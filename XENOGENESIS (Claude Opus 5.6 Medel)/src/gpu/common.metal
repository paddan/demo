#include <metal_stdlib>
using namespace metal;
typedef float2 v2;typedef float3 v3;typedef float4 v4;
// must match struct U in main.m
struct U{v4 cp,cx,cy,cz,pp,px,py,pz,g[8],c[4],s,r,j,t,k,orb;};
#define UA constant U&u
#define T u.t.x
#define BEAT u.t.w
#define KICK u.s.x
#define HAT u.s.y
#define BASS u.s.z
#define LEAD u.s.w
constexpr sampler sm(filter::linear,address::clamp_to_edge);
constexpr sampler sr(filter::linear,address::repeat);
v2 rt(v2 p,float a){float c=cos(a),s=sin(a);return v2(c*p.x-s*p.y,s*p.x+c*p.y);}
float h1(v3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float h2(v2 p){return h1(v3(p,7.7));}
v3 h3(uint n){uint a=n*747796405u+2891336453u;a=((a>>((a>>28)+4u))^a)*277803737u;a^=a>>22;uint b=a*1664525u+1013904223u;b^=b>>16;b*=0x85ebca6bu;b^=b>>13;uint c=b*22695477u+a;c^=c>>15;c*=0xc2b2ae35u;c^=c>>16;return v3(a>>8,b>>8,c>>8)/16777216.;}
float ns(v3 x){v3 i=floor(x),f=x-i;f=f*f*(3-2*f);v2 e=v2(0,1);
return mix(mix(mix(h1(i),h1(i+e.yxx),f.x),mix(h1(i+e.xyx),h1(i+e.yyx),f.x),f.y),mix(mix(h1(i+e.xxy),h1(i+e.yxy),f.x),mix(h1(i+e.xyy),h1(i+e.yyy),f.x),f.y),f.z);}
float fbm(v3 p){float a=.5,s=0;for(int i=0;i<4;i++){s+=a*ns(p);p=p.yzx*2.03+1.7;a*=.5;}return s;}
v3 pal(UA,float x){v3 a=.5+.5*cos(6.2832*(x*u.c[0].w+u.c[0].xyz));return a*a;}
v2 path(UA,float z){v4 g=u.g[0];return v2(g.x*(sin(z*g.y)+.5*sin(z*g.y*.43+1.7)),g.z*sin(z*g.w+.8));}
float smn(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float bx(v3 p,v3 b){p=abs(p)-b;return length(max(p,0.))+min(max(p.x,max(p.y,p.z)),0.);}
float ign(v2 p,float f){return fract(52.9829189*fract(dot(p+5.588238*f,v2(.06711056,.00583715))));}
v3 cur(v3 p){v3 a=0;float f=1;for(int i=0;i<4;i++){p+=.35*sin(p.yzx*1.7+a);a+=(sin(p.zxy*f+1.3)*cos(p.yzx*f*1.1))/f;f*=1.9;}return a;}
v3 stars(v3 d){v3 c=0;for(int k=0;k<2;k++){v3 q=d*(90+k*110.),i=floor(q);float h=h1(i+k*37.);if(h>.985){float r=length(q-i-.5);c+=smoothstep(.45,0.,r)*pow(fract(h*917.),6.)*5.*(v3(.7,.8,1)+v3(.5,.1,-.3)*fract(h*331.));}}return c;}
v3 neb(UA,v3 d){float a=fbm(d*2.3+u.g[7].x),b=fbm(d*4.1+a*2.5+u.g[7].y);float m=smoothstep(.35,.85,a);
return pal(u,b*.7+.1)*m*m*b*.55+pal(u,a+.4)*pow(b,4.)*.5+pal(u,.2+d.y*.2)*.012;}
v2 prj(UA,v3 p,thread float&z){p-=u.cp.xyz;z=dot(p,u.cz.xyz);return v2(dot(p,u.cx.xyz),dot(p,u.cy.xyz))*u.cz.w/max(z,1e-3);}
// integral of a point light's in-scatter along a ray
float scat(v3 ro,v3 rd,v3 l,float t){v3 q=l-ro;float b=dot(q,rd),h=sqrt(max(dot(q,q)-b*b,2e-4));return (atan((t-b)/h)+atan(b/h))/h;}
