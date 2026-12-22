// development only: headless stills, contact sheets and wav (not part of the shipped binary)
#import <ImageIO/ImageIO.h>
static void png(Tex t,const char*fn){int w=(int)t.width,h=(int)t.height;id<MTLBuffer> b=[dev newBufferWithLength:w*h*8l options:0];id<MTLCommandBuffer> c=[cq commandBuffer];id<MTLBlitCommandEncoder> e=[c blitCommandEncoder];
 [e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1) toBuffer:b destinationOffset:0 destinationBytesPerRow:w*8 destinationBytesPerImage:w*h*8l];[e endEncoding];[c commit];[c waitUntilCompleted];
 uint8_t*o=malloc(w*h*4l);__fp16*p=b.contents;for(long i=0;i<w*h*4l;i++){float v=p[i];v=v<0?0:v>1?1:v;v=v<.0031308f?v*12.92f:1.055f*powf(v,1/2.4f)-.055f;o[i]=(i&3)==3?255:v*255+.5f;}
 CGColorSpaceRef s=CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);CGContextRef x=CGBitmapContextCreate(o,w,h,8,w*4,s,kCGImageAlphaNoneSkipLast);CGImageRef im=CGBitmapContextCreateImage(x);
 CGImageDestinationRef d=CGImageDestinationCreateWithURL((CFURLRef)[NSURL fileURLWithPath:@(fn)],CFSTR("public.png"),1,0);CGImageDestinationAddImage(d,im,0);CGImageDestinationFinalize(d);free(o);}
static void step1(Tex out,float dt){dispatch_semaphore_wait(sem,DISPATCH_TIME_FOREVER);@autoreleasepool{frame(out,dt,nil);}}
static int devmain(int ac,char**av){
 NSString*m=@(av[1]);
 if([m isEqual:@"wav"]){int n=atoi(av[2])*SR;X.seed=strtoull(av[3],0,16);X.ready=1<<30;X.idx=ac>5?0:-1;X.gain=1;float L[512],Rr[512];FILE*f=fopen(av[4],"wb");
  for(int i=0;i<n;i+=512){int pt=X.tr,pi=X.idx;synth(L,Rr,512);if(pt!=X.tr)printf("%.2f idx %d tr %d bpm %.1f\n",i/SR,X.idx,X.tr,X.bpm);for(int k=0;k<512;k++){fwrite(L+k,4,1,f);fwrite(Rr+k,4,1,f);}}fclose(f);return 0;}
 if([m isEqual:@"soak"]){ // soak <scenes> <seedhex> <w> <h> <outprefix>
  seed0=X.seed=strtoull(av[3],0,16);W=atoi(av[4]);H=atoi(av[5]);setup();still=1;rsc=.7;Tex out=tex(W,H,MTLPixelFormatRGBA16Float,0);
  dispatch_async(dispatch_get_global_queue(0,0),^{Scene*n=evolve(0);nxt=n;__sync_synchronize();X.ready=0;});
  float L[800],Rr[800];int shot=-1,N=atoi(av[2]);char fn[512];X.gain=1;while(X.idx<N){synth(L,Rr,800);step1(out,1/60.f);if(!X.tr&&X.idx!=shot&&X.beat>16&&X.idx>=0){shot=X.idx;snprintf(fn,512,"%s_%03d.png",av[6],shot);for(int k=0;k<2;k++)dispatch_semaphore_wait(sem,DISPATCH_TIME_FOREVER);for(int k=0;k<2;k++)dispatch_semaphore_signal(sem);png(out,fn);}
   if(!X.tr&&X.ready==X.idx)usleep(1500);}
  printf("scenes %d frames %d\n",X.idx,fr);return 0;}
 // shot <kind|-1> <seedhex> <w> <h> <outprefix> t1 t2 ...   (t = scene seconds; negative = transition phase*-1 into scene)
 forceKind=atoi(av[2]);seed0=strtoull(av[3],0,16);W=atoi(av[4]);H=atoi(av[5]);setup();still=getenv("ADAPT")?0:1;rsc=getenv("RS")?atof(getenv("RS")):.7;
 Tex out=tex(W,H,MTLPixelFormatRGBA16Float,0);char fn[512];X.bpm=100;double T=0;
 cur=evolve(0);cur->g.u=cur->g.u;X.idx=0;X.tr=0;X.ready=0;lastTr=0;shown=0;int s=0;float per=1/60.f;
 for(int i=7;i<ac;i++){float t=atof(av[i]);
  if(t<0){ // transition frame
   static int on;if(!on){on=1;nxt=evolve(1);X.ready=1;X.tr=1;T=0;}
   while(T<-t*8){X.beat=T;step1(out,per);T+=per*100/60;}
  }else while(st<t){X.beat=T;float b=fmod(T,1);X.env[0]=expf(-b*5);X.env[1]=.2;X.env[2]=expf(-fmod(T*2,1)*2)*.6;X.env[3]=.3+.3*sinf(T);step1(out,per);T+=per*100/60;s++;}
  snprintf(fn,512,"%s_%02d.png",av[6],i-7);for(int k=0;k<2;k++)dispatch_semaphore_wait(sem,DISPATCH_TIME_FOREVER);for(int k=0;k<2;k++)dispatch_semaphore_signal(sem);png(out,fn);printf("%s gpu %.1f ms scale %.2f\n",fn,gms,rsc);}
 return 0;}
