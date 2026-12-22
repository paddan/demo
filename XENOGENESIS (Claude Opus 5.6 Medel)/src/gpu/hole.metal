v4 scene(UA,v3 ro,v3 rd,v2 uv,float j,texture2d<float> H){
 v3 p=ro,v=rd,c=0,ph=0;v3 X=cross(p,v);float hh=dot(X,X),tr=1,dep=length(ro);bool in=false;
 float RI=u.g[1].x,RO=u.g[1].y;
 v3 K=normalize(u.g[2].xyz);// disc normal
 v3 A=normalize(cross(K,v3(.3,.1,1))),B=cross(K,A);
 p+=v*.12*j;
 for(int i=0;i<190;i++){
  float r2=dot(p,p),r=sqrt(r2);if(r<1.){in=true;break;}if(r>26&&dot(p,v)>0)break;
  float y=dot(p,K);
  float dt=max(.03,.13*(r-.75));if(r<RO+1.5)dt=min(dt,.05+abs(y)*.45);
  if(r>RI*.8&&r<RO&&abs(y)<.55){
   v2 q=v2(dot(p,A),dot(p,B));float w=u.g[1].z*T/pow(r,1.5)+log(r)*u.g[1].w;v2 m=rt(q,w);
   float n=fbm(v3(m*1.7,y*3.))*.6+.55*ns(v3(r*9.,y*2.,3.))*ns(v3(m*4.,7));
   float th=.035+.05*r*n;float de=exp(-y*y/(th*th))*smoothstep(RI*.85,RI*1.15,r)*smoothstep(RO,RO*.45,r);
   de*=pow(smoothstep(.25,.8,n),1.6)*3.;
   if(de>.002){v3 vo=normalize(cross(K,p));float be=.62*sqrt(1.6/r);float D=1/(1+be*dot(vo,v));D=D*D*D*D;
    float te=pow(RI/r,1.1);v3 e=mix(pal(u,.12+r*.055),v3(1.,.9,.8),te*te*te*.7)*(.16+2.*te*te);
    e*=1+1.6*KICK*exp(-abs(r-RI-fract(BEAT)*(RO-RI))*2.2);
    float a=1-exp(-de*dt*5.);c+=tr*a*e*D*1.2;tr*=1-a*.8;}}
  float ay=abs(y),rh=length(p-K*y);
  c+=tr*u.c[3].xyz*u.g[2].w*dt*exp(-rh*rh/(.012+.012*ay*ay))*exp(-ay*.16)*(.4+.6*sin(ay*3.-T*9.)*sin(ay*3.-T*9.)+BASS)*smoothstep(.9,1.6,ay)*.7;
  ph+=tr*u.c[1].xyz*.0016*dt/(.002+pow(abs(r-1.5),2.))*.25;
  if(tr<.01)break;
  v+=-1.5*hh*p/(r2*r2*r)*dt;p+=v*dt;}
 if(!in){c+=ph;v3 d=normalize(v);c+=tr*(stars(d)*1.7+neb(u,d)*1.7);}
 return v4(c,dep);}
