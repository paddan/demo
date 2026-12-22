#define SCL .15
#define AMB 1.
#define FOGC u.c[2].xyz
#define STEPS 90
#define RSTEPS 34
#define FAR 26.
#define GLOW pal(u,o.x*.27+o.z*.5)*.00022/(.012+d)*(.3+LEAD+KICK*.6)
v3 env(UA,v3 d){float a=smoothstep(.75,1.,sin(d.y*7.+d.x*2.))+2*smoothstep(.8,.95,sin(atan2(d.x,d.z)*5.))*smoothstep(.5,.0,abs(d.y-.2));return neb(u,d)*1.6+stars(d)+(u.c[3].xyz*.5+.1)*a*.35*smoothstep(-.2,.6,d.y);}
float map(UA,v3 p,thread v4&o){
 float bub=.7-length(p-u.cp.xyz);
 p*=u.g[1].x;float r2=dot(p,p);v4 z=v4(2*p,r2-1)/(1+r2);
 z.xw=rt(z.xw,T*u.g[1].y);z.yz=rt(z.yz,T*u.g[1].z);z.zw=rt(z.zw,T*.07+1.);
 float c4=z.w;for(int i=0;i<ITER;i++){MIRRORS}
 float a=dot(z,VV),d=1e3;o=0;
 EDGES
 float v=length(z-a*VV)-u.g[1].w*1.7;if(v<d-u.g[1].w){o=v4(4,0,0,0);d=v+u.g[1].w;}
 o.z=c4;d=(d-u.g[1].w)*(1+r2)*.5/u.g[1].x;
 return max(d*.85,bub);}
void mat(UA,v3 p,v3 n,v4 o,thread v3&al,thread v3&em,thread float&r,thread v3&f){
 float vn=saturate(dot(n,normalize(u.cp.xyz-p)));v3 c=pal(u,o.x*.27+o.z*.5+vn*.8);al=c*.25;f=c*.7+.25;r=.09;
 float w=pow(.5+.5*cos(o.y*14.-BEAT*3.1416),24.);
 em=u.c[3].xyz*w*(.12+2.2*KICK);
 if(o.x>3.5){em=u.c[1].xyz*(.06+1.2*KICK+.4*LEAD)*pow(.5+.5*dot(n,-normalize(p-u.cp.xyz)),2.);}}
