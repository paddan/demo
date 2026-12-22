// AEON | music generated in the audio queue callback, 48 kHz stereo.
// Oscillator phases stay bounded. Only the transport counts absolute samples.
#define TAU 6.28318530718f
typedef struct {float l,r;} Pair;
static float sat(float x){return fminf(1,fmaxf(0,x));}
static float ramp(float a,float b,float x){float y=sat((x-a)/(b-a));return y*y*(3-2*y);}
static float wave(float p){return sinf(TAU*p);}
static float hz(float n){return 440*exp2f((n-69)*(1.f/12));}
static float osc(float *phase,float f){
    float p=*phase+f/48000;
    return *phase=p-floorf(p);
}
static float rnd(void){
    static uint32_t s=368904;
    s^=s<<13;s^=s>>17;s^=s<<5;
    return (float)(int32_t)s*(1.f/2147483648);
}
static float soft(float x){return x/sqrtf(1.f+x*x);}
static float low(float *y,float x,float t){return *y+=t*(x-*y);}
static void pan(Pair *p,float x,float pos){p->l+=x*(1-pos);p->r+=x*(1+pos);}
static Pair space(Pair in){
    // Crossed dotted echoes and a damped eight-line feedback network.
    static float dl[16875],dr[22500],room[8][5000],damp[8];
    static int il,ir,idx[8];
    static const int length[8]={1499,1789,2081,2503,2843,3319,3931,4591};
    float l=dl[il],r=dr[ir];
    dl[il]=in.l+.42f*r;dr[ir]=in.r+.41f*l;
    if(++il==16875)il=0;
    if(++ir==22500)ir=0;
    float a[8];
    for(int i=0;i<8;i++)a[i]=low(damp+i,room[i][idx[i]],.37f);
    Pair out={.38f*l+.19f*(a[1]+a[3]-a[5]+a[6]),.38f*r+.19f*(a[2]-a[4]+a[0]-a[7])};
    for(int n=1;n<8;n*=2)for(int j=0;j<8;j+=n+n)for(int k=j;k<j+n;k++){
        float x=a[k],y=a[k+n];a[k]=x+y;a[k+n]=x-y;
    }
    for(int i=0;i<8;i++){
        float send=(i&1?in.l+l*.49f:in.r+r*.49f)*(i&2?.48f:-.48f);
        room[i][idx[i]]=.303f*a[i]+send;
        if(++idx[i]==length[i])idx[i]=0;
    }
    return out;
}
// Bass, then five voices in open inversions. F# minor / A major.
static const int harmony[][6]={
    {30,49,54,57,61,68},{26,50,54,57,61,64},
    {33,49,52,57,59,64},{28,47,52,56,59,66},
    {25,49,52,56,59,64},{35,47,54,57,62,66},
    {28,47,52,57,59,64},{30,49,54,57,61,66}
};

// Harmonic routes. Each scene takes a fresh path with chord substitutions.
static const int routes[][8]={
    {0,1,2,3,5,0,1,6},{1,3,4,0,1,3,5,6},
    {0,5,1,4,0,2,3,6},{2,3,0,1,5,4,1,3},
    {5,3,7,2,1,5,6,3},{1,0,2,3,5,1,4,7},
    {0,4,1,6,0,3,5,3},{0,1,5,3,1,3,4,7}
};
static const int phrase[][8]={
    {2,3,5,3,2,1,3,4},{4,2,1,2,4,5,3,2},{1,3,4,5,3,2,1,3},
    {5,4,2,1,3,2,4,3},{2,2,3,5,4,5,3,1},{5,3,4,2,3,1,2,3}
};
static const uint16_t masks[]={0x1111,0x1141,0x0509,0x0911,0x4111,0x4101};
static const uint16_t riffs[]={0x2559,0x4551,0x9159,0x1445,0x4951,0x5555};
typedef struct {float phase[5][3],freq[5],tone[2],gain;} Pad;
typedef struct{
    int groove,phrase,route,melody,scale,voice,idx,step,bar;
    int kick,hat,clap;
    float energy,rate,tone,pulse,swirl,arps,bass,arp,lead,focus,pan;
    Shot shot;
} Music;
static void sequence(uint64_t sample,Music *m,Pad *pad){
    static Deck score;
    uint64_t step=sample/STEP;
    int i=m->step=step%16;
    int j=m->bar=(step/16)%2;
    if(!i){
        m->shot=at(&score,(double)(sample/BEAT));
        int opening=!m->shot.number;
        int bar=m->idx=m->shot.beat/4;
        uint64_t s=m->shot.id;
        m->phrase=next64(&s)%6;m->route=next64(&s)%8;
        m->melody=next64(&s)%6;m->groove=next64(&s)%6;
        m->voice=next64(&s)%4;
        m->scale=(int)(permute(session+sample/(BEAT*SPAN*3))%5)-2;
        m->tone=unit(&s);m->pulse=unit(&s);m->swirl=unit(&s);m->arps=unit(&s);
        m->energy=.73f+.27f*unit(&s);
        if(m->shot.env==5||m->shot.env==11||m->shot.env==3)m->energy*=.44f;
        if(m->shot.form==1)m->energy*=.36f;
        if(opening){m->route=0;m->groove=0;m->voice=2;m->energy=.63f;}
        if(m->energy<.52f)m->groove=5;
        int chord=routes[m->route][bar];
        if((bar&1)&&((next64(&s)>>(bar*3))&7)==0)chord=bar==3?6:5;
        m->rate=hz(harmony[chord][0]+m->scale);
        for(int k=0;k<5;k++)pad[j].freq[k]=hz(harmony[chord][k+1]+m->scale);
    }
    const float *notes=pad[j].freq;
    uint64_t u=permute(session+step);
    int idx=m->idx;
    m->kick=(masks[m->groove]>>i)&1;
    if(i==14&&idx%4==3)m->kick=1;
    m->clap=(i==4||i==12)&&(m->energy>.52f||i==12);
    m->hat=(i%2==0)||((u&7)<(m->energy*4));
    int offset=(i+(idx/2)*2)%8;
    int n=phrase[m->phrase][offset]-1;
    m->arp=notes[n]*((i==6&&idx%2)?4:2);
    m->pan=(float)((u>>8)&255)*.005f-.6375f;
    m->bass=m->rate*(i%4==3?2.f:1.f);
    if((i%4==1&&(u&1))||m->kick||((u&7)==3))m->bass=0;
    if((riffs[m->melody]>>i)&1){
        int degree=phrase[m->melody][(i/2+(idx%2)*3)%8]-1;
        if(!i)degree=(idx%4==3)?1:3;
        float oct=m->voice==1?1.f:2.f;
        if(!i||m->energy>.51f||i==6)m->lead=notes[degree]*oct;
    }
}
// Band-limited enough for the low register. Vocal formant peaks travel
// between adjacent harmonics without resetting their common phase.
static float vowel(float ph,float freq,float peak){
    float n=peak/freq,k=floorf(n),v=n-k;
    return (1-v)*wave(ph*k)+v*wave(ph*(k+1));
}
static uint64_t transport;
static void sound(float *out,int frames){
    static Music m;
    static float bp,bp2,bb1,bb2,ap,lf,lt,lp[3],lg,ltime,leadFilter[2];
    static float lpNoise,band1,band2,hatNoise,swell,fxPhase,fxPhase2,dc[2];
    static float ka,sd,ha,vp[2],breath,rattle,carrier,chime,energy;
    static Pad pad[2];
    for(int frame=0;frame<frames;frame++,transport++){
        uint64_t sample=transport;
        int intra=sample%STEP;
        if(!intra){
            m.lead=0;
            sequence(sample,&m,pad);
            if(m.kick)ka=0;
            if(m.clap||sample==0)sd=sample?.0f:1.f;
            if(m.hat)ha=0;
            if(m.lead>0){lt=m.lead;if(!lf)lf=lt;ltime=0;}
        }
        float t=(sample%(48000ULL*1000))/48000.f;
        int step=m.step,bar=m.bar;
        float st=intra*(1.f/STEP);
        float local=m.shot.beat+(step+st)*.25f;
        float remain=m.shot.len-local;
        float startup=m.shot.number?1.f:ramp(2,15,local);
        float drive=low(&energy,m.energy*startup,.00051f);
        float groove=drive*ramp(.04f,.69f,remain);
        float duck=1-.71f*groove*expf(-ka*15);
        Pair dry={0},wet={0};
        float sn=rnd(),hi=sn-low(&hatNoise,sn,.66f);
        float color=low(&band1,sn,.176f)-low(&band2,sn,.029f);

        // Detuned saw ensemble. Keep the previous harmony alive across the downbeat.
        for(int bank=0;bank<2;bank++){
            Pad *a=&pad[bank];Pair v={0};
            low(&a->gain,(bar&1)==bank?1:0,(bar&1)==bank?.00019f:.000086f);
            if(a->gain<.0001f)continue;
            for(int j=0;j<5;j++){
                float f=a->freq[j];
                float p=osc(&a->phase[j][0],f);
                float left=osc(&a->phase[j][1],f*.9964f+.19f);
                float right=osc(&a->phase[j][2],f*1.0043f-.12f);
                float center=.66f*wave(p)+.42f*(p-.5f);
                v.l+=center+left-.5f;v.r+=center+right-.5f;
            }
            float cutoff=.055f+.17f*drive*m.tone+.027f*wave(.126f*t);
            float gain=.060f*a->gain*duck;
            v.l=low(&a->tone[0],v.l,cutoff)*gain;v.r=low(&a->tone[1],v.r,cutoff)*gain;
            dry.l+=v.l;dry.r+=v.r;wet.l+=v.l*.7f;wet.r+=v.r*.7f;
        }
        if(m.bass>0){
            float a=osc(&bp,m.bass),p=osc(&bp2,m.bass*2.006f);
            float env=ramp(0,.034f,st)*ramp(1,.73f,st);
            float saw=(a*2-1)+(p-.5f)*.86f;
            float cut=.045f+.24f*expf(-st*5)*(.5f+.5f*drive);
            float filtered=low(&bb2,low(&bb1,saw,cut),cut);
            float bassline=soft(-.94f*wave(a)+.98f*filtered);
            pan(&dry,bassline*env*.42f*duck*drive,0);
        }

        float pa=osc(&ap,m.arp);
        float pluck=wave(pa+(.08f+.42f*m.swirl)*expf(-st*6)*wave(2.001f*pa));
        float ag=(.31f+.71f*m.arps)*(.64f+.31f*wave(.09f*t))*startup;
        float arp=pluck*ramp(0,.026f,st)*ramp(1,.83f,st)*expf(-st*(2.2f+3*m.tone))*ag*.14f;
        pan(&dry,arp,m.pan);pan(&wet,arp*1.35f,m.pan);
        // Detuned portamento lead, FM bells, flute or reed.
        ltime+=1.f/48000;
        float lead=low(&lf,lt,.0007f+.003f*m.tone)*(1+.0041f*wave(t*5.4f)*ramp(.02f,.27f,ltime));
        int solo=m.voice==0||m.voice==1;
        float la=osc(lp,lead),lb=osc(lp+1,lead*.995f),lc=osc(lp+2,lead*1.006f);
        float le=low(&lg,.71f+.26f*wave(.072f*t),.0014f);
        float bell=wave(la+.22f*wave(lb)*expf(-ltime*4))+.39f*wave(2*lc);
        float env=expf(-ltime*(solo?1.69f:2.08f));
        float core=(solo?.54f*bell:bell)*.124f*env;
        float wide=solo?.179f*(.36f+.64f*env):.011f*env;
        if(m.voice==3)core=env*.127f*wave(la+.29f*wave(2*lb));
        float left=low(leadFilter,core+(la+lb-1)*wide,.24f)*le;
        float right=low(leadFilter+1,core+(la+lc-1)*wide,.24f)*le;
        dry.l+=left;dry.r+=right;wet.l+=left;wet.r+=right;
        float base=low(&carrier,pad[bar].freq[0]*.5f,.00032f);
        if(base>67){
            float form=670+259*wave(t*.11f),whisper=.56f+.43f*wave(.17f*t);
            float gain=low(&breath,(.018f+.044f*(1-drive))*whisper,.0006f);
            for(int i=0;i<2;i++){
                float voice=osc(vp+i,base*(1+.004f*wave(.37f*t+.5f*i)));
                float chant=gain*(wave(voice)+.54f*vowel(voice,base,form)+.26f*vowel(voice,base,1270+form*.34f));
                pan(&dry,chant,i-.5f);pan(&wet,chant*1.26f,i-.5f);
            }
        }
        float k=ka;
        float kick=wave(49*k+2.3f*(1-expf(-k*52))+.28f*(1-expf(-k*410)));
        kick=soft(1.7f*kick)*expf(-k*10.8f)*ramp(.37f,.26f,k)+.18f*sn*expf(-k*340);
        pan(&dry,kick*.86f*groove,0);
        float clap=0;
        for(int i=0;i<3;i++){
            float s=sd-i*.0124f;
            if(s>=0)clap+=(.4f*sn+1.6f*color)*expf(-s*(i==2?13:185));
        }
        float snare=(.24f*clap+.19f*wave(178*sd+.71f*(1-expf(-sd*93)))*expf(-sd*23))*drive;
        pan(&dry,snare,.02f);pan(&wet,snare*.59f,-.05f);
        float hh=(.067f+.041f*(step%4==2))*expf(-ha*(step%4==2?26:95));
        pan(&dry,hi*hh*drive,(step&1)?.26f:-.28f);
        float roll=ramp(3.1f,.35f,remain)*ramp(0,.27f,remain);
        float fill=.119f*roll*expf(-st*7)*(sn+wave(st*(17+remain*2)));
        pan(&dry,fill,.4f*wave(t*2.7f));
        ka+=1.f/48000;sd+=1.f/48000;ha+=1.f/48000;
        // A slowly circling shower of inharmonic dust.
        float age8=(sample%(8*BEAT))/48000.f;
        float pitch=96+(460+830*m.swirl)*expf(-age8*3.2f)+74*wave(t*.27f);
        float ping=wave(osc(&fxPhase,pitch)+.12f*wave(t*31))*expf(-age8*3.6f)*ramp(0,.035f,age8);
        pan(&wet,ping*.186f,.74f*wave(.173f*t));
        pan(&dry,ping*.056f,.74f*wave(.173f*t));
        float rain=low(&rattle,sn,.141f);
        float ripple=wave(osc(&chime,pad[bar].freq[3]*3.01f+rain*66))*ramp(.45f,.99f,wave(.39f*t))*.024f;
        pan(&wet,ripple,.88f*wave(t*.27f));
        float rise=ramp(5,0,remain);
        float fall=expf(-local*.86f);
        float sweep=low(&lpNoise,sn,.019f+.32f*(rise+fall));
        float band=sweep-low(&swell,sweep,.008f+.072f*(rise+fall));
        float fx=.16f*band*(rise+fall)+.018f*rise*wave(osc(&fxPhase2,75+rise*rise*902));
        float impact=wave(18.47f*local+2.3f*(1-expf(-local*3)))*fall*.26f;
        pan(&dry,fx+impact,0);pan(&wet,fx,.48f*wave(t*.56f));
        Pair echo=space(wet);
        float master=.79f*(m.shot.number?1.f:ramp(0,.16f,local));
        float l=dry.l+echo.l,r=dry.r+echo.r;
        *out++=.86f*soft((l-low(dc,l,.0018f))*master*1.59f);
        *out++=.86f*soft((r-low(dc+1,r,.0018f))*master*1.59f);
    }
}
