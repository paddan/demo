// lit ray marcher used by every solid world; map(), mat(), env() are supplied by the family + genome
v3 nrm(UA,v3 p,float e){v4 o;v2 k=v2(1,-1);return normalize(k.xyy*map(u,p+k.xyy*e,o)+k.yyx*map(u,p+k.yyx*e,o)+k.yxy*map(u,p+k.yxy*e,o)+k.xxx*map(u,p+k.xxx*e,o));}
float shd(UA,v3 p,v3 l,float m,float j){float r=1,t=.02+.05*j;v4 o;for(int i=0;i<30&&t<m;i++){float d=map(u,p+l*t,o);r=min(r,12*d/t);if(r<.01)break;t+=clamp(d,.015,1.);}return saturate(r);}
float occ(UA,v3 p,v3 n,float k){float a=0,w=1;v4 o;for(int i=1;i<5;i++){float h=k*i*i*.4;a+=w*(h-map(u,p+n*h,o));w*=.55;}return saturate(1-a/k*.8);}
float ggx(v3 n,v3 v,v3 l,float r){v3 h=normalize(v+l);float a=r*r,d=saturate(dot(n,h)),k=d*d*(a*a-1)+1;return a*a/(3.14*k*k)*.25/max(.1,saturate(dot(l,h)));}
v3 lit(UA,v3 p,v3 rd,v3 n,v4 o,float t,float j,bool q,thread float&ro,thread v3&f0){
 v3 al=.5,em=0;ro=.4;f0=.04;mat(u,p,n,o,al,em,ro,f0);
 v3 L=u.orb.xyz-p;float l=length(L);L/=l;v3 c=em;
 float e=.001+.0015*t,a=occ(u,p,n,SCL);
 v3 K=normalize(u.g[6].xyz);
 float nl=saturate(dot(n,L)),nk=saturate(dot(n,K));
 float s1=1,s2=1;
 if(q){
#ifdef SUN
  if(nk>0)s2=shd(u,p+n*e*3,K,30,j);
#else
  if(nl>0)s1=shd(u,p+n*e*3,L,l-.15,j);s2=a;
#endif
 }else s2=a;
 c+=(al/3.14*nl+f0*ggx(n,-rd,L,max(ro,.12))*nl)*u.c[1].xyz*u.orb.w*s1/(l*l+.15);
 c+=(al/3.14*nk+f0*ggx(n,-rd,K,max(ro,.12))*nk)*u.c[3].xyz*u.g[6].w*s2;
 c+=al*a*a*(pal(u,.5+.25*n.y)*.10+.03)*AMB;
 f0=f0*a;
 return c;}
v3 fog(UA,v3 c,v3 ro,v3 rd,float t){float f=exp(-t*u.c[2].w);
 return c*f+FOGC*(1-f)+u.c[1].xyz*u.orb.w*.0045*scat(ro,rd,u.orb.xyz,t);}
v4 scene(UA,v3 ro,v3 rd,v2 uv,float j,texture2d<float> H){
 float t=.02+.05*j,px=.6/u.r.y;v4 o;v3 gl=0;int i=0;float d=0;
 for(;i<STEPS;i++){d=map(u,ro+rd*t,o);gl+=GLOW;if(d<px*t||t>FAR)break;t+=d;}
 v3 c;float dep=t;
 if(t>FAR){c=env(u,rd);dep=900;t=FAR;
#ifdef SUN
  c+=u.c[1].xyz*u.orb.w*.0045*scat(ro,rd,u.orb.xyz,t);
#else
  c=fog(u,c,ro,rd,t);
#endif
 }
 else{
  v3 p=ro+rd*t,n=nrm(u,p,max(.0006,px*t));v4 oo=o;map(u,p,o);float r;v3 f0;
  c=lit(u,p,rd,n,o,t,j,true,r,f0);
  v3 F=f0+(max(1-r,f0)-f0)*pow(1-saturate(dot(n,-rd)),5.);
  if(max(F.x,max(F.y,F.z))>.015&&r<.6){
   v3 h=h3(uint(j*65535.))*2-1;v3 R=normalize(reflect(rd,n)+h*r*r*.6);if(dot(R,n)<0)R=reflect(R,n);
   float s=.02+.02*j;v3 q=p+n*.004;int k=0;
   for(;k<RSTEPS;k++){d=map(u,q+R*s,o);if(d<.002*s||s>FAR*.6)break;s+=d*1.1;}
   v3 rc;if(k==RSTEPS||s>FAR*.6)rc=env(u,R);else{v3 w=q+R*s,m=nrm(u,w,.003);float r2;v3 f2;rc=lit(u,w,R,m,o,s+t,j,false,r2,f2);rc+=f2*env(u,reflect(R,m));}
   c+=F*fog(u,rc,q,R,min(s,FAR));
  }
  c=fog(u,c,ro,rd,t);
 }
 return v4(c+gl,dep);}
