#define SUN
#define SCL .6
#define AMB 1.6
#define STEPS 130
#define RSTEPS 45
#define FAR 90.
#define GLOW 0
#define FOGC sky(u,normalize(v3(rd.x,max(rd.y,.03)*.4+.02,rd.z)))
v3 sky(UA,v3 d){float y=max(d.y,0.);v3 K=normalize(u.g[6].xyz);float s=saturate(dot(d,K));
 return mix(u.c[2].xyz*5+pal(u,.1)*.12,pal(u,.45)*.045,pow(y,.4))+u.c[3].xyz*(pow(s,6.)*.16+pow(s,90.)*.5);}
v3 env(UA,v3 d){
 v3 c=sky(u,d),K=normalize(u.g[6].xyz);float s=dot(d,K);c+=u.c[3].xyz*smoothstep(.9992,.9996,s)*14;
 c+=(stars(d)*.7+neb(u,d)*.5)*smoothstep(.02,.4,d.y);
 // curtains of aurora
 if(d.y>.02){v2 q=d.xz/(d.y+.25);float a=0;for(int i=0;i<3;i++){float w=q.x*1.3+sin(q.y*1.1+T*.13+i*2.)*.8+.35*sin(q.y*3.+T*.2);a+=exp(-abs(w-i*1.1+1.)*7.)*(.5+.5*ns(v3(q*5.,T*.4)));}c+=pal(u,.75+d.y*.6)*a*u.g[2].w*(.5+LEAD)*smoothstep(.02,.2,d.y);}
 // giant ringed planet
 v3 P=normalize(u.g[2].xyz)*10;float R=u.g[3].x;float b=dot(P,d),q=dot(P,P)-b*b;v3 N=normalize(u.g[3].yzw);
 float tp=1e3;
 if(q<R*R&&b>0){tp=b-sqrt(R*R-q);v3 n=(d*tp-P)/R;float l=dot(n,N);float bd=fbm(v3(l*9.,l*2.,0)+fbm(n*3.+T*.02)*1.2);
  float e=saturate(dot(n,K)+.05);v3 g=pal(u,bd*1.4)*(.15+bd)*e*.9;
  v3 w=P+n*R;float k=-dot(n*R,N)/dot(K,N);float rr=length(n*R+K*k)/R;if(k>0&&rr>1.35&&rr<2.3)g*=.35;
  float rim=pow(1-saturate(-dot(n,d)),3.);c=mix(c,g+u.c[3].xyz*rim*e*.8,smoothstep(0.,.06,R-sqrt(q)));}
 float tr=dot(P,N)/dot(d,N);if(tr>0&&tr<tp+.0){v3 w=d*tr-P;float r=length(w)/R;if(r>1.35&&r<2.3){float a=(.25+.75*ns(v3(r*38.,1,2)))*ns(v3(r*9.,5,2))*smoothstep(1.35,1.42,r)*smoothstep(2.3,2.1,r);
  float k=dot(w,K);float sh=(k<0&&length(w-K*k)<R)?.08:1;c=mix(c,(pal(u,r*.6)*.5+.25)*.9*sh,a*.85);}}
 return c;}
float hgt(UA,v2 x,int n){float w=smoothstep(u.g[1].x*.5,u.g[1].x*3.5,abs(x.x-path(u,x.y).x));
 v2 p=x*u.g[1].y+u.g[7].xy;float a=1,h=0;
 for(int i=0;i<n;i++){float v=ns(v3(p,i));OCT h+=v*a;a*=.47;p=rt(p,.6)*2.05;}
 SHAPE
 return -.35+w*(h*u.g[1].z+.3);}
float map(UA,v3 p,thread v4&o){
 float h=hgt(u,p.xz,6),d=(p.y-h)*.55;
 o=v4(0,h,0,0);
 if(p.y<d){float y=p.y+.012*sin(p.x*7.+T*1.7+3*sin(p.z*3.-T))+.008*sin(p.z*17.-T*2.3+p.x*9.)*exp(-length(p.xz-u.cp.xz)*.12);d=max(y,.0);o.x=1;}
 return min(d,4.);}
void mat(UA,v3 p,v3 n,v4 o,thread v3&al,thread v3&em,thread float&r,thread v3&f){
 if(o.x>.5){al=.006;f=.045;r=.03;float k=saturate((p.y-o.y)*3.);em=pal(u,.7)*exp(-k*5.)*(.15+1.3*pow(ns(v3(p.xz*2.,T*.4)),3.)*(1+2*BASS));return;}
 float g=ns(p*6.)*.5+ns(p*21.)*.5;al=mix(pal(u,.2+p.y*.06)*.22+.02,pal(u,.5)*.4+.35,smoothstep(.55,.8,n.y+g*.2-.1))*(.5+g);r=.7;f=.04;
 float c=abs(fract(p.y*.8-BEAT*.125)-.5);
 em=u.c[1].xyz*VEIN*(.25+1.6*KICK);}
