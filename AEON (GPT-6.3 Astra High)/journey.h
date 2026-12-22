// A deck contains every environment / sculpture pairing exactly once.
// Random access, including seeks far into the future, has bounded cost.
#include <stdint.h>
#include <stdlib.h>
#include <math.h>
#define BEAT 22500
#define STEP 5625
enum {N=12, CARDS=N*N, SPAN=96, DECK=CARDS*SPAN/4};
static uint64_t session;
static uint64_t permute(uint64_t a){
    a=(a^(a>>30))*UINT64_C(0xbf58476d1ce4e5b9);
    a=(a^(a>>27))*UINT64_C(0x94d049bb133111eb);
    return a^(a>>31);
}
static uint64_t next64(uint64_t *a){return permute(*a+=UINT64_C(0x9e3779b97f4a7c15));}
static float unit(uint64_t *a){return (next64(a)>>40)*0x1p-24f;}
typedef struct {
    uint64_t epoch;
    int valid;
    int env[CARDS],form[CARDS],len[CARDS];
} Deck;
typedef struct{
    uint64_t number,id;
    int env,form,len;
    double beat;
} Shot;
static void shuffle(int *a,int n,uint64_t *s){
    for(int i=n-1;i>0;i--){
        int j=next64(s)%(i+1),t=a[i];a[i]=a[j];a[j]=t;
    }
}
// In each deck the 12 matchings have unique offsets. Their order, the
// underlying labels and the order inside each matching are all shuffled.
static void arrange(Deck *deck,uint64_t epoch){
    uint64_t s=permute(session+epoch);
    int sky[N],shape[N],offset[N],order[N];
    for(int i=0;i<N;i++)sky[i]=shape[i]=offset[i]=order[i]=i;
    shuffle(sky,N,&s);shuffle(shape,N,&s);shuffle(offset,N,&s);
    for(int row=0;row<N;row++){
        int idx=N*row;
        for(int trial=0;trial<256;trial++){
            shuffle(order,N,&s);
            int ok=1;
            for(int j=0;j<N;j++){
                int k=idx+j;
                deck->env[k]=sky[order[j]];
                deck->form[k]=shape[(order[j]+offset[row])%N];
                for(int h=1;h<=3&&k>=h;h++){
                    if(deck->env[k]==deck->env[k-h]||deck->form[k]==deck->form[k-h])ok=0;
                }
            }
            if(ok)break;
        }
    }
    for(int i=0;i<CARDS;i+=4){
        int *l=deck->len+i;l[0]=16;l[1]=l[2]=24;l[3]=32;shuffle(l,4,&s);
    }
    deck->valid=1;deck->epoch=epoch;
}
// Only the first three slots can conflict across a boundary. Repair them
// with safe swaps in the middle of row zero, leaving its last three intact.
static void deal(Deck *deck,uint64_t epoch){
    arrange(deck,epoch);
    Deck before;
    if(epoch)arrange(&before,epoch-1);
    for(int i=0;i<3;i++){
        for(int j=i;j<9;j++){
            int ok=deck->env[j]!=0||epoch!=0;
            if(epoch)for(int k=CARDS-3+i;k<CARDS;k++)
                if(before.env[k]==deck->env[j]||before.form[k]==deck->form[j])ok=0;
            if(ok){
                int e=deck->env[i],f=deck->form[i];
                deck->env[i]=deck->env[j];deck->form[i]=deck->form[j];
                deck->env[j]=e;deck->form[j]=f;
                break;
            }
        }
    }
}
// Each pairing has its own permutation of palette, camera and transition.
// 12 x 8 x 4 distinct combinations per pair before reusing a combination.
// The 64-bit shot identity independently drives all continuous controls.
static int choreography(Shot shot){
    if(!shot.number)return 0;
    uint64_t k=permute(session+shot.env*N+shot.form);
    uint64_t epoch=(shot.number-1)/CARDS;
    return ((k%384)+epoch*(1+6*((k>>20)%64)))%384;
}
static Shot at(Deck *d,double beat){
    if(beat<16)return (Shot){0,permute(session),0,12,16,beat};
    beat-=16;
    uint64_t block=(uint64_t)(beat/SPAN),epoch=block/(CARDS/4);
    if(!d->valid||d->epoch!=epoch)deal(d,epoch);
    int i=(block%(CARDS/4))*4;
    beat-=block*SPAN;
    while(beat>=d->len[i])beat-=d->len[i++];
    uint64_t n=1+epoch*CARDS+i;
    return (Shot){n,permute(session+n),d->env[i],d->form[i],d->len[i],beat};
}
