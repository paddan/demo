#include <metal_stdlib>
using namespace metal;
typedef float2 V;
typedef float3 F;
typedef float4 Q;
struct Uniform{
    V res; float beat,level;
    float env,form,len,transition;
    Q x,y,z,stage;
};
struct Vertex{float4 pos [[position]]; V uv;};
vertex Vertex screen(uint id [[vertex_id]]){
    V q=V((id<<1)&2,id&2);
    return {Q(q*V(2,-2)+V(-1,1),0,1),q};
}
constant float pi=3.14159265, tau=6.2831853;
constant F ice=F(.06,.68,1.35),rose=F(1,.018,.25),gold=F(1,.32,.045);
float sq(float a){return a*a;}
float dot2(V v){return dot(v,v);}
float dot2(F v){return dot(v,v);}
float ss(float a,float b,float t){float x=saturate((t-a)/(b-a));return x*x*(3.-2.*x);}
V rot(V p,float a){return V(p.x*cos(a)-p.y*sin(a),p.x*sin(a)+p.y*cos(a));}
float hash(float n){return fract(sin(n)*4375.1);}
float hash(V v){
    F p=fract(v.xyx*F(.1031,.103,.0973));
    p+=dot(p,p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}
float noise(V p){
    V a=floor(p),u=fract(p);u=u*u*(3.-2.*u);
    return mix(mix(hash(a),hash(a+V(1,0)),u.x),mix(hash(a+V(0,1)),hash(a+1.),u.x),u.y);
}
float fbm(V p){
    float f=0.,w=.52;
    for(int i=0;i<6;i++){f+=w*noise(p);p=rot(p,.61)*2.09+13.17;w*=.51;}
    return f;
}
F stars(V p,float t){
    F c=0;
    for(int i=0;i<3;i++){
        V q=p*(31.+37.*i)+3.7*i;
        V a=floor(q);float h=hash(a);
        V d=fract(q)-.1-.8*fract(V(61.64,17.4)*h);
        float w=ss(.84,.998,h)*(.65+.35*sin(t*2.+h*267.));
        float r=dot2(d);
        c+=mix(F(.35,.68,1.),F(1,.56,.27),fract(h*37.))*w*(.0012/(r+.00032)+.03*exp(-20.*r));
    }
    return c;
}
F cosmos(V p,float t){
    float n=fbm(p*3.+V(1.-t*.017,4.));
    float l=p.y-.22-.37*p.x+.73*(n-.48);
    float d=exp(-6.*abs(l));
    F col=F(.003,.004,.021)+F(.014,.019,.081)*n;
    col+=mix(F(.045,.21,.53),F(.47,.032,.24),ss(-.35,.55,p.x+l))*d*pow(n,2.4)*2.;
    col+=F(.35,.16,.28)*sq(d)*ss(.52,.9,n);
    return col+stars(p,t);
}
float box(V p,V r){V q=abs(p)-r;return max(q.x,q.y);}
float cut(V p,V r,float b){return max(box(p,r),dot(abs(p)-r,V(1))+b)*.82;}
float line(V p,V a,V b){V v=b-a;return length(p-a-v*saturate(dot(p-a,v)/dot2(v)));}
constexpr sampler smp(coord::normalized,address::clamp_to_edge,filter::linear);
typedef texture2d<float> Tex;
F tap(Tex x,V p){return x.sample(smp,p).rgb;}
fragment Q shrink(Vertex in [[stage_in]],constant Uniform &a [[buffer(0)]],Tex x [[texture(0)]]){
    V v=in.uv;
    V d=.64/V(x.get_width(),x.get_height());
    F c=.25*(tap(x,v+d)+tap(x,v-d)+tap(x,v+V(d.x,-d.y))+tap(x,v+V(-d.x,d.y)));
    if(a.level==1.)c*=ss(.08,.88,max(c.r,max(c.b,c.g)));
    return Q(c,1);
}
fragment Q grow(Vertex in [[stage_in]],Tex x [[texture(0)]],Tex y [[texture(1)]]){
    V v=in.uv,d=.59/V(y.get_width(),y.get_height());
    F c=.25*(tap(y,v+d)+tap(y,v-d)+tap(y,v+V(d.x,-d.y))+tap(y,v+V(-d.x,d.y)));
    return Q(tap(x,v)+.94*c,1.);
}
#define U constant Uniform&
constant F inks[]={
    F(.015,.66,1.3),F(1.3,.085,.023),F(.23,.095,1.23),F(1.27,.53,.065),
    F(.012,1.,.51),F(.014,.22,1.29),F(1.14,.017,.19),F(.01,.63,.79),
    F(.75,.053,1.04),F(.09,.24,1.25),F(.018,.85,.77),F(.72,.15,.033)};
constant F sparks[]={
    F(1.16,.007,.16),F(.036,.58,1.),F(1.,.22,.024),F(.49,.04,.91),
    F(.44,.082,1.),F(.99,.026,.55),F(1.4,.51,.051),F(.91,.34,.031),
    F(.01,.98,.85),F(.03,1.,.74),F(.98,.081,.21),F(.09,.56,.97)};
F ink(U a){return inks[int(a.x.x*12.)];}
F fire(U a){return sparks[int(a.x.x*12.)];}
float tick(U a){return exp(-5.4*fract(a.beat));}
float age(U a){return a.beat/a.len;}
float timeOf(U a){return a.beat*.46875+22.*a.x.z;}
F lift(F x,float y){return x*mix(.96,1.26,y);}
float poly(V p,float n,float spin){
    float angle=atan2(p.y,p.x)+spin;
    return length(p)*cos((fract(angle*n/tau+.5)-.5)*tau/n);
}
F flare(V d,F col){
    float f=.00045/(.0012+abs(d.y))*exp(-3.2*abs(d.x));
    return col*(f+.00055/(.00018+dot2(d))+.08*exp(-abs(d.y)*88.-abs(d.x)*2.));
}
// The cold sun and its dust belts, seen again in broken water.
F horizon(V p,U a){
    float t=timeOf(a);
    bool opening=a.form>11.;
    F cold=opening?F(.028,.25,1.):ink(a),hot=opening?F(1.2,.115,.014):fire(a);
    float tilt=opening?.31+.021*sin(t*.4):a.y.z*1.68-.84;
    float sea=-.208+.038*sin(.44*t);
    float y=p.y-sea,wave=0.;
    V v=p;
    if(y<0.){
        float z=1./(.032-y);
        V w=V(p.x*z,z)*V(2.4,6.)+V(t*.36,-t*1.3);
        wave=noise(w)+.48*noise(3.*w+t)+.22*noise(w*8.)-.82;
        v.x+=wave*(.032-.17*y);
        v.y=sea-y+wave*(.042-.22*y);
    }
    V center=opening?V(.023*cos(t*.27),.083):V((a.z.w-.5)*.8,.128+.102*sin(.36*t));
    float size=opening?.291+.043*age(a):.18+.23*a.y.w;
    V q=(v-center)/size;
    V e=rot(q,-tilt);
    float r=length(q),x=length(e*V(1.,5.3+.88*cos(.5*t)));
    float f=fbm(v*2.7+V(.039*t,17.*a.x.w));
    F c=F(.001,.003,.012)+stars(v+.006*t,t)*.58;
    c+=mix(cold,hot,ss(-.42,.66,v.x))*.73*pow(f,4.)*ss(1.6,.01,abs(e.y));
    float glint=length(q-V(.58,.814));
    float w=exp(-abs(r-1.)*7.);
    c+=mix(cold,hot,ss(-.6,.66,q.x))*(w*.34+.027/(.05+abs(r-1.)));
    float streak=noise(V(atan2(q.y,q.x)*52.+t,r*5.-t));
    c+=hot*(.06+.4*streak)*exp(-3.1*glint);
    if(r<1.){
        float z=sqrt(saturate(1.-r*r));
        F n=F(q,z);
        float terrain=fbm(V(e.x+z-t*.062,3.*e.y)*4.);
        float night=pow(saturate(dot(n,normalize(F(.74,.82,-.58)))),3.);
        c=F(.001,.002,.009)+hot*night*(.23+1.6*terrain);
        c+=cold*exp(-7.*z)*(.51+terrain);
        c+=cold*.047*terrain;
    }
    c+=(cold*.47+hot*(.29+1.38*exp(-glint*3.)))*exp(-245.*abs(1.-r));
    if((r>=1.||e.y<0.)&&x<2.8&&x>1.13){
        float grooves=.12+noise(V(x*71.,t*.035))*.62+.33*sin(x*137.);
        float belt=ss(1.18,1.32,x)*ss(2.7,1.51,x)*(1.-ss(.064,.047,abs(x-1.65)));
        c+=mix(cold,hot,ss(-.6,.84,e.x))*(belt*grooves+.52*exp(-144.*abs(x-1.78))+.86*exp(-210.*abs(x-1.15)));
    }
    c+=flare((v-center)-V(.58,.814)*size,hot*1.24);
    c+=cold*.22*exp(-12.*abs(v.y-sea));
    float peaks=fbm(V(v.x*6.+t*.026,16.+a.z.y*2.))*(.063+.14*abs(v.x));
    if(v.y-sea<peaks)c*=.066+.21*peaks;
    c+=hot*(.18+.43*f)*exp(-140.*abs(y));
    if(y<0.)c=c*(.48+.38*wave)+cold*.061*pow(saturate(wave+.48),4.);
    return c;
}
float titleD(V p){
    p.x-=p.y*.204;
    V q=p+V(1.754,0.);
    float d=max(abs(q.x)-(.364-.477*q.y),abs(q.y)-.5);
    d=max(d,min(q.y+.147,.115-abs(q.x)-.46*q.y));
    d=max(d,min(-q.y-.32,.208-abs(q.x)-.43*(q.y+.32)));
    q=p+V(.55,0.);
    d=min(d,min(box(q+V(.36,0),V(.135,.5)),min(box(V(q.x,abs(q.y)-.381),V(.495,.119)),box(q+V(.04,0),V(.455,.092)))));
    q=p-V(.623,0.);
    d=min(d,max(cut(q,V(.548,.5),.207),-cut(q,V(.25,.253),.091)));
    q=p-V(1.864,0.);
    d=min(d,min(box(V(abs(q.x)-.41,q.y),V(.144,.5)),max(abs(q.x+.86*q.y)-.19,box(q,V(.465,.5)))));
    return d;
}
F title(V p,U a,F bg){
    float b=a.beat;
    float open=ss(.52,3.8,b),end=ss(13.,16.,b);
    if(open==0.||end==1.)return bg;
    V q=(p+V(0.,.049))/(.195+.072*(1.-open)-.0011*b);
    float sl=hash(floor(q.y*50.)+13.);
    q.x+=sign(sl-.5)*sl*(sq(1.-open)+end*end)*2.6;
    float d=titleD(q),y=q.y;
    float back=titleD(q+V(.037,.069));
    float v=.018*sin(q.x*1.93-b*.67);
    float h=y+v;
    F c=mix(F(.006,.008,.035),F(.65,1.18,1.6),ss(.008,.44,h));
    c+=F(1.,1.16,1.44)*exp(-18.*abs(.41-h));
    c=mix(c,mix(F(.076,.003,.027),F(1.93,.17,.031),ss(-.46,.036,h)),ss(.038,.019,h));
    c+=F(2.1,1.6,.66)*exp(-44.*abs(h-.023));
    c*=1.-.48*ss(-.03,-.47,h)*ss(.72,.95,fract(y*27.));
    float l=exp(-7.*sq(q.x-q.y*.75+4.4-.724*b));
    c+=l*1.48;
    c+=F(.84,.9,1.)*ss(.02,.002,abs(d+.024));
    c+=F(.09,.27,.68)*exp(-22.*abs(d+.063));
    F col=mix(bg,F(.006,.004,.021),ss(.054,.028,min(d,back)));
    col+=rose*.78*ss(.018,.002,abs(back));
    col+=F(.32,.68,.96)*ss(.019,.006,abs(d-.02));
    col=mix(col,c,ss(.007,-.005,d));
    float blade=abs(q.x-.2*y);
    for(int j=0;j<3;j++){
        float f=max(abs(y-.084+.155*j)-.035,max(2.57-blade,blade-(3.04+.27*j)));
        col+=mix(F(1,.32,.035),rose,float(j)*.5)*1.32*ss(.009,-.01,f);
    }
    col+=flare((q-V(-2.6+.58*b,.506))*.33,F(.2,.62,1.24))*.44*ss(9.7,7.,b);
    return mix(bg,col,open*(1.-end));
}
// Star atlas. Every point is generated on the GPU, with bounded local time.
struct Spark {float4 position [[position]];float size [[point_size]];F color;};
float rnd(uint i){
    i^=i>>16;i*=0x7feb352du;i^=i>>15;i*=0x846ca68bu;i^=i>>16;
    return float(i>>8)*0x1p-24;
}
F orient(F p,float t,U a){
    p.xz=rot(p.xz,t*(.27+.23*a.z.z));
    p.yz=rot(p.yz,.54*sin(t*.57+a.z.x*6.)+.14);
    p.xy=rot(p.xy,.33*cos(t*.37)+.19*(a.x.y-.5));
    return p;
}
vertex Spark spark(uint id [[vertex_id]],U a [[buffer(0)]]){
    float k=rnd(id+17),j=rnd(id+580001),l=rnd(id+3141001),h=rnd(id+600002);
    float t=timeOf(a),pulse=tick(a);
    float az=k*tau;
    float s=1.,f=.7,bright=.36,dof=.0;
    float cam=3.36+.56*sin(t*.53)+.43*a.x.y-.07*pulse;
    F q=0;
    if(a.form==0.){
        float arms=2.+floor(4.*a.x.y);
        float u=sqrt(j);
        float ang=t*.32+floor(k*arms)*tau/arms+u*(8.+7.*a.y.z)+sq(l)*2.1;
        float r=.038+u*1.98;
        q=F(cos(ang)*r,(h-.5)*(.11+(.41+.24*sin(u*13.+t))*l*l),sin(ang)*r);
        q.y+=.17*cos(ang*2.+t)*u;
        q.yz=rot(q.yz,.48+.41*sin(t*.31));
        q.xy=rot(q.xy,.62*sin(t*.29));
        f=ss(.15,.83,u)+.21*sin(ang*2.);
        bright=.13+.63*pow(l,6.);
    }else if(a.form==1.){
        // Lace wings with a standing wave at each vein.
        float n=3.+floor(a.z.z*5.);
        float w=pi*k;
        float v=sin(w)*(.79+.32*cos(n*w+t*.61)+.14*sin(w*16.));
        float r=.17+.83*sqrt(j);
        float m=sin(22.*w+t*.7);
        float x=v*r;
        float flap=.27+.74*sin(t*(1.9+a.x.w));
        q=F(sign(h-.5)*x*cos(flap),cos(w)*1.25*r-.22*x,x*sin(flap)+.053*m+.023*l);
        q.xy=rot(q.xy,.37*sin(t*.48));
        q.xz=rot(q.xz,.56*sin(t*.45));
        f=.5+.46*cos(n*w+5.*j+t);
        bright=.056+.38*pow(abs(m),12.)+.64*ss(.92,.99,j);
    }else if(a.form==2.){
        float m=2.+floor(a.z.y*4.);
        float n=m+1.;
        float v=az*m+t*.48;
        float w=az*n+t*.83+j*.91;
        float radius=.91+.39*cos(w)+.07*cos(6.*w-t*1.7);
        q=F(radius*cos(v),radius*sin(v),.48*sin(w));
        q+=.14*F(cos(az*33.+t+j*2.),sin(az*33.+t+j*2.),l-.5)*sq(h);
        q=orient(q,t,a);bright=.143+.29*pow(h,6.);f=j;
    }else if(a.form==3.){
        float x=(k-.5)*4.6,z=(j-.5)*3.1;
        float v=sin(x*(3.+a.x.w*4.)-t*1.6+cos(z*2.+t));
        float y=.32*v+.32*cos(3.*z+.87*t+x*v)+.11*sin(z*7.+t);
        q=F(x,y,z);
        q.yz=rot(q.yz,.35+.23*sin(t*.27));
        q.xy=rot(q.xy,.39*cos(.33*t));
        f=v*.48+.5;bright=.11+.51*pow(abs(v),11.);
        q.y+=.065*h*h*l;
    }else if(a.form==4.){
        float y=2.*j-1.,x=sqrt(1.-y*y);
        float rings=5.+floor(9.*a.x.w);
        float v=sin(y*rings+az*3.+t*1.8);
        float r=.93+.21*v+.092*sin(az*7.+y*4.-t)+.19*h*h*h;
        q=orient(F(x*cos(az),y,x*sin(az))*r,t,a);
        f=.5+.47*v;bright=.107+.63*pow(abs(v),16.);
    }else if(a.form==5.){
        // A continuous family of 3D strange attractors.
        float A=1.36+.38*cos(t*.23),B=1.51+.39*a.z.x;
        q=F(k,j,l)*3.-1.5;
        for(int i=0;i<11;i++)q=sin(A*q.zxy+cos(B*q.yzx+F(.18*t,a.x.y*3.,.14*t)))+.54*cos(q*2.1);
        q=orient(q*.67,t,a);
        f=.46+.39*q.y;bright=.21;
    }else{
        float speed=.043+.073*a.z.w;
        float u=fract(l-t*speed);
        q=F(5.*(k-.5),3.12*(j-.5),u*4.4-2.95);
        q.xy=rot(q.xy,t*(a.y.w-.5)*.41+.36*u);
        cam=3.48;bright=ss(.0,.11,u)*ss(1.,.71,u)*(.02+.79*pow(h,6.));
        if(a.form==12.)bright*=.35;
        f=h;
    }
    if(a.form<6.){
        float open=ss(.0,.32,age(a));
        float scatter=(.16+.42*a.y.z)*(1.-open);
        q+=scatter*(F(l,h,j)-.5);
        q.xy=rot(q.xy,(a.stage.w-.5)*.49*sin(t*.73));
        if(a.stage.x==3.)cam+=.41-.96*sin(t*.63);
        if(a.stage.x==6.)cam-=.64*ss(.24,.74,age(a));
    }
    float z=max(.12,cam+q.z);
    V p=q.xy/z;
    if(a.form<6.){
        int mode=int(a.stage.x);
        if(mode==1){
            float signSide=id%2?1.:-1.;
            p=rot(p*.67,signSide*.34*sin(t))+
                V(signSide*(.34+.076*cos(t*.71)),signSide*.13*sin(.68*t));
            f=signSide>0.?f:1.-f;
        }else if(mode==2)p+=V(.29*cos(.41*t),.091*sin(.71*t));
        else if(mode==4){
            float phase=float(id%3)*tau/3.+t*.42;
            p=rot(p*.54,phase)+V(.394*cos(phase),.24*sin(phase));
            bright*=1.51;
        }else if(mode==5){
            p.xy=rot(p.xy,1.64*sin(.3*t+a.stage.w*tau));
            p*=1.+.21*sin(.72*t);
        }else if(mode==7){
            float w=sin(8.*p.y+2.*t);
            p.x+=.12*w*sin(.42*t);
            p.y+=.076*cos(p.x*7.+t*.62);
        }
    }
    dof=ss(2.1,.56,z);
    s=(a.res.y/1040.)*(1.41+1.8*pow(l,12.)+dof*6.);
    F hue=mix(ink(a),fire(a),saturate(f));
    if(a.form==12.)hue=mix(ice,gold,h);
    if(a.form<6.)bright*=2.68;
    bright*=.85+.22*sin(t*4.2+l*411.)+.17*pulse;
    float size=max(1.5,s);
    return {Q(p*V(2.*a.res.y/a.res.x,2.),0.,1.),size,hue*bright*sq(s/size)*(.84-.68*dof)};
}
fragment Q dust(Spark in [[stage_in]],V point [[point_coord]]){
    V q=point*2.-1.;
    return Q(in.color*sq(saturate(1.-dot2(q))),0.);
}
F space(V p,U a){
    float t=timeOf(a);
    V u=rot(p,a.x.y*4.+.033*t);
    float n=fbm(u*3.1+V(.041*t,14.*a.y.x));
    float l=u.y+.18*sin(5.*u.x+t*.19)+.93*(n-.48);
    float v=fbm(V(u.x*4.+n+t*.041,l*5.1));
    float g=exp(-4.3*abs(l));
    F hue=mix(ink(a),fire(a),ss(-.43,.34,u.x+.6*v-.29));
    F c=hue*g*(.36*pow(n,2.)+.54*pow(v,3.8));
    c*=.14+.91*ss(.24,.62,n);
    c+=hue*pow(v,4.)*ss(.16,.71,l)*.28;
    c+=F(.35,.47,.74)*pow(v,6.)*g;
    c+=stars(u*.94,t)*(.34+.68*n);
    return c+F(.002,.003,.009);
}
F metropolis(V p,U a){
    float t=timeOf(a);
    float z=t*(5.+a.y.z*7.);
    p=rot(p,.108*sin(t*.71));
    float level=.057+.081*sin(.73*t);
    p.y-=level;
    float h=abs(p.y);
    float fog=fbm(V(p.x*3.,h*6.)+a.z.x*19.);
    F glow=mix(fire(a),ink(a),ss(-.4,.4,p.x));
    F c=glow*(.59*fog+.14)*exp(-h*7.)+stars(p,t)*.54;
    float road=.99+1.36*a.z.w;
    if(p.y<0.){
        float depth=1./h;
        float x=p.x*depth;
        float ray=abs(abs(x)-road);
        c=F(.004,.006,.02)+glow*.21*exp(-abs(p.y)*6.);
        c+=ink(a)*(.13/(.042+ray)+.6*ss(.035,.01,abs(ray-.25)));
        c+=fire(a)*ss(.04,.009,abs(x))*step(.46,fract((depth+z)/3.));
        c+=glow*ss(.025,.002,abs(fract((depth+z)*.21)-.5))*.19;
        c+=glow*pow(noise(V(x*2.,(depth+z)*6.)),3.)*.25;
    }
    // Perspective slices of towers, windows, roof beacons and crossing bridges.
    for(int i=29;i>0;i--){
        float k=floor(z*.5)+i,d=2.*k-z;
        V q=V(abs(p.x)*d,p.y*d+1.);
        if(q.y<0.)continue;
        float u=q.x-road-.39;
        float lane=floor(u/1.49);
        float id=hash(V(k,lane+sign(p.x)*19.));
        if(u<0.||id<.14)continue;
        float tower=.7+pow(id,2.)*(5.2+5.9*a.y.x);
        float x=fract(u/1.49);
        if(q.y>tower||x<.045||x>.95)continue;
        F hue=mix(ink(a),fire(a),fract(id*7.));
        float w=ss(.08,.0,abs(x-.064));
        float neon=ss(.033,.002,abs(tower-q.y));
        V win=V(x*9.,q.y*5.1);
        float lights=step(.51,hash(floor(win)+k))*step(.38,fract(win.y))*step(.27,fract(win.x));
        F steel=(.005+.032*x)*hue+F(.001,.002,.006);
        steel+=hue*(lights*.49*id+neon*1.63+.57*w);
        steel+=hue*ss(.021,.004,abs(x-.89))*step(.5,id)*1.5;
        c=mix(steel,c,ss(3.,68.,d)*.84);
    }
    return c;
}
F crystal(V p,U a){
    float t=timeOf(a),r=length(p);
    float m=3.+floor(a.z.x*7.);
    float ang=atan2(p.y,p.x)+t*.13;
    ang=abs(fract(ang*m/tau+.5)-.5)*tau/m;
    V q=V(cos(ang),sin(ang))*r;
    F c=F(.003,.004,.014);
    for(int i=0;i<6;i++){
        q=rot(abs(q)-V(.23+.12*sin(t*.39+a.z.y),.105+.052*cos(t*.7)),.48+a.x.z*2.+t*.097)*1.49;
        float d=abs(length(q)-.27-.13*sin(t*.66+float(i)));
        float e=abs(poly(q,4.+floor(a.x.w*4.),t*.17)-.18);
        float l=exp(-25.*d)+exp(-47.*e);
        F hue=mix(fire(a),ink(a),.5+.5*cos(i*1.33+t*.56));
        c+=hue*(.009/(.031+e)+.042*l+ss(.012,.001,d)*.33)/(1.+.55*i);
    }
    return c*ss(.02,.71,r)+.092*stars(p,t);
}
F field(V p,U a){
    float t=timeOf(a),z=t*(3.23+a.z.x*3.);
    p=rot(p,.086*sin(.53*t));
    float rise=.66+.24*sin(t*.42);
    F c=space(p,a)*.41;
    F hue=mix(ink(a),fire(a),ss(-.3,.3,p.x));
    c+=hue*.41*exp(-11.*abs(p.y+.09));
    float d=.11;
    for(int i=0;i<78;i++){
        V q=V(p.x*d,d+z);
        float w=sin(q.x*(.7+a.x.w)+sin(q.y*.65)+t*.5)+.73*sin(q.y*.91+q.x*.44);
        float y=p.y*d+rise+.12*d-w*(.21+.45*ss(1.,6.,abs(q.x)));
        if(y<.006){
            V cell=abs(fract(q*2.7)-.5);
            float e=min(cell.x,cell.y);
            float grid=ss(.024+d*.0016,0.,e);
            F col=mix(ink(a),fire(a),.5+.41*w)*(.015+grid*.98);
            col+=hue*(.043+.078*exp(-abs(w)*2.1));
            c=mix(col,c,ss(1.,16.,d));break;
        }
        d+=max(.009,y*.48);if(d>17.)break;
    }
    return c;
}
F aurora(V p,U a){
    float t=timeOf(a);
    float h=p.y+.284;
    V q=V(p.x,abs(h));
    if(h<0.){
        V uv=V(q.x,1.)/(.03-h);
        q+=.052*(noise(uv*V(2.,11.)+t)-.5)*V(.61,1.);
    }
    F c=F(.002,.006,.023)+stars(q+t*.003,t)*.66;
    for(int i=0;i<30;i++){
        float z=float(i)/30.;
        float u=q.x*(1.71+z*2.)+.12*t+1.8*z;
        float edge=.42+.25*sin(2.26*u+a.x.y*6.)+.17*cos(u*3.7+.26*t)+.18*z;
        float delta=q.y-edge;
        float w=noise(V(u*49.+z*37.,z*8.+t*.31));
        c+=mix(ink(a),fire(a),ss(.022,.23,delta))
          *ss(-.025,.022,delta)*exp(-10.*max(0.,delta))*(.017+.083*w);
    }
    float mountain=fbm(V(q.x*4.+t*.019,a.x.w*11.))*(.12+.19*abs(q.x));
    c+=fire(a)*.12*exp(-q.y*15.);
    if(q.y<mountain)c*=.08;
    return h<0.?c*.56:c;
}
F lattice(V p,U a){
    float t=timeOf(a),z=t*(3.+a.z.y*6.);
    p=rot(p,.7*sin(.39*t)+.17*t);
    F c=space(p,a)*.54;
    float sides=3.+floor(5.*a.y.w);
    for(int j=25;j>0;j--){
        float k=floor(z)+j,d=k-z;
        V v=p*d*.83-V(sin(k*.19)-sin(z*.19),cos(k*.146)-cos(z*.146));
        float turn=k*(.076+a.x.w*.12)+.49*sin(k*.24+.81*t);
        float f=poly(v,sides,turn);
        float rad=2.74+.61*sin(k*.49+.89*t);
        float u=abs(fract((atan2(v.y,v.x)+turn)*sides/tau+.5)-.5);
        float s=abs(f-rad);
        float fade=exp(-.094*d)*ss(.17,1.3,d);
        F hue=mix(ink(a),fire(a),.5+.5*sin(k*.63+t*.71));
        float v1=step(.17,u)*ss(.064,.021,s);
        float v2=ss(.31,.24,s)*ss(.031,.018,abs(u-.29));
        float dim=ss(.6,.46,s)*ss(.05,.21,u);
        c=mix(c,F(.003,.004,.017)+hue*(.026+.034*cos(s*22.)),dim*.96);
        c+=hue*fade*(v1+v2*1.73+.042/(.1+s)+ss(.026,.01,abs(s-.42))*.51);
    }
    return c;
}
F plasma(V p,U a){
    float t=timeOf(a);
    V u=p*(1.3+a.z.z);
    for(int i=1;i<7;i++){
        float h=float(i);
        u+=.26*sin(u.yx*(1.72+h)+V(.64,-.39)*t+V(12.*a.x.w,h*1.42))/h;
        u=rot(u,.29+.17*cos(t*.19));
    }
    float w=u.y+.37*u.x;
    float k=abs(fract(w*2.+t*.13)-.5);
    float f=.5+.5*sin(w*15.+t*.81);
    F c=mix(ink(a),fire(a),ss(-.6,.6,u.x-.32*w));
    c*=.006+.14*pow(f,4.)+.39*exp(-81.*k)+.061*pow(.5+.5*cos(w*129.),6.);
    c+=F(.25,.42,.71)*pow(f,22.)*.64;
    return c*(.36+.84*ss(.08,.67,length(p)));
}
F hyper(V p,U a){
    float t=timeOf(a),r=max(.001,length(p));
    float alpha=atan2(p.y,p.x)/tau+.5;
    F c=space(rot(p,.18*t),a)*.31;
    for(int i=0;i<4;i++){
        float n=51.+41.*i;
        float ang=n*(alpha+.019*t+.027*sin(3.*r+a.x.w+t*.43));
        float h=hash(floor(ang)+i*17.);
        float d=abs(fract(ang)-.5);
        float z=fract(.25/r+t*(.81+.4*i)+h*21.);
        float beam=ss(.15,.026,d)*ss(.02,.29,z)*ss(.49,.29,z)*h;
        c+=mix(ink(a),fire(a),fract(h*58.))*(beam*1.42+.002/(.05+d));
    }
    return c*ss(.067,.37,r)+ink(a)*.11*exp(-9.*r);
}
F lens(V p,U a){
    float t=timeOf(a);
    float r=length(p),hole=.104+.054*sin(t*.47)+.051*a.x.y;
    V q=rot(p,a.y.z*3.+t*.16);
    float h=length(q*V(1.,3.2+1.5*sin(t*.41)));
    float e=abs(r-hole);
    V bend=q*(1.-hole*hole/max(.0001,r*r));
    F c=space(bend+.032*t,a)*.54;
    float arc=length(V(q.x,abs(q.y)*1.17-.058));
    float disk=min(h,arc*2.02);
    float ang=atan2(q.y,q.x);
    float k=fbm(V(sin(ang+t*.54)*3.+disk*4.,disk*5.));
    float lines=sin(disk*145.+k*8.-t*.72);
    F hue=mix(fire(a),ink(a),ss(.27,1.22,disk));
    c+=hue*(.066+.67*k*k+.12*lines)*exp(-2.87*abs(disk-.26));
    c+=hue*(.0028/(e+.0031)+1.2*exp(-e*489.));
    if(r<hole-.004)c*=.04;
    return c;
}
F boulevard(V p,U a){
    float t=timeOf(a);
    p=rot(p,.079*sin(.67*t));
    p.y+=.104+.022*sin(t);
    float y=abs(p.y);
    float x=p.x+.085*sin(t*.57);
    F c=space(p,a)*.43;
    float r=length(V(x,p.y-.137));
    float size=.196+.104*a.z.y;
    float u=fract(p.y*(27.+floor(22.*a.x.w))-.14*t);
    F hue=mix(ink(a),fire(a),ss(.31,.0,p.y));
    c+=hue*.36*exp(-14.*abs(r-size));
    c=mix(c,hue*1.32,ss(size+.002,size,r)*ss(.46,.51,u)*ss(-.05,.05,p.y));
    if(p.y<0.||p.y>.31+a.z.w*.19){
        float z=1./max(y,.002);
        V uv=V(x*z,z+t*5.);
        V cell=abs(fract(uv*V(1.,.51))-.5);
        float e=min(cell.x,cell.y);
        F col=mix(fire(a),ink(a),ss(1.,8.,abs(uv.x)));
        float w=ss(.04+z*.0011,0.,e);
        col*=.012+w*(.51+.31*sq(sin(z*.9+t)));
        c=mix(c,col,ss(.001,.061,y)*(p.y<0.?1.:.43));
    }
    return c+fire(a)*.47*exp(-y*36.);
}
F undersea(V p,U a){
    float t=timeOf(a),v=(p.x+.12*sin(t*.28))/(.96-p.y);
    float caustic=.58*noise(V(7.*v,t*.23))+.42*noise(V(23.*v,t*.19));
    F c=F(.001,.008,.019)+ink(a)*exp((p.y-.56)*3.1)*(.059+pow(caustic,3.)*1.62);
    c+=stars(p*.91-V(.006,.026)*t,t)*.29;
    for(int i=0;i<5;i++){
        float h=hash(float(i)+a.y.x*7.);
        float scale=.051+.12*h;
        V q=(p-V((float(i)-2.)*.364+.13*sin(t*.52+h*14.),-.76+1.61*fract(h+t*.023)))/scale;
        q=rot(q,.43*sin(t*.68+i));
        float w=sin(t*2.+i),r=length(q*V(1.+.13*w,1.46-.11*w));
        float edge=q.y+.13*(1.-sq(q.x))+.035*sin(q.x*14.+t*2.);
        F hue=mix(ink(a),fire(a),h);
        if(r<1.&&edge>0.)c+=hue*(.016+.039/(.066+abs(r-1.))+.38*exp(-29.*edge));
        if(q.y<0.&&q.y>-2.76){
            for(int j=0;j<7;j++){
                float x=(float(j)-3.)*.15+.18*sin(q.y*4.+j+t*2.)+.086*sin(q.y*7.+t+j);
                c+=hue*.002/(.019+abs(q.x-x))*ss(-2.76,-.28,q.y);
            }
        }
    }
    return c;
}
F landscape(V p,U a){
    int i=int(a.env);
    if(i==0)return horizon(p,a);
    if(i==1)return metropolis(p,a);
    if(i==2)return crystal(p,a);
    if(i==3)return space(p,a);
    if(i==4)return field(p,a);
    if(i==5)return aurora(p,a);
    if(i==6)return lattice(p,a);
    if(i==7)return plasma(p,a);
    if(i==8)return hyper(p,a);
    if(i==9)return lens(p,a);
    if(i==10)return boulevard(p,a);
    return undersea(p,a);
}

float smin(float a,float b,float w){
    float h=max(w-abs(a-b),0.);
    return min(a,b)-.25*h*h/w;
}
// The second distance component is a material coordinate or an emissive inlay.
V mapS(F p,U a){
    float t=timeOf(a),kick=tick(a);
    if(a.form==6.){
        float n=3.+2.*floor(3.*a.x.w);
        float an=atan2(p.y,p.x);
        V v=V(length(p.xy)-.98,p.z);
        float phi=an*n*.5+t*.72;
        V o=V(cos(phi),sin(phi))*(.36+.072*sin(t*.95));
        V q=dot(v,o)>0.?v-o:v+o;
        float rib=cos(atan2(q.y,q.x)*3.-an*(n+4.)+t*5.);
        float d=length(q)-.201-.023*rib-.028*kick;
        return V(d*mix(.27,.58,ss(.32,.92,length(p.xy))),rib);
    }
    if(a.form==7.){
        float d=length(p)-.42-.068*kick;
        for(int i=0;i<8;i++){
            float u=t*(.84+.27*sin(i*7.1))+i*2.4;
            F q=p-F(cos(u),sin(t*1.1+i*3.1),sin(u))*(.71+.36*cos(1.37*t+2.*i));
            float r=.29+.13*sin(u*1.64);
            d=smin(d,length(q)-r,.37+.19*a.y.x);
        }
        float l=sin(p.x*8.+t)*cos(p.y*8.-t)*sin(p.z*8.);
        return V((d+.041*l)*.76,cos(14.*length(p)+l+2.*t));
    }
    if(a.form==8.){
        float scale=1.,d=10.,mat=0.;
        p*=.91;
        for(int i=0;i<5;i++){
            p=abs(p);
            if(p.x<p.y)p.xy=p.yx;
            if(p.y<p.z)p.yz=p.zy;
            if(p.x<p.y)p.xy=p.yx;
            float b=(dot(p,F(1.))-.78)*.57735/scale;
            if(b<d){d=b;mat=i==3?1.:float(i)*.12;}
            p=2.48*p-F(2.07,1.04,.0);
            p.xz=rot(p.xz,.39+.41*sin(t*.71)+a.z.w*.64);
            scale*=2.48;
        }
        return V(d,mat);
    }
    if(a.form==9.){
        // A varying power bulb, iterated in spherical coordinates.
        F w=p;
        float m=4.+floor(a.z.x*6.),r=length(p),deriv=1.;
        float trap=1.;
        for(int i=0;i<6;i++){
            if(r>2.3)break;
            float theta=acos(clamp(w.z/max(.00001,r),-1.,1.))*m;
            float phi=m*atan2(w.y,w.x)+.78*sin(t*.67);
            float powr=pow(r,m-1.);
            deriv=m*powr*deriv+1.;
            w=powr*r*F(sin(theta)*cos(phi),sin(theta)*sin(phi),cos(theta))+p;
            trap=min(trap,abs(w.y));r=length(w);
        }
        return V(.41*log(max(.001,r))*r/deriv,1.-trap*2.);
    }
    if(a.form==10.){
        float d=length(p)-.28-.068*kick,mat=1.;
        for(int i=0;i<5;i++){
            F q=p;
            q.xz=rot(q.xz,t*.63+i*(1.+a.x.w));
            q.yz=rot(q.yz,t*(.46+.08*i)+i*.76);
            float r=.52+.228*i,ang=atan2(q.y,q.x);
            V v=V(length(q.xy)-r,q.z);
            float dist=length(v)-(.052+.016*sin(3.*ang+t));
            float dash=cos((11.+floor(a.y.w*23.))*ang+t*1.73);
            float armor=max(box(v,V(.086,.112)),.12*(cos(4.*ang+float(i))-.47));
            float h=min(dist,armor);
            if(h<d){d=h;mat=armor>dist?.99:dash;}
        }
        return V(d*.84,mat);
    }
    // A rotating crown with two sets of petals.
    float n=5.+floor(a.z.z*7.);
    float d=length(p)-.29,mat=1.;
    for(int i=0;i<2;i++){
        float f=float(i);
        float u=atan2(p.y,p.x)+pi*f/n;
        float an=(fract(u*n/tau+.5)-.5)*tau/n;
        F q=F(length(p.xy)*V(cos(an),sin(an)),p.z);
        q.x-=.33;
        q.xz=rot(q.xz,.43*cos(t*1.29)+.86*f-.38+.19*kick);
        q.x-=.54-.09*f;
        q.z+=q.x*q.x*.67;
        float vein=sin(q.x*29.+t*3.+q.y*7.);
        float e=(length(q*F(.26, .71+.31*a.y.x,1.63))-.167-.012*vein)*.47;
        if(e<d){d=e;mat=vein;}
    }
    return V(d,mat);
}
F studio(F r,U a){
    float t=timeOf(a);
    float h=r.y+.2*sin(3.*r.x+t);
    F hue=mix(ink(a),fire(a),ss(-.43,.46,r.x));
    F c=F(.003,.004,.013)+hue*(.086+.054*sin(17.*h));
    c+=hue*(1.39*exp(-9.*abs(h-.19))+.32*exp(-7.*abs(h+.64)));
    c+=F(1.4,1.56,1.72)*ss(.087,.023,abs(h-.56))*ss(.83,.43,abs(r.x));
    c+=ink(a)*2.12*ss(.032,.009,abs(h+.37));
    c+=fire(a)*1.7*ss(.093,.042,abs(r.x-.59))*ss(.74,.37,abs(h));
    c+=F(3.51,2.4,1.54)*pow(saturate(dot(r,normalize(F(-.69,.49,-.78)))),28.);
    return c;
}
F sculpture(V p,U a,F bg){
    float t=timeOf(a);
    float phase=.5-.5*cos(age(a)*tau);
    int mode=int(a.stage.x);
    float travel=mix(4.43,3.91,a.z.y)+.37*sin(t*.72)-.87*phase*sq(a.z.w);
    if(mode==1){
        float side=sign(p.x);
        p.x=abs(p.x)-.372;
        p.y-=.106*side*sin(t*.58);
        p=rot(p,side*.37*t)*1.32;
        travel+=.79;
    }else if(mode==2){
        p-=V(.28*cos(.41*t),.088*sin(.71*t));
        travel+=.25;
    }else if(mode==3)travel+=.41-1.48*phase;
    else if(mode==4){
        V ax=rot(p,.28*sin(t*.61));
        if(abs(ax.x)>.339){
            p=V(abs(ax.x)-.515,ax.y)*2.1;
            p=rot(p,t*.67);
        }else p=ax*1.13;
        travel+=1.36;
    }else if(mode==5)p=rot(p,1.17*sin(t*.32+a.stage.w*tau));
    else if(mode==6)travel-=1.4*ss(.31,.98,age(a));
    else if(mode==7){
        p=rot(p,(.74+.46*cos(t*.76))*sq(length(p))*3.);
        p*=1.+.1*sin(t*.83);
    }
    if(a.form==9.)travel*=.84;
    if(a.form==11.)travel+=.36;
    travel=max(2.04,travel);
    float dolly=1.-.026*tick(a);
    F ro=orient(F(.16*sin(t),.11*cos(t*1.3),-travel),t,a);
    F v=orient(normalize(F(p,.94*dolly)),t,a);
    float dist=max(.03,length(ro)-1.83);
    float glow=0.;V k=0.;F q;
    for(int i=0;i<103;i++){
        q=ro+v*dist;k=mapS(q,a);
        glow+=.00057/(.039+abs(k.x));
        if(k.x<.00048*dist||dist>6.36)break;
        dist+=k.x*.96;
    }
    F c=bg+fire(a)*.12*glow;
    if(k.x<.00062*dist&&dist<6.36){
        V e=V(.00067*dist,0.);
        F n=normalize(F(mapS(q+e.xyy,a).x,mapS(q+e.yxy,a).x,mapS(q+e.yyx,a).x)-k.x);
        F r=reflect(v,n);
        float fr=pow(saturate(1.+dot(n,v)),3.);
        F hue=mix(ink(a),fire(a),.5+.5*cos(t+q.x*2.+q.y*2.6));
        F l=normalize(F(.74,.63,-.43));
        float diffuse=saturate(dot(n,l));
        float ao=.21+.79*saturate(mapS(q+n*.093,a).x*15.);
        if(a.form==6.)ao=.59+.41*ao;
        float lit=ss(.951,.996,k.y);
        float glaze=a.z.x;
        if(a.form==9.||a.form==8.)glaze=.95;
        c=studio(r,a)*(.49+.76*fr)*(1.-glaze*.77);
        c+=mix(hue,F(.54,.65,.82),a.y.w)*(.051+diffuse*.74)*glaze;
        c+=hue*fr*(.42+.71*a.z.z)+F(.18,.21,.26)*pow(diffuse,28.);
        c*=ao;
        c+=hue*lit*(.64+.96*tick(a))*(a.form==9.?.27:1.);
        c+=ink(a)*.066*glow;
    }
    return c;
}

fragment Q world(Vertex in [[stage_in]],U a [[buffer(0)]]){
    V p=(in.uv-.5)*V(a.res.x/a.res.y,-1);
    V view=p;
    if(a.form<12.){
        float t=timeOf(a);
        float speed=.11+.34*a.stage.z;
        view=rot(p,(a.stage.w-.5)*.56*sin(speed*t));
        view*=.94+.14*cos(speed*t+a.stage.z*tau);
        view.x+=.136*sin(t*.38+a.stage.w*9.);
    }
    F c=landscape(view,a);
    if(a.form<12.)c*=mix(.18,.83,ss(.1,.59,length(p)));
    if(a.form>=6.&&a.form<12.)c=sculpture(p,a,c);
    if(a.form==12.)c=title(p,a,c);
    return Q(clamp(c,0.,20.),1.);
}
fragment Q splice(Vertex in [[stage_in]],U a [[buffer(0)]],Tex old [[texture(0)]],Tex next [[texture(1)]]){
    V p=in.uv-.5;
    float t=ss(0.,2.,a.beat),r=length(p);
    float n=fbm(p*5.+a.y.z*13.);
    int mode=int(a.stage.y);
    float f=mode==0?r*1.36:mode==1?.5+.68*p.x+.16*sin(8.*p.y):mode==2?abs(p.y)*1.8:.5+.25*sin(p.x*7.+p.y*4.+n)+.37*p.y;
    float u=1.52*t-.25-(saturate(f)*.83+n*.17);
    float edge=exp(-abs(u)*27.);
    float w=ss(-.127,.13,u);
    V a1=.5+p*(1.-.35*t*t),a2=.5+p*(1.+.42*sq(1.-t));
    F c=mix(tap(old,a1),tap(next,a2),w);
    c+=mix(fire(a),ink(a),t)*edge*.38*ss(.0,.12,t)*ss(1.,.88,t);
    return Q(c,1.);
}
fragment Q film(Vertex in [[stage_in]],U a [[buffer(0)]],Tex x [[texture(0)]],Tex y [[texture(1)]]){
    V p=in.uv-.5;float r=dot2(p);
    float b=a.beat;
    V uv=.5+p*(.994+.013*r);
    float jump=a.transition*sq(sin(pi*.5*b));
    V shift=p*(.00068+.003*r+jump*.012);
    F c=F(tap(x,uv+shift).r,tap(x,uv).g,tap(x,uv-shift).b);
    c+=.111*tap(y,uv);
    c*=1.08-.98*r;
    c=clamp((c*(2.51*c+.03))/(c*(2.43*c+.59)+.14),0.,1.);
    c=pow(c,F(.46));
    c*=.98+.02*sin(in.pos.y*pi);
    c+=.026*(hash(in.pos.xy+fract(b)*37.)-.5);
    if(a.form==12.)c*=ss(0.,.84,b);
    return Q(c,1.);
}
