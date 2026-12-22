// HAPAX sound: a small orchestra, a sequencer that never writes the same bar plan twice,
// and an echo chamber whose walls are the walls on screen.
#include "synth.h"
#include <math.h>
#include <string.h>
#include <stdatomic.h>
#define SR 48000.f
#define TAU 6.2831853f
#define F(i,n) for(int i=0;i<(n);i++)
volatile double S_beat=0,S_cross=1e9,S_next=1e9;double S_bps=1.6;volatile int S_quit=0;
Song S_song[2];float S_echo[32],S_echop[32];
static Ev ring[256];static _Atomic unsigned rw,rrd;
static void push(float b,float pan,float pit,float vel,int t){unsigned w=rw;ring[w&255]=(Ev){b,pan,pit,vel,t};atomic_store(&rw,w+1);}
int S_event(Ev*e){unsigned r=rrd;if(r==atomic_load(&rw))return 0;*e=ring[r&255];rrd=r+1;return 1;}
static uint32_t rs=1;
static float rf(void){rs^=rs<<13;rs^=rs>>17;rs^=rs<<5;return (rs>>8)/16777216.f;}
static int ri(int n){return (int)(rf()*n)%n;}
static float cl(float x,float a,float b){return x<a?a:x>b?b:x;}
static float m2f(float m){return 440*exp2f((m-69)/12);}
static float sn(float p){return sinf(p*TAU);}                       // phase 0..1
static float blep(float t,float d){if(t<d){t/=d;return t+t-t*t-1;}if(t>1-d){t=(t-1)/d;return t*t+t+t+1;}return 0;}
static float adv(float*p,float d){*p+=d;if(*p>=1)*p-=1;return *p;}
static float saw(float*p,float d){float t=adv(p,d);return 2*t-1-blep(t,d);}
typedef struct{float a,b;}SV;                                       // zero-delay state variable filter
static float svf(SV*s,float x,float f,float q,int m){float g=tanf(3.14159f*cl(f,20,20000)/SR),k=1/q,a=1/(1+g*(g+k)),v3=x-s->b,v1=a*s->a+g*a*v3,v2=s->b+g*v1;s->a=2*v1-s->a;s->b=2*v2-s->b;return m==0?v2:m==1?v1*k:x-k*v1-v2;}

// ---- score ----
static const int SC[6][7]={{0,2,3,5,7,8,10},{0,2,3,5,7,9,10},{0,2,4,6,7,9,11},{0,2,4,5,7,9,10},{0,2,3,5,7,8,11},{0,1,3,5,7,8,10}};
static double start=0;static int laststep=-1;
static int prog[8],arp[32],nar,bas[16],kp[16],hp[16],sp[16],arpoct,bell_r;static float fmr,fmi,fdec,choirm,cutb,swing;
static float padt[6]={0},padf[6],padg;static float rootm=33;static int chd;
static int deg(int d,int base){const int*s=SC[S_song[0].scale%6];int o=0;while(d<0){d+=7;o--;}while(d>6){d-=7;o++;}return base+s[d]+12*o;}
static void euc(int*o,int k,int n,int r){F(i,n)o[(i+r)%n]=((i*k)%n)<k&&k>0;}
static void compose(void){
  Song*s=&S_song[0];rs=s->seed|1;float e=s->energy;
  static const int nx[5]={5,3,4,2,6};prog[0]=0;for(int i=1;i<8;i++){int d;do d=ri(4)?nx[ri(5)]:1;while(d==prog[i-1]);prog[i]=(i==4)?0:d;}
  static const int P[10]={0,4,7,9,11,2,8,14,12,6};nar=ri(3)==0?12:ri(2)?16:32;int run=ri(3);F(i,32)arp[i]=rf()<.28f+.35f*(1-e)?-99:run==0?P[(i*(3+ri(2)))%8]:run==1?P[ri(9)]:P[(i/2+(i&1)*4)%9];arp[0]=0;
  F(i,16)bas[i]=-99;int bk=3+ri(6),tmp[16];euc(tmp,bk,16,0);F(i,16)if(tmp[i])bas[i]=ri(4)?0:ri(2)?7:4;
  int st=ri(4);euc(kp,st==1?3+ri(3):4,16,0);if(st==2)kp[10+ri(5)]=1;euc(hp,5+ri(8),16,ri(3));memset(sp,0,sizeof sp);if(st==3)sp[8]=1;else sp[4]=sp[12]=1;if(ri(2))sp[13+ri(3)]=2;
  static const float R_[7]={1,1.41f,2,3.01f,3.5f,5.02f,7.01f};fmr=R_[ri(7)];fmi=.6f+2.6f*rf();fdec=.18f+.8f*rf()*(1.3f-e);choirm=rf();cutb=480+900*rf();arpoct=ri(2)*12;swing=ri(3)?0:.06f+.08f*rf();bell_r=5+ri(6);
}
// ---- voices ----
typedef struct{float p,q,f,a,d,pl,pr,i,r;}Bell;static Bell bl[32];static int bi;
static void bell(float note,float vel,float pan,float dec,float idx,float rat){Bell*b=&bl[bi++&31];*b=(Bell){0,0,m2f(note)/SR,vel,expf(-1/(dec*SR)),sqrtf(.5f-.45f*pan),sqrtf(.5f+.45f*pan),idx,rat};}
static float ka,kph,kfe,sa,sat_,ha,hd,hpn,ba,bfe,bph,bph2,bnote=33,bcur=33,ta,tph,tf,tpan,imp,impf,iph,wf=300,wt=300,wa,wph,wvb,zap,zf,zph;
static SV pv[6],fv[6],bsv[2],hv,nv[4],rv[2],iv,zv;static uint32_t ns=77;static float nz(void){ns=ns*1664525+1013904223;return (int)ns/2147483648.f;}
static float pp[6][4],shp[8],shx;static float duck=1;
#define DL 131072
static float dl[2][DL],ech[DL],fd[8][16384],fl[8],sh[16384];static unsigned w_;static float dlp[2],dhp[2],et[32],shph,dcx[2],dcy[2],lim=1,mg=0;static float ggate;
static const int FL[8]={1447,1931,2473,3079,3719,4447,5209,6047};
static float rd(float*b,unsigned mask,float t){unsigned i=(unsigned)t;float f=t-i;return b[(w_-i)&mask]*(1-f)+b[(w_-i-1)&mask]*f;}

static void step(int s,double sb){
  Song*g=&S_song[0];double t=sb-start,left=S_cross-sb;int i=s&15;float e=g->energy;
  int ph=(int)(t/8);int full=e>.3f&&t>=24&&left>4,seq=t>=8||e>.6f,mid=e>.18f&&t>=16;
  if(i%32==0||s%32==0){}
  if((s&31)==0||chd<0){                                               // new harmony every two bars, voices move to the nearest tone
    chd=prog[ph&7];static const int V[6]={0,4,2,6,8,4};static const int lo[6]={45,50,55,58,62,67};
    F(v,6){float n=deg(chd+V[v],g->root);while(n<lo[v]-6)n+=12;while(n>lo[v]+6)n-=12;padt[v]=n;}
    rootm=deg(chd,g->root);while(rootm>40)rootm-=12;while(rootm<29)rootm+=12;
    if(ri(2)){wt=m2f(deg(chd+4*ri(3),g->root)+12+12*ri(2));wa=.7f;if(ri(2))wf=wt*(ri(2)?.5f:1.5f);}
  }
  if(full&&kp[i]){ka=1;kph=0;kfe=1;push(sb,0,0,1,1);}
  if(full&&t>=32&&sp[i]){sa=sp[i]==2?.45f:1;ggate=1;push(sb,0,0,sa,2);}
  if(mid&&left>2&&hp[i]){ha=.35f+.5f*rf()*(i&2?1:.7f);hd=expf(-1/((i==14||ri(9)==0?.16f:.035f)*SR));hpn=rf()*1.4f-.7f;}
  if(seq&&left>1){int k=arp[s%nar];if(k>-50&&rf()<.92f){float pan=.85f*sinf(s*.61f+t*.05f),n=deg(chd+k,g->root);while(n<57)n+=12;while(n>86)n-=12;float v=(.35f+.4f*rf())*(i%4==0?1.25f:.9f)*cl(t/20,.35f,1);bell(n+arpoct*(ri(3)==0),v,pan,fdec,fmi*(.5f+rf()),fmr);if(i%2==0||v>.55f)push(sb,pan,n,v,0);}}
  if(!seq&&(s%bell_r)==0){float pan=rf()*1.8f-.9f,n=deg(chd+2*ri(5),g->root)+24;while(n<64)n+=12;while(n>91)n-=12;bell(n,.55f,pan,1.6f,1.1f,3.5f);push(sb,pan,n,.9f,0);}
  if(full&&bas[i]>-50){bnote=rootm+(bas[i]==7?12:bas[i]==4?7:0);ba=1;bfe=1;}
  if(ri(64)==0&&t>4){zap=.5f;zf=600+3000*rf();}
  if(mid&&(s%64)>=60&&ri(2)){ta=1;tph=0;tf=90+140*rf();tpan=rf()*1.6f-.8f;}
  if(left<=4&&left>0&&e>.3f&&(i%2==0||left<2)){sa=.3f+.5f*(1-left/4);}
}
void S_init(uint32_t seed){rs=seed|1;chd=-1;F(i,6)padt[i]=padf[i]=45+i*5;F(i,32){S_echo[i]=8+i*.7f;S_echop[i]=sinf(i*2.4f);et[i]=2000;}compose();}

void S_render(float*o,int n){
  double b=S_beat;static float t_=0;
  F(k,n){
    double inc=S_bps/SR;Song*g=&S_song[0];S_bps+=(g->bpm/60-S_bps)*.00002;b+=inc;t_+=1/SR;if(t_>10000)t_-=10000;w_++;
    if(b>=S_cross){start=S_cross;S_song[0]=S_song[1];S_cross=1e9;compose();chd=-1;imp=1;impf=1;iph=0;laststep=(int)(start*4)-1;}
    int s=(int)(b*4);double sw=(s&1)?swing:0;if(s!=laststep&&b*4-s>=sw){laststep=s;step(s,s*.25);}
    double t=b-start,left=S_cross-b;float e=g->energy,ap=left<20?1-(float)left/20:0;           // ap: how close the next world is
    static float hold=1;hold+=((left<.5?0:1)-hold)*.004f;float L=0,Rr=0,sL=0,sR=0,dL=0,dR=0,no=nz(),eS=0;
    // --- pads: six gliding voices, saw choir with moving vowels
    padg+=((t<2?.55f:1)-padg)*.00002f;float pm=0,pl=0,pr=0;
    F(v,6){padf[v]+=(padt[v]-padf[v])*.00009f;float f=m2f(padf[v]+.05f*sinf(t_*(.7f+v*.13f)))/SR;
      float a=saw(&pp[v][0],f*1.0035f),c=saw(&pp[v][1],f*.9965f),d=saw(&pp[v][2],f*(1+.0021f*sinf(t_*.31f+v))),am=.6f+.4f*sinf(t_*(.11f+.037f*v)+v*2);
      pl+=(a+.6f*d)*am;pr+=(c+.6f*d)*am;pm+=(a+c)*am;}
    float lf=.5f+.5f*sinf(t_*.17f),fc=cutb*(1+2.2f*lf*g->bright+1.5f*e+ap*7);
    pl=svf(&pv[0],svf(&pv[2],pl,fc,.8f,0),fc*1.3f,1.1f,0);pr=svf(&pv[1],svf(&pv[3],pr,fc*1.06f,.8f,0),fc*1.35f,1.1f,0);
    {float vw=.5f+.5f*sinf(t_*.23f),x=pm*.5f;float c1=svf(&fv[0],x,360+430*vw,9,1),c2=svf(&fv[1],x,760+480*vw,11,1),c3=svf(&fv[2],x,2450+250*vw,12,1);float c=(c1+c2*.7f+c3*.35f)*choirm*1.1f;pl+=c;pr+=svf(&fv[3],c,1800,.5f,0);}
    {float sw=padg*(.058f+.045f*ap+.02f*e);pl*=sw;pr*=sw;}{static float h1,h2;h1+=(pl-h1)*.018f;h2+=(pr-h2)*.018f;pl-=h1*.8f;pr-=h2*.8f;}
    // --- drone and sub
    static float dp1,dp2;float rf_=m2f(rootm);float dr=(sn(adv(&dp1,rf_/SR))+.35f*sn(adv(&dp2,rf_*1.5f/SR))*(.5f+.5f*sinf(t_*.4f)))*.065f*(1-.45f*(e>.3f&&t>24));
    // --- bells: what you hear here you see as shells of light
    F(v,32){Bell*q=bl+v;if(q->a>.0004f){float m=sn(adv(&q->q,cl(q->f*q->r,0,.45f)))*q->i*q->a/TAU*2;float x=q->p+q->f;q->p=x-(int)x;float y=sn(q->p+m+2)*q->a*.40f;q->a*=q->d;L+=y*q->pl;Rr+=y*q->pr;}}
    dL+=L*.55f;dR+=Rr*.55f;sL+=L*.35f;sR+=Rr*.35f;eS+=(L+Rr)*.8f;
    // --- kick
    float kk=0;if(ka>.0005f){kph+=(42+165*kfe*kfe*kfe)/SR;kfe*=.99965f;ka*=.99988f;kk=tanhf(sn(kph)*ka*2.2f)*.55f+no*kfe*kfe*kfe*kfe*kfe*kfe*.05f;}
    float dk=ka*ka;duck+=((1-.72f*dk)-duck)*.01f;
    // --- snare with a gated hall, hats, toms
    if(sa>.001f){float x=svf(&nv[0],no,1900,.7f,1)*1.5f+svf(&nv[1],no,5200,.6f,2)*.35f;static float sph;x+=sn(adv(&sph,186/SR))*sa*.5f;x*=sa*.32f;sa*=.99972f;L+=x*.7f;Rr+=x*.7f;sL+=x*1.1f;sR+=x*1.1f;eS+=x*1.4f;}
    if(ha>.001f){float x=svf(&hv,no,7600,.9f,2)*ha*.34f;ha*=hd;L+=x*(.5f-.5f*hpn);Rr+=x*(.5f+.5f*hpn);dL+=x*.25f;}
    if(ta>.001f){tph+=tf*(1+ta*1.2f)/SR;float x=sn(tph)*ta*.3f;ta*=.99985f;L+=x*(.5f-.5f*tpan);Rr+=x*(.5f+.5f*tpan);dL+=x*.5f;dR+=x*.5f;eS+=x;}
    // --- bass
    if(ba>.001f){bcur+=(bnote-bcur)*.004f;float f=m2f(bcur)/SR,x=saw(&bph,f)+.7f*sn(adv(&bph2,f*.5f))*0+.8f*sn(bph);float c=90+(700+2600*g->bright*e)*bfe*bfe*(.6f+.4f*lf);x=svf(&bsv[0],x,c,2.6f,0);x=tanhf(x*1.7f)*.17f*ba;bfe*=.99982f;ba*=.99990f;x*=duck;L+=x;Rr+=x;eS+=x*.15f;}
    // --- creatures: long gliding calls and small electric insects
    wf+=(wt-wf)*.000022f;wa*=.9999925f;{float v=sn(adv(&wvb,(4.2f+sinf(t_*.5f))/SR));float x=sn(adv(&wph,wf*(1+.006f*v)/SR)+.16f*sn(wph*2))*.075f*wa*wa*(1-wa*.6f);dL+=x;dR+=x*.7f;sL+=x*1.3f;sR+=x*1.6f;eS+=x*.8f;}
    if(zap>.001f){zph+=zf*(1+3*zap*zap)*(1+.5f*sn(t_*31))/SR;float x=sn(zph)*zap*.05f;zap*=.99975f;dL+=x;dR+=x;eS+=x*2;}
    {static SV av[2];float w=.35f+.65f*sinf(t_*.12f)*sinf(t_*.071f+1),x=svf(&av[0],no,2600+1900*w,1.6f,1)*.020f*w*w;sL+=x;sR+=svf(&av[1],nz(),3400-1500*w,1.6f,1)*.020f*w*w;L+=x*.6f;}
    // --- falling into the next world: rising noise, endless Shepard tone, then the blast
    if(ap>0){float a2=ap*ap,x=svf(&rv[0],no,250*exp2f(ap*5.2f),2.5f,1)*a2*.30f*(1+.5f*sinf(b*TAU*(left<8?4:2)));sL+=x;sR+=x*.8f;L+=x*.5f;Rr+=svf(&rv[1],x,4000,.6f,0)*.5f;
      shx+=(.10f+a2*.9f)/SR;float y=0;F(v,8){float z=fmodf(shx+v,8);float w=sinf(z*3.14159f/8);y+=sn(adv(&shp[v],m2f(rootm)*exp2f(z)/SR))*w*w;}y*=.055f*ap;L+=y;Rr+=y;sL+=y;sR+=y;}
    if(imp>.0003f){impf*=.99996f;iph+=(24+62*impf*impf)/SR;float x=tanhf(sn(iph)*imp*2.6f)*.5f,y=svf(&iv,no,90+5200*imp*imp*imp,.7f,0)*imp*imp*.42f;imp*=.99997f;L+=x+y*.6f;Rr+=x+y*.5f;sL+=y;sR+=y*1.1f;}
    L*=hold;Rr*=hold;
    // --- ping-pong delay at dotted eighths
    float tm=cl(.75f/S_bps*SR,2000,DL-100);static float dtm=22000;dtm+=(tm-dtm)*.0001f;float a=rd(dl[0],DL-1,dtm),c=rd(dl[1],DL-1,dtm*1.003f);
    dlp[0]+=(a-dlp[0])*.32f;dlp[1]+=(c-dlp[1])*.32f;dhp[0]+=(dlp[0]-dhp[0])*.02f;dhp[1]+=(dlp[1]-dhp[1])*.02f;a=dlp[0]-dhp[0];c=dlp[1]-dhp[1];
    dl[0][w_&(DL-1)]=tanhf(dL+c*.62f);dl[1][w_&(DL-1)]=tanhf(dR*.6f+a*.62f);L+=a*.75f;Rr+=c*.75f;sL+=a*.3f;sR+=c*.3f;
    // --- the walls answer: 32 rays from the camera are 32 echoes, moving walls bend the pitch
    ech[w_&(DL-1)]=eS;float gl=0,gr=0;F(v,32){float d=S_echo[v],tt=cl(d,.2f,39)*1150+60;et[v]+=cl((tt-et[v])*.0002f,-.035f,.035f);if(d<39){float x=rd(ech,DL-1,et[v])*.42f/(1.2f+et[v]*.00035f);gl+=x*(.5f-.5f*S_echop[v]);gr+=x*(.5f+.5f*S_echop[v]);}}
    L+=gl*.55f;Rr+=gr*.55f;sL+=gl*.4f;sR+=gr*.4f;
    // --- hall: eight feedback lines with an octave of shimmer in the loop
    static float ih[2];float inL=sL+pl*.6f,inR=sR+pr*.6f;ih[0]+=(inL-ih[0])*.026f;ih[1]+=(inR-ih[1])*.026f;inL-=ih[0];inR-=ih[1];float su=0,x8[8];F(v,8){float y=rd(fd[v],16383,FL[v]+9*sinf(t_*(.21f+.05f*v)+v));fl[v]+=(y-fl[v])*(.42f+.30f*g->bright);x8[v]=fl[v];su+=y=fl[v];}
    float hs=x8[0]+x8[3]-x8[5]+x8[6];sh[w_&16383]=hs;shph+=1.f/9000;if(shph>=1)shph-=1;float p2=shph+.5f;if(p2>=1)p2-=1;float s1=rd(sh,16383,9001*(1-shph)+2)*sinf(3.14159f*shph),s2=rd(sh,16383,9001*(1-p2)+2)*sinf(3.14159f*p2);float shim=(s1+s2)*.13f*g->wet;
    float dec=.845f+.10f*g->wet;F(v,8)fd[v][w_&16383]=tanhf((v&1?inR:inL)*.5f+(x8[v]-su*.25f)*dec+shim*(v&2?1:-1));
    float wl=(x8[0]-x8[2]+x8[4]-x8[6]),wr=(x8[1]-x8[3]+x8[5]-x8[7]);
    // --- mix
    float wx=(.38f+.25f*g->wet);L=L+pl*duck+dr*duck+wl*wx*(.35f+.65f*duck)+kk;Rr=Rr+pr*duck+dr*duck+wr*wx*(.35f+.65f*duck)+kk;
    float io[2]={L,Rr};F(v,2){float x=io[v],y=x-dcx[v]+.9965f*dcy[v];dcx[v]=x;dcy[v]=y;static float sh_[2];sh_[v]+=(y-sh_[v])*.2f;io[v]=y+.7f*(y-sh_[v]);}
    float pk=fmaxf(fabsf(io[0]),fabsf(io[1]))*lim;if(pk>.9f)lim*=.9f/pk;else lim+=(1.f-lim)*.000012f;
    mg+=((S_quit?0:1)-mg)*(S_quit?.0006f:.00006f);
    o[2*k]=tanhf(io[0]*lim*1.02f)*mg;o[2*k+1]=tanhf(io[1]*lim*1.05f)*mg;
  }
  S_beat=b;
}
