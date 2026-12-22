#define N 2048
#define WS 9.
float ht(texture2d<float> H,v2 p){v4 c=H.sample(sr,p/WS,level(0));return 1-exp(-dot(c.xyz,v3(.55)));}
v4 scene(UA,v3 ro,v3 rd,v2 uv,float j,texture2d<float> H){
 float A=u.g[2].x;v3 bg=neb(u,rd)*1.+stars(rd)*.6+u.c[2].xyz*exp(-abs(rd.y)*6.)*2.;
 if(rd.y>-.01)return v4(bg+u.c[1].xyz*u.orb.w*.008*scat(ro,rd,u.orb.xyz,60),900);
 float t=max(0.,(A-ro.y)/rd.y),e=-ro.y/rd.y,s=(e-t)/40.;t+=s*j;float h=0;
 int i=0;for(;i<42;i++){v3 p=ro+rd*t;h=ht(H,p.xz)*A;if(p.y<h)break;t+=s;}
 for(int k=0;k<5;k++){s*=.5;v3 p=ro+rd*t;t+=p.y<ht(H,p.xz)*A?-s:s;}
 v3 p=ro+rd*t;v2 E=v2(.006+.002*t,0);h=ht(H,p.xz);
 v3 n=normalize(v3(ht(H,p.xz-E.xy)-ht(H,p.xz+E.xy),2*E.x/A,ht(H,p.xz-E.yx)-ht(H,p.xz+E.yx)));
 v3 c=H.sample(sr,p.xz/WS,level(0)).xyz,b=H.sample(sr,p.xz/WS,level(3)).xyz;
 v3 al=pal(u,.05)*c.x+pal(u,.35)*c.y+pal(u,.68)*c.z,gl=pal(u,.05)*b.x+pal(u,.35)*b.y+pal(u,.68)*b.z;al/=1+dot(c,v3(.4));
 v3 L=u.orb.xyz-p;float l=length(L);L/=l;v3 r=reflect(rd,n);
 float w=exp(-abs(length(p.xz-u.orb.xz)-fract(BEAT*.25)*9.)*2.5);
 v3 o=al*(.05+.5*h*h+2.2*w*h)+al*al*(.5*KICK+.15)+gl*.07;
 o+=(al*.9+.02)*saturate(dot(n,L))*u.c[1].xyz*u.orb.w/(l*l+.2);
 o+=u.c[1].xyz*pow(saturate(dot(r,L)),40.)*1.6*u.orb.w/(l*l+1.);
 o+=(.04+.96*pow(1-saturate(-dot(n,rd)),5.))*(neb(u,r)*1.5+u.c[3].xyz*.1*smoothstep(.2,.8,r.y));
 float f=exp(-t*.075);o=o*f+u.c[2].xyz*2.*(1-f);
 return v4(o+u.c[1].xyz*u.orb.w*.008*scat(ro,rd,u.orb.xyz,t),t);}
kernel void P(device v4*b[[buffer(1)]],device atomic_uint*a[[buffer(4)]],texture2d<float> H[[texture(2)]],UA[[buffer(0)]],uint i[[thread_position_in_grid]]){
 v3 h=h3(i+uint(u.k.x)*7919u);v4 w=b[i];v3 g=h3(i);uint s=i%3;
 if(u.t.y<.1||!(abs(w.x)<9999.)){float r=.42*sqrt(g.x),q=g.y*6.2832;w=v4((.5+r*cos(q)*step(.3,g.z))*N,(.5+r*sin(q)*step(.3,g.z))*N,q+3.14+s,0);if(g.z<.3)w.xy=h3(i*3u).xy*N;}
 v4 q=u.g[4];float SA=q.x*(1+.25*s),SD=q.y*(1+.35*s)*(1+.4*sin(T*.21+s)),RA=q.z*(1+.2*s),V=q.w;
 v3 m=-.55;m[s]=1.;
 #define SE(x) dot(H.sample(sr,(w.xy+SD*v2(cos(w.z+x),sin(w.z+x)))/N,level(0)).xyz,m)
 float f=SE(0.),l=SE(SA),r=SE(-SA);
 if(f<l||f<r){if(l>r)w.z+=RA*(.5+h.x*.5);else w.z-=RA*(.5+h.x*.5);if(f<l&&f<r)w.z+=(h.y-.5)*2*RA;}
 // gentle vortex field keeps the colony migrating
 v2 c=w.xy/N*6.2832;w.z+=.02*sin(c.x*2+T*.1+sin(c.y))*cos(c.y+T*.07);
 float v=V*(1+KICK*1.2);w.xy+=v*v2(cos(w.z),sin(w.z));w.xy=fract(w.xy/N)*N;b[i]=w;
 uint2 k=min(uint2(w.xy),uint2(N-1));atomic_fetch_add_explicit(a+(k.y*N+k.x)*3+s,1u,memory_order_relaxed);}
kernel void Q(device uint*a[[buffer(4)]],texture2d<float> H[[texture(2)]],texture2d<float,access::write> O[[texture(3)]],UA[[buffer(0)]],uint2 i[[thread_position_in_grid]]){
 v2 p=(v2(i)+.5)/N;v4 c=0;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++)c+=H.sample(sr,p+v2(x,y)/N,level(0));
 uint n=(i.y*N+i.x)*3;v3 d=v3(a[n],a[n+1],a[n+2]);a[n]=0;a[n+1]=0;a[n+2]=0;
 if(u.t.y<.1)c=0;
 O.write(v4(min(c.xyz/9.*u.g[2].y+d*u.g[2].z,12.),1),i);}
