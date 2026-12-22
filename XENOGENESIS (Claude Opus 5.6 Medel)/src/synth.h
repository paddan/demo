// XENOGENESIS synth: everything you hear is computed here, sample by sample, and never repeats.
#include <math.h>
#include <string.h>
#include <stdint.h>
#define SR 48000.f
#define TAU 6.2831853f
typedef struct{uint64_t s;}Rng;
static uint64_t rnext(Rng*r){uint64_t z=(r->s+=0x9E3779B97F4A7C15ull);z=(z^(z>>30))*0xBF58476D1CE4E5B9ull;z=(z^(z>>27))*0x94D049BB133111EBull;return z^(z>>31);}
static float rf(Rng*r){return (rnext(r)>>40)/16777216.f;}
static float rr(Rng*r,float a,float b){return a+(b-a)*rf(r);}
static int ri(Rng*r,int n){return rnext(r)%n;}

// the audio clock is the master clock of the whole demo
static struct{volatile int idx,tr,ready;volatile double beat;volatile float bpm,env[4];volatile uint64_t seed;volatile float gain,gt;}X;

typedef struct{float ph,mp,f,a,d,ix,id,ra,l,r,m;}Vo;
static Vo vo[20];static int vn;
static float dl[2][1<<17],fd[8][8192],sh[16384];static uint32_t wp;
static const int FL[8]={2311,2777,3181,3677,4153,4733,5381,6007};
static float lpf[8],z1,z2,pf[4],pt[4],pph[24],bph,bf=55,bt=55,be,bl,kph,ke,kp,ne,nc,he,hd,hl,sf,lf=440,lt=440,le,lg,lph,lp2,vib,shp,boom,bmp,dcx[2],dcy[2],noil[3];
static float svl[2],svb[2],rb1,rb2,rsh[6];
static uint32_t nz=1;static float ns(void){nz=nz*1664525u+1013904223u;return (int32_t)nz/2147483648.f;}
static double sb;static int st_=-1;
static struct{int root,mode[7],prog[4],kick,hat,sn,bp,arp[16],an,oct,len,cplen;float bpm,ratio,cut,dirt,swing,dens;uint32_t arpm;uint8_t lay[16];Rng r;}M;
static int chord;static int prevroot=45;
static float mtof(float m){return 440*exp2f((m-69)/12);}
static const int MODES[7][7]={{0,2,3,5,7,9,10},{0,2,3,5,7,8,10},{0,2,4,6,7,9,11},{0,1,3,5,7,8,10},{0,2,3,5,7,8,11},{0,2,4,5,7,9,10},{0,1,4,5,7,8,10}};
static int deg(int d){int o=0;while(d<0){d+=7;o--;}return M.mode[d%7]+12*(d/7+o);}
static uint32_t euc(int k,int n,int rot){uint32_t m=0;for(int i=0;i<n;i++)if((i*k)%n<k)m|=1u<<((i+rot)%n);return m;}
static void compose(int idx){
 Rng r={X.seed^(uint64_t)(idx+77)*0xD6E8FEB86659FD93ull};rnext(&r);
 static const int mv[6]={5,7,3,8,2,10};
 prevroot+=mv[ri(&r,6)];while(prevroot>52)prevroot-=12;while(prevroot<41)prevroot+=12;
 M.root=prevroot;memcpy(M.mode,MODES[ri(&r,7)],28);
 M.prog[0]=0;for(int i=1;i<4;i++)do M.prog[i]=ri(&r,7);while(M.prog[i]==M.prog[i-1]||(i==3&&!M.prog[i]));
 static const int kk[6]={0x1111,0x0411|0x0040,0x0101,0x0449,0x1111,0x2409};static const int sn[4]={0x1010,0x0100,0x1010,0x9010};
 M.kick=kk[ri(&r,6)];M.sn=sn[ri(&r,4)];M.hat=ri(&r,2)?0x4444:euc(5+ri(&r,8),16,ri(&r,4));
 M.bp=euc(3+ri(&r,6),16,0)|1;M.an=ri(&r,2)?16:12+ri(&r,4);M.arpm=euc(6+ri(&r,7),M.an,ri(&r,3));
 int d=ri(&r,5);for(int i=0;i<16;i++){M.arp[i]=d;d+=ri(&r,5)-2+(ri(&r,4)?0:3);if(d<0)d+=5;if(d>11)d-=6;}
 M.oct=ri(&r,2);M.len=32+8*ri(&r,3);M.cplen=ri(&r,3)?8:4;
 M.bpm=rr(&r,88,122);static const float ra[6]={1,2,3.5,1.41,5.03,2.76};M.ratio=ra[ri(&r,6)];
 M.cut=rr(&r,.03,.10);M.dirt=rr(&r,1,3.2);M.swing=rf(&r)*.12;M.dens=rf(&r);
 for(int i=0;i<16;i++)M.lay[i]=(ri(&r,5)?1:0)|(ri(&r,4)?2:0)|(ri(&r,4)?4:0)|(ri(&r,3)?8:0);
 M.lay[0]=3|8;M.lay[1]|=5;M.lay[M.len/8-1]=15;
 M.r=r;}
static void setch(int c){chord=c;int d=M.prog[c&3];
 bt=mtof(M.root-12+deg(d)%12);
 static const int q[4]={0,2,4,6};for(int i=0;i<4;i++){int n=M.root+12+deg(d+q[i]);while(n>M.root+26)n-=12;pt[i]=mtof(n);}}
static void pluck(float f,float g,float pan,float ratio,float ix,float dec){Vo*v=&vo[vn++%20];v->ph=v->mp=0;v->f=f;v->a=g;v->d=expf(-1/(dec*SR));v->ix=ix;v->id=expf(-1/(dec*.35f*SR));v->ra=ratio;v->l=cosf((pan+1)*.785f);v->r=sinf((pan+1)*.785f);v->m=0;}
static void step(int s,double b){// one 16th note
 int k=s&15,L=X.tr?0:M.lay[(s/32)&15];Rng*r=&M.r;
 if(s%(M.cplen*4)==0)setch(s/(M.cplen*4));
 if(!X.tr){
  if((L&1)&&(M.kick>>k&1)){ke=1;kp=1;kph=0;}
  if((L&1)&&(M.sn>>k&1)&&M.kick){ne=1;}
  if((L&2)&&(M.hat>>k&1)){he=(k&2)?.8:.45;hd=expf(-1/((ri(r,6)?.035f:.14f)*SR));}
  if((L&8)&&(M.bp>>k&1)){be=1;}
  if((L&4)&&(M.arpm>>(s%M.an)&1)){int d=M.prog[chord&3]+M.arp[(s/2+s/64)%16];
   pluck(mtof(M.root+24+12*M.oct+deg(d)-(M.oct?12:0)),rr(r,.10,.18),rr(r,-.8,.8),M.ratio,rr(r,.6,3.2),rr(r,.12,.5));X.env[3]+=.25f;}
 }else if(rf(r)<.3)pluck(mtof(M.root+36+deg(M.prog[chord&3]+2*ri(r,5))),.045,rr(r,-1,1),3.5,1.4,.9);
 if(s%8==0){// wandering lead
  if(rf(r)<(X.tr?.25:.42)){lt=mtof(M.root+24+deg(M.prog[chord&3]+2*ri(r,5)));lg=.11;}else if(rf(r)<.6)lg=0;}
 if(k%4==2&&rf(r)<.05)pluck(rr(r,900,4200),.035,rr(r,-1,1),rr(r,.2,.7),9,.35);// stray signals from elsewhere
}
static float blep(float p,float d){if(p<d){p/=d;return p+p-p*p-1;}if(p>1-d){p=(p-1)/d;return p*p+p+p+1;}return 0;}
static float satf(float x){return x/(1+fabsf(x));}
static void synth(float*L,float*R,int n){
 static int init;if(!init){init=1;compose(-1);M.bpm=96;setch(0);for(int i=0;i<4;i++)pf[i]=pt[i];for(int i=0;i<24;i++)pph[i]=i*.37f-(int)(i*.37f);boom=.8;bmp=1;}
 for(int i=0;i<n;i++){
  double tl=X.idx<0?12:8;
  int hold=X.tr&&X.ready<=X.idx&&sb>tl*.45;
  if(!hold)sb+=M.bpm/60/SR;
  if(X.tr){if(sb>=tl){sb-=tl;X.idx++;X.tr=0;st_=-1;boom=.9;bmp=1;ne=1.2;nc=1;}}
  else if(sb>=M.len){
   if(X.ready>X.idx){sb-=M.len;compose(X.idx+1);X.tr=1;st_=-1;boom=1.3;bmp=1;ne=1.6;nc=1;lg=0;}
   else M.len+=8;}
  double q=sb*4;int s=(int)q;float sw=(s&1)?M.swing:0;if(s!=st_&&q-s>=sw){st_=s;step(s,sb);}
  float tx=X.tr?sb/tl:0;
  // kick
  ke*=.99985f;kp*=.9990f;ke*=ke<.5f?.9998f:1;kph+=(46+170*kp*kp+900*kp*kp*kp*kp*kp*kp)/SR;if(kph>1)kph-=1;
  float duck=1-.75f*ke*ke;float kick=tanhf(sinf(TAU*kph)*ke*2.2f)*.62f;
  // boom: the impact under every shattering
  boom*=.99997f;bmp*=.99995f;bph+=(27+62*bmp*bmp)/SR;if(bph>1)bph-=1;float bo=sinf(TAU*bph)*boom*.55f;
  // snare / crash noise
  float w=ns(),w2=ns();ne*=nc>.02f?.99994f:.9996f;nc*=.99997f;sf+=.32f*(w-sf);noil[0]+=.06f*(sf-noil[0]);float sn=(sf-noil[0])*ne*ne*.26f;
  he*=hd;hl+=.45f*(w2-hl);float ht=(w2-hl)*he*.17f;
  // bass
  bf+=(bt-bf)*.0012f;be*=.99988f;bl+=((be>.05f?be:0)-bl)*.01f;static float bp1,bp2,blp;bp1+=bf/SR;if(bp1>1)bp1-=1;bp2+=bf*1.006f/SR;if(bp2>1)bp2-=1;
  float bs=2*bp1-1-blep(bp1,bf/SR)+2*bp2-1-blep(bp2,bf/SR);float bc=.012f+.10f*bl*bl;blp+=bc*(bs-blp);static float blq;blq+=bc*(blp-blq);
  float bass=(tanhf(blq*M.dirt)*.30f+sinf(TAU*bp1)*.26f)*bl*duck;
  // pad: 4 voices x 3 detuned saws x 2 sides, slow state-variable filter
  float pd[2]={0,0};vib+=.23f/SR;if(vib>1)vib-=1;
  for(int v=0;v<4;v++){pf[v]+=(pt[v]-pf[v])*.00006f;for(int d=0;d<6;d++){float f=pf[v]*(1+.0042f*(d-2.5f)+.0006f*sinf(TAU*vib+d+v))/SR;float*p=&pph[v*6+d];*p+=f;if(*p>1)*p-=1;pd[d&1]+=2**p-1-blep(*p,f);}}
  float pc=M.cut*(1.1f+.6f*sinf(TAU*vib*1+1)+(X.tr?2.4f*tx*tx:1.1f*sinf(sb*.196f)));if(pc<.02f)pc=.02f;
  for(int c=0;c<2;c++){float h=pd[c]*.055f-svl[c]-.75f*svb[c];svb[c]+=pc*h;svl[c]+=pc*svb[c];pd[c]=svl[c]*(.35f+.65f*duck)*.72f;}
  // FM plucks
  float al=0,ar=0;for(int v=0;v<20;v++){Vo*o=&vo[v];if(o->a<1e-4f)continue;o->mp+=o->f*o->ra/SR;if(o->mp>1)o->mp-=1;o->ph+=o->f/SR;if(o->ph>1)o->ph-=1;o->m+=(1-o->m)*.01f;
   float y=sinf(TAU*o->ph+o->ix*sinf(TAU*o->mp))*o->a*o->m;o->a*=o->d;o->ix*=o->id;al+=y*o->l;ar+=y*o->r;}
  // lead: a singing, sliding theremin ghost
  lf+=(lt-lf)*.00011f;le+=(lg-le)*(lg>le?.00004f:.00002f);static float vb;vb+=5.1f/SR;if(vb>1)vb-=1;float vf=lf*(1+.007f*sinf(TAU*vb));lph+=vf/SR;if(lph>1)lph-=1;
  float ld=(sinf(TAU*lph+.8f*sinf(TAU*lph)+.35f*sinf(TAU*3*lph))+.012f*w)*le;
  // endless Shepard riser + wind while the image is matter
  float rl=0,rrr=0;static float rg;rg+=((X.tr?.02f+.16f*tx*tx:0)-rg)*.0008f;
  if(rg>1e-4f){shp+=.11f/SR*(1+tx*2);if(shp>1)shp-=1;for(int o=0;o<6;o++){float u=(o+shp)/6;rsh[o]+=55*exp2f(o+shp)*(M.root<46?1:1.12246f)/SR;if(rsh[o]>1)rsh[o]-=1;float y=sinf(TAU*rsh[o]+sinf(TAU*rsh[o]))*sinf(3.1416f*u)*sinf(3.1416f*u);if(o&1)rl+=y;else rrr+=y;}
   float fc=.02f+.5f*tx*tx;rb1+=fc*(w-rb1-.5f*rb2);rb2+=fc*rb1;rl=(rl*.5f+rb1*.55f)*rg;rrr=(rrr*.5f+rb2*.55f)*rg;}
  // ping-pong delay, dotted eighths
  uint32_t m=(1<<17)-1;int D=(int)(SR*60/M.bpm*.75f)&m;static float ds;if(ds<1)ds=D;ds+=(D-ds)*.0001f;int di=ds;float df=ds-di;
  float d0=dl[0][(wp-di)&m]*(1-df)+dl[0][(wp-di-1)&m]*df,d1=dl[1][(wp-di)&m]*(1-df)+dl[1][(wp-di-1)&m]*df;
  static float dq[2];dq[0]+=.35f*(d1-dq[0]);dq[1]+=.35f*(d0-dq[1]);float fb=X.tr?.72f:.52f;
  dl[0][wp&m]=al*.8f+ld*.35f+dq[0]*fb;dl[1][wp&m]=ar*.8f+ld*.35f+dq[1]*fb;
  // shimmer reverb: 8-line FDN with an octave-up pitch shifter in its throat
  float in=(pd[0]+pd[1])*.22f+(al+ar)*.4f+ld*.8f+sn*.45f+ht*.15f+(d0+d1)*.25f+bo*.12f+(rl+rrr)*.4f;
  float x[8];static float lfo;lfo+=.31f/SR;if(lfo>1)lfo-=1;float mo=(sinf(TAU*lfo)+1)*14;int mi=mo;float mf=mo-mi;
  for(int k=0;k<8;k++){int d=FL[k]-(k<2?mi:0);float y=fd[k][(wp-d)&8191];if(k<2)y=y*(1-mf)+fd[k][(wp-d+1)&8191]*mf;lpf[k]+=.42f*(y-lpf[k]);x[k]=lpf[k];}
  float wl=(x[0]+x[2]-x[4]+x[6])*.5f,wr=(x[1]-x[3]+x[5]+x[7])*.5f;
  sh[wp&16383]=wl+wr;float so=0;for(int h=0;h<2;h++){uint32_t p=(wp+h*4096)&8191;float g=sinf(3.14159f*p/8192.f);so+=sh[(wp-(8192-p))&16383]*g*g;}
  static float sl,sd;sl+=.3f*(so-sl);sd+=.01f*(sl-sd);float sm=sl-sd;wl+=sm*.22f;wr+=sm*.22f; // shimmer: no DC in the loop, most of it goes straight out
  for(int h=4;h;h>>=1)for(int k=0;k<8;k++)if(!(k&h)){float a=x[k],b=x[k|h];x[k]=a+b;x[k|h]=a-b;}
  // loop gain must stay below 1 or the tail grows forever: .90 (unitary mix) + .022*4 (shimmer: |tap| 1.41 x |spread| 2.83) = .988
  for(int k=0;k<8;k++){float y=x[k]*.35355f*.90f+(k&1?-in:in)*.35f+sm*.022f;fd[k][wp&8191]=y>4?4:y<-4?-4:y;}
  wp++;
  float l=pd[0]+al*.75f+d0*.55f+ld*.3f+wl*.85f+rl,r=pd[1]+ar*.75f+d1*.55f+ld*.3f+wr*.85f+rrr;
  l=l*(.55f+.45f*duck)+kick+bass+sn+bo+ht*.8f;r=r*(.55f+.45f*duck)+kick+bass+sn*.9f+bo+ht;
  X.gain+=(X.gt-X.gain)*(X.gt<X.gain?.00012f:.00003f);
  float o[2]={l,r};for(int c=0;c<2;c++){float y=o[c]-dcx[c]+.9993f*dcy[c];dcx[c]=o[c];dcy[c]=y;o[c]=tanhf(y*1.15f)*.86f*X.gain;}
  L[i]=o[0];R[i]=o[1];
  X.env[0]=ke*ke;X.env[1]=he;X.env[2]=bl*.8f;X.env[3]*=.9999f;if(X.env[3]>1)X.env[3]=1;
 }
 X.beat=sb;X.bpm=M.bpm;}
