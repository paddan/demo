// development harness, not in the release binary
static char*slurp(const char*n){char p[512];const char*d=getenv("SRC");snprintf(p,512,"%s/%s",d?d:"src",n);FILE*f=fopen(p,"r");if(!f){perror(p);exit(1);}char*b=calloc(1,1<<20);fread(b,1,(1<<20)-1,f);fclose(f);return b;}
static void png(const char*n,uint8_t*b,int w,int h){for(int i=0;i<w*h;i++)b[i*4+3]=255;CGColorSpaceRef s=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);CGContextRef c=CGBitmapContextCreate(b,w,h,8,w*4,s,kCGImageAlphaNoneSkipFirst|kCGBitmapByteOrder32Little);CGImageRef i=CGBitmapContextCreateImage(c);
  CGImageDestinationRef d=CGImageDestinationCreateWithURL((CFURLRef)[NSURL fileURLWithPath:@(n)],CFSTR("public.png"),1,0);CGImageDestinationAddImage(d,i,0);CGImageDestinationFinalize(d);CFRelease(d);CGImageRelease(i);CGContextRelease(c);CGColorSpaceRelease(s);}
static id<MTLTexture> bgra(int w,int h){return tex(w,h,MTLPixelFormatBGRA8Unorm,1);}
// sheet <seed> <kind|-1> <count> <cols> <out> [time] [w] [h] : grid of worlds, 16 settled frames each
static int dev(int ac,char**av){
  if(!setup(slurp("prelude.metal"),slurp("worlds.txt"),slurp("fixed.metal")))return 1;
  if(!strcmp(av[1],"sheet")){
    runseed=atoll(av[2]);int kind=atoi(av[3]),n=atoi(av[4]),co=atoi(av[5]);float tm=ac>7?atof(av[7]):6;int w=ac>8?atoi(av[8]):640,h=ac>9?atoi(av[9]):272;screen(w,h);w=OW;h=OH;int ro=(n+co-1)/co;
    uint8_t*s=calloc(w*co*h*ro,4);id<MTLTexture> t=bgra(w,h);scl=getenv("SCL")?atof(getenv("SCL")):.66f;tries=getenv("TRIES")?atoi(getenv("TRIES")):1;letters("HAPAX",1.2f,0);uint64_t c=0;
    for(int i=0;i<n;i++)@autoreleasepool{World*b=0;int k=kind<0?i%rule("skel",4)->c:kind;double t0=CACurrentMediaTime();
      for(int j=0;j<tries;j++){World*x=birth(++c,k);if(!build(x)){if(getenv("SRCOUT"))puts(x->src);bury(x);continue;}judge(x);if(!b||x->score>b->score){bury(b);b=x;}else bury(x);}if(!b)continue;memcpy(arch[nA++],b->ft,sizeof b->ft);
      double t1=CACurrentMediaTime();Wa=b;Wb=0;cross=1e9;begun=-100;first=0;bA=0;fno=0;int F_=k==11?400:40;float g=0;for(int f=0;f<F_;f++){frame((tm+f/60.)/.55,1/60.f,t,0,1);g=gput*1e-3f;}
      [t getBytes:s+(i/co*h*w*co+i%co*w)*4 bytesPerRow:w*co*4 fromRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0];
      fprintf(stderr,"[%d,%d] %s %016llx kind %d score %.2f make %.2fs gpu %.2fms\n",i/co,i%co,b->name,b->id,b->kind,b->score,t1-t0,g);if(getenv("SRCOUT"))puts(b->src);}
    png(av[6],s,w*co,h*ro);
  }else if(!strcmp(av[1],"film")){ // film <seed> <seconds> <w> <h> <raw-video-out|-> <wav-f32-out> [skip]
    runseed=atoll(av[2]);float sec=atof(av[3]),skip=ac>8?atof(av[8]):0;screen(atoi(av[4]),atoi(av[5]));scl=.6f;id<MTLTexture> t=bgra(OW,OH);FILE*v=!strcmp(av[6],"-")?0:fopen(av[6],"w"),*a=fopen(av[7],"w");uint8_t*b=malloc(OW*OH*4);
    if(getenv("TRIES"))tries=atoi(getenv("TRIES"));open_();float z[1600];double gt=0;int gn=0;
    for(int f=0;f<sec*60;f++)@autoreleasepool{S_render(z,800);fwrite(z,4,1600,a);if(!first||S_beat>8)while(busy&&!ready&&cross>1e8)usleep(1000);World*o=Wa;if(v||f%4==0||(getenv("SNAP")&&f>=skip*60-100)||(S_beat>cross-1))frame(S_beat,1/60.f,t,0,1);if(o!=Wa)fprintf(stderr,"%.2fs enter %s kind %d score %.2f energy %.2f bpm %.0f\n",f/60.,Wa->name,Wa->kind,Wa->score,Wa->m['e'-'a'],S_song[0].bpm);gt+=gput;gn++;
      if(getenv("SNAP")){static int k;int ev=atof(getenv("SNAP"))*60;if(f>=skip*60&&(f-(int)(skip*60))%ev==0){[t getBytes:b bytesPerRow:OW*4 fromRegion:MTLRegionMake2D(0,0,OW,OH) mipmapLevel:0];char q[300];snprintf(q,300,"%s_%03d.png",getenv("SNAPTO"),k++);png(q,b,OW,OH);}}
      if(v&&f>=skip*60){[t getBytes:b bytesPerRow:OW*4 fromRegion:MTLRegionMake2D(0,0,OW,OH) mipmapLevel:0];fwrite(b,1,OW*OH*4,v);}}
    fprintf(stderr,"avg gpu %.2f ms\n",gt/gn/1000);if(v)fclose(v);fclose(a);
  }
  return 0;}
