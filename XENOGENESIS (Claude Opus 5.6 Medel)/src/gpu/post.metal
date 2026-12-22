v2 asp(UA){return v2(u.r.z/u.r.w,1);}
float da(UA,v2 q){return .3*(length((q-.5)*asp(u))*.55+.5*fbm(v3(q*asp(u)*5.,u.g[7].x)));}
float db(UA,v2 q){return .58+.2*(length((q-.5)*asp(u))*.4+.6*fbm(v3(q*asp(u)*4.,u.g[7].y)));}
// temporal reconstruction: low-res jittered input -> full-res history
kernel void taa(texture2d<float> I[[texture(0)]],texture2d<float> H[[texture(1)]],texture2d<float,access::write> O[[texture(2)]],UA[[buffer(0)]],uint2 i[[thread_position_in_grid]]){
 v2 uv=(v2(i)+.5)/u.r.zw,q=uv*u.r.xy;int2 b=int2(floor(q-u.j.xy));int2 M=int2(u.r.xy)-1;
 v3 m=0,s=0,c=0;float w=0,dn=1e9,near=0;
 for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){int2 k=clamp(b+int2(x,y),int2(0),M);v4 a=I.read(uint2(k));a.xyz=a.xyz/(1+max(a.x,max(a.y,a.z)));
  v2 e=q-(v2(b+int2(x,y))+.5+u.j.xy);float g=exp(-dot(e,e)*2.3);c+=a.xyz*g;w+=g;near=max(near,g);m+=a.xyz;s+=a.xyz*a.xyz;dn=min(dn,a.w);}
 c/=w;m/=9;s=sqrt(max(s/9-m*m,0.));
 v2 n=(uv*2-1)*v2(u.r.z/u.r.w,-1);v3 rd=normalize(n.x*u.cx.xyz+n.y*u.cy.xyz+u.cz.w*u.cz.xyz);
 v3 p=u.cp.xyz+rd*dn-u.pp.xyz;float z=dot(p,u.pz.xyz);v2 pv=v2(dot(p,u.px.xyz),dot(p,u.py.xyz))*u.pz.w/max(z,1e-3);
 pv=(pv*v2(u.r.w/u.r.z,-1)+1)*.5;
 v3 o=c;
 if(u.j.z>.5&&z>0&&all(pv>0)&&all(pv<1)){
  // 5-tap Catmull-Rom history
  v2 sp=pv*u.r.zw,t1=floor(sp-.5)+.5,f=sp-t1;v2 w0=f*(-.5+f*(1-.5*f)),w1=1+f*f*(-2.5+1.5*f),w2=f*(.5+f*(2-1.5*f)),w3=f*f*(-.5+.5*f);
  v2 wm=w1+w2,t0=(t1-1)/u.r.zw,t3=(t1+2)/u.r.zw,tm=(t1+w2/wm)/u.r.zw;
  v4 h=v4(H.sample(sm,v2(tm.x,t0.y)).xyz,1)*wm.x*w0.y+v4(H.sample(sm,v2(t0.x,tm.y)).xyz,1)*w0.x*wm.y+v4(H.sample(sm,tm).xyz,1)*wm.x*wm.y+v4(H.sample(sm,v2(t3.x,tm.y)).xyz,1)*w3.x*wm.y+v4(H.sample(sm,v2(tm.x,t3.y)).xyz,1)*wm.x*w3.y;
  v3 g=max(h.xyz/h.w,0.);g=g/(1+max(g.x,max(g.y,g.z)));g=clamp(g,m-s*1.3,m+s*1.3);
  o=mix(g,c,.03+.10*near);}
 o=max(o,0.);o/=max(1-max(o.x,max(o.y,o.z)),.012);
 O.write(v4(o,1),i);}
// the shattering: every particle carries one piece of the old image, spells a name, becomes the new one
kernel void shat(texture2d<float> A[[texture(0)]],texture2d<float> B[[texture(1)]],device atomic_uint*a[[buffer(2)]],device v2*pt[[buffer(3)]],UA[[buffer(0)]],uint i[[thread_position_in_grid]]){
 float x=u.k.z;v3 h=h3(i),g=h3(i+0x5bd1e995u);v2 S=asp(u);
 v2 pa=h.xy,pb=g.xy;
 float a0=da(u,pa),b0=db(u,pb);if(x<a0||x>b0+.2)return;
 float e1=smoothstep(0.,.25,x-a0),e2=smoothstep(0.,.2,x-b0);
 float txt=step(h.z,.5);
 float R=1.05+1.*pow(g.z,1.6),an=h.x*6.2832+(x*2.2+1.)/R;v2 rg=v2(cos(an),sin(an)*.32)*R+(h3(i*7u).xy-.5)*.06;rg=rt(rg,-.25);
 v2 mid=mix(rg,pt[i&65535u]+(h3(i*5u).xy-.5)*.0035,txt);
 v2 p0=(pa*2-1)*S,p1=(pb*2-1)*S;
 v2 p=mix(p0,mid,e1);p=mix(p,p1,e2);
 float k1=sin(3.1416*e1),k2=sin(3.1416*e2);
 v3 c3=cur(v3(p*1.6+u.g[7].x,x*2.5+h.z*.25));
 p+=c3.xy*(k1*.42+k2*.3+.006+(1-txt)*.05*e1)*(.5+h.z);
 p*=1+(k1*.7*g.z*g.z+k2*.25*g.x);
 v2 q=(p/S*.5+.5)*u.r.zw;if(q.x<0||q.y<0||q.x>=u.r.z||q.y>=u.r.w)return;
 v3 ca=A.sample(sm,pa).xyz,cb=B.sample(sm,pb).xyz;ca=min(ca,6.);cb=min(cb,6.);
 v3 cm=mix(pal(u,g.y*.35+p.x*.12)*1.1,u.c[1].xyz*1.6,step(.93,g.x))*mix(.5,.16+.06*sin(T*9.+h.x*50.),txt)+.012;cm*=mix(.3,1.,txt);
 v3 c=mix(mix(ca,cm,e1),cb,e2)+(k1+k2)*.05*u.c[1].xyz;
 c*=u.r.z*u.r.w/u.j.w;
 uint n=(uint(q.y)*uint(u.r.z)+uint(q.x))*3;uint3 e=uint3(c*4096.);
 atomic_fetch_add_explicit(a+n,e.x,memory_order_relaxed);atomic_fetch_add_explicit(a+n+1,e.y,memory_order_relaxed);atomic_fetch_add_explicit(a+n+2,e.z,memory_order_relaxed);}
kernel void acc(texture2d<float> P[[texture(0)]],texture2d<float,access::write> O[[texture(1)]],device uint*a[[buffer(2)]],UA[[buffer(0)]],uint2 i[[thread_position_in_grid]]){
 uint n=(i.y*uint(u.r.z)+i.x)*3;v3 c=v3(a[n],a[n+1],a[n+2])/4096.;a[n]=0;a[n+1]=0;a[n+2]=0;
 float k=u.t.z;O.write(v4(c*(1-k)+P.read(i).xyz*k,1),i);}
kernel void comp(texture2d<float> B[[texture(0)]],texture2d<float> A[[texture(1)]],texture2d<float> P[[texture(2)]],texture2d<float,access::write> O[[texture(3)]],UA[[buffer(0)]],uint2 i[[thread_position_in_grid]]){
 v2 q=(v2(i)+.5)/u.r.zw;v3 c;float x=u.k.z;
 if(x<0)c=B.read(i).xyz;else{float a=x-da(u,q),b=x-db(u,q)-.17;
  c=A.read(i).xyz*step(a,0.)+B.read(i).xyz*smoothstep(0.,.045,b);
  c+=u.c[1].xyz*(exp(-a*a*30000.)*1.6*step(.001,x)+.25*exp(-b*b*9000.));}
 O.write(v4(c+P.read(i).xyz,1),i);}
kernel void dn(texture2d<float> I[[texture(0)]],texture2d<float,access::write> O[[texture(1)]],uint2 i[[thread_position_in_grid]]){
 v2 s=1/v2(O.get_width(),O.get_height()),p=(v2(i)+.5)*s;v3 c=0;float w=0;
 for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){v3 a=min(I.sample(sm,p+v2(x,y)*s*.75).xyz,40.);float k=(2-abs(x))*(2-abs(y))/(1+.15*max(a.x,max(a.y,a.z)));c+=a*k;w+=k;}
 O.write(v4(c/w,1),i);}
kernel void up(texture2d<float> I[[texture(0)]],texture2d<float> L[[texture(1)]],texture2d<float,access::write> O[[texture(2)]],uint2 i[[thread_position_in_grid]]){
 v2 s=1/v2(O.get_width(),O.get_height()),p=(v2(i)+.5)*s;v3 c=0;
 for(int y=-1;y<2;y++)for(int x=-1;x<2;x++)c+=L.sample(sm,p+v2(x,y)*s*2.).xyz*((2-abs(x))*(2-abs(y))/16.);
 O.write(v4(I.read(i).xyz*.45+c*.85,1),i);}
v3 aces(v3 c){c=v3(dot(c,v3(.59719,.35458,.04823)),dot(c,v3(.076,.90834,.01566)),dot(c,v3(.0284,.13383,.83777)));
 c=(c*(c+.0245786)-.000090537)/(c*(.983729*c+.432951)+.238081);
 return saturate(v3(dot(c,v3(1.60475,-.53108,-.07367)),dot(c,v3(-.10208,1.10813,-.00605)),dot(c,v3(-.00327,-.07276,1.07602))));}
kernel void fin(texture2d<float> I[[texture(0)]],texture2d<float> B[[texture(1)]],texture2d<float> W[[texture(2)]],texture2d<float> L[[texture(3)]],texture2d<float,access::write> O[[texture(4)]],UA[[buffer(0)]],uint2 i[[thread_position_in_grid]]){
 v2 q=(v2(i)+.5)/u.r.zw,d=q-.5;float r=dot(d*asp(u),d*asp(u));
 // impact shockwave bends the picture
 float x=u.k.z,sw=x<0?0:exp(-pow((sqrt(r)-x*4.5)*9.,2.))*.05*step(x,.4);v2 e=normalize(d+1e-5);q-=e*sw;
 v2 ca=d*(r*.0022+.0003+sw*.25+KICK*.0008);
 v3 c=v3(I.sample(sm,q+ca).x,I.sample(sm,q).y,I.sample(sm,q-ca).z);
 v3 b=B.sample(sm,q).xyz;v3 an=0;for(int k=-6;k<7;k++)an+=W.sample(sm,q+v2(k*.022,0)).xyz*exp(-k*k*.07);
 c=mix(c,b,.13)+an*.006*(u.c[1].xyz*.6+.4);
 c*=(1-.55*r)*(1.05+.12*KICK)*u.k.y;
 v3 o=aces(c*1.35);
 // real highlights on EDR displays
 float l=max(c.x,max(c.y,c.z));o*=1+(u.k.w-1)*smoothstep(1.2,7.,l);
 float n=ign(v2(i),u.k.x)-.5;o+=n*(.004+.018*sqrt(max(o,0.))*.35);
 // genome caption
 v2 s=v2(L.get_width(),L.get_height())*u.r.w/1620.,lp=(v2(i)-v2(u.r.w*.05,u.r.w*.95-s.y))/s;
 if(all(lp>0)&&all(lp<1)&&u.g[5].x>0){float m=L.sample(sm,lp).x;float ty=u.g[5].y*1.3-lp.x*.55-lp.y*.45;float w=smoothstep(0.,.02,ty);
  o=mix(o,v3(.92,.96,1),m*w*u.g[5].x*.8)+m*exp(-ty*ty*900.)*u.c[1].xyz*u.g[5].x;}
 O.write(v4(max(o,0.)*u.g[5].z,1),i);}
