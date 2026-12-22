#include <metal_stdlib>
using namespace metal;
// ---- shared with main.m (keep in sync) ----
struct WP{float4 h0,h1,c[8],k[4];};
struct CM{float4 p,r,u,f;};
struct U{CM a,a0,b,b0;WP wa,wb;float4 po,pl,na[16],nb[16],nc[16],v,m,g,w,o,q,sa,sb,r;};
struct Pt{float4 p,v;};
// U.po seed centre,radius  pl lens,spin,glow,type  v res,jitter  m beat,kick,snare,energy  g frame,dt,text,converge
// U.w camera mode,switch,box,reset  o outres,uvscale  q fade,swarm light,text light,body origin
// sa,sb the swarm as a lamp in world A/B (xyz,power)
// r seed exposure
// WP.c: 0 albedo 1 albedo2 2 accent 3 glow 4 key light(w=power) 5 zenith 6 horizon(w=fog) 7 second glow
// WP.k: 0 light dir/pos(w=metal) 1 rough,glow,shafts,pointlight 2 carve,far,bump,ambient 3 random
struct X{float T,k,s,b;constant WP*w;float4 sl;float e;float4 po;};
#define sat saturate
float2x2 rot(float a){float s=sin(a),c=cos(a);return float2x2(c,s,-s,c);}
float mx(float3 p){return max(p.x,max(p.y,p.z));}
float mn(float3 p){return min(p.x,min(p.y,p.z));}
float box(float3 p,float3 b){p=abs(p)-b;return length(max(p,0))+min(mx(p),0.);}
float bx2(float2 p,float2 b){p=abs(p)-b;return length(max(p,0))+min(max(p.x,p.y),0.);}
float oct(float3 p,float s){p=abs(p);return (p.x+p.y+p.z-s)*.577;}
float tor(float3 p,float a,float b){return length(float2(length(p.xz)-a,p.y))-b;}
float cyl(float3 p,float r,float h){float2 d=float2(length(p.xz)-r,abs(p.y)-h);return length(max(d,0))+min(max(d.x,d.y),0.);}
float hexp(float2 p,float r){p=abs(p);return max(p.x*.866+p.y*.5,p.y)-r;}
float frm(float3 p,float3 b,float e){p=abs(p)-b;float3 q=abs(p+e)-e;
 return min(min(length(max(float3(p.x,q.y,q.z),0))+min(max(p.x,max(q.y,q.z)),0.),length(max(float3(q.x,p.y,q.z),0))+min(max(q.x,max(p.y,q.z)),0.)),length(max(float3(q.x,q.y,p.z),0))+min(max(q.x,max(q.y,p.z)),0.));}
float smin(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float smax(float a,float b,float k){return -smin(-a,-b,k);}
float gy(float3 p){return dot(sin(p),cos(p.yzx));}
float sch(float3 p){return cos(p.x)+cos(p.y)+cos(p.z);}
float3 rep(float3 p,float3 c){return p-c*round(p/c);}
float2 pol(float2 p,float n){float a=atan2(p.y,p.x),s=6.2831853/n;a-=s*round(a/s);return length(p)*float2(cos(a),sin(a));}
float h11(float p){p=fract(p*.1031);p*=p+33.33;p*=p+p;return fract(p);}
float h21(float2 q){float3 p=fract(q.xyx*.1031);p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);}
float h31(float3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float3 h33(float3 p){p=fract(p*float3(.1031,.1030,.0973));p+=dot(p,p.yxz+33.33);return fract((p.xxy+p.yxx)*p.zyx);}
float n3(float3 p){float3 i=floor(p),f=p-i;f=f*f*(3-2*f);
 return mix(mix(mix(h31(i),h31(i+float3(1,0,0)),f.x),mix(h31(i+float3(0,1,0)),h31(i+float3(1,1,0)),f.x),f.y),
 mix(mix(h31(i+float3(0,0,1)),h31(i+float3(1,0,1)),f.x),mix(h31(i+float3(0,1,1)),h31(i+1),f.x),f.y),f.z);}
float n2(float2 p){float2 i=floor(p),f=p-i;f=f*f*(3-2*f);return mix(mix(h21(i),h21(i+float2(1,0)),f.x),mix(h21(i+float2(0,1)),h21(i+1),f.x),f.y);}
float fbm(float3 p){float a=.5,s=0;for(int i=0;i<5;i++){s+=a*n3(p);p=p.yzx*2.03+1.7;p.xy=rot(.6)*p.xy;a*=.5;}return s;}
float nn(float3 p){return n3(p)*.65+n3(p.zxy*2.7+3)*.35;}
float3 abc(float3 p){return float3(sin(p.z)+cos(p.y),sin(p.x)+cos(p.z),sin(p.y)+cos(p.x));}
float2 path(float z,X c){float4 a=c.w->h0,b=c.w->h1;return float2(a.x*sin(z*a.y+a.z)+b.z*sin(z*b.w),a.w*sin(z*b.x+b.y));}
float carve(float d,float3 p,X c){float r=c.w->k[2].x;return smax(d,r-length(p.xy-path(p.z,c)),r*.3);}
float3 stars(float3 d,float k){float3 q=d*k,i=floor(q),f=q-i-.5,h=h33(i);float s=length(f-(h-.5)*.7);return step(.86,h.x)*smoothstep(.09,.0,s)*(.3+3*h.y*h.y)*mix(float3(1,.75,.5),float3(.6,.8,1),h.z);}
float3 dome(float3 d,X c){return mix(c.w->c[6].xyz,c.w->c[5].xyz,pow(sat(abs(d.y)*1.15+.02),.6));}
float3 sun(float3 d,X c,float z){float3 l=normalize(c.w->k[0].xyz);float a=max(dot(d,l),0.);return c.w->c[4].xyz*(pow(a,z)*6+pow(a,z*.06)*.35+pow(a,4.)*.12);}
float3 planet(float3 d,X c,float r,float3 v){v=normalize(v);float b=dot(d,v),k=1-r*r,h=b*b-k;float3 l=normalize(c.w->k[0].xyz),o=0;float a=1;
 if(h>0&&b>0){float3 n=normalize(d*(b-sqrt(h))-v);float y=dot(n,normalize(float3(.3,1,.1)));float w=fbm(float3(y*7,y*2.+n.x*.6,n.z*.6)*2.3);float3 al=mix(c.w->c[0].xyz,c.w->c[2].xyz,w);
  float m=smoothstep(0.,r*.03,sqrt(h));o=m*(al*pow(sat(dot(n,l)*1.1+.08),1.2)*c.w->c[4].xyz*c.w->c[4].w*.6+c.w->c[7].xyz*pow(1-sat(-dot(n,d)),4.)*.35);a=1-m;}
 float3 rn=normalize(float3(.35,1,.2+v.x*.4));float t=dot(v,rn)/dot(d,rn);if(t>0){float3 p=d*t-v;float q=length(p)/r;float g=smoothstep(1.35,1.4,q)*smoothstep(2.4,2.3,q)*(.25+.75*n2(float2(q*46,3)))*(h>0&&b>0&&t>b?0.:1.);float s=length(cross(p,l))>r||dot(p,l)>0?1.:.06;o=mix(o,mix(c.w->c[1].xyz,c.w->c[4].xyz,.5)*s*.8,g*.8);a*=1-g*.8;}
 return o+a*dome(d,c)*0;}
float pmask(float3 d,float r,float3 v){v=normalize(v);float b=dot(d,v),h=b*b-1+r*r;return b>0&&h>0?1-smoothstep(0.,r*.03,sqrt(h)):1;}
float3 neb(float3 d,X c,float f){float3 q=d*f+c.w->k[3].xyz*20;float a=fbm(q),b=fbm(q*1.7+a*2.4+c.T*.015);float k=pow(sat(b*1.5-.35),2.);return k*mix(c.w->c[7].xyz,c.w->c[3].xyz,sat(a*2-.5))*.45;}
float3 auro(float3 d,X c){float3 o=0;if(d.y<.02)return o;float jt=h31(d*911.);for(int j=0;j<16;j++){float i=j+jt;float h=1+i*.08;float2 p=d.xz/(d.y+.12)*h;float w=n2(p*.55+float2(c.T*.05,3));float r=abs(w-.5+.18*sin(p.x*.8+c.T*.1));o+=exp(-r*26)*mix(c.w->c[3].xyz,c.w->c[7].xyz,i/16.)*(1-i/16.)*(.5+n2(p*float2(7,1)));}return o*.13*smoothstep(.02,.25,d.y);}
float3 stud(float3 d,X c,float n){float3 l=normalize(c.w->k[0].xyz);float3 o=dome(d,c)*.6;float a=atan2(d.x,d.z);float s=pow(sat(cos(a*n+c.T*.12)),24.)*smoothstep(.75,.3,abs(d.y-.1));o+=s*c.w->c[4].xyz*2.6*c.e;o+=smoothstep(.93,.96,dot(d,l))*c.w->c[4].xyz*5*(.2+.8*c.e);o+=smoothstep(.06,.0,abs(d.y+.35))*c.w->c[3].xyz*1.1*c.e;return o;}
float3 shells(float3 p,constant float4*N,constant U&u){float3 s=0;for(int i=0;i<16;i++){float4 c=u.nc[i];if(c.w>.004){float x=length(p-N[i].xyz)-N[i].w*9;s+=c.xyz*c.w*(exp(-x*x*70)*1.6+(x<0?exp(x*.9)*.4:0.));}}return s;}
template<class W>float3 nrm(float3 p,float e,X c){float2 k=float2(1,-1);return normalize(k.xyy*W::map(p+k.xyy*e,c).x+k.yyx*W::map(p+k.yyx*e,c).x+k.yxy*W::map(p+k.yxy*e,c).x+k.xxx*W::map(p+k.xxx*e,c).x);}
template<class W>float shd(float3 p,float3 l,float mt,int n,X c){float r=1,t=.03;for(int i=0;i<n;i++){float d=W::map(p+l*t,c).x;r=min(r,10*d/t);t+=clamp(d,.03,1.2);if(r<.004||t>mt)break;}r=sat(r);return r*r*(3-2*r);}
template<class W>float occ(float3 p,float3 n,X c){float o=0,s=1;for(int i=1;i<6;i++){float h=.035*i*i;o+=max(0.,h-W::map(p+n*h,c).x)*s/h;s*=.72;}return sat(1-o*.36);}
template<class W>float trc(float3 o,float3 r,float t,float mt,int n,X c,thread float4&m){for(int i=0;i<n;i++){m=W::map(o+r*t,c);if(m.x<.0006*t+.0003)return t;t+=m.x;if(t>mt)break;}return mt;}
float3 lgt(float3 p,X c,thread float&a){float4 k=c.w->k[0];if(c.w->k[1].w>.5){float3 l=k.xyz-p;float d=length(l);a=26/(3+d*d);return l/d;}a=1;return normalize(k.xyz);}
template<class W>float3 lit(float3 p,float3 rd,float t,float4 m,X c,constant float4*N,constant U&u,bool hi){
 constant WP&w=*c.w;float3 n=nrm<W>(p,max(.0006,.0007*t),c),ng=n;
 float bk=w.k[2].z*exp(-t*.12);
 if(hi&&bk>.01){float3 q=p*9,e=float3(.12,0,0);float b=nn(q);n=normalize(n-bk*(float3(nn(q+e),nn(q+e.yxy),nn(q+e.yyx))-b)*3);}
 float at;float3 l=lgt(p,c,at);float a=occ<W>(p,n,c),nl=sat(dot(n,l));
 float sh=nl>0?shd<W>(p+n*.01,l,w.k[1].w>.5?length(w.k[0].xyz-p):16.,hi?34:12,c):0.;
 float gr=hi?nn(p*2.6+n3(p*9)*.7)*.7+.3*n3(p*31):.5;float3 al=mix(w.c[0].xyz,w.c[1].xyz,sat(m.y))*(.35+1.3*gr),key=w.c[4].xyz*w.c[4].w*at,h=normalize(l-rd);
 float met=sat(w.k[0].w+m.w),ro=clamp(w.k[1].x-m.w*.3+(gr-.5)*.35,.05,1.),nv=sat(-dot(n,rd)),nh=sat(dot(n,h)),r4=ro*ro*ro*ro,dn=nh*nh*(r4-1)+1;
 float3 f0=mix(float3(.045),al,met),fr=f0+(max(float3(1-ro),f0)-f0)*pow(1-nv,5.);
 float3 df=al*(1-met),o=(df+min(r4/(3.14*dn*dn)*.25/(.1+nl*.9)/(.1+nv),30.)*fr*3)*key*nl*sh;
 {float3 z=c.sl.xyz-p;float d2=dot(z,z),d=sqrt(d2);z/=d;float q=sat(dot(n,z));if(c.sl.w*q>.001){float I=c.sl.w*5/(.35+d2);if(hi&&I>.02)I*=shd<W>(p+n*.015,z,d,16,c);float3 hh=normalize(z-rd);o+=(df+fr*pow(sat(dot(n,hh)),mix(90.,8.,ro))*mix(4.,.6,ro))*w.c[3].xyz*q*I;}}
 float3 am=mix(w.c[6].xyz*(.45-.25*n.y),w.c[5].xyz,.5+.5*n.y)*w.k[2].w;
 o+=df*am*a+df*key*a*.10*sat(.5-.5*dot(n,l))+df*w.c[7].xyz*.10*a*pow(1-nv,3.);
 float3 rf=reflect(rd,normalize(mix(ng,n,.2))),en;
 if(hi&&(met>.25||w.k[1].x<.3)){float4 q;float rt=trc<W>(p+n*.02,rf,.02,18,44,c,q);
  if(rt<18){float3 z=p+rf*rt,zn=nrm<W>(z,.004,c);float za;float3 zl=lgt(z,c,za);float3 b=mix(w.c[0].xyz,w.c[1].xyz,sat(q.y));
   en=b*(w.c[4].xyz*w.c[4].w*za*sat(dot(zn,zl))*.7+am*.8)+q.z*w.c[3].xyz*w.k[1].y+shells(z,N,u)*b;en=mix(en,w.c[6].xyz,1-exp(-rt*w.c[6].w*1.5));}
  else en=W::sky(rf,c);
 }else en=W::sky(rf,c)*.6;
 o+=en*fr*(a*.8+.2);
 float sg=sat(m.z);
 o+=(sg*mix(w.c[3].xyz,w.c[7].xyz,sat(m.z-1))+pow(sg,5.)*.8)*w.k[1].y*(.45+.8*c.k)*(.35+.65*nv);
 o+=shells(p,N,u)*(al*.8+.12)*(a*.7+.3)*1.5;
 return o;}
float3 halo(float3 ro,float3 rd,float t,X c){float3 q=c.sl.xyz-ro;float b=dot(q,rd),h=sqrt(max(dot(q,q)-b*b,.02));return c.w->c[3].xyz*c.sl.w*(atan((t-b)/h)+atan(b/h))/h*(.012+c.w->c[6].w*.22);}
float3 fog(float3 o,float3 rd,float t,X c){constant WP&w=*c.w;float f=1-exp(-pow(t*w.c[6].w,1.35));float at;float3 l=normalize(w.k[0].xyz);at=w.k[1].w>.5?0:pow(max(dot(rd,l),0.),6.);return mix(o,mix(w.c[6].xyz,w.c[5].xyz,sat(rd.y*.7+.15))+w.c[4].xyz*at*.6,f);}
// opaque worlds
template<class W>float3 surf(float3 ro,float3 rd,thread float&t,X c,constant float4*N,constant U&u,float dz){
 constant WP&w=*c.w;float mt=w.k[2].y;float4 m;t=trc<W>(ro,rd,.02,mt,150,c,m);
 float3 o;if(t<mt)o=fog(lit<W>(ro+rd*t,rd,t,m,c,N,u,1),rd,t,c);else{c.e=0;o=W::sky(rd,c);}
 o+=halo(ro,rd,t,c);float vs=w.k[1].z;
 if(vs>.01){float3 a=0;float L=min(t,16.);const int n=9;for(int i=0;i<n;i++){float x=(i+dz)/n;x*=x;float3 p=ro+rd*L*x;float at;float3 l=lgt(p,c,at);float s=shd<W>(p,l,9,7,c);
   float ph=w.k[1].w>.5?.5:.07+1.1*pow(sat(dot(rd,l)*.5+.5),5.);a+=(w.c[4].xyz*w.c[4].w*s*ph*at+shells(p,N,u)*.35)*(2*(i+dz)/n);}
  o+=a*L/n*vs*.05;}
 return o;}
// light-only worlds: the field itself glows
template<class W>float3 veil(float3 ro,float3 rd,thread float&t,X c,constant float4*N,constant U&u,float dz){
 constant WP&w=*c.w;float mt=w.k[2].y;t=.05+dz*.08;float3 o=0;float tr=1,td=mt;
 for(int i=0;i<84;i++){float3 p=ro+rd*t;float4 m=W::map(p,c);float a=abs(m.x),g=1/(1+a*a*9000)+.04/(1+a*40);
  float3 e=mix(w.c[3].xyz,w.c[7].xyz,sat(m.y))*(.35+m.z*1.6)+shells(p,N,u)*1.2;
  float st=max(a*.62,.018+t*.004);o+=tr*e*g*st*4.2;tr*=exp(-g*st*2.2);if(tr<.4&&td==mt)td=t;t+=st;if(t>mt||tr<.02)break;}
 t=td;return o*w.k[1].y*.8+tr*W::sky(rd,c);}
// refractive worlds with dispersion
template<class W>float3 glas(float3 ro,float3 rd,thread float&t,X c,constant float4*N,constant U&u,float dz){
 constant WP&w=*c.w;float mt=w.k[2].y;float4 m;t=trc<W>(ro,rd,.02,mt,130,c,m);if(t>=mt){c.e=0;return W::sky(rd,c);}
 float3 p=ro+rd*t,n=nrm<W>(p,.0012,c),r=refract(rd,n,.69),q=p-n*.012,o=0,ab=1;float f=.03+.97*pow(1+dot(rd,n),5.);
 float3 rl=reflect(rd,n);o+=f*W::sky(rl,c)*1.4;float al;float3 l=lgt(p,c,al);o+=pow(sat(dot(rl,l)),180.)*w.c[4].xyz*w.c[4].w*4;
 float3 tn=1-mix(w.c[0].xyz,w.c[1].xyz,sat(m.y));
 for(int b=0;b<4;b++){float s=.01,x=0;float4 g;for(int i=0;i<46;i++){g=W::map(q+r*s,c);x+=exp(-abs(g.x)*7)*.02;s+=max(-g.x,.006);if(g.x>0)break;}
  q+=r*s;ab*=exp(-tn*s*.75);o+=ab*x*w.c[3].xyz*w.k[1].y*(.12+.4*c.k)+ab*shells(q,N,u)*.35;
  float3 k=-nrm<W>(q,.0015,c),z=refract(r,k,1.45);
  if(dot(z,z)>.5){float3 z1=refract(r,k,1.40),z2=refract(r,k,1.5);if(dot(z2,z2)<.5)z2=z;
   float ff=.04+.9*pow(1+dot(r,k),5.);o+=(1-f)*ab*(1-ff)*float3(W::sky(z1,c).x,W::sky(z,c).y,W::sky(z2,c).z)*1.15;ab*=ff;}
  r=reflect(r,k);q+=k*.012;if(max(ab.x,max(ab.y,ab.z))<.02)break;}
 return fog(o,rd,t*.5,c);}
float3 ray(constant CM&c,float2 q){return normalize(c.f.xyz+c.r.xyz*q.x*c.r.w+c.u.xyz*q.y*c.u.w);}
float2 prj(constant CM&c,float3 p){p-=c.p.xyz;float z=max(dot(p,c.f.xyz),.001);return float2(dot(p,c.r.xyz)/z/c.r.w,dot(p,c.u.xyz)/z/c.u.w);}
X ctx(constant CM&c,constant WP&w,constant U&u){return X{c.p.w,u.m.y,u.m.z,u.m.x,&w,&w==&u.wa?u.sa:u.sb,1,&w==&u.wa&&u.po.w>.01?float4(u.po.xyz,u.po.w*1.55):float4(0,0,0,-99)};}
float ign(float2 p,float f){return fract(52.9829189*fract(dot(p,float2(.06711056,.00583715)))+f*.61803399);}
// the seed: a membrane inside world A through which world B is already running
float seed(float3 p,constant U&u){float r=u.po.w,y=u.pl.w;if(y>2.5)return box(p,float3(r*.72))-r*.1;if(y>1.5)return max(oct(p,r*1.35),length(p)-r*1.05);if(y>.5){float2 q=pol(p.xy,7);return max(max(abs(p.z)*.8+q.x*.62-r*.78,q.x-r),length(p)-r*1.1);}
 return length(p)-r*(1+.02*sin(p.x*5/r+u.m.x*3)*sin(p.y*4/r+u.m.x*2));}
float3 sdp(float3 p,constant U&u){p-=u.po.xyz;float a=u.pl.y;p=float3(dot(p,u.a.r.xyz),dot(p,u.a.u.xyz),-dot(p,u.a.f.xyz));p.xz=rot(a)*p.xz;p.yz=rot(a*.7)*p.yz;return p;}
void put(texture2d<float,access::write>o,texture2d<float,access::write>dp,texture2d<float,access::write>mv,uint2 g,float3 c,float t,float2 cu,float2 pv){
 o.write(float4(min(select(c,float3(0),isnan(c)),60.),1),g);dp.write(.02/max(t,.02),g);mv.write(float4((pv-cu)*float2(.5,-.5),0,0),g);}
#define KARG texture2d<float,access::write>o[[texture(0)]],texture2d<float,access::write>dp[[texture(1)]],texture2d<float,access::write>mv[[texture(2)]],constant U&u[[buffer(0)]],uint2 g[[thread_position_in_grid]]
template<class A>void solo(KARG){
 float2 q=(float2(g)+.5+u.v.zw)/u.v.xy*float2(2,-2)+float2(-1,1),q0=(float2(g)+.5)/u.v.xy*float2(2,-2)+float2(-1,1);float3 rd=ray(u.a,q);float t;X c=ctx(u.a,u.wa,u);
 float3 l=A::draw(u.a.p.xyz,rd,t,c,u.na,u,ign(float2(g),fmod(u.g.x,64)));
 put(o,dp,mv,g,l,t,q0,prj(u.a0,u.a.p.xyz+ray(u.a,q0)*min(t,200.)));}
template<class A>struct Cv{static float4 map(float3 p,X c){return A::map(p,c);}static float3 sky(float3 d,X c){return A::sky(d,c);}};
template<class A,class B>void dual(KARG){
 float2 q=(float2(g)+.5+u.v.zw)/u.v.xy*float2(2,-2)+float2(-1,1),q0=(float2(g)+.5)/u.v.xy*float2(2,-2)+float2(-1,1);float3 ro=u.a.p.xyz,rd=ray(u.a,q),l=0;float t=0,dz=ign(float2(g),fmod(u.g.x,64));X c=ctx(u.a,u.wa,u),e=ctx(u.b,u.wb,u);
 // bounding test, then find the membrane
 float3 oc=ro-u.po.xyz;float b=dot(oc,rd),R=u.po.w*1.75,h=b*b-dot(oc,oc)+R*R,s=1e4;
 if(h>0&&u.po.w>.01){float x=max(0.,-b-sqrt(h)),xe=-b+sqrt(h);for(int i=0;i<60&&x<xe;i++){float d=seed(sdp(ro+rd*x,u),u);if(d<.002){s=x;break;}x+=d*.8;}}
 float hl=exp(-max(sqrt(max(dot(oc,oc)-b*b,0.))-u.po.w,0.)*5.5/u.po.w)*step(b,0.);
 bool ib=0;
 if(s<1e3){float4 m;float ta=trc<A>(ro,rd,.02,s,110,c,m);if(ta>=s*.995)ib=1;}
 if(ib){float3 p=ro+rd*s,n;float2 k=float2(1,-1)*.004*u.po.w;
  n=normalize(k.xyy*seed(sdp(p+k.xyy,u),u)+k.yyx*seed(sdp(p+k.yyx,u),u)+k.yxy*seed(sdp(p+k.yxy,u),u)+k.xxx*seed(sdp(p+k.xxx,u),u));
  float nv=sat(-dot(n,rd)),lk=u.pl.x;float3 r=normalize(mix(rd,refract(rd,n,.72),lk));
  float3 v=float3(dot(r,u.a.r.xyz),dot(r,u.a.u.xyz),dot(r,u.a.f.xyz)),rb=normalize(v.x*u.b.r.xyz+v.y*u.b.u.xyz+v.z*u.b.f.xyz);float tb;
 l=B::draw(u.b.p.xyz,rb,tb,e,u.nb,u,dz)*u.r.x;
  float fr=pow(1-nv,3.)*lk;float3 ir=.5+.5*cos(6.283*(nv*2.2+float3(0,.33,.67))+u.m.x*.4);
  l=l*(1-fr*.8)+fr*(A::sky(reflect(rd,n),c)*.8+ir*u.wb.c[3].xyz*.5+ir*.5)*u.pl.z;
  l=fog(l,rd,s*.6*lk,c);t=s<.05?tb:s;
 }else l=A::draw(ro,rd,t,c,u.na,u,dz);
 if(!ib)l+=hl*hl*u.wb.c[3].xyz*u.pl.z*.35*(t>-b?1.:.06);
 put(o,dp,mv,g,l,t,q0,prj(u.a0,ro+ray(u.a,q0)*min(t,200.)));}
// the swarm: a sheet of living light that flies ahead, wraps around things, writes words and seeds worlds
float3 body(float a,X c,int md,float R){float T=c.T;float4 K=c.w->k[3];
 if(md==1||md==3){float h=T*(.35+.4*K.y)+a*(1.6+4*K.z);R=md==3?1.1:R*(.42+.2*K.w);float3 q=float3(R*cos(h),R*(.2+.4*K.x)*sin(h*(K.y>.5?2:3)+T*.23),R*sin(h));return md==3?float3(q.xy,3.6+q.z):q;}
 float z=R+2.6+a*(4+6*K.z);float2 o=float2((.4+.6*K.x)*sin(a*(4+4*K.y)-T*1.5+K.w*6),(.3+.6*K.w)*cos(a*(3+4*K.x)-T*1.2));float2 q=path(z,c);return float3(q+o,z);}
template<class A>void sim(device Pt*P,uint i,constant U&u,constant float4*G){
 Pt q=P[i];float3 p=q.p.xyz,v=q.v.xyz;float r=q.p.w,dt=u.g.y;X c=ctx(u.a,u.wa,u);float3 cp=u.a.p.xyz;int md=u.w.x;
 if(u.w.y>.5){p-=u.a0.p.xyz;v=float3(dot(v,u.a0.r.xyz),dot(v,u.a0.u.xyz),dot(v,u.a0.f.xyz));p=float3(dot(p,u.a0.r.xyz),dot(p,u.a0.u.xyz),dot(p,u.a0.f.xyz));p=cp+p.x*u.a.r.xyz+p.y*u.a.u.xyz+p.z*u.a.f.xyz;v=v.x*u.a.r.xyz+v.y*u.a.u.xyz+v.z*u.a.f.xyz;}
 float3 rn=h33(float3(i&1023,i>>10,7));
 float B=u.w.z;float3 cv=(cp-u.a0.p.xyz)/max(dt,.001)*(1-step(.5,u.w.y)),w=A::flow(p,rn,c);float kf=2.5,gl=.15;bool cr=rn.x<.86&&md<4;
 if(cr){float4 K=u.wa.k[3];float a=rn.y,R=u.q.w,k=floor(rn.z*(16+80*K.x*K.x)),g=h11(k+3);
  float3 o=body(a,c,md,R),e=normalize(body(a+.02,c,md,R)-o+1e-5),s=normalize(cross(e,float3(.2,1,.1))),n=cross(s,e);
  float en=sin(a*3.1416),th2=r*39.7,sp=r>.93?.09:.007;float2 z;
  if(K.w<.45){float th=k*2.4+a*(1+9*K.y*g)+c.T*(.5+.8*g)*(g<.5?1:-1);z=float2(cos(th),sin(th))*(.05+en*(.12+.6*g*g)*(.75+.25*sin(a*17-c.T*3+k)));}
  else if(K.w<.75){float b=(rn.z-.5)*2,th=a*(3+5*K.y)+c.T*.8;b=mix(b,(floor(b*9)+.5)/9,step(.3,g));z=float2(cos(th),sin(th))*b*(.1+.6*en)+float2(-sin(th),cos(th))*(.14*sin(b*5+a*13-c.T*2.2)+.06*sin(b*13-a*9+c.T*3));}
  else{float th=6.2832*rn.z*(1+floor(K.y*3));a=(floor(a*18)+.5)/18;o=body(a,c,md,R);en=sin(a*3.1416);z=float2(cos(th),sin(th))*(.08+.55*en*(.6+.4*sin(a*12-c.T*2.5)))*(1+.25*sin(th*(3+floor(K.x*6))+c.T*2+a*9));}
  z*=(md==1?1.7:1.)*(1+.3*u.m.y);
  float3 tg=o+s*z.x+n*z.y+(s*cos(th2)+n*sin(th2))*sp*fract(r*917.);w=(tg-p)*8+(md==1||md==3?float3(0):cv)+w*.06;kf=14;gl=(K.w<.75?.3:.5)+1.3*exp(-7*fract(a*1.5+g*.3-u.m.x*.25))*step(r,.93);gl*=.12+min(en*1.6,1.);}
 float d=A::map(p,c).x;
 if(d<.4){float3 n=nrm<A>(p,.01,c);w-=n*min(dot(w,n),0.)*sat(1-d*2.5);w+=n*sat(.05-d)*20;}
 for(int k=0;k<16;k++)if(u.nc[k].w>.02){float3 z=p-u.na[k].xyz;float x=length(z)-u.na[k].w*9;w+=normalize(z+1e-4)*exp(-x*x*3)*u.nc[k].w*2;}
 // write words in light
 float tx=u.g.z,ink=0;
 if(tx>.001&&rn.x<.72){float4 s=G[(i*2654435761u)>>22];float2 a=mix(s.xy,s.zw,rn.y);float th=6.283*r,rr=.026*sqrt(rn.z)*(1+1.5*step(.9,r));float3 lp=float3(a+rr*float2(cos(th),sin(th)),4.2+.12*sin(a.x*2+u.m.x*.5)+rr*(r-.5)*4);
  float on=smoothstep(0.,.45,tx*1.5-(a.x*.12+.5)*.5);float3 tg=cp+lp.x*u.a.r.xyz+lp.y*u.a.u.xyz+lp.z*u.a.f.xyz;w=mix(w,(tg-p)*9+cv,on);kf=mix(kf,16.,on);ink=on;}
 // condense around the seed
 float cn=u.g.w;if(cn>.001&&rn.y<.9){float3 z=p-u.po.xyz,ax=normalize(u.a.f.xyz*-.45+u.a.u.xyz+u.a.r.xyz*.35);float hh=dot(z,ax);float3 zz=z-ax*hh;float L=length(zz)+1e-4,R=u.po.w*(1.25+2.2*rn.z*rn.z);
  w=mix(w,cv+cross(ax,zz/L)*(3.2/sqrt(R))*1.4-zz/L*(L-R)*2.6-ax*(hh-(r-.5)*.05*R)*4,cn*smoothstep(26.,4.,length(z)));kf=mix(kf,6.,cn);gl=mix(gl,.10,cn);}
 v=mix(w,v,exp(-dt*kf));p+=v*dt;
 if(ink<.5&&(!cr||distance(p,cp)>30)){float3 z=p-cp,z0=z;z-=2*B*round(z/(2*B));if(any(z!=z0)){p=cp+z;v*=.2;}}
 if(any(isnan(p))||u.w.w>.5){p=cp+(h33(float3(i&4095,i>>12,u.g.x))-.5)*2*B;v=0;r=h11(i*.37+3);}
 P[i].p=float4(p,r);P[i].v=float4(v,ink>.5?1+ink:gl);}
// echo location: how far away are the walls you see
template<class A>void prob(device float*D,constant U&u,uint i){float y=1-2*(i+.5)/32,a=i*2.39996,s=sqrt(1-y*y);X c=ctx(u.a,u.wa,u);float4 m;float3 v=float3(s*cos(a),y,s*sin(a)),rd=v.x*u.a.r.xyz+v.y*u.a.u.xyz+v.z*u.a.f.xyz;D[i]=trc<A>(u.a.p.xyz,rd,.02,40,48,c,m);}
