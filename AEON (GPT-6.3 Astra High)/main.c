// AEON | macOS arm64 host. C -> Cocoa / Metal via the native runtime ABI.
#include <objc/runtime.h>
#include <objc/message.h>
#include <CoreGraphics/CoreGraphics.h>
#include <AudioToolbox/AudioToolbox.h>
#include <mach/mach_time.h>
#include <zlib.h>
#include <stdint.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "gpu.h"
#include "journey.h"
#include "music.h"

extern id MTLCreateSystemDefaultDevice(void);
#define C(k) ((id)objc_getClass(#k))
#define S(m) sel_registerName(#m)
#define M(T,a,m,...) ((T(*)(id,SEL,##__VA_ARGS__))objc_msgSend)(a,S(m)
#define get(a,m) M(id,a,m))
#define send(a,m,v) M(void,a,m,id),v)
#define obj(a,m,v) M(id,a,m,id),v)
#define num(a,m,v) M(void,a,m,long),v)
#define flag(a,m,v) M(void,a,m,BOOL),v)
#define ns(t) M(id,C(NSString),stringWithUTF8String:,const char *),t)
#define release(a) M(void,a,release))
#define pool() get(C(NSAutoreleasePool),new)
#define msg(a,m) M(void,a,m))
typedef unsigned long U;
typedef struct {U x,y,z;} Extent;
typedef struct {
    float w,h,beat,param;
    float env,form,duration,transition;
    float f[16];
} Uniform;
static Uniform settings(Shot shot,int w,int h){
    Uniform u={w,h,shot.beat,0,shot.env,shot.form,shot.len,0,{0}};
    uint64_t id=shot.id;
    for(int i=0;i<12;i++)u.f[i]=unit(&id);
    int code=choreography(shot);
    u.f[0]=(code%12+.5f)/12.f;
    u.f[12]=(code/12)%8;
    u.f[13]=code/96;
    // A distinct phase trajectory for each shot, independent of uptime.
    u.f[14]=(shot.id&65535)/65536.f;
    u.f[15]=((shot.id>>16)&65535)/65536.f;
    return u;
}
static id device,queue,scene,down,up,post,dust,blend,tex[7],prevScene,mixed;
#ifndef PROOF
static id layer,window;
#endif
static int W,H;
static double now(void){
    static mach_timebase_info_data_t tb;
    if(!tb.denom) mach_timebase_info(&tb);
    return mach_absolute_time()*(1e-9*tb.numer/tb.denom);
}
static id check(id a,id err){
    if(!a){fprintf(stderr,"%s\n",err ? M(const char*,get(err,localizedDescription),UTF8String)) : "Metal unavailable"); exit(1);}
    return a;
}
static id pipeline(id lib,const char *name,int format){
    id desc=get(C(MTLRenderPipelineDescriptor),new),err=nil;
    int points=!strcmp(name,"dust");
    id vs=obj(lib,newFunctionWithName:,ns(points?"spark":"screen")),fs=obj(lib,newFunctionWithName:,ns(name));
    send(desc,setVertexFunction:,vs);
    send(desc,setFragmentFunction:,fs);
    id col=M(id,get(desc,colorAttachments),objectAtIndexedSubscript:,U),0);
    num(col,setPixelFormat:,format);
    if(points){
        flag(col,setBlendingEnabled:,YES);
        num(col,setSourceRGBBlendFactor:,1);
        num(col,setDestinationRGBBlendFactor:,1);
    }
    id p=M(id,device,newRenderPipelineStateWithDescriptor:error:,id,id*),desc,&err);
    release(vs);release(fs);release(desc);
    return check(p,err);
}
static id texture(int w,int h,int format){
    id d=M(id,C(MTLTextureDescriptor),texture2DDescriptorWithPixelFormat:width:height:mipmapped:,U,U,U,BOOL),format,w,h,NO);
    num(d,setUsage:,5);
    return check(obj(device,newTextureWithDescriptor:,d),nil);
}
static void setup(int w,int h){
    W=w; H=h;
    device=check(MTLCreateSystemDefaultDevice(),nil);
    queue=get(device,newCommandQueue);
    static unsigned char src[131072]; uLongf len=sizeof(src)-1;
    if(uncompress(src,&len,gpu,sizeof(gpu))) exit(2);
    id err=nil;
    id lib=M(id,device,newLibraryWithSource:options:error:,id,id,id*),ns((char*)src),nil,&err);
    check(lib,err);
    scene=pipeline(lib,"world",115);
    down=pipeline(lib,"shrink",115);
    up=pipeline(lib,"grow",115);
    post=pipeline(lib,"film",80);
    dust=pipeline(lib,"dust",115);
    blend=pipeline(lib,"splice",115);
    prevScene=texture(W,H,115);mixed=texture(W,H,115);
    release(lib);
    for(int i=0;i<7;i++) tex[i]=texture(W>>i,H>>i,115);
}
static void pass(id cmd,id p,id dst,id t0,id t1,Uniform u){
    id desc=get(C(MTLRenderPassDescriptor),renderPassDescriptor);
    id att=M(id,get(desc,colorAttachments),objectAtIndexedSubscript:,U),0);
    send(att,setTexture:,dst); num(att,setStoreAction:,1);
    id encoder=obj(cmd,renderCommandEncoderWithDescriptor:,desc);
    send(encoder,setRenderPipelineState:,p);
    M(void,encoder,setFragmentBytes:length:atIndex:,void*,U,U),&u,sizeof(u),0);
    if(t0) M(void,encoder,setFragmentTexture:atIndex:,id,U),t0,0);
    if(t1) M(void,encoder,setFragmentTexture:atIndex:,id,U),t1,1);
    M(void,encoder,drawPrimitives:vertexStart:vertexCount:,U,U,U),3,0,3);
    if(p==scene){
        send(encoder,setRenderPipelineState:,dust);
        M(void,encoder,setVertexBytes:length:atIndex:,void*,U,U),&u,sizeof(u),0);
        M(void,encoder,drawPrimitives:vertexStart:vertexCount:,U,U,U),0,0,u.form<6?245760:18432);
    }
    msg(encoder,endEncoding);
}
static id blur[6];
static id draw(id dst,id drawable,double b){
    id cmd=get(queue,commandBuffer);
    static Deck deck,old;
    Shot s=at(&deck,b);
    Uniform u=settings(s,W,H);
    pass(cmd,scene,tex[0],nil,nil,u);
    id src=tex[0];
    if(s.number&&s.beat<2.){
        Shot a=at(&old,b-s.beat-1.);
        a.beat=a.len+s.beat;
        pass(cmd,scene,prevScene,nil,nil,settings(a,W,H));
        u.transition=1.;
        pass(cmd,blend,mixed,prevScene,src,u);
        src=mixed;
    }
    for(int i=1;i<=6;i++){
        u.param=i;
        pass(cmd,down,tex[i],i==1?src:tex[i-1],nil,u);
    }
    id prev=tex[6];
    for(int i=5;i>0;i--){
        if(!blur[i])blur[i]=texture(W>>i,H>>i,115);
        pass(cmd,up,blur[i],tex[i],prev,u);
        prev=blur[i];
    }
    pass(cmd,post,dst,src,prev,u);
    if(drawable) send(cmd,presentDrawable:,drawable);
    msg(cmd,commit);
    return cmd;
}
#ifdef PROOF
int main(int argc,char **argv){
    session=getenv("SEED")?strtoull(getenv("SEED"),NULL,10):173;
    id mem=pool();
    if(argc==1){
        float out[9600]; double start=now();
        for(int i=0;i<1200;i++){sound(out,4800); fwrite(out,8,4800,stdout);}
        fprintf(stderr,"Audio %.2fs\n",now()-start);return 0;
    }
    int w=atoi(argv[1]);setup(w,w*9/16);
    id dst=texture(W,H,80);uint8_t *buf=malloc(4*W*H);
    for(int i=2;i<argc;i++){
        id frame=pool();
        double b=atof(argv[i]);
        Deck plan={0}; Shot sh=at(&plan,fabs(b));
        printf("shot %llu sky %d shape %d layout %d  ",(unsigned long long)sh.number,sh.env,sh.form, (choreography(sh)/12)%8);
        int n=(b<0)?40:1;
        double start=now();
        for(int k=0;k<n;k++){
            id cmd=draw(dst,nil,fabs(b)+k*.04);
            msg(cmd,waitUntilCompleted);
            check(!get(cmd,error)?cmd:nil,get(cmd,error));
        }
        printf("%g  %.2fms\n",b,1000*(now()-start)/n);fflush(stdout);
        if(n==1){
            typedef struct{Extent o,s;} Region;
            M(void,dst,getBytes:bytesPerRow:fromRegion:mipmapLevel:,void*,U,Region,U),buf,W*4,(Region){{0,0,0},{W,H,1}},0);
            char path[80];snprintf(path,sizeof(path),"frame-%s.ppm",argv[i]);
            FILE *f=fopen(path,"wb");fprintf(f,"P6\n%d %d\n255\n",W,H);
            for(int j=0;j<W*H;j++){uint8_t *a=buf+4*j;fputc(a[2],f);fputc(a[1],f);fputc(a[0],f);}
            fclose(f);
        }
        release(frame);
    }
    release(mem);
}
#else
static void fill(void *ctx,AudioQueueRef q,AudioQueueBufferRef b){
    (void)ctx;
    sound(b->mAudioData,b->mAudioDataBytesCapacity/8);
    b->mAudioDataByteSize=b->mAudioDataBytesCapacity;
    AudioQueueEnqueueBuffer(q,b,0,NULL);
}
static AudioQueueRef music(void){
    AudioQueueRef q;
    AudioStreamBasicDescription fmt={48000,kAudioFormatLinearPCM,kAudioFormatFlagIsFloat|kAudioFormatFlagIsPacked,8,1,8,2,32,0};
    if(AudioQueueNewOutput(&fmt,fill,NULL,NULL,NULL,0,&q)) return NULL;
    for(int i=0;i<5;i++){
        AudioQueueBufferRef b;
        if(AudioQueueAllocateBuffer(q,16384,&b)) return NULL;
        fill(NULL,q,b);
    }
#ifdef SILENT_TEST
    AudioQueueSetParameter(q,kAudioQueueParam_Volume,0);
#endif
    if(AudioQueueStart(q,NULL)) return NULL;
    return q;
}
// AppKit's borderless windows need to opt into keyboard focus.
static BOOL canKey(id self,SEL cmd){(void)self;(void)cmd;return YES;}
int main(int argc,char **argv){
    arc4random_buf(&session,sizeof(session));
    int windowed=argc>1 && !strcmp(argv[1],"-w");
    id mem=pool(),app=get(C(NSApplication),sharedApplication);
    M(BOOL,app,setActivationPolicy:,long),0);
    msg(app,finishLaunching);
    id screen=get(C(NSScreen),mainScreen);
    CGRect r=M(CGRect,screen,frame));
    if(windowed) {r.size.width*=.78;r.size.height=r.size.width*9/16;}
    double scale=fmin(M(double,screen,backingScaleFactor)),2304./r.size.width);
    setup((int)(r.size.width*scale)&~1,(int)(r.size.height*scale)&~1);
    Class wc=objc_allocateClassPair((Class)C(NSWindow),"AeonWindow",0);
    class_addMethod(wc,S(canBecomeKeyWindow),(IMP)canKey,"B@:");
    objc_registerClassPair(wc);
    window=M(id,get((id)wc,alloc),initWithContentRect:styleMask:backing:defer:,CGRect,U,U,BOOL),r,windowed?3:0,2,NO);
    send(window,setTitle:,ns("AEON"));
    flag(window,setReleasedWhenClosed:,NO);
    if(windowed) msg(window,center);
    else {num(window,setLevel:,4);flag(window,setHidesOnDeactivate:,YES);num(app,setPresentationOptions:,10);}
    layer=get(C(CAMetalLayer),layer);
    send(layer,setDevice:,device);num(layer,setPixelFormat:,80);
    id view=get(window,contentView);
    flag(view,setWantsLayer:,YES);send(view,setLayer:,layer);
    M(void,layer,setDrawableSize:,CGSize),CGSizeMake(W,H));
    id preroll=pool(),first=get(layer,nextDrawable);
    if(first)msg(draw(get(first,texture),first,0),waitUntilCompleted);
    release(preroll);
#ifdef SILENT_TEST
    M(void,window,setAlphaValue:,double),.02);
    flag(window,setIgnoresMouseEvents:,YES);
    send(window,orderBack:,nil);
    int frames=0,clocks=0,sent=0,escaped=0;double stamp=0,last=0;
#else
    send(window,makeKeyAndOrderFront:,nil);flag(app,activateIgnoringOtherApps:,YES);
    if(!windowed)msg(C(NSCursor),hide);
#endif
    // Hold a playback-scoped display assertion only for a full-screen show.
    id info=get(C(NSProcessInfo),processInfo);
    id activity=windowed?nil:M(id,info,beginActivityWithOptions:reason:,U,id),1UL<<40,ns("AEON full-screen playback"));
    AudioQueueRef q=music();
    double start=now(),beat=0;
    double sync=0,lastSync=start;
    for(;;){
        id frame=pool(),event;
        while((event=M(id,app,nextEventMatchingMask:untilDate:inMode:dequeue:,U,id,id,BOOL),~0UL,get(C(NSDate),distantPast),ns("kCFRunLoopDefaultMode"),YES))){
            if(M(long,event,type))==10){
                int code=M(unsigned short,event,keyCode));
                if(code==53){
#ifdef SILENT_TEST
                    escaped=1;
#endif
                    goto done;
                }
            }
            send(app,sendEvent:,event);
        }
        if(windowed&&!M(BOOL,window,isVisible)))break;
        id drawable=get(layer,nextDrawable);
        AudioTimeStamp ts={0};
        double wall=now();
        if(q && !AudioQueueGetCurrentTime(q,NULL,&ts,NULL) && ts.mSampleTime/BEAT>sync){
            sync=ts.mSampleTime/BEAT;
            lastSync=wall;
        }
        beat=fmax(beat,sync+(wall-lastSync)*(128./60));
#ifdef SILENT_TEST
        frames++;
        if(q&&ts.mSampleTime>0)clocks++;
        if(now()-start>=stamp){
            fprintf(stderr,"%.2f s  %d frames  beat %.3f  audio %.0f  %.1fx%.1f\n",now()-start,frames,beat,ts.mSampleTime,M(CGSize,layer,drawableSize)).width,M(CGSize,layer,drawableSize)).height);
            stamp+=5;
        }
        if(beat+0.04<last)fprintf(stderr,"clock reversed\n");
        last=beat;
        if(!sent&&now()-start>TEST_TIME){
            id key=M(id,C(NSEvent),keyEventWithType:location:modifierFlags:timestamp:windowNumber:context:characters:charactersIgnoringModifiers:isARepeat:keyCode:,U,CGPoint,U,double,long,id,id,id,BOOL,unsigned short),10,CGPointZero,0,wall,M(long,window,windowNumber)),nil,ns("\033"),ns("\033"),NO,53);
            M(void,app,postEvent:atStart:,id,BOOL),key,YES);
            sent=1;
        }
        if(now()-start>TEST_TIME+4)break;
#endif

        if(drawable)draw(get(drawable,texture),drawable,beat);
        release(frame);
    }
done:
    if(activity)send(info,endActivity:,activity);
    if(q)AudioQueueDispose(q,1);
#ifndef SILENT_TEST
    if(!windowed)msg(C(NSCursor),unhide);
#else
    fprintf(stderr,"%.3fs: %d presented, %d audio timestamps, beat %.3f\n",now()-start,frames,clocks,beat);
    if(!frames||clocks<frames*.95||!escaped)return 1;
    fprintf(stderr,"Esc received\n");
#endif
    send(window,orderOut:,nil);
    release(mem);
    return 0;
}
#endif
