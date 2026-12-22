#define SCL .5
#define AMB .7
#define FOGC (u.c[2].xyz*(1.4+KICK*.5))
#define STEPS 120
#define RSTEPS 50
#define FAR 75.
#define GLOW 0
#define S u.g[1].x
v3 env(UA,v3 d){float a=abs(d.y);return u.c[2].xyz*exp(-a*3)*2.4+neb(u,d)+stars(d)*step(0.,d.y)+u.c[1].xyz*.25*exp(-a*18.);}
float eq(UA,v2 c){float h=h2(c+u.g[7].xy);float b=dot(u.s,v4(h<.25,h>=.25&&h<.5,h>=.5&&h<.75,h>=.75));return b;}
float map(UA,v3 p,thread v4&o){
 MIRR
 v2 c=round(p.xz/S),q=p.xz-c*S;float h=h2(c+u.g[7].xy);
 float w=smoothstep(S*.6,S*4.,abs(c.x*S-path(u,c.y*S).x));
 float e=eq(u,c);
 float H=.25+w*u.g[1].y*h*h+.5*h+e*(.15+w*1.2),W=S*(.24+.18*fract(h*57.));
 v3 b=v3(q.x,p.y,q.y);
 float d;TOWER
 d=min(d,S-S*.45-max(abs(q.x),abs(q.y)));
 o=v4(h,p.y,H,e);
 if(p.y<d){d=p.y;o.x=-1;}
 return min(d,1.6)*.9;}
void mat(UA,v3 p,v3 n,v4 o,thread v3&al,thread v3&em,thread float&r,thread v3&f){
 if(o.x<0){al=.015;f=.35;r=.06+.22*fbm(p*v3(1.3,1,1.3));
  v2 q=abs(p.xz/S-round(p.xz/S));float k=min(.5-q.x,.5-q.y)*S;
  float z=p.z+(q.x>q.y?0:p.x);float s=fract(z*.045-T*.35*sign(p.x-path(u,p.z).x)+h1(v3(round(p.xz.x/S-.5),2,3)));
  em=u.c[1].xyz*exp(-k*22.)*(.12+3*pow(s,14.))+u.c[3].xyz*exp(-abs(k-.2)*70.)*.5*pow(1-s,10.);return;}
 al=.035;f=.22;r=.18;
 float y=p.y*u.g[1].z;v2 s=abs(n.y)>.5?p.xz*3.:v2(dot(p.xz,normalize(v2(-n.z,n.x)+1e-4))*u.g[1].z*1.4,y);
 v2 c=floor(s),g=abs(fract(s)-.5);float h=h1(v3(c,o.x*91.));
 float win=smoothstep(.42,.34,max(g.x*1.1,g.y*1.35))*step(u.g[1].w,h);
 float tw=.6+.4*sin(T*(1+3*h)+h*60.);
 em=pal(u,o.x*.8+.15*h)*win*tw*(abs(n.y)>.5?.1:.75);
 float run=exp(-abs(p.y-o.z*fract(BEAT*.25+o.x))*7.);
 em+=u.c[3].xyz*(run*.7+exp(-abs(p.y-o.z)*14.)*(.35+2.5*o.w))*(n.y>.5?.10:1.);}
