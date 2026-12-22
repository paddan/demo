// ---------- the show ----------
static World*Wa,*Wb;static id<MTLComputePipelineState> Dp;static double bA,bB,cross=1e9,begun;static _Atomic int ready,busy;
static World*pend;static id<MTLComputePipelineState> pendD;static dispatch_queue_t bg;
static CM ca,cb_;static V4 nA_[16],nB_[16],nC_[16];static double nT[16];static int nI;static double kT=-99,sT=-99;static int fno,first=1;static _Atomic int gput;
static int root=33,half,fps=60;static int tries=7;

static Song tune(World*w){float*m=w->m;uint64_t h=mixh(w->id^99);Song s;s.seed=(uint32_t)h;static const int mv[8]={5,7,-3,3,-4,2,-2,8};root+=mv[(h>>32)&7];while(root>40)root-=12;while(root<29)root+=12;s.root=root;
  float e=m['e'-'a'];e=w->kind==11?.1f:e;s.energy=e;s.bright=((h>>40)&255)/255.f;s.wet=((h>>48)&255)/255.f*.7f+.3f*(m['r'-'a']<.1f?1:.5f);s.scale=(h>>56)%6;s.bpm=86+34*e+((h>>44)&7);return s;}
static void direct(void){if(busy)return;busy=1;World*a=Wa;dispatch_async(bg,^{World*n=0;while(!n)n=audition(tries);pendD=splice(a,n);pend=n;ready=1;});}

// letters as strokes on a 5x7 grid; an A needs no crossbar out here
static const char*const GL="002640\0" "00063645443303 33424130 3000\0" "461605011040\0" "00063645413000\0" "46060040 0333\0" "460600 0333\0" "4616050110404323\0" "0006 0343 4640\0" "2026\0" "4641301001\0" "0006 46030340\0" "060040\0" "0006234640\0" "00064046\0" "1636454130100105 0516\0" "000636454433 3303\0" "1636454130100105 0516 2240\0" "000636454433 3303 2340\0" "46160504133342413000\0" "0646 2620\0" "060110304146\0" "062046\0" "0610243046\0" "0046 0640\0" "0623 4623 2320\0" "06460040\0";
static void letters(const char*s,float sz,float y0){
  static float sg[400][4];int n=0;float tot=0;int L=(int)strlen(s);
  for(int i=0;i<L;i++){const char*g=GL;for(int k=s[i]-'A';k-->0;)g+=strlen(g)+1;float ox=(i-(L-1)*.5f)*1.45f*sz-.5f*sz;
    for(;*g;){if(*g==' '){g+=1;continue;}if(g[2]&&g[2]!=' '){float*q=sg[n++];for(int j=0;j<2;j++){q[2*j]=ox+(g[2*j]-'0')*.25f*sz;q[2*j+1]=y0+((g[2*j+1]-'0')/6.f-.5f)*sz*1.5f;}tot+=hypotf(q[2]-q[0],q[3]-q[1]);}g+=2;}}
  V4*o=bt.contents;float a=0;int j=0;float l=hypotf(sg[0][2]-sg[0][0],sg[0][3]-sg[0][1]);
  for(int i=0;i<1024;i++){float x=tot*i/1024;while(x>a+l&&j<n-1){a+=l;j++;l=hypotf(sg[j][2]-sg[j][0],sg[j][3]-sg[j][1]);}float u=(x-a)/l,v=fminf((x+tot/1024-a)/l,1);float*q=sg[j];
    o[i]=(V4){q[0]+(q[2]-q[0])*u,q[1]+(q[3]-q[1])*u,q[0]+(q[2]-q[0])*v,q[1]+(q[3]-q[1])*v};}
}
static float half_(int i,int b){float f=1,r=0;while(i){f/=b;r+=f*(i%b);i/=b;}return r;}

// The system keeps every compiled shader on disk forever. Ours are never seen twice, so give
// this process a private cache folder that nothing can be written to.
static void nocache(void){char p[1024];setenv("DIRHELPER_USER_DIR_SUFFIX","hapax",1);if(confstr(_CS_DARWIN_USER_CACHE_DIR,p,sizeof p)&&strstr(p,"hapax")){mkdir(p,0700);chmod(p,0500);}}
static bool setup(const char*pp,const char*gg,const char*ff){
  nocache();
  dv=MTLCreateSystemDefaultDevice();qu=[dv newCommandQueue];qb=[dv newCommandQueue];pre=[[NSString alloc] initWithUTF8String:pp];gram=strdup(gg);parse(gram);
  fx=comp([NSString stringWithFormat:@"%s%s",pp,ff]);if(!fx)return 0;
  kdn=kern(fx,@"dn");kup=kern(fx,@"up");kex=kern(fx,@"ex");
  MTLRenderPipelineDescriptor*d=[MTLRenderPipelineDescriptor new];d.vertexFunction=[fx newFunctionWithName:@"pv"];d.fragmentFunction=[fx newFunctionWithName:@"pf"];
  MTLRenderPipelineColorAttachmentDescriptor*c=d.colorAttachments[0];c.pixelFormat=MTLPixelFormatRGBA16Float;c.blendingEnabled=YES;c.sourceRGBBlendFactor=c.destinationRGBBlendFactor=MTLBlendFactorOne;
  rpt=[dv newRenderPipelineStateWithDescriptor:d error:0];d.vertexFunction=[fx newFunctionWithName:@"fv"];d.fragmentFunction=[fx newFunctionWithName:@"ff"];c.blendingEnabled=NO;c.pixelFormat=MTLPixelFormatBGRA8Unorm;rff=[dv newRenderPipelineStateWithDescriptor:d error:0];
  arch=calloc(4096,sizeof*arch);bp=[dv newBufferWithLength:NP*32 options:MTLResourceStorageModePrivate];be=[dv newBufferWithLength:16 options:0];bt=[dv newBufferWithLength:16384 options:0];bd=[dv newBufferWithLength:128 options:0];
  *(float*)be.contents=1;bg=dispatch_queue_create("h",dispatch_queue_attr_make_with_qos_class(0,QOS_CLASS_UTILITY,0));return rpt&&rff;
}
static void screen(int w,int h){
  OW=w&~7;OH=h&~7;MW=(int)(OW*.67f)&~1;MH=(int)(OH*.67f)&~1;tc=tex(MW,MH,MTLPixelFormatRGBA16Float,0);td=tex(MW,MH,MTLPixelFormatR32Float,0);tm_=tex(MW,MH,MTLPixelFormatRG16Float,0);th=tex(OW,OH,MTLPixelFormatRGBA16Float,0);
  for(int i=0;i<7;i++)tb[i]=tex(MAX(OW>>(i+1),1),MAX(OH>>(i+1),1),MTLPixelFormatRGBA16Float,0);
  MTLFXTemporalScalerDescriptor*d=[MTLFXTemporalScalerDescriptor new];d.colorTextureFormat=d.outputTextureFormat=MTLPixelFormatRGBA16Float;d.depthTextureFormat=MTLPixelFormatR32Float;d.motionTextureFormat=MTLPixelFormatRG16Float;
  d.inputWidth=MW;d.inputHeight=MH;d.outputWidth=OW;d.outputHeight=OH;d.autoExposureEnabled=YES;d.inputContentPropertiesEnabled=YES;d.inputContentMinScale=1.48f;d.inputContentMaxScale=3;up=[d newTemporalScalerWithDevice:dv];up.depthReversed=YES;
}
static void open_(void){ // world zero: nothing but dust
  Wa=birth(0,11);build(Wa);Wa->m['e'-'a']=.0f;letters("HAPAX",fminf(1.25f,.52f*OW/OH),0);bA=0;S_song[0]=tune(Wa);S_song[0].bpm=92;S_init((uint32_t)runseed);direct();}

static void frame(double vb,float dt,id<MTLTexture> dst,id<CAMetalDrawable> dr,float fade){
  U u;memset(&u,0,sizeof u);bool sw=0;
  if(ready&&cross>1e8&&busy){double c=ceil((vb+20.2)/16)*16,m=begun+(first?32:64);if(c<m)c=m;Wb=pend;Dp=pendD;S_song[1]=tune(Wb);cross=c;S_cross=c;bB=c-20;ready=0;}
  if(vb>=cross){World*o=Wa;u.a0=ca;sw=1;Wa=Wb;bA=bB;Wb=0;begun=cross;cross=1e9;first=0;memcpy(nA_,nB_,sizeof nA_);[Dp release];Dp=0;bury(o);busy=half=0;direct();letters(Wa->name,fminf(.62f,OW*.9f/OH/strlen(Wa->name)*1.7f),-1.15f);}
  float T=(vb-bA)*.55f,TB=(vb-bB)*.55f,tau=cross<1e8?(float)((vb-bB)/20):-1;bool du=tau>=0&&Dp;
  CM c;camera(Wa,T,&c);u.a=c;if(!sw)u.a0=fno?ca:c;u.wa=Wa->p;ca=c;
  if(du){CM d;camera(Wb,TB,&d);u.b=d;u.b0=cb_;u.wb=Wb->p;cb_=d;
    int md=Wa->m['m'-'a'];float r=md==3?1.1f:1.35f,D0=md==1?Wa->m['r'-'a']*.52f:md==0?9:12,x=D0+(r*.93f-D0)*(.12f*tau+.88f*powf(tau,3.6f)),w=(1-tau*tau);V4 p;
    if(md==0){float z=camz(Wa,T);V4 q=along(Wa,z+x);p=q*w+(c.p+c.f*x)*(1-w);}else p=c.p+c.f*x+(c.r*sinf(vb*.21f)*1.6f+c.u*(.5f+.4f*sinf(vb*.17f)))*w*.8f;
    p.w=r*sm(tau*3.2f)*(1+.05f*expf(-(vb-kT)*3));u.po=p;float g=sm(tau*4);u.pl=(V4){.95f*(1-powf(tau,5)),(float)vb*.13f,g,(float)(Wb->id>>9&3)};u.g.w=sm(tau*2.2f-.1f)*(1-sm(tau*8-7));
    float x_=(Wa->lum>0?Wa->lum:.02f)/(Wb->lum+.001f)*1.5f;x_=x_<.6f?.6f:x_>7?7:x_;u.r.x=x_+(1-x_)*powf(tau,7);}
  // sound becomes light
  Ev e;static Ev hold;static int hv;while(hv||S_event(&hold)){hv=1;if(hold.beat>vb&&hold.beat<vb+8)break;hv=0;e=hold;if(e.type==1)kT=e.beat;else if(e.type==2)sT=e.beat;else{int i=nI++&15;float y=((int)(e.pitch*7)%11-5)*.32f;nT[i]=e.beat;
      nA_[i]=c.p+c.f*(5+e.vel*4)+c.r*(e.pan*4)+c.u*y;if(du)nB_[i]=u.b.p+u.b.f*(5+e.vel*4)+u.b.r*(e.pan*4)+u.b.u*y;else nB_[i]=nA_[i];float hu=e.pitch*.5236f;nC_[i]=lch(.76f,.17f,hu,e.vel);nC_[i]=mul(nC_[i],1.5f);}}
  for(int i=0;i<16;i++){float ag=(vb-nT[i])*.55f;V4 k=nC_[i];k.w*=ag<0?0:expf(-ag*1.25f)*fminf(ag*12,1);u.na[i]=nA_[i];u.nb[i]=nB_[i];u.na[i].w=u.nb[i].w=ag;u.nc[i]=k;}
  u.m=(V4){(float)vb,expf(-(vb-kT)*3.2),expf(-(vb-sT)*4),Wa->m['e'-'a']};
  static const float bx[6]={0};(void)bx;int at=Wa->kind==11;double tw=vb-begun;float a=first?5:3,b=first?21:17;float tx=tw>a&&tw<b?sm((tw-a)/5)*1:0;
  fno++;int RW=(int)(OW*scl)&~1,RH=(int)(OH*scl)&~1;if(RW>MW)RW=MW;if(RH>MH)RH=MH;float jx=half_(1+(fno&31),2)-.5f,jy=half_(1+(fno&31),3)-.5f;
  u.v=(V4){RW,RH,jx,jy};u.g.x=fno%4096;u.g.y=fmaxf(dt,.001f);u.g.z=tx;u.w=(V4){at?4:Wa->m['m'-'a'],sw,at?11:5.5f,fno==1};u.o=(V4){OW,OH,(float)RW/MW,(float)RH/MH};
  u.q=(V4){fade*sm(vb/6),(at?1.5f:.45f),first?1.25f:.8f,org(Wa,T)};
  if(!at){u.sa=lamp(Wa,T,.4f);u.sa.w*=(1+.8f*u.m.y)*(1-.8f*u.g.w);}if(du&&Wb->kind!=11)u.sb=lamp(Wb,TB,.4f);
#ifdef DEV
  if(getenv("NOP"))u.q.y=0;
#endif
  static id<MTLBuffer> ub[4];if(!ub[0])for(int i=0;i<4;i++)ub[i]=[dv newBufferWithLength:sizeof u options:0];id<MTLBuffer> B=ub[fno&3];memcpy(B.contents,&u,sizeof u);
  id<MTLCommandBuffer> cb=[qu commandBuffer];id<MTLComputeCommandEncoder> k=[cb computeCommandEncoder];
  [k setBuffer:B offset:0 atIndex:0];[k setTexture:tc atIndex:0];[k setTexture:td atIndex:1];[k setTexture:tm_ atIndex:2];grid(k,du?Dp:Wa->solo,RW,RH);
  int np=(int)(NP*(at?1:.45f)*fminf(1,scl/.5f));[k setBuffer:bp offset:0 atIndex:1];[k setBuffer:bt offset:0 atIndex:2];
#ifdef DEV
  if(getenv("NPT"))np=atoi(getenv("NPT"));
#endif
  grid(k,Wa->sim,sw||fno==1?NP:np,1);
  [k setBuffer:bd offset:0 atIndex:1];grid(k,Wa->prob,32,1);[k endEncoding];
  up.colorTexture=tc;up.depthTexture=td;up.motionTexture=tm_;up.outputTexture=th;up.inputContentWidth=RW;up.inputContentHeight=RH;up.motionVectorScaleX=RW;up.motionVectorScaleY=RH;up.jitterOffsetX=-jx;up.jitterOffsetY=-jy;up.reset=fno==1;
#ifdef DEV
  if(getenv("JS")){int j=atoi(getenv("JS"));up.jitterOffsetX=j&1?jx:-jx;up.jitterOffsetY=j&2?jy:-jy;if(j&4){up.motionVectorScaleX=-RW;up.motionVectorScaleY=-RH;}if(j&8)up.motionVectorScaleX=up.motionVectorScaleY=0;}
#endif
  [up encodeToCommandBuffer:cb];
  MTLRenderPassDescriptor*rp=[MTLRenderPassDescriptor renderPassDescriptor];rp.colorAttachments[0].texture=th;rp.colorAttachments[0].loadAction=MTLLoadActionLoad;rp.colorAttachments[0].storeAction=MTLStoreActionStore;
  id<MTLRenderCommandEncoder> r=[cb renderCommandEncoderWithDescriptor:rp];[r setRenderPipelineState:rpt];[r setVertexBuffer:B offset:0 atIndex:0];[r setVertexBuffer:bp offset:0 atIndex:1];[r setVertexBuffer:be offset:0 atIndex:2];[r setVertexTexture:td atIndex:0];[r drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:np];[r endEncoding];
  k=[cb computeCommandEncoder];V4 z={1,.62f,0,0};for(int i=0;i<7;i++){z.x=!i;[k setBytes:&z length:16 atIndex:0];[k setTexture:i?tb[i-1]:th atIndex:0];[k setTexture:tb[i] atIndex:1];grid(k,kdn,(int)tb[i].width,(int)tb[i].height);}
  z.x=fno<3;z.y=1-expf(-dt*1.6f);[k setBuffer:be offset:0 atIndex:0];[k setBytes:&z length:16 atIndex:1];[k setTexture:tb[5] atIndex:0];grid(k,kex,1,1);z.y=.62f;
  for(int i=5;i>=0;i--){[k setBytes:&z length:16 atIndex:0];[k setTexture:tb[i+1] atIndex:0];[k setTexture:tb[i] atIndex:1];grid(k,kup,(int)tb[i].width,(int)tb[i].height);}[k endEncoding];
  rp.colorAttachments[0].texture=dst;rp.colorAttachments[0].loadAction=MTLLoadActionDontCare;r=[cb renderCommandEncoderWithDescriptor:rp];[r setRenderPipelineState:rff];[r setFragmentBuffer:B offset:0 atIndex:0];[r setFragmentBuffer:be offset:0 atIndex:1];[r setFragmentTexture:th atIndex:0];[r setFragmentTexture:tb[0] atIndex:1];[r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];[r endEncoding];
  if(dr){if(half)[cb presentDrawable:dr afterMinimumDuration:1.9/fps];else [cb presentDrawable:dr];}
  [cb addCompletedHandler:^(id<MTLCommandBuffer> q){gput=(int)((q.GPUEndTime-q.GPUStartTime)*1e6);float*D=bd.contents;for(int i=0;i<32;i++){float y=1-2*(i+.5f)/32;S_echo[i]=D[i];S_echop[i]=sqrtf(1-y*y)*cosf(i*2.39996f);}}];
  [cb commit];if(!dr)[cb waitUntilCompleted];
}
#ifdef DEV
#include "dev.h"
#endif
static OSStatus snd(void*a,AudioUnitRenderActionFlags*f,const AudioTimeStamp*t,UInt32 b,UInt32 n,AudioBufferList*l){S_render(l->mBuffers[0].mData,n);return 0;}
static bool sound(void){
  AudioComponentDescription d={'auou','def ','appl',0,0};AudioComponent c=AudioComponentFindNext(0,&d);AudioUnit x;if(!c||AudioComponentInstanceNew(c,&x))return 0;
  AudioStreamBasicDescription s={48000,kAudioFormatLinearPCM,kAudioFormatFlagIsFloat|kAudioFormatFlagIsPacked,8,1,8,2,32,0};AURenderCallbackStruct r={snd,0};
  return !AudioUnitSetProperty(x,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Input,0,&s,sizeof s)&&!AudioUnitSetProperty(x,kAudioUnitProperty_SetRenderCallback,kAudioUnitScope_Input,0,&r,sizeof r)&&!AudioUnitInitialize(x)&&!AudioOutputUnitStart(x);
}
@interface HX:NSWindow @end
@implementation HX -(BOOL)canBecomeKeyWindow{return YES;} @end

#ifndef DEV
#include "blob.h"
static char*unpack(void){char*o=calloc(1,RAWLEN+1);compression_decode_buffer((uint8_t*)o,RAWLEN,blob,sizeof blob,0,COMPRESSION_LZMA);return o;}
#endif
int main(int ac,char**av){@autoreleasepool{
  runseed=((uint64_t)arc4random()<<32)|arc4random();
#ifdef DEV
  if(ac>1)return dev(ac,av);char*s0=slurp("prelude.metal"),*s1=slurp("worlds.txt"),*s2=slurp("fixed.metal");
#else
  char*s0=unpack(),*s1=s0+strlen(s0)+0,*s2;s1=strchr(s0,1);*s1++=0;s2=strchr(s1,1);*s2++=0;
#endif
  if(!setup(s0,s1,s2)){fprintf(stderr,"HAPAX needs a Metal GPU.\n");return 1;}
  [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];[NSApp finishLaunching];
  NSScreen*S=NSScreen.mainScreen;NSRect f=S.frame;HX*w=[[HX alloc] initWithContentRect:f styleMask:0 backing:NSBackingStoreBuffered defer:NO];
  CAMetalLayer*l=[CAMetalLayer layer];l.device=dv;l.pixelFormat=MTLPixelFormatBGRA8Unorm;l.opaque=YES;float q=S.backingScaleFactor,W=f.size.width*q,H=f.size.height*q;while(W>3900){W/=2;H/=2;}screen(W,H);l.drawableSize=CGSizeMake(OW,OH);
  w.contentView.layer=l;w.contentView.wantsLayer=YES;w.backgroundColor=NSColor.blackColor;[w setFrame:f display:YES];
  [NSApp setPresentationOptions:NSApplicationPresentationHideDock|NSApplicationPresentationHideMenuBar];[w makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];[NSCursor hide];
  [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiated|NSActivityIdleDisplaySleepDisabled|NSActivityLatencyCritical reason:@"demo"];
  open_();bool aud=sound();double t0=CACurrentMediaTime(),vb=0;float fade=1,sd=1/60.f;fps=MAX(S.maximumFramesPerSecond,60);
  for(;;)@autoreleasepool{
    NSEvent*e;while((e=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil inMode:NSDefaultRunLoopMode dequeue:YES])){if(e.type==NSEventTypeKeyDown){
#ifdef DEV
      fprintf(stderr,"key %d at %.2f\n",e.keyCode,CACurrentMediaTime()-t0);
#endif
      if(e.keyCode==53||(e.keyCode==12&&e.modifierFlags&NSEventModifierFlagCommand))S_quit=1;}else [NSApp sendEvent:e];}
    id<CAMetalDrawable> d=[l nextDrawable];if(!d){usleep(4000);continue;}
    double t=CACurrentMediaTime(),dt=t-t0;t0=t;if(dt>.1)dt=.1;
    if(!aud){float z[2*4800];int n=(int)(dt*48000);S_render(z,MIN(n,4800));}
    sd+=(dt-sd)*.12f;dt=sd;vb+=dt*S_bps;double er=S_beat-vb;vb+=fabs(er)>1?er:er*.03;
    if(CGEventSourceKeyState(kCGEventSourceStateHIDSystemState,53)&&NSApp.isActive)S_quit=1; // even if the event itself gets lost
    if(S_quit&&(fade-=dt*3.2)<=0)break;
    float g=gput*1e-6f;if(g>0){static int slow;slow=scl<.336f&&g>.95f/fps?slow+1:0;if(slow>150&&fps>90)half=1;float k=sqrtf((half?1.5f:.8f)/fps/g);k=k<.985f?.985f:k>1.004f?1.004f:k;scl*=k;scl=scl<.3334f?.3334f:scl>.67f?.67f:scl;}
    frame(vb,dt,d.texture,d,fade);
#ifdef DEV
    {static int n;static double l,mx_;if(t-l>2){fprintf(stderr,"fps %.0f gpu %.2fms scale %.2f half %d worst %.1fms beat %.1f/%.1f kind %d ready %d active %d key %d\n",n/(t-l),gput*1e-3,scl,half,mx_*1e3,vb,S_beat,Wa->kind,(int)ready,NSApp.isActive,w.isKeyWindow);l=t;n=0;mx_=0;}n++;static double pt;if(pt&&t-pt>mx_)mx_=t-pt;pt=t;}
#endif
  }
  _exit(0);}
}
