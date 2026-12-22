v4 scene(UA,v3 ro,v3 rd,v2 uv,float j,texture2d<float> H){return v4(neb(u,rd)*.35+stars(rd)*.5,900);}
kernel void P(device v4*b[[buffer(1)]],device atomic_uint*a[[buffer(2)]],UA[[buffer(0)]],uint i[[thread_position_in_grid]]){
 v3 h=h3(i+uint(u.k.x)*7919u);v4 w=b[i];v3 p=w.xyz;
 if(u.t.y<.1||h.x<.0015||!(dot(p,p)<400.))p=(h3(i*31u+uint(u.k.x))-.5)*2.;
 v3 o=p;
 for(int k=0;k<SUB;k++){v3 q=p;STEP}
 b[i]=v4(p,0);
 v3 x=(p-u.g[2].xyz)*u.g[2].w;float sp=length(p-o)*u.g[3].x;
 float z;v3 d=x-u.cp.xyz;z=dot(d,u.cz.xyz);if(z<.15)return;
 v3 g=h3(i);
 // thin-lens bokeh: every particle lands somewhere on its circle of confusion
 float coc=abs(z-u.g[3].y)*u.g[3].z/z;float an=h.y*6.2832,rr=sqrt(h.z)*coc;
 v2 s=prj(u,x,z)+rr*v2(cos(an),sin(an));
 v2 q=(s*v2(1,-1)*u.r.w+u.r.zw)*.5;
 if(q.x<0||q.y<0||q.x>=u.r.z||q.y>=u.r.w)return;
 v3 c=pal(u,sp*.9+length(p)*.12+g.x*.08)+.02;c=mix(c,u.c[1].xyz*2,step(.985,g.y)*(.6+2*LEAD));
 float ring=exp(-abs(length(x)-fract(BEAT*.5)*3.2)*9.)*2.5;
 c*=u.g[3].w*(1+ring)/(z*z)*(.8+.5*KICK);
 uint n=(uint(q.y)*uint(u.r.z)+uint(q.x))*3;uint3 e=uint3(c*4096.+h.x);
 atomic_fetch_add_explicit(a+n,e.x,memory_order_relaxed);atomic_fetch_add_explicit(a+n+1,e.y,memory_order_relaxed);atomic_fetch_add_explicit(a+n+2,e.z,memory_order_relaxed);}
