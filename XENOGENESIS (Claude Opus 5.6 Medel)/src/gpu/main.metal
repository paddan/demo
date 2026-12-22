kernel void K(texture2d<float,access::write> O[[texture(0)]],texture2d<float> H[[texture(2)]],UA[[buffer(0)]],uint2 i[[thread_position_in_grid]]){
 v2 q=v2(i)+.5+u.j.xy;v2 uv=(2*q-u.r.xy)/u.r.y*v2(1,-1);
 v3 rd=normalize(uv.x*u.cx.xyz+uv.y*u.cy.xyz+u.cz.w*u.cz.xyz);
 v4 c=scene(u,u.cp.xyz,rd,uv,ign(v2(i),u.k.x),H);
 c.xyz*=u.c[1].w;c=select(c,v4(0,0,0,900),isnan(c)||isinf(c));
 O.write(v4(clamp(c.xyz,0.,60.),clamp(c.w,.01,900.)),i);}
