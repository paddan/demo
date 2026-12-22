// HAPAX - everything you see happens once.
#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#import <QuartzCore/QuartzCore.h>
#import <AudioToolbox/AudioToolbox.h>
#include <compression.h>
#include <simd/simd.h>
#include <sys/stat.h>
#include "synth.h"
#ifdef DEV
#import <ImageIO/ImageIO.h>
#endif
typedef simd_float4 V4;typedef simd_float3 V3;
typedef struct{V4 h0,h1,c[8],k[4];}WP;
typedef struct{V4 p,r,u,f;}CM;
typedef struct{CM a,a0,b,b0;WP wa,wb;V4 po,pl,na[16],nb[16],nc[16],v,m,g,w,o,q,sa,sb,r;}U;
#define NP (1<<21)
#define FN 104
typedef struct{uint64_t id;float m[26];WP p;char name[24];char*src;id<MTLComputePipelineState> solo,sim,prob;float ft[FN],score,lum;int kind;}World;

static id<MTLDevice> dv;static id<MTLCommandQueue> qu,qb;
static NSString*pre;static char*gram;static id<MTLLibrary> fx;
static id<MTLComputePipelineState> kdn,kup,kex;static id<MTLRenderPipelineState> rpt,rff;
static id<MTLBuffer> bp,be,bt,bd;
static int OW,OH,MW,MH;static float scl=.5;
static id<MTLTexture> tc,td,tm_,th,tb[7];static id<MTLFXTemporalScaler> up;
static uint64_t runseed;

// ---------- random ----------
static uint64_t mixh(uint64_t z){z=(z^(z>>30))*0xbf58476d1ce4e5b9ull;z=(z^(z>>27))*0x94d049bb133111ebull;return z^(z>>31);} // a bijection: distinct ids stay distinct
static uint64_t rs;
static float rf(void){rs+=0x9e3779b97f4a7c15ull;return (mixh(rs)>>40)/16777216.f;}
static float rr(float a,float b){return a+(b-a)*rf();}
static int ri(int n){return (int)(rf()*n)%n;}

// ---------- the grammar: worlds are written, not stored ----------
typedef struct{const char*n;int nl;const char*alt[26];int len[26],c;}Rule;
static Rule R[80];static int nR;
static void parse(char*g){
  Rule*r=0;char*e;
  for(char*p=g;*p;p=*e?e+1:e){e=strchr(p,'\n');if(!e)e=p+strlen(p);
    if(*p=='@'){r=&R[nR++];r->n=p+1;r->nl=(int)(e-p-1);r->c=0;}
    else if(*p=='|'&&r){r->alt[r->c]=p+1;r->len[r->c++]=(int)(e-p-1);}}
}
typedef struct{char*o;World*w;int force;struct{char a[8],b[8];}ov[6];int no;}Gen;
static Rule*rule(const char*s,int n){for(int i=0;i<nR;i++)if(R[i].nl==n&&!strncmp(R[i].n,s,n))return R+i;return 0;}
static void grow(Gen*g,const char*s,int n){
  const char*e=s+n;
  while(s<e){char c=*s++;
    if(c=='$'){const char*b=s;while(s<e&&(isalnum(*s)))s++;int l=(int)(s-b);
      if(l==1&&*b=='W'){g->o+=sprintf(g->o,"W%llx",g->w->id);continue;}
      char nm[8]={0};memcpy(nm,b,l<7?l:7);for(int i=0;i<g->no;i++)if(!strcmp(g->ov[i].a,nm))strcpy(nm,g->ov[i].b);
      Rule*r=rule(nm,(int)strlen(nm));if(!r){g->o+=sprintf(g->o,"?%s?",nm);continue;}
      int k=ri(r->c);if(!strcmp(nm,"skel")){k=g->force>=0?g->force%r->c:k;g->w->kind=k;}grow(g,r->alt[k],r->len[k]);
    }else if((c=='#'||c=='%')&&s<e&&(isdigit(*s)||*s=='-'||*s=='.')){char*q;float a=strtof(s,&q),b=strtof(q+1,&q);s=q+1;
      if(c=='#'){a=rr(a,b);g->o+=sprintf(g->o,a<0?"(%.4f)":"%.4f",a);}else g->o+=sprintf(g->o,"%d",(int)a+ri((int)(b-a)+1));
    }else if(c=='`'){const char*q=memchr(s,';',e-s);
      if(*s=='>'){const char*m=memchr(s,':',q-s);int i=g->no++;memset(g->ov+i,0,16);memcpy(g->ov[i].a,s+1,m-s-1);memcpy(g->ov[i].b,m+1,q-m-1);}
      else{char t[64],*sv=g->o;g->o=t;grow(g,s+1,(int)(q-s-1));*g->o=0;g->o=sv;g->w->m[*s-'a']=strtof(t+(*t=='('),0);}
      s=q+1;
    }else *g->o++=c;}
  *g->o=0;
}

// ---------- colour ----------
static V4 lch(float L,float C,float h,float w){float a=C*cosf(h),b=C*sinf(h),l=L+.3963f*a+.2158f*b,m=L-.1056f*a-.0639f*b,s=L-.0895f*a-1.2915f*b;l*=l*l;m*=m*m;s*=s*s;
  return (V4){fmaxf(4.0767f*l-3.3077f*m+.2310f*s,0),fmaxf(-1.2685f*l+2.6098f*m-.3413f*s,0),fmaxf(-.0042f*l-.7034f*m+1.7076f*s,0),w};}
static V4 mul(V4 a,float k){float w=a.w;a*=k;a.w=w;return a;}
static float dkh(float h){h=fmodf(h+12.566f,6.2832f);return h>1.55f&&h<2.55f?(h<2.05f?1.35f:2.75f):h;} // no mud: dark yellow-greens step aside
static void paint(World*w){
  WP*p=&w->p;float*m=w->m,hl,hs,ha;int s=ri(9),z=ri(20);
  hl=z<9?rr(.75f,1.55f):z<13?rr(3.7f,4.6f):rr(0,6.283f);hs=dkh(hl+3.14f+rr(-.75f,.75f));ha=hl+(ri(2)?1:-1)*rr(1.5f,2.5f); // light, shadow, accent hues
  float amb=1,al=rr(.45f,.8f);int k=ri(5);
  float C=k<2?rr(.0f,.03f):rr(.05f,.12f),h=k==4?ha:ri(2)?hs:hl;
  p->c[0]=lch(al,C,h,1);p->c[1]=lch(al*rr(.35f,.7f),C*1.3f+.015f,dkh(h+rr(-.6f,.6f)),1);p->c[2]=lch(rr(.5f,.7f),.15f,ha,1);
  p->c[3]=mul(lch(.74f,.2f,ha,1),2.6f);p->c[7]=mul(lch(.66f,.22f,ha+rr(.6f,1.3f)*(ri(2)?1:-1),1),2);
  p->c[4]=lch(.92f,rr(.06f,.15f),hl,rr(4.2f,7));
  float zl=rr(.2f,.34f),hz=rr(.32f,.5f);
  if(s==6){p->c[0]=lch(.86f,.02f,hl,1);p->c[1]=lch(.6f,.09f,ha,1);amb=3.4f;}          // pearl: bright air
  if(s==7){p->c[0]=lch(.5f,0,h,1);p->c[1]=lch(.22f,0,h,1);amb=.5f;}                   // noir: only the light has colour
  if(s==8){p->c[0]=lch(.32f,.03f,hs,1);p->c[1]=lch(.16f,.02f,hs,1);m['l'-'a']=fmaxf(m['l'-'a'],.5f);m['b'-'a']*=1.3f;} // obsidian
  p->c[5]=mul(lch(zl,rr(.05f,.1f),hs,1),amb);p->c[6]=mul(lch(hz,rr(.06f,.13f),dkh(ri(3)?hs+rr(-.5f,.9f):hl),m['g'-'a']),amb*.75f);
  float az=ri(3)?rr(-1,1):rr(1.6f,4.6f),el=rr(.16f,.95f);
  p->k[0]=(V4){sinf(az)*cosf(el),sinf(el),cosf(az)*cosf(el),m['l'-'a']};
  if(m['p'-'a']>.5f){p->k[0]=(V4){1e-3,2e-3,0,m['l'-'a']};p->c[4].w*=.8f;}
  p->k[1]=(V4){m['o'-'a'],m['b'-'a'],m['v'-'a'],m['p'-'a']};
  p->k[2]=(V4){m['r'-'a'],m['d'-'a'],m['k'-'a'],m['a'-'a']};
  p->k[3]=(V4){rf(),rf(),rf(),rf()};
  p->h0=(V4){rr(1,2.6f),rr(.09f,.22f),rr(0,6),rr(.5f,1.6f)};p->h1=(V4){rr(.08f,.2f),rr(0,6),rr(.2f,.7f),rr(.25f,.45f)};
}
static void nameit(char*o){static const char*A="V\0TH\0N\0S\0M\0KR\0L\0AR\0X\0PH\0Z\0OR\0D\0QU\0R\0EL\0",*B="A\0E\0I\0O\0U\0Y\0AE\0IO\0",*E="N\0X\0RA\0L\0S\0TH\0M\0LUM\0";
#define PK(T,n) ({const char*z=T;for(int i=ri(n);i--;)z+=strlen(z)+1;z;})
  *o=0;int n=2+ri(2);for(int i=0;i<n;i++){strcat(o,PK(A,16));strcat(o,PK(B,8));}strcat(o,PK(E,8));if(strlen(o)>9)o[9]=0;}

// ---------- camera ----------
static V4 v3(float x,float y,float z){return (V4){x,y,z,0};}
static float sm(float x){x=x<0?0:x>1?1:x;return x*x*(3-2*x);}
static V4 crs(V4 a,V4 b){return v3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x);}
static V4 nrm(V4 a){a.w=0;return a/sqrtf(simd_dot(a,a)+1e-9f);}
static void path(WP*p,float z,float*x,float*y){V4 a=p->h0,b=p->h1;*x=a.x*sinf(z*a.y+a.z)+b.z*sinf(z*b.w);*y=a.w*sinf(z*b.x+b.y);}
static V4 along(World*w,float z){float x,y;path(&w->p,z,&x,&y);if(w->m['m'-'a']==2)y=w->m['h'-'a']+.35f*y;return v3(x,y,z);}
static float camz(World*w,float T){return w->m['s'-'a']*(T+.22f*sinf(T*2.856f));} // surges once per bar
static void camera(World*w,float T,CM*c){
  float*m=w->m,s=m['s'-'a'],ph=w->p.k[3].x*6.28f,fov=m['f'-'a'],rl=0;int md=m['m'-'a'];V4 o,t;
  if(md==1){float a=ph+T*s,R=m['r'-'a']*(1+.22f*sinf(T*.17f+ph));float e=.22f+.38f*sinf(T*.13f+ph*2);o=v3(R*sinf(a)*cosf(e),R*sinf(e)+.4f,-R*cosf(a)*cosf(e));t=v3(.9f*sinf(T*.21f),.5f*sinf(T*.16f),0);rl=.18f*sinf(T*.15f+1);}
  else if(md==3){o=v3(.5f*sinf(T*.23f),.4f*sinf(T*.19f+1),-1.2f);t=v3(.9f*sinf(T*.17f+ph),.7f*cosf(T*.14f),3);rl=T*.06f;}
  else{float z=camz(w,T);o=along(w,z);t=along(w,z+2.6f);float y=.55f*sinf(T*.19f+ph)*sinf(T*.083f+1);V4 d=t-o;float cs=cosf(y),sn=sinf(y);t=o+v3(d.x*cs+d.z*sn,d.y+.5f*sinf(T*.14f+ph*3)-(md==2?.55f:0),d.z*cs-d.x*sn);
    V4 q=along(w,z+5);rl=(q.x-2*t.x+o.x)*.12f+(md==2?.06f:.3f)*sinf(T*.11f+ph);}
  V4 f=nrm(t-o),r=nrm(crs(v3(sinf(rl),cosf(rl),0),f)),u=crs(f,r);
  c->p=o;c->p.w=T;c->r=r;c->r.w=fov*OW/OH;c->u=u;c->u.w=fov;c->f=f;
}

static float org(World*w,float T){int md=w->m['m'-'a'];return md==1?w->m['r'-'a']:md==3?0:camz(w,T);}
static V4 lamp(World*w,float T,float a){int md=w->m['m'-'a'];float R=org(w,T);V4 o,K=w->p.k[3]; // the middle of the swarm's body, as in prelude body()
  if(md==1||md==3){float h=T*(.35f+.4f*K.y)+a*(1.6f+4*K.z);R=md==3?1.1f:R*(.42f+.2f*K.w);o=v3(R*cosf(h),R*(.2f+.4f*K.x)*sinf(h*(K.y>.5f?2:3)+T*.23f),R*sinf(h));if(md==3)o.z+=3.6f;}
  else{float z=R+2.6f+a*(4+6*K.z),x,y;path(&w->p,z,&x,&y);if(md==2)y=w->m['h'-'a']+.35f*y;o=v3(x+(.4f+.6f*K.x)*sinf(a*(4+4*K.y)-T*1.5f+K.w*6),y+(.3f+.6f*K.w)*cosf(a*(3+4*K.x)-T*1.2f),z);}
  o.w=.8f;return o;}
// ---------- making worlds ----------
static id<MTLComputePipelineState> kern(id<MTLLibrary> l,NSString*n){NSError*e=0;id f=[l newFunctionWithName:n];id<MTLComputePipelineState> p=[dv newComputePipelineStateWithFunction:f error:&e];[f release];
#ifdef DEV
  if(!p)NSLog(@"%@: %@",n,e);
#endif
  return p;}
static id<MTLLibrary> comp(NSString*s){NSError*e=0;MTLCompileOptions*o=[MTLCompileOptions new];id l=[dv newLibraryWithSource:s options:o error:&e];[o release];
#ifdef DEV
  if(!l){NSLog(@"%@",[e.localizedDescription substringToIndex:MIN(3000,e.localizedDescription.length)]);}
#endif
  return l;}
static World*birth(uint64_t n,int force){
  World*w=calloc(1,sizeof*w);w->id=mixh(runseed+n);rs=w->id;float*m=w->m;
#define M(c,v) m[c-'a']=v
  M('s',1.3f);M('r',1);M('g',.04f);M('d',48);M('o',rr(.25f,.7f));M('l',ri(4)?0:.7f);M('a',.4f);M('b',rr(1.4f,2.6f));M('f',rr(.5f,.72f));M('k',ri(2)?0:rr(.12f,.4f));M('v',0);M('e',rf());
  Gen g={0};char*b=malloc(1<<16);g.o=b;g.w=w;g.force=force;
  static const char k[]="$world";grow(&g,k,6);
  w->src=realloc(b,strlen(b)+1);paint(w);nameit(w->name);
  return w;
}
static bool build(World*w){
  @autoreleasepool{NSString*s=[NSString stringWithFormat:@"%@%s\nkernel void A(KARG){solo<W%llx>(o,dp,mv,u,g);}\nkernel void S(device Pt*P[[buffer(1)]],constant U&u[[buffer(0)]],constant float4*G[[buffer(2)]],uint i[[thread_position_in_grid]]){sim<W%llx>(P,i,u,G);}\nkernel void P(device float*D[[buffer(1)]],constant U&u[[buffer(0)]],uint i[[thread_position_in_grid]]){prob<W%llx>(D,u,i);}",pre,w->src,w->id,w->id,w->id];
  id<MTLLibrary> l=comp(s);if(!l)return 0;
  w->solo=kern(l,@"A");w->sim=kern(l,@"S");w->prob=kern(l,@"P");[l release];return w->solo&&w->sim&&w->prob;}
}
static id<MTLComputePipelineState> splice(World*a,World*b){
  @autoreleasepool{id<MTLLibrary> l=comp([NSString stringWithFormat:@"%@%s\n%s\nkernel void D(KARG){dual<W%llx,W%llx>(o,dp,mv,u,g);}",pre,a->src,b->src,a->id,b->id]);if(!l)return 0;id p=kern(l,@"D");[l release];return p;}
}
static void bury(World*w){if(!w)return;[w->solo release];[w->sim release];[w->prob release];free(w->src);free(w);}

// ---------- the critic ----------
#define CW 160
#define CH 68
static float (*arch)[FN];static int nA;
static id<MTLTexture> tex(int w,int h,MTLPixelFormat f,int shared){MTLTextureDescriptor*d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:w height:h mipmapped:NO];d.usage=7;d.storageMode=shared?MTLStorageModeShared:MTLStorageModePrivate;return [dv newTextureWithDescriptor:d];}
static void grid(id<MTLComputeCommandEncoder> e,id<MTLComputePipelineState> p,int w,int h){[e setComputePipelineState:p];[e dispatchThreads:MTLSizeMake(w,h,1) threadsPerThreadgroup:h>1?MTLSizeMake(8,8,1):MTLSizeMake(32,1,1)];}
static float bell(float x,float a,float b,float s){float d=x<a?a-x:x>b?x-b:0;return expf(-d*d/(s*s));}
static void judge(World*w){w->lum=0;
  static id<MTLTexture> c,d,v;if(!c){c=tex(CW,CH,MTLPixelFormatRGBA32Float,1);d=tex(CW,CH,MTLPixelFormatR32Float,1);v=tex(CW,CH,MTLPixelFormatRG16Float,1);}
  static float px[CW*CH*4],dp[CW*CH],lu[CW*CH],lo[CW*CH];float sc=1;memset(w->ft,0,sizeof w->ft);
  const int T=5;
  for(int k=0;k<T;k++)@autoreleasepool{
    U u;memset(&u,0,sizeof u);camera(w,3+k*7.3f,&u.a);u.a0=u.a;u.wa=w->p;u.v=(V4){CW,CH,0,0};u.m=(V4){k*9.7f,.3f,0,.5f};if(w->kind!=11)u.sa=lamp(w,u.a.p.w,.4f);
    id<MTLCommandBuffer> cb=[qb commandBuffer];id<MTLComputeCommandEncoder> e=[cb computeCommandEncoder];[e setTexture:c atIndex:0];[e setTexture:d atIndex:1];[e setTexture:v atIndex:2];[e setBytes:&u length:sizeof u atIndex:0];grid(e,w->solo,CW,CH);[e endEncoding];[cb commit];[cb waitUntilCompleted];
    MTLRegion rg=MTLRegionMake2D(0,0,CW,CH);[c getBytes:px bytesPerRow:CW*16 fromRegion:rg mipmapLevel:0];[d getBytes:dp bytesPerRow:CW*4 fromRegion:rg mipmapLevel:0];
    float la=0;for(int i=0;i<CW*CH;i++){float*p=px+i*4;la+=log2f(fmaxf(p[0]*.2f+p[1]*.7f+p[2]*.1f,.0008f));}la=exp2f(la/(CW*CH));w->lum+=la/T;float ex=fminf(.2f/powf(la,.72f),4);
    float mean=0,sq=0,ed=0,near=0,chr=0,mv=0,cut=0;
    for(int i=0;i<CW*CH;i++){float*p=px+i*4;float r=p[0]*ex,g=p[1]*ex,b=p[2]*ex,l=r*.2f+g*.7f+b*.1f;l=l/(1+l);lu[i]=l;mean+=l;sq+=l*l;float hi=fmaxf(r,fmaxf(g,b)),ln=fminf(r,fminf(g,b));chr+=(hi-ln)/(hi+.05f);if(.02f/dp[i]<.45f)near++;if(l>.8f)cut++;
      int x=i%CW,y=i/CW,q=(y*4/CH)*8+x*8/CW;float n=T*(CW*CH/32.f);w->ft[q]+=l/n*1.6f;w->ft[32+q]+=(r-g)/(hi+.05f)/n;w->ft[64+q]+=(b-g)/(hi+.05f)/n;
      if(x&&y){float a=fabsf(l-lu[i-1])+fabsf(l-lu[i-CW]);ed+=fminf(a,.3f);}if(k)mv+=fabsf(l-lo[i]);}
    float N=CW*CH;mean/=N;sq=sqrtf(fmaxf(sq/N-mean*mean,0));ed/=N;near/=N;chr/=N;mv/=N;cut/=N;memcpy(lo,lu,sizeof lu);
    w->ft[96]+=ed*4/T;w->ft[97]+=sq*2/T;w->ft[98]+=near/T;w->ft[99]+=mean/T;
    float s=bell(mean,.12f,.45f,.12f)*bell(sq,.12f,.35f,.06f)*bell(ed,.02f,.13f,.03f)*bell(near,0,.12f,.15f)*bell(chr,.18f,.8f,.12f)*bell(cut,0,.08f,.1f);
    if(k)s*=bell(mv,.03f,.5f,.03f);
#ifdef DEV
    if(getenv("CRIT"))fprintf(stderr,"  k%d mean %.3f sd %.3f edge %.3f near %.2f chr %.2f mv %.3f cut %.3f -> %.2f\n",k,mean,sq,ed,near,chr,mv,cut,s);
#endif
    sc*=powf(s+1e-4f,1.f/T);}
  // never resemble anything shown before
  float dm=9;for(int i=0;i<nA&&i<4096;i++){float q=0;for(int j=0;j<FN;j++){float x=arch[i][j]-w->ft[j];q+=x*x;}dm=fminf(dm,sqrtf(q));}
  w->score=sc*sm(dm/.9f);if(w->kind==11)w->score=.8f;
#ifdef DEV
  if(getenv("CRIT"))fprintf(stderr,"%016llx kind %d score %.3f novelty %.2f\n",w->id,w->kind,sc,dm);
#endif
}
static int bag[26],nb,lastk=-1;static uint64_t cnt;
static int draw(void){int n=rule("skel",4)->c;uint64_t sv=rs;rs=mixh(runseed^(cnt*77+5));if(!nb){for(int i=0;i<n;i++)bag[i]=i;nb=n;}int i=ri(nb);if(bag[i]==lastk&&nb>1)i=(i+1)%nb;int k=bag[i];bag[i]=bag[--nb];lastk=k;rs=sv;return k;}
static World*audition(int tries){
  World*best=0;int k=draw();
#ifdef DEV
  if(getenv("KIND"))k=atoi(getenv("KIND"));
#endif

  for(int i=0;i<tries;i++){World*w=birth(++cnt,k);if(!build(w)){bury(w);continue;}judge(w);
    if(!best||w->score>best->score){bury(best);best=w;}else bury(w);if(best->score>.75f&&i>1)break;}
  if(best)memcpy(arch[nA++&4095],best->ft,sizeof best->ft);
  return best;
}
#include "show.h"
