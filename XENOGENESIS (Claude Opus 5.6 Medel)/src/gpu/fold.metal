#define SCL .12
#define AMB 1.
#define FOGC u.c[2].xyz
#define STEPS 110
#define RSTEPS 40
#define FAR 34.
#define GLOW u.c[3].xyz*(.0016/(.02+abs(o.x)*.9+d*3))*pow(.5+.5*sin(ro.z*.7+rd.z*t*.7-BEAT*1.5708),6.)*(.4+KICK)
v3 env(UA,v3 d){return neb(u,d)+stars(d);}
float map(UA,v3 p,thread v4&o){
 float cor=u.g[1].x*(1+.25*sin(p.z*.31))-length(p.xy-path(u,p.z));
 float L=u.g[1].y;p=abs(fmod(abs(p+L*vec<float,3>(1,3,1)),4*L)-2*L)-L;
 float s=1.25/L;p*=s;o=v4(1e3);
 for(int i=0;i<ITER;i++){FOLD o=min(o,v4(abs(p)/s*8.,dot(p,p)));}
 return max((PRIM)/s,cor)*.75;}
void mat(UA,v3 p,v3 n,v4 o,thread v3&al,thread v3&em,thread float&r,thread v3&f){
 float k=log(1+o.w);v3 c=pal(u,k*u.g[1].z+p.z*.012);
 float m=step(.45,fract(k*1.1+u.g[1].w));al=mix(c*.6+.02,v3(.02),m);f=mix(v3(.05),c*.7+.15,m);r=mix(.5,.12,m);
 float w=pow(.5+.5*sin(p.z*.7-BEAT*1.5708),6.);
 em=(u.c[3].xyz*exp(-o.x*34.)+pal(u,.6+p.z*.05)*exp(-o.y*30.))*(.03+1.7*w*(.5+KICK));}
