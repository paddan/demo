v4 scene(UA,v3 ro,v3 rd,v2 uv,float j,texture2d<float> H){
 v3 c=0;float z=.05+.25*j,s;
 for(int i=0;i<96;i++){v3 p=ro+rd*z;v3 q=p;
  WARP
  float d;SHAPE
  s=.005+abs(d)*u.g[1].x;
  c+=(pal(u,z*u.g[1].y+HUE)+u.c[3].xyz*.12)*exp(-z*.06)*smoothstep(.2,3.,z)*min(1/s,70.)*min(1.,s*30.);
  z+=s;if(z>32)break;}
 c*=.004*(.75+.7*KICK);c*=sqrt(c+.02)*1.3;c*=u.c[1].w;c/=(1+.75*max(c.x,max(c.y,c.z)))*u.c[1].w;c+=neb(u,rd)*.4;
 c+=u.c[1].xyz*u.orb.w*.012*scat(ro,rd,u.orb.xyz,z);
 return v4(c,min(z,30.)*.5);}
