v3 env(UA,v3 d){v3 c=neb(u,d)*2.+stars(d);
 float a=smoothstep(.8,.97,sin(atan2(d.x,d.z)*3.+T*.1)),b=smoothstep(.1,.25,d.y)*smoothstep(.85,.6,d.y);
 c+=(u.c[1].xyz*.6+.35)*a*b*1.5;c+=u.c[3].xyz*smoothstep(.93,.97,d.y)*4.;c+=pal(u,.3)*exp(-abs(d.y+.35)*22.)*.7;return c;}
float map(UA,v3 p){v3 q=p;float d;BODY return d*u.g[1].x;}
v3 nrm(UA,v3 p){v2 k=v2(1,-1);float e=.0025;return normalize(k.xyy*map(u,p+k.xyy*e)+k.yyx*map(u,p+k.yyx*e)+k.yxy*map(u,p+k.yxy*e)+k.xxx*map(u,p+k.xxx*e));}
v3 film(UA,float c){float k=u.g[1].z*(1.2+c);return .5+.5*cos(k*v3(1.,1.25,1.5)+u.g[1].w);}
float mar(UA,v3 p,v3 d,int n,float m){float t=.02;for(int i=0;i<n;i++){float h=map(u,p+d*t);if(h<.0012)return t;t+=h;if(t>m)break;}return -1;}
v3 orbl(UA,v3 ro,v3 rd,float t){return u.c[1].xyz*u.orb.w*.008*scat(ro,rd,u.orb.xyz,t);}
v3 back(UA,v3 p,v3 d){return env(u,d)+orbl(u,p,d,30);}
v4 scene(UA,v3 ro,v3 rd,v2 uv,float j,texture2d<float> H){
 float b=dot(ro,rd),q=b*b-dot(ro,ro)+9.;float t=-1;
 if(q>0){float s=max(0.,-b-sqrt(q));t=mar(u,ro+rd*s,rd,110,2*sqrt(q)+1);if(t>0)t+=s;}
 if(t<0)return v4(back(u,ro,rd),900);
 v3 p=ro+rd*t,n=nrm(u,p),r=reflect(rd,n);float c=saturate(-dot(n,rd)),F=.04+.96*pow(1-c,5.);
 v3 fi=film(u,c),L=normalize(u.orb.xyz-p);
 float sp=pow(saturate(dot(r,L)),240.)*7.;
 // second bounce for reflections
 float s=mar(u,p+n*.01,r,46,6);v3 R;
 if(s>0){v3 w=p+n*.01+r*s,m=nrm(u,w);v3 e=reflect(r,m);R=back(u,w,e)*mix(v3(.85),film(u,saturate(-dot(m,r))),.6);}else R=back(u,p,r);
 v3 o;
#ifdef GLASS
 v3 col=0;v3 d=refract(rd,n,1/1.42),w=p-n*.012;float len=0;
 for(int k=0;k<2;k++){float s=.02;for(int i=0;i<44;i++){float h=-map(u,w+d*s);if(h<.0012)break;s+=h;}
  w+=d*s;len+=s;v3 m=-nrm(u,w);
  v3 e=refract(d,m,1.42);
  if(dot(e,e)>.1||k==1){
   v3 e0=refract(d,m,1.36),e2=refract(d,m,1.49);v3 f=reflect(d,m);
   if(dot(e,e)<.1)e=f;if(dot(e0,e0)<.1)e0=f;if(dot(e2,e2)<.1)e2=f;
   col=v3(back(u,w,e0).x,back(u,w,e).y,back(u,w,e2).z);break;}
  d=reflect(d,m);w+=m*.012;}
 v3 ab=(1-pal(u,.55))*u.g[1].y;
 o=col*exp(-len*ab)*(1-F)+pal(u,.55)*(1-exp(-len*.35))*(.10+.5*KICK);
 o+=R*(F+fi*.22*(1-c));
#else
 o=R*mix(v3(.9),fi*1.25,u.g[1].y)*(.75+.25*F);
#endif
 o+=sp*u.c[1].xyz;
 return v4(o+orbl(u,ro,rd,t),t);}
