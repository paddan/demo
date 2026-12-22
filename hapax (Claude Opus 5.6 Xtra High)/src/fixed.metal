constexpr sampler sl(filter::linear,address::clamp_to_edge);
float3 b13(texture2d<float>s,float2 u,float2 p){float3 c=0;c+=s.sample(sl,u).xyz*.125;
 for(int i=0;i<4;i++){float2 d=float2(i&1,i>>1)*2-1;c+=s.sample(sl,u+d*p).xyz*.125;c+=s.sample(sl,u+d*2*p).xyz*.03125;c+=s.sample(sl,u+(i<2?float2(d.x*2,0):float2(0,d.x*2))*p).xyz*.0625;}return c;}
kernel void dn(texture2d<float>s[[texture(0)]],texture2d<float,access::write>o[[texture(1)]],constant float4&k[[buffer(0)]],uint2 g[[thread_position_in_grid]]){
 float2 r=float2(o.get_width(),o.get_height()),u=(float2(g)+.5)/r;float3 c=b13(s,u,1/float2(s.get_width(),s.get_height()));
 if(k.x>.5){float l=max(c.x,max(c.y,c.z));c*=1/(1+l*.04);}o.write(float4(c,1),g);}
kernel void up(texture2d<float>s[[texture(0)]],texture2d<float,access::read_write>o[[texture(1)]],constant float4&k[[buffer(0)]],uint2 g[[thread_position_in_grid]]){
 float2 r=float2(o.get_width(),o.get_height()),u=(float2(g)+.5)/r,p=1.2/float2(s.get_width(),s.get_height());float3 c=0;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++)c+=s.sample(sl,u+float2(x,y)*p).xyz*(2-abs(x))*(2-abs(y))/16.;
 o.write(float4(mix(o.read(g).xyz,c,k.y),1),g);}
kernel void ex(texture2d<float>s[[texture(0)]],device float*e[[buffer(0)]],constant float4&k[[buffer(1)]]){
 float a=0,n=0,b=0,m=0;for(int i=0;i<288;i++){float2 u=(float2(i&15,(i>>4)%9)+.5)/float2(16,9);float w=1.2-length(u-.5),l=max(dot(s.sample(sl,u).xyz,float3(.2,.7,.1)),.0008);if(i<144){a+=w*log2(l);n+=w;}else{float q=exp(-l*5/n);b+=l*q;m+=q;}if(i==143)n=exp2(a/n);}
 a=n;b=b/m*.68;e[1]=k.x>.5?b:mix(e[1],b,k.y);a=max(a-b*.9,a*.12);float t=clamp(.175/pow(a,.68),.25,4.);e[0]=k.x>.5?t:mix(e[0],t,k.y);}
struct VO{float4 p[[position]];float3 c;float s[[point_size]];};
vertex VO pv(uint i[[vertex_id]],const device Pt*P[[buffer(1)]],constant U&u[[buffer(0)]],const device float*e[[buffer(2)]],texture2d<float>dp[[texture(0)]]){
 VO o;Pt q=P[i];float3 p=q.p.xyz-u.a.p.xyz;float z=dot(p,u.a.f.xyz);float2 s=float2(dot(p,u.a.r.xyz)/u.a.r.w,dot(p,u.a.u.xyz)/u.a.u.w)/max(z,.01);
 o.p=float4(s,.5,1);o.s=1;o.c=0;float tx=q.v.w>1.2,gv=q.v.w;
 if(z<.12||any(abs(s)>1.02)){o.p=float4(9,9,.5,1);return o;}
 float2 uv=s*float2(.5,-.5)+.5;float d=.02/max(dp.sample(sl,uv*u.o.zw).x,1e-5);float L=length(p);
 if(d<L-.02-.01*L&&tx<.5){o.p=float4(9,9,.5,1);return o;}
 float px=u.o.y,sz=px*.0016*(.6+q.p.w*.9)/z*(1+tx*.6)+px*.0022*abs(z-6)/z*(1-tx),S=clamp(sz,1.3,px*.014);
 float sp=length(q.v.xyz);float3 c=mix(u.wa.c[3].xyz,u.wa.c[7].xyz,sat(sp*.35+q.p.w*.4-.2));
 float I=u.q.y*gv*min(sz*sz/(S*S),4.)*2.2/(S*S+1)*7;
 if(tx>.5){c=mix(c,float3(1),.35);I=u.q.z*(1+u.m.y*.5)*.5;}
 else{c+=shells(q.p.xyz,u.na,u)*3;I*=exp(-L*u.wa.c[6].w*1.2)*smoothstep(u.w.z,u.w.z*.6,L)*smoothstep(.12,.7,z)*(.5+u.m.y*.8);}
 o.c=c*I;o.s=S;return o;}
fragment float4 pf(VO i[[stage_in]],float2 q[[point_coord]]){float r=length(q-.5)*2;return float4(i.c*smoothstep(1.,.35,r),1);}
vertex VO fv(uint i[[vertex_id]]){VO o;o.p=float4(i&1?3:-1,i&2?3:-1,0,1);o.s=1;o.c=0;return o;}
float3 tm(float3 x){float3x3 a=float3x3(float3(.842,.0423,.0424),float3(.0784,.878,.0784),float3(.0792,.0792,.879));x=a*x;x=clamp((log2(max(x,1e-8))+12.47393)/16.5,0.,1.);
 float3 x2=x*x,x4=x2*x2;x=15.5*x4*x2-40.14*x4*x+31.96*x4-6.868*x2*x+.4298*x2+.1191*x-.00232;
 float l=dot(x,float3(.2126,.7152,.0722));x=l+1.52*(pow(max(x,0.),float3(1.28))-l*.985);
 float3x3 b=float3x3(float3(1.1968,-.0528,-.0529),float3(-.098,1.1519,-.098),float3(-.099,-.0989,1.151));return pow(sat(b*x),float3(2.2));}
fragment float4 ff(VO i[[stage_in]],texture2d<float>s[[texture(0)]],texture2d<float>b[[texture(1)]],constant U&u[[buffer(0)]],const device float*e[[buffer(1)]]){
 float2 r=float2(s.get_width(),s.get_height()),q=i.p.xy/u.o.xy,z=q-.5;float a=dot(z,z);float2 ca=z*a*.012;
 float3 c=float3(s.sample(sl,q+ca).x,s.sample(sl,q).y,s.sample(sl,q-ca).z);
 float3 n=(s.sample(sl,q+float2(1,0)/r).xyz+s.sample(sl,q-float2(1,0)/r).xyz+s.sample(sl,q+float2(0,1)/r).xyz+s.sample(sl,q-float2(0,1)/r).xyz)*.25;c=max(c+(c-n)*.25,0.);
 float3 g=b.sample(sl,q).xyz;c=mix(c,g,.13)+max(g-.8/e[0],0.)*.12;float lu=dot(c,float3(.2,.7,.1))+1e-5;c*=(max(lu-e[1],0.)+.04*lu)/lu*e[0]*(1-a*.75);c*=u.q.x*(1+u.m.z*.10);
 c=tm(c);c=mix(c,c*c*(3-2*c),.55);float h=h31(float3(i.p.xy,fmod(u.m.x*61.,97.)))+h31(float3(i.p.yx,fmod(u.m.x*37.,89.)))-1;c=pow(c,float3(1/2.2))+h*.014;return float4(c,1);}
