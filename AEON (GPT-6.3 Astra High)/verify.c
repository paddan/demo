// Offline stress checks for the transport, arrangement, shader parameters
// and synth. No graphics device, window, audio output or random seed needed.
#include <stdio.h>
#include <string.h>
#include <assert.h>
#include "journey.h"
#include "music.h"
static int compare(const void *p,const void *q){
    uint64_t a=*(const uint64_t*)p,b=*(const uint64_t*)q;
    return (a>b)-(a<b);
}
static void check_score(unsigned seed){
    enum {TOTAL=CARDS*384};
    static uint64_t ids[TOTAL];
    unsigned char seen[TOTAL]={0};
    session=seed;
    Deck d={0};
    int prior[3]={0,0,0},forms[3]={12,12,12};
    double b=16;
    for(int k=0;k<TOTAL;k++){
        Shot a=at(&d,b);
        assert(a.beat==0&&a.number==(uint64_t)k+1);
        assert(a.env>=0&&a.env<N&&a.form>=0&&a.form<N);
        int layout=choreography(a);
        assert(layout>=0&&layout<384);
        int key=layout*CARDS+N*a.env+a.form;
        assert(!seen[key]);seen[key]=1;
        ids[k]=a.id;
        for(int j=0;j<3;j++)assert(a.env!=prior[j]&&a.form!=forms[j]);
        prior[k%3]=a.env;forms[k%3]=a.form;
        assert(a.len==16||a.len==24||a.len==32);
        b+=a.len;
        Shot end=at(&d,b-.0001);
        assert(end.number==a.number&&end.beat>a.len-.001);
    }
    assert(b==16+384*DECK);
    qsort(ids,TOTAL,sizeof(ids[0]),compare);
    for(int k=1;k<TOTAL;k++)assert(ids[k]!=ids[k-1]);
}
int main(void){
    for(int i=0;i<32;i++)check_score(173+7919*i);
    printf("32 seeds x 55296 unique combinations, distinct shot IDs, all boundaries and cooldowns passed.\n");
    session=173;
    uint64_t seconds[]={0,119,1627,44739,86400,604800,2592000,31536000,315360000};
    for(unsigned i=0;i<sizeof(seconds)/sizeof(*seconds);i++){
        uint64_t s=seconds[i]*48000;
        transport=s/(BEAT*4)*(BEAT*4);
        double energy=0,peak=0;
        for(int j=0;j<60;j++){
            float out[9600];sound(out,4800);
            for(int k=0;k<9600;k++){
                assert(isfinite(out[k]));
                energy+=out[k]*out[k];peak=fmax(peak,fabs(out[k]));
            }
        }
        double rms=sqrt(energy/(60*9600));
        assert(rms>.012&&peak<.87);
        printf("audio near %llu s | rms %.4f | peak %.4f\n",(unsigned long long)seconds[i],rms,peak);
    }
}
