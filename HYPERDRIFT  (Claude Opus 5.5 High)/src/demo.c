// ============================================================================
//  H Y P E R D R I F T  —  an endless, never-repeating audiovisual voyage
//
//  A deterministic "conductor" turns a section index k into everything:
//  key, mode, tempo, chords, a freshly composed melody, drum patterns and
//  timbres for the music, and a world family, 16 continuous parameters, a
//  colour palette, camera modifiers, post style, transition and a generated
//  name for the visuals.  Sections chain forever; families are drawn from
//  shuffle bags so the same kind of world never follows itself, and every
//  instance is new.  Plain C; Cocoa/Metal through the Objective-C runtime.
//
//  usage: hyperdrift [-w] [-m] [-t seconds] [-s seed]        ESC quits
// ============================================================================
#include <objc/runtime.h>
#include <objc/message.h>
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>
#include <ImageIO/ImageIO.h>
#include <AudioToolbox/AudioToolbox.h>
#include <compression.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include "shader.h"

typedef unsigned long UL;
typedef long long LL;
#define SL(x) sel_registerName(x)
#define CL(x) ((id)objc_getClass(x))
#define M(R, ...) ((R(*)(id, SEL, ##__VA_ARGS__))objc_msgSend)
extern id MTLCreateSystemDefaultDevice(void);
extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *);
extern id const NSDefaultRunLoopMode;
typedef struct { UL x, y, z, w, h, d; } Region;

static float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static float smooth(float a, float b, float x) { x = clampf((x - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); }
static unsigned hsh(unsigned x) { x ^= x >> 16; x *= 0x7feb352dU; x ^= x >> 15; x *= 0x846ca68bU; x ^= x >> 16; return x; }
static unsigned H2(unsigned a, unsigned b) { return hsh(a * 0x9E3779B1U ^ hsh(b + 0x7F4A7C15U)); }
static float rf(unsigned *s) { *s = hsh(*s + 0x6D2B79F5U); return (*s >> 8) * (1.0f / 16777216.0f); }
static int ri(unsigned *s, int n) { int v = (int)(rf(s) * n); return v >= n ? n - 1 : v; }

// ============================================================================
//  CONDUCTOR  —  section k -> music + visuals (pure, deterministic)
// ============================================================================
#define SR 44100
#define TAU 6.28318531f
enum { AMB, BUILD, DROP, BRK };
enum { F_NEBULA, F_TUNNEL, F_FRACT, F_KIFS, F_BLOBS, F_SYNTH, F_PLANET, F_HOLE, F_REEF, F_BOX, F_FIELD, F_TWIST, F_AURORA, NFAM };
static const char *FNAME[NFAM] = {"NEBULA", "CONDUIT", "CATHEDRAL", "LATTICE", "MERCURY GARDEN", "OUTRUN", "GAS GIANT",
                                  "EVENT HORIZON", "GYROID REEF", "CITADEL", "CUBE OCEAN", "TWISTER", "AURORA"};
static const unsigned char BAGS[2][8] = {{F_NEBULA, F_PLANET, F_HOLE, F_REEF, F_AURORA, F_BLOBS}, {F_TUNNEL, F_FRACT, F_KIFS, F_SYNTH, F_BOX, F_FIELD, F_TWIST}};
static const unsigned char BAGN[2] = {6, 7};
static const unsigned char TPL[3][8] = {{AMB, BUILD, DROP, DROP, BRK, BUILD, DROP, DROP},
                                        {AMB, AMB, BUILD, DROP, BRK, DROP, DROP, BRK},
                                        {BUILD, DROP, BRK, BUILD, DROP, DROP, AMB, AMB}};
static const unsigned char MODES[5][7] = {{0,2,3,5,7,8,10},{0,2,3,5,7,9,10},{0,2,4,6,7,9,11},{0,2,4,5,7,9,10},{0,1,3,5,7,8,10}};
static const unsigned char NEXTD[7][4] = {{5,3,6,4},{4,6,3,0},{5,3,0,6},{0,4,1,5},{0,5,2,3},{3,6,1,4},{0,2,5,3}};
static const unsigned RHY[6] = {0x49249249u, 0x11111111u, 0x8A8A8A8Au, 0x24912491u, 0x11551155u, 0x42424949u};
static const unsigned char ARPP[4][16] = {{0,1,2,3,4,5,6,7,8,9,8,7,6,5,4,3},{0,2,4,1,3,5,2,4,6,3,5,7,4,6,8,5},
                                          {0,5,1,6,2,7,3,8,4,9,3,8,2,7,1,6},{0,1,2,0,1,2,3,4,2,3,4,5,6,4,5,6}};
static const float BELLR[5] = {3.5f, 1.4f, 2.0f, 4.0f, 2.76f};
static unsigned RUNSEED;

typedef struct {
    LL k, start; int stepS, type, prevType, nextType, mov, idx;
    int root, mode, padType, leadType, kickPat, hatPat, bassPat, arpPat, chordRate, ambArp, lead, bells;
    float bellR, bright;
    signed char deg[8], mel[128]; unsigned char mlen[128];
    int fam, trans, crt; float p[16], pal[9], kal, fish, roll, ca, grain, bloom;
    char cap[96], poem[200];
} Sec;
typedef struct { Sec s[8]; LL hi; int bagi[2]; unsigned char bag[2][8]; int lastf; } Planner;

static int secType(LL k) { LL m = k / 8; int tp = m == 0 ? 0 : (int)(H2(RUNSEED, (unsigned)m * 31 + 7) % 3); return TPL[tp][k % 8]; }
static int snote(int root, int mode, int idx) { int o = idx >= 0 ? idx / 7 : -((-idx + 6) / 7); return root + 12 * o + MODES[mode][idx - o * 7]; }
static void hsv(float h, float s, float v, float *o) {
    for (int i = 0; i < 3; i++) { float k = fmodf(h * 6 + (i == 0 ? 5 : i == 1 ? 3 : 1), 6); o[i] = v - v * s * clampf(fminf(k, 4 - k), 0, 1); }
}
static const char *SYL[20] = {"vae","lor","nyx","tha","ori","zen","kai","sol","myr","dra","esh","ul","ix","ara","quo","vel","syn","tor","eon","lys"};
static const char *ADJ[16] = {"violet","silent","electric","endless","golden","drifting","hollow","burning","frozen","neon","ancient","weightless","distant","liquid","midnight","crystal"};
static const char *NOUN[16] = {"engines","oceans","stars","machines","cathedrals","signals","rivers","dreams","satellites","horizons","echoes","comets","gardens","cities","pulses","waves"};
static const char *VERB[12] = {"drift beyond","sing to","dissolve into","orbit","fall through","remember","wake beneath","burn across","whisper to","dance around","melt into","search for"};

static void gen_sec(Planner *P, LL k) {
    Sec *s = &P->s[k & 7], *pv = k ? &P->s[(k - 1) & 7] : 0;
    memset(s, 0, sizeof *s);
    s->k = k; s->mov = (int)(k / 8); s->idx = (int)(k % 8);
    unsigned ms = H2(RUNSEED, (unsigned)s->mov * 7919 + 1), ss = H2(RUNSEED, (unsigned)k * 104729 + 3);
    s->type = secType(k); s->prevType = k ? secType(k - 1) : -1; s->nextType = secType(k + 1);
    // --- movement-wide choices: key, mode, tempo, timbres, patterns, progression
    s->root = s->mov == 0 ? 50 : 45 + ri(&ms, 12);
    s->mode = s->mov == 0 ? 0 : ri(&ms, 5);
    int bpm = s->mov == 0 ? 104 : 94 + ri(&ms, 28);
    s->stepS = SR * 15 / bpm;
    s->padType = s->mov == 0 ? 0 : ri(&ms, 3); s->leadType = ri(&ms, 3);
    s->kickPat = ri(&ms, 3); s->hatPat = ri(&ms, 3); s->bassPat = ri(&ms, 4); s->arpPat = ri(&ms, 4);
    s->chordRate = rf(&ms) < 0.65f ? 1 : 2; s->bellR = BELLR[ri(&ms, 5)]; s->bright = 0.7f + 0.6f * rf(&ms);
    int prog[4] = {0}; for (int i = 1; i < 4; i++) prog[i] = NEXTD[prog[i - 1]][ri(&ms, 4)];
    // --- section-level variation
    if (rf(&ss) < 0.35f) prog[1 + ri(&ss, 3)] = NEXTD[prog[0]][ri(&ss, 4)];
    for (int b = 0; b < 8; b++) s->deg[b] = prog[(b / s->chordRate) & 3];
    s->ambArp = rf(&ss) < 0.5f; s->bells = s->type == AMB || s->type == BRK || rf(&ss) < 0.2f;
    s->lead = s->type == BRK || (s->type == DROP && rf(&ss) < 0.65f);
    s->start = pv ? pv->start + 128LL * pv->stepS : 0;
    // --- a new melody: a 2-bar motif sequenced along the chords
    memset(s->mel, -1, sizeof s->mel);
    if (s->lead) {
        unsigned rm = RHY[ri(&ss, 6)]; signed char mo[32]; int d = 7 + ri(&ss, 5);
        static const signed char ST[8] = {-2, -1, -1, 1, 1, 2, 0, 3};
        for (int j = 0; j < 32; j++) { mo[j] = d; d += ST[ri(&ss, 8)]; if (d < 5) d = 6; if (d > 14) d = 12; }
        int last = -1;
        for (int i = 0; i < 128; i++) {
            int j = i & 31; if (!((rm >> j) & 1)) continue;
            int b = i >> 4, sh = s->deg[b] - s->deg[(i & ~31) >> 4], sd = mo[j] + sh;
            if ((i & 15) == 0 && ((sd - s->deg[b]) & 1)) sd++;
            s->mel[i] = (signed char)snote(s->root, s->mode, sd) - (s->root > 50 ? 12 : 0);
            if (last >= 0) s->mlen[last] = (unsigned char)(i - last > 6 ? 6 : i - last);
            last = i;
        }
        if (last >= 0) s->mlen[last] = (unsigned char)(128 - last > 10 ? 10 : 128 - last);
    }
    // --- visuals: family from shuffle bags (calm worlds for quiet sections)
    int cb = (s->type == AMB || s->type == BRK) ? 0 : 1;
    if (k == 0) s->fam = F_NEBULA;
    else {
        if (P->bagi[cb] == 0) {
            unsigned bs = H2(RUNSEED, (unsigned)k * 13 + cb);
            for (int i = 0; i < BAGN[cb]; i++) P->bag[cb][i] = BAGS[cb][i];
            for (int i = BAGN[cb] - 1; i > 0; i--) { int j = ri(&bs, i + 1); unsigned char t = P->bag[cb][i]; P->bag[cb][i] = P->bag[cb][j]; P->bag[cb][j] = t; }
            if (P->bag[cb][0] == P->lastf) { unsigned char t = P->bag[cb][0]; P->bag[cb][0] = P->bag[cb][1]; P->bag[cb][1] = t; }
        }
        s->fam = P->bag[cb][P->bagi[cb]];
        if (s->fam == P->lastf) s->fam = P->bag[cb][(P->bagi[cb] + 1) % BAGN[cb]];
        P->bagi[cb] = (P->bagi[cb] + 1) % BAGN[cb];
    }
    P->lastf = s->fam;
    unsigned vs = H2(RUNSEED, (unsigned)k * 7 + 0xABCD);
    for (int i = 0; i < 16; i++) s->p[i] = rf(&vs);
    float h = rf(&vs), off[2];
    switch (ri(&vs, 4)) {
    case 0: off[0] = 0.08f; off[1] = -0.08f; break;          // analogous
    case 1: off[0] = 0.5f; off[1] = 0.06f; break;            // complementary
    case 2: off[0] = 0.333f; off[1] = 0.667f; break;         // triadic
    default: off[0] = 0.42f; off[1] = 0.58f; break;          // split
    }
    hsv(h, 0.65f + 0.3f * rf(&vs), 1, s->pal); hsv(h + off[0], 0.6f + 0.35f * rf(&vs), 1, s->pal + 3); hsv(h + off[1], 0.4f + 0.5f * rf(&vs), 1, s->pal + 6);
    s->trans = ri(&vs, 6);
    s->crt = rf(&vs) < (s->fam == F_TWIST ? 0.6f : 0.1f);
    int kalok = s->fam == F_KIFS || s->fam == F_FRACT || s->fam == F_TUNNEL || s->fam == F_BOX || s->fam == F_NEBULA;
    s->kal = (kalok && rf(&vs) < (s->fam == F_KIFS ? 0.5f : 0.22f)) ? 3 + ri(&vs, 6) : 0;
    s->fish = rf(&vs) < 0.2f ? 0.5f + rf(&vs) : 0;
    s->roll = (rf(&vs) - 0.5f) * 0.3f;
    s->ca = 0.5f + rf(&vs); s->grain = 0.5f + rf(&vs); s->bloom = 0.12f + 0.12f * rf(&vs);
    // --- a name for the world, a line of poetry for the scroller
    char nm[32]; int n = 0, ns = 2 + ri(&vs, 2);
    for (int i = 0; i < ns; i++) { const char *y = SYL[ri(&vs, 20)]; while (*y) nm[n++] = toupper(*y++); }
    nm[n] = 0;
    snprintf(s->cap, sizeof s->cap, "SECTOR %04lld   /   %s   %s", k, nm, FNAME[s->fam]);
    snprintf(s->poem, sizeof s->poem, "*   %s %s %s the %s %s   *   %s %s %s the %s %s   *",
             ADJ[ri(&vs, 16)], NOUN[ri(&vs, 16)], VERB[ri(&vs, 12)], ADJ[ri(&vs, 16)], NOUN[ri(&vs, 16)],
             ADJ[ri(&vs, 16)], NOUN[ri(&vs, 16)], VERB[ri(&vs, 12)], ADJ[ri(&vs, 16)], NOUN[ri(&vs, 16)]);
}
static void plan_init(Planner *P) { memset(P, 0, sizeof *P); P->hi = -1; P->lastf = -1; }
static Sec *plan(Planner *P, LL k) {               // sections live in a ring of 8: rewinding replays from 0
    if (k < 0) k = 0;
    if (k <= P->hi - 7) plan_init(P);
    while (P->hi < k) gen_sec(P, ++P->hi);
    return &P->s[k & 7];
}

// --------------------------------------------------- patterns (shared by synth + visuals)
static int chordNote(const Sec *s, int b, int i) { return snote(s->root, s->mode, s->deg[b] + 2 * i); }
static float kickv(const Sec *s, int i) {
    int b = i >> 4, p = i & 15;
    if (s->type == BUILD) return (b >= 2 && b < 6 && (p & 7) == 0) ? 0.8f : 0;
    if (s->type != DROP) return 0;
    if (b == 7 && p >= 12 && s->nextType != DROP) return 0;
    switch (s->kickPat) {
    case 0: return (p & 3) == 0;
    case 1: return p == 0 || p == 6 || p == 10 || (p == 14 && (b & 1));
    default: return p == 0 || p == 10 || (p == 7 && (b & 3) == 3);
    }
}
static float clapv(const Sec *s, int i) {
    int b = i >> 4, p = i & 15;
    if (s->type != DROP || (b == 7 && p >= 12 && s->nextType != DROP)) return 0;
    return s->kickPat == 2 ? p == 8 : (p == 4 || p == 12);
}
static float rollv(const Sec *s, int i) {
    if (s->type != BUILD || i < 96) return 0;
    float x = (i - 96) / 32.f; int p = i & 15;
    int on = x < 0.5f ? (p & 3) == 0 : x < 0.75f ? (p & 1) == 0 : 1;
    return on ? 0.25f + 0.75f * x : 0;
}
static float hatv(const Sec *s, int i) {
    int p = i & 15;
    if (s->type == BUILD) return (p & 1) ? 0.15f + 0.15f * i / 128 : 0.25f + 0.2f * i / 128;
    if (s->type == BRK) return s->hatPat == 1 && (p & 3) == 2 ? 0.25f : 0;
    if (s->type != DROP) return 0;
    if (s->hatPat == 2 && (p & 3) == 2) return 0;
    if (s->hatPat == 1) return (p & 1) ? 0 : (p & 3) == 2 ? 0.55f : 0.2f;
    return (p & 3) == 2 ? 0.55f : (p & 1) ? 0.25f : 0.38f;
}
static float ohatv(const Sec *s, int i) { return s->type == DROP && s->hatPat == 2 && (i & 3) == 2 ? 0.5f : 0; }
static float bassv(const Sec *s, int i, int *note, float *len) {
    int b = i >> 4, p = i & 15, r = chordNote(s, b, 0);
    while (r > 47) r -= 12; while (r < 34) r += 12;
    if ((s->type == BUILD && b >= 2) || s->type == BRK) { if (p) return 0; *note = r; *len = 15.5f; return s->type == BRK ? 0.6f : 0.5f + 0.06f * b; }
    if (s->type != DROP || (b == 7 && p >= 12 && s->nextType != DROP)) return 0;
    *len = 0.8f; *note = r;
    switch (s->bassPat) {
    case 0: if ((p & 3) == 0) return 0; *note += p >= 14 ? 12 : 0; return (p & 3) == 2 ? 1.f : 0.75f;
    case 1: if (p & 1) return 0; *note += (p & 3) == 2 ? 12 : 0; *len = 1.6f; return 0.9f;
    case 2: if ((p & 3) != 2) return 0; *len = 1.6f; return 1.f;
    default: if (!(p == 0 || p == 3 || p == 6 || p == 10 || p == 12)) return 0; *len = 2.4f; *note += p == 10 ? 7 : 0; return 0.95f;
    }
}
static float bassEnv(const Sec *s, int i) { int n; float l; return bassv(s, i, &n, &l); }
static float arpv(const Sec *s, int i, int *note) {
    int b = i >> 4, p = i & 15;
    if (s->type == AMB && !(s->ambArp && (p & 1) == 0)) return 0;
    int k = ARPP[s->arpPat][p]; *note = chordNote(s, b, k % 5) + 12 * (k / 5) + 12;
    while (*note > 88) *note -= 12;
    float v = s->type == BUILD ? 0.35f + 0.45f * i / 128 : s->type == BRK ? 0.45f : s->type == AMB ? 0.3f : 0.8f;
    return v * ((p & 3) == 0 ? 1.f : 0.75f);
}
static float bellv(const Sec *s, int i, int *note) {
    if (!s->bells || (s->type == DROP && (i & 3))) return 0;
    unsigned h = H2((unsigned)s->k, (unsigned)i * 7 + 1);
    if ((h & 1023) > (s->type == DROP ? 120 : 190)) return 0;
    static const unsigned char PD[5] = {0, 1, 2, 4, 5};
    *note = snote(s->root, s->mode, PD[(h >> 10) % 5] + 7 * (1 + ((h >> 14) & 1))) + 12;
    return 0.4f + 0.6f * ((h >> 16) & 255) / 255.f;
}
static float blipv(const Sec *s, int i) {
    if (s->type == DROP) return 0;
    unsigned h = H2((unsigned)s->k * 3 + 1, (unsigned)i);
    return (h & 1023) < 45 ? 0.5f + ((h >> 10) & 255) / 512.f : 0;
}
static float leadv(const Sec *s, int i, int *note, float *len) {
    if (s->mel[i] < 0) return 0;
    *note = s->mel[i]; *len = s->mlen[i];
    return s->type == BRK ? 0.75f : 0.85f;
}
static float impactv(const Sec *s, int i) {
    if (i) return 0;
    if (s->type == DROP && s->prevType != DROP) return 1;
    return (s->idx == 0 && s->k) || (s->type == BRK && s->prevType == DROP) ? 0.55f : 0;
}

// ============================================================================
//  SYNTH
// ============================================================================
typedef struct { float a, b; } SV;
static inline float svf(SV *s, float x, float g, float k, int mode) {
    float a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2;
    float v3 = x - s->b, v1 = a1 * s->a + a2 * v3, v2 = s->b + a2 * s->a + a3 * v3;
    s->a = 2 * v1 - s->a; s->b = 2 * v2 - s->b;
    return mode == 0 ? v2 : mode == 1 ? v1 : x - k * v1 - v2;
}
static inline float gco(float fc) { return tanf(3.14159265f * clampf(fc, 20, 18000) / SR); }
static inline float blep(float t, float dt) {
    if (t < dt) { t /= dt; return t + t - t * t - 1; }
    if (t > 1 - dt) { t = (t - 1) / dt; return t * t + t + t + 1; }
    return 0;
}
static inline float saw(float *ph, float dt) { float p = *ph, s = 2 * p - 1 - blep(p, dt); p += dt; if (p >= 1) p -= 1; *ph = p; return s; }
static inline float adv(float *ph, float dt) { float p = *ph + dt; p -= (int)p; *ph = p; return p; }
static inline float ar(float t, float dur, float a, float r) { float g = t < a ? t / a : 1; if (t < dur) return g; return (dur < a ? dur / a : 1) * expf(-(t - dur) / r); }
static float mtof(int m) { return 440.f * powf(2.f, (m - 69) / 12.f); }

enum { PAD, ARP, BELL, LEAD, BASS, BLIP };
typedef struct { int ins, on, sub; float f, f0, v, pan, dur, t, aux, ph[7]; SV fl, fr, f2l, f2r; } Voice;
#define NV 72
static Voice VO[NV];
static const float DET[7] = {0.98909f, 0.99366f, 0.99712f, 1.f, 1.00289f, 1.00637f, 1.01103f};
static const short CLEN[8] = {1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617};
static const short ALEN[4] = {556, 441, 341, 225};

#ifdef DEV
static unsigned MUTE; static int MAXON, STOLEN;
#define MU(bit, x) ((MUTE >> (bit)) & 1 ? 0.f : (x))
#else
#define MU(bit, x) (x)
#endif

static struct {
    Planner P; LL n, nextStep, k; int step; Sec *sec; unsigned rng;
    float kt, kph, kv, sct, ct, cv, ht, hv, ot, ov, it, iv, iph, lastLead;
    int crl;
    SV cbp, hhp, ohp, ihp, rbl, rbr, padl, padr;
    float padG, arpCut, bassCut, rise, riseG, fall, cg, hg, ig, mg;
    float dl[65536], dr[65536], dlp1, dlp2; int dpos, dlen;
    float pre[4096]; int ppos;
    float comb[16][2048], cf[16]; int ci[16], cl[16];
    float ap[8][1024]; int ai[8], al[8];
    float hpl, hpr, xl, xr, lim;
} G;

static inline float nz(void) { G.rng ^= G.rng << 13; G.rng ^= G.rng >> 17; G.rng ^= G.rng << 5; return (int)G.rng * (1.0f / 2147483648.0f); }

static Voice *vnew(int ins, float f, float v, float dur, float pan) {
    Voice *best = VO; float bt = -1;
#ifdef DEV
    int on = 0; for (int i = 0; i < NV; i++) on += VO[i].on;
    if (on > MAXON) MAXON = on; if (on == NV) STOLEN++;
#endif
    for (int i = 0; i < NV; i++) {
        if (!VO[i].on) { best = &VO[i]; break; }
        if (VO[i].t > bt) { bt = VO[i].t; best = &VO[i]; }
    }
    memset(best, 0, sizeof *best);
    best->ins = ins; best->on = 1; best->f = best->f0 = f; best->v = v; best->dur = dur; best->pan = pan;
    for (int k = 0; k < 7; k++) best->ph[k] = (nz() + 1) * 0.5f;
    return best;
}

static void synth_init(void) {
    memset(&G, 0, sizeof G); memset(VO, 0, sizeof VO);
    plan_init(&G.P);
    G.rng = 0x9e3779b9; G.kt = G.ct = G.ht = G.ot = G.it = -1; G.sct = 100; G.mg = 1; G.fall = -1;
    G.cg = gco(1500); G.hg = gco(7500); G.ig = gco(2200);
    for (int k = 0; k < 8; k++) { G.cl[k] = CLEN[k] * 6 / 5; G.cl[k + 8] = (CLEN[k] + 23) * 6 / 5; }
    for (int k = 0; k < 4; k++) { G.al[k] = ALEN[k]; G.al[k + 4] = ALEN[k] + 23; }
    G.sec = plan(&G.P, 0);
}

static void events(Sec *s, int i) {
    int b = i >> 4, p = i & 15, note; float v, len;
    if ((v = kickv(s, i)) > 0) { G.kt = 0; G.kph = 0; G.kv = v; G.sct = 0; }
    if ((v = clapv(s, i)) > 0) { G.ct = 0; G.cv = v; G.crl = 0; }
    if ((v = rollv(s, i)) > 0) { G.ct = 0; G.cv = v * 0.7f; G.crl = 1; }
    if ((v = hatv(s, i)) > 0) { G.ht = 0; G.hv = v; G.ot = -1; }
    if ((v = ohatv(s, i)) > 0) { G.ot = 0; G.ov = v; }
    if ((v = impactv(s, i)) > 0) { G.it = 0; G.iv = v; G.iph = 0; }
    if (i == 0 && s->type == BRK) G.fall = 0;
    if (p == 0 && (b == 0 || s->deg[b] != s->deg[b - 1])) {
        int r = s->chordRate;
        for (int k = 0; k < 5; k++) {
            int nt = chordNote(s, b, k); while (nt > 76) nt -= 12; while (nt < 52) nt += 12;
            Voice *pv = vnew(PAD, mtof(nt), 1, r * 16 * s->stepS / (float)SR + 0.1f, (k - 2) * 0.2f);
            pv->sub = s->padType;
        }
    }
    if ((v = bassv(s, i, &note, &len)) > 0) vnew(BASS, mtof(note), v, len * s->stepS / SR, 0);
    if ((v = arpv(s, i, &note)) > 0) vnew(ARP, mtof(note), v, 0.1f, (p & 1) ? 0.55f : -0.55f);
    if ((v = bellv(s, i, &note)) > 0) { Voice *bv = vnew(BELL, mtof(note), v, 0, nz() * 0.8f); bv->aux = s->bellR; }
    if ((v = blipv(s, i)) > 0) { Voice *bv = vnew(BLIP, mtof(76 + (int)((nz() + 1) * 10)), v, 0, nz()); bv->sub = G.rng & 1; }
    if ((v = leadv(s, i, &note, &len)) > 0) {
        Voice *l = vnew(LEAD, mtof(note), v, len * s->stepS / SR * 0.92f, 0);
        l->sub = s->leadType;
        if (G.lastLead > 0) l->f0 = G.lastLead;
        G.lastLead = l->f;
    }
}

static void control(void) {
    Sec *s = G.sec; float x = G.step / 128.f, br = s->bright;
    float pc;
    switch (s->type) {
    case AMB: pc = s->prevType == AMB ? 1400 + 900 * sinf(x * 3.1f) : 500 * powf(6.f, x); break;
    case BUILD: pc = 3000 + 1500 * x; break;
    case DROP: pc = 3200; break;
    default: pc = 1900 + 900 * sinf(x * 6.28f);
    }
    G.padG = gco(pc * br);
    G.arpCut = (s->type == BUILD ? 250 * powf(16.f, x) : s->type == DROP ? 3000 : s->type == BRK ? 900 : 700) * br;
    G.bassCut = s->type == BUILD ? 150 * powf(3.5f, x) : s->type == BRK ? 260 : 420 * br;
    G.rise = 0;
    if (s->type == BUILD && x >= 0.75f) { float r = (x - 0.75f) * 4; G.rise = r * r; G.riseG = gco(250 * powf(40, r)); }
    G.mg = smooth(0, 3 * SR, (float)G.n);
}

static void synth(float *out, int nfr) {
    unsigned long fpcr; __asm__ volatile("mrs %0, fpcr" : "=r"(fpcr)); fpcr |= 1 << 24; __asm__ volatile("msr fpcr, %0" ::"r"(fpcr));
    const float dt = 1.f / SR;
    for (int i = 0; i < nfr; i++) {
        if (G.n >= G.nextStep) {
            if (G.step == 128) { G.k++; G.step = 0; G.sec = plan(&G.P, G.k); }
            events(G.sec, G.step);
            G.dlen = 3 * G.sec->stepS;
            G.step++; G.nextStep += G.sec->stepS;
        }
        if ((G.n & 31) == 0) control();
        if (!out) { G.n++; continue; }
        float L = 0, R = 0, PL = 0, PR = 0, rv = 0, dly = 0;
        float sc = G.sct; G.sct += dt;
        float duck = 1 - 0.7f * (sc < 0.004f ? sc / 0.004f : expf(-(sc - 0.004f) * 7.f));

        if (G.kt >= 0) {
            float t = G.kt, f = 44 + 120 * expf(-t * 30) + 25 * expf(-t * 7);
            float a = expf(-t * 5) * clampf((0.55f - t) * 20, 0, 1);
            float k = sinf(TAU * adv(&G.kph, f * dt)) * a + (t < 0.004f ? nz() * 0.3f * (1 - t / 0.004f) : 0);
            k = MU(0, tanhf(k * 1.8f) * 0.72f * G.kv);
            L += k; R += k; G.kt += dt; if (G.kt > 0.6f) G.kt = -1;
        }
        if (G.ct >= 0) {
            float t = G.ct, e = G.crl ? expf(-t * 30) : t < 0.025f ? expf(-fmodf(t, 0.0085f) * 350) : expf(-(t - 0.025f) * 13);
            float b = svf(&G.cbp, nz(), G.cg, 0.9f, 1);
            float body = sinf(TAU * 185 * t) * expf(-t * 30) * 0.5f;
            float c = MU(1, (b * 1.8f * e + body * (G.crl ? 0.3f : 1)) * G.cv * 0.8f);
            L += c * 0.9f; R += c; rv += c * 0.6f; dly += G.crl ? 0 : c * 0.12f;
            G.ct += dt; if (G.ct > 1.5f) G.ct = -1;
        }
        if (G.ht >= 0) {
            float n = MU(2, svf(&G.hhp, nz(), G.hg, 1.2f, 2) * expf(-G.ht * 55) * G.hv * 0.6f);
            L += n * 0.7f; R += n; rv += n * 0.15f; G.ht += dt; if (G.ht > 0.3f) G.ht = -1;
        }
        if (G.ot >= 0) {
            float n = MU(2, svf(&G.ohp, nz(), G.hg, 1.0f, 2) * expf(-G.ot * 8) * G.ov * 0.35f);
            L += n; R += n * 0.7f; rv += n * 0.2f; dly += n * 0.2f; G.ot += dt; if (G.ot > 1) G.ot = -1;
        }
        if (G.it >= 0) {
            float t = G.it;
            float boom = MU(8, sinf(TAU * adv(&G.iph, (28 + 60 * expf(-t * 5)) * dt)) * expf(-t * 1.3f) * G.iv * 0.9f);
            float cr = MU(8, svf(&G.ihp, nz(), G.ig, 1, 2) * expf(-t * 1.6f) * G.iv * 0.3f);
            L += boom + cr * 0.8f; R += boom + cr; rv += cr * 0.8f + boom * 0.15f;
            G.it += dt; if (G.it > 4) G.it = -1;
        }
        if (G.rise > 0 || G.fall >= 0) {                      // noise riser / downlifter
            float a, g;
            if (G.fall >= 0) { float x = G.fall / 2.5f; a = 0.3f * (1 - x) * (1 - x); g = gco(8000 * powf(0.03f, x)); G.fall += dt; if (G.fall > 2.5f) G.fall = -1; }
            else { a = G.rise * 0.3f; g = G.riseG; }
            a = MU(8, a);
            float bl = svf(&G.rbl, nz(), g, 0.35f, 1), br = svf(&G.rbr, nz(), g, 0.35f, 1);
            L += bl * a; R += br * a; rv += (bl + br) * a * 0.5f;
        }
        for (int k = 0; k < NV; k++) {
            Voice *v = &VO[k]; if (!v->on) continue;
            float t = v->t; v->t += dt;
            switch (v->ins) {
            case PAD: {
                float e = ar(t, v->dur, 0.9f, 2.6f) * v->v, sl = 0, sr = 0;
                if (t > v->dur + 9) v->on = 0;
                if (v->sub == 0) {                               // supersaw
                    for (int j = 0; j < 7; j++) {
                        float s = saw(&v->ph[j], v->f * DET[j] * dt), pj = (j - 3) * 0.3f;
                        sl += s * (1 - pj); sr += s * (1 + pj);
                    }
                    e *= 0.028f;
                } else if (v->sub == 1) {                        // formant choir
                    float s = saw(&v->ph[0], v->f * 0.997f * dt) + saw(&v->ph[1], v->f * 1.003f * dt) + saw(&v->ph[2], v->f * 2.001f * dt) * 0.4f;
                    float vw = 0.5f + 0.5f * sinf(t * 0.7f + v->pan * 3), vw2 = 0.5f + 0.5f * sinf(t * 0.53f + 1 + v->pan * 2);
                    float f1 = 300 + 430 * vw, f2 = 870 + 1100 * vw2;
                    sl = svf(&v->fl, s, gco(f1), 0.25f, 1) + 0.7f * svf(&v->f2l, s, gco(f2), 0.3f, 1);
                    sr = svf(&v->fr, s, gco(f1 * 1.02f), 0.25f, 1) + 0.7f * svf(&v->f2r, s, gco(f2 * 0.98f), 0.3f, 1);
                    e *= 0.05f;
                } else {                                         // glass: FM + octave shimmer
                    float I = 1.2f + 0.8f * sinf(t * 0.9f);
                    float s = sinf(TAU * adv(&v->ph[0], v->f * dt) + I * sinf(TAU * adv(&v->ph[1], v->f * 2.f * dt)));
                    float o = sinf(TAU * adv(&v->ph[2], v->f * 2.003f * dt)) * (0.5f + 0.5f * sinf(t * 5.1f));
                    sl = s + o * 0.6f; sr = s * 0.8f + o; e *= 0.07f;
                }
                PL += MU(4, sl * e * (1 - v->pan)); PR += MU(4, sr * e * (1 + v->pan)); break;
            }
            case ARP: {
                float e = (t < 0.002f ? t / 0.002f : 1) * expf(-t * 7.f); if (t > 1.2f) v->on = 0;
                float d = v->f * dt, p = v->ph[0], p2 = p + 0.25f; if (p2 >= 1) p2 -= 1;
                float s = (2 * p - 1 - blep(p, d)) - (2 * p2 - 1 - blep(p2, d));
                p += d; if (p >= 1) p -= 1; v->ph[0] = p;
                s = svf(&v->fl, s, gco(G.arpCut * (0.4f + 3.f * expf(-t * 20))), 0.6f, 0);
                float o = MU(5, s * e * v->v * 0.15f);
                L += o * (1 - v->pan) * duck; R += o * (1 + v->pan) * duck; dly += o * 0.6f; rv += o * 0.3f; break;
            }
            case BELL: {
                float e = (t < 0.003f ? t / 0.003f : 1) * expf(-t * 0.8f); if (t > 8) v->on = 0;
                float I = 2.2f * expf(-t * 3.5f) + 0.3f;
                float s = sinf(TAU * adv(&v->ph[0], v->f * dt) + I * sinf(TAU * adv(&v->ph[1], v->f * v->aux * dt)))
                        + 0.25f * sinf(TAU * adv(&v->ph[2], v->f * 2.76f * dt)) * expf(-t * 2.5f);
                float o = MU(6, s * e * v->v * 0.1f);
                L += o * (1 - v->pan); R += o * (1 + v->pan); rv += o * 0.9f; dly += o * 0.5f; break;
            }
            case BLIP: {
                float e = (t < 0.002f ? t / 0.002f : 1) * expf(-t * 9.f); if (t > 1) v->on = 0;
                float f = v->f * (v->sub ? 1 + 2.5f * expf(-t * 18) : 1.6f - 0.6f * expf(-t * 25));
                float s = sinf(TAU * adv(&v->ph[0], f * dt) + 2.5f * expf(-t * 10) * sinf(TAU * adv(&v->ph[1], f * 1.5f * dt)));
                float o = MU(6, s * e * v->v * 0.05f);
                L += o * (1 - v->pan); R += o * (1 + v->pan); dly += o * 0.9f; rv += o * 0.6f; break;
            }
            case LEAD: {
                float e = ar(t, v->dur, 0.012f, 0.35f); if (t > v->dur + 3) v->on = 0;
                float f = v->f + (v->f0 - v->f) * expf(-t * 25.f);
                f *= 1 + 0.008f * sinf(TAU * 5.3f * t) * clampf((t - 0.15f) * 3, 0, 1);
                float s1, s2, sub = sinf(TAU * adv(&v->ph[2], f * 0.5f * dt)) * 0.3f;
                if (v->sub == 0) { s1 = saw(&v->ph[0], f * 1.0045f * dt); s2 = saw(&v->ph[1], f * 0.9955f * dt); }
                else if (v->sub == 1) {
                    float d = f * dt, p = v->ph[0], p2 = p + 0.5f; if (p2 >= 1) p2 -= 1;
                    s1 = (2 * p - 1 - blep(p, d)) - (2 * p2 - 1 - blep(p2, d)); adv(&v->ph[0], d);
                    s2 = saw(&v->ph[1], f * 1.003f * dt) * 0.5f;
                } else { s1 = sinf(TAU * adv(&v->ph[0], f * dt)) * 1.4f; s2 = sinf(TAU * adv(&v->ph[1], f * 1.4983f * dt)) * 0.6f; }
                float g = gco(1200 + 3800 * expf(-t * 4));
                float l = svf(&v->fl, s1 * 0.7f + s2 * 0.3f + sub, g, 0.9f, 0);
                float r = svf(&v->fr, s2 * 0.7f + s1 * 0.3f + sub, g, 0.9f, 0);
                float a = MU(7, e * v->v * 0.2f);
                L += l * a; R += r * a; rv += (l + r) * a * 0.35f; dly += (l + r) * a * 0.45f; break;
            }
            case BASS: {
                float e = ar(t, v->dur, 0.003f, 0.05f); if (t > v->dur + 0.5f) v->on = 0;
                float s = saw(&v->ph[0], v->f * 1.004f * dt) + saw(&v->ph[1], v->f * 0.996f * dt);
                float l = svf(&v->fl, s * 0.5f, gco(G.bassCut * (1 + 5 * expf(-t * 16))), 0.7f, 0);
                float o = MU(3, (l + sinf(TAU * adv(&v->ph[2], v->f * dt)) * 0.6f) * e * v->v * 0.3f * duck);
                L += o; R += o; break;
            }
            }
        }
        PL = svf(&G.padl, PL, G.padG, 0.8f, 0) * duck; PR = svf(&G.padr, PR, G.padG, 0.8f, 0) * duck;
        L += PL; R += PR; rv += (PL + PR) * 0.3f; dly += (PL + PR) * 0.05f;

        int rp = (G.dpos - G.dlen) & 65535;                    // ping-pong delay, dotted eighth
        float yl = G.dl[rp], yr = G.dr[rp];
        G.dlp1 += (yr - G.dlp1) * 0.35f; G.dlp2 += (yl - G.dlp2) * 0.35f;
        G.dl[G.dpos] = dly + G.dlp1 * 0.55f; G.dr[G.dpos] = G.dlp2 * 0.55f;
        G.dpos = (G.dpos + 1) & 65535;
        L += MU(10, yl * 0.6f); R += MU(10, yr * 0.6f); rv += (yl + yr) * 0.15f;

        float in = G.pre[(G.ppos - 1500) & 4095] * 0.015f; G.pre[G.ppos] = rv; G.ppos = (G.ppos + 1) & 4095;
        float wl = 0, wr = 0;                                  // freeverb-style hall
        for (int k = 0; k < 16; k++) {
            float *bf = G.comb[k], y = bf[G.ci[k]];
            G.cf[k] = y * 0.7f + G.cf[k] * 0.3f;
            bf[G.ci[k]] = in + G.cf[k] * 0.9f;
            if (++G.ci[k] >= G.cl[k]) G.ci[k] = 0;
            if (k < 8) wl += y; else wr += y;
        }
        for (int k = 0; k < 8; k++) {
            float *bf = G.ap[k], bo = bf[G.ai[k]], x = k < 4 ? wl : wr, y = bo - x;
            bf[G.ai[k]] = x + bo * 0.5f;
            if (++G.ai[k] >= G.al[k]) G.ai[k] = 0;
            if (k < 4) wl = y; else wr = y;
        }
        float rduck = 0.6f + 0.4f * duck;
        L += MU(9, wl * 1.6f * rduck); R += MU(9, wr * 1.6f * rduck);

        G.hpl = 0.9995f * (G.hpl + L - G.xl); G.xl = L;
        G.hpr = 0.9995f * (G.hpr + R - G.xr); G.xr = R;
        float pk = fmaxf(fabsf(G.hpl), fabsf(G.hpr)) * G.mg;
        G.lim = pk > G.lim ? pk : G.lim * 0.9998f + pk * 0.0002f;
        float gr = G.mg * (G.lim > 0.85f ? 0.85f / G.lim : 1.f);
        out[2 * i] = tanhf(G.hpl * gr * 1.1f) * 0.92f;
        out[2 * i + 1] = tanhf(G.hpr * gr * 1.1f) * 0.92f;
        G.n++;
    }
}

// ============================================================================
//  VISUAL STATE
// ============================================================================
typedef struct {
    float res[2], t, dur, beat, bar, kick, snare, hat, bass, energy, lead, kal, fish, roll, seed;
    float p[16], pal[9], gt, x, pad;
} SU;
typedef struct {
    float res[2], gt, x, trans, flash, glitch, fade, kick, snare, energy, ca, grain, crt, bloom, pad;
    float tx[3][8], tw[8];
} PU;

static const char *PNAME[NFAM + 1] = {"f_nebula", "f_tunnel", "f_fract", "f_kifs", "f_blobs", "f_synth", "f_planet",
                                      "f_hole", "f_reef", "f_box", "f_field", "f_twist", "f_aurora", "f_post"};
#define P_POST NFAM
#define ROWH 256
#define ATW 16384
#define NROWS 8
static float ROWW[NROWS];
static Planner PV;
static LL rowsFor = -1;

// envelope of the most recent event of a pattern before sample position P
static float envAt(LL k, double P, float (*f)(const Sec *, int), float decay) {
    for (int back = 0; back < 2 && k - back >= 0; back++) {
        const Sec *s = plan(&PV, k - back);
        int i = (int)((P - s->start) / s->stepS); if (i > 127) i = 127;
        for (int n = 0; n < 48 && i >= 0; n++, i--) {
            float v = f(s, i);
            if (v > 0) return v * expf(-(float)((P - (s->start + (LL)i * s->stepS)) / SR) * decay);
        }
    }
    return 0;
}
static float win(double x, double a, double b, double f) { return smooth(a, a + f, x) * (1 - smooth(b - f, b, x)); }
static void txt(PU *u, int sl, int row, float cx, float cy, float size, float a, int style, float p1) {
    float *t = u->tx[sl]; t[0] = row; t[1] = cx; t[2] = cy; t[3] = size; t[4] = a; t[5] = style; t[6] = p1;
}
static float energyOf(const Sec *s, float x) { return s->type == AMB ? 0.2f : s->type == BUILD ? 0.3f + 0.5f * x : s->type == DROP ? 0.9f : 0.4f; }

static void fill_su(SU *a, const Sec *s, double tloc, double dur) {
    memcpy(a->p, s->p, sizeof s->p); memcpy(a->pal, s->pal, sizeof s->pal);
    a->t = tloc; a->dur = dur; a->kal = s->kal; a->fish = s->fish; a->roll = s->roll; a->seed = (float)(s->k % 977);
}

// computes everything for sample position P; returns scene count (1, or 2 while transitioning)
static int frame_state(double P, SU *A, SU *B, PU *pu, int *fa, int *fb, float aspect) {
    static LL k = 0;
    if (P < plan(&PV, k)->start) k = 0;
    while (P >= plan(&PV, k + 1)->start) k++;
    Sec *s = plan(&PV, k), *n = plan(&PV, k + 1), *pv = k ? plan(&PV, k - 1) : 0;
    memset(A, 0, sizeof *A); memset(B, 0, sizeof *B); memset(pu, 0, sizeof *pu);
    double tsec = (P - s->start) / SR, len = 128.0 * s->stepS / SR;
    double tin = pv ? 16.0 * pv->stepS / SR : 0, tout = 16.0 * s->stepS / SR;
    double beats = (P - s->start) / (4.0 * s->stepS);
    float x = (float)(tsec / len);
    SU base = {{0}};
    base.beat = beats; base.bar = beats / 4;
    base.kick = envAt(k, P, kickv, 7); base.snare = fmaxf(envAt(k, P, clapv, 6), envAt(k, P, rollv, 10));
    base.hat = fmaxf(envAt(k, P, hatv, 25), envAt(k, P, ohatv, 8)); base.bass = envAt(k, P, bassEnv, 8);
    base.energy = energyOf(s, x); base.gt = fmod(P / SR, 600.0);
    *A = base; *B = base;
    fill_su(A, s, tsec + tin, len + tin + tout);
    *fa = s->fam;
    int ns = 1; float m = 0;
    if (tsec > len - tout) {                       // transition into the next world
        m = (float)((tsec - (len - tout)) / tout);
        fill_su(B, n, tsec - (len - tout), 128.0 * n->stepS / SR + 2 * tout);
        *fb = n->fam; ns = 2;
    }
    pu->gt = base.gt; pu->x = m; pu->trans = n->trans;
    pu->kick = base.kick; pu->snare = base.snare; pu->energy = base.energy;
    float w = smooth(0.2f, 0.8f, m);
    pu->ca = s->ca + (n->ca - s->ca) * w; pu->grain = s->grain + (n->grain - s->grain) * w;
    pu->crt = s->crt + (n->crt - s->crt) * w; pu->bloom = s->bloom + (n->bloom - s->bloom) * w;
    pu->flash = (s->type == DROP && s->prevType != DROP) ? expf(-tsec * 2.5f) : 0;
    pu->glitch = n->trans == 2 ? 0.8f * expf(-fabsf(m - 0.5f) * 6) * (m > 0) : 0;
    pu->fade = smooth(0, 3, P / SR);
    for (int i = 0; i < NROWS; i++) pu->tw[i] = ROWW[i];
    float sz = fminf(1.f, aspect / 1.9f);
    if (k == 0) {
        float bar = beats / 4;
        txt(pu, 0, 0, 0, 0.1f, 0.62f * sz, win(bar, 1.5, 7.6, 1.2), 1, 0);
        txt(pu, 1, 1, 0, -0.32f, 0.15f * sz, win(bar, 3, 7.5, 0.8), 0, clampf((bar - 3) / 1.5f, 0, 1));
    } else {
        txt(pu, 2, 2 + (int)(k & 1), -aspect + 0.14f, -0.86f, 0.1f, win(tsec, 0.6, 8.5, 0.5), 4, clampf((tsec - 0.8f) / 2.2f, 0, 1));
        if (s->fam == F_SYNTH) {
            float size = 0.36f * sz, q0 = -aspect / size * ROWH, q1 = ROWW[4 + (k & 1)] + aspect / size * ROWH;
            txt(pu, 0, 4 + (int)(k & 1), 0, -0.5f, size, win(tsec, 0, len, 0.6), 2, q0 + (q1 - q0) * clampf((tsec - 0.3f) / (len - 0.8f), 0, 1));
        }
    }
    return ns;
}

// ============================================================================
//  METAL
// ============================================================================
static id dev, queue, lib, PSO[NFAM + 1], texA, texB, textTex;
static int sceneW, sceneH;
static const float RSCALE[] = {1.0f, 0.8f, 0.667f, 0.5f, 0.4f, 0.333f, 0.25f};

static id nsstr(const char *s) { return M(id, const char *)(CL("NSString"), SL("stringWithUTF8String:"), s); }
static const char *cstr(id s) { return M(const char *)(s, SL("UTF8String")); }
static id newobj(const char *c) { return M(id)(M(id)(CL(c), SL("alloc")), SL("init")); }
static id idx0(id arr) { return M(id, UL)(arr, SL("objectAtIndexedSubscript:"), 0); }
static id newtex(UL fmt, int w, int h, int mips, UL usage, UL storage) {
    id d = M(id, UL, UL, UL, BOOL)(CL("MTLTextureDescriptor"), SL("texture2DDescriptorWithPixelFormat:width:height:mipmapped:"), fmt, w, h, mips);
    M(void, UL)(d, SL("setUsage:"), usage);
    M(void, UL)(d, SL("setStorageMode:"), storage);
    return M(id, id)(dev, SL("newTextureWithDescriptor:"), d);
}
static void *mkpipe(void *arg) {
    long i = (long)arg;
    void *pool = objc_autoreleasePoolPush();
    id pd = newobj("MTLRenderPipelineDescriptor");
    M(void, id)(pd, SL("setVertexFunction:"), M(id, id)(lib, SL("newFunctionWithName:"), nsstr("vs")));
    M(void, id)(pd, SL("setFragmentFunction:"), M(id, id)(lib, SL("newFunctionWithName:"), nsstr(PNAME[i])));
    M(void, UL)(idx0(M(id)(pd, SL("colorAttachments"))), SL("setPixelFormat:"), i == P_POST ? 81 : 115);
    id err = 0;
    PSO[i] = M(id, id, id *)(dev, SL("newRenderPipelineStateWithDescriptor:error:"), pd, &err);
    if (!PSO[i]) fprintf(stderr, "pipeline %s: %s\n", PNAME[i], err ? cstr(M(id)(err, SL("localizedDescription"))) : "?");
    objc_autoreleasePoolPop(pool);
    return 0;
}
static void gen_mips(id tex) {
    id cb = M(id)(queue, SL("commandBuffer"));
    id bl = M(id)(cb, SL("blitCommandEncoder"));
    M(void, id)(bl, SL("generateMipmapsForTexture:"), tex);
    M(void)(bl, SL("endEncoding"));
    M(void)(cb, SL("commit"));
}
// rasterize one line of text into an atlas row
static void text_row(int r, const char *s, const char *font, float size, float kern) {
    unsigned char *buf = calloc(ATW, ROWH);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(buf, ATW, ROWH, 8, ATW, cs, kCGImageAlphaNone);
    CGContextSetGrayFillColor(ctx, 1, 1);
    CFStringRef fn = CFStringCreateWithCString(0, font, kCFStringEncodingUTF8);
    CTFontRef f = CTFontCreateWithName(fn, size, 0);
    CFNumberRef kn = CFNumberCreate(0, kCFNumberFloatType, &kern);
    const void *keys[] = {kCTFontAttributeName, kCTForegroundColorFromContextAttributeName, kCTKernAttributeName};
    const void *vals[] = {f, kCFBooleanTrue, kn};
    CFDictionaryRef attr = CFDictionaryCreate(0, keys, vals, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFStringRef str = CFStringCreateWithCString(0, s, kCFStringEncodingUTF8);
    CFAttributedStringRef as = CFAttributedStringCreate(0, str, attr);
    CTLineRef line = CTLineCreateWithAttributedString(as);
    ROWW[r] = fmin(CTLineGetTypographicBounds(line, 0, 0, 0), ATW - 512);
    CGContextSetTextPosition(ctx, 256, (ROWH - CTFontGetCapHeight(f)) * 0.5);
    CTLineDraw(line, ctx);
    CFRelease(line); CFRelease(as); CFRelease(str); CFRelease(attr); CFRelease(kn); CFRelease(f); CFRelease(fn);
    CGContextRelease(ctx); CGColorSpaceRelease(cs);
    Region rg = {0, (UL)r * ROWH, 0, ATW, ROWH, 1};
    M(void, Region, UL, const void *, UL)(textTex, SL("replaceRegion:mipmapLevel:withBytes:bytesPerRow:"), rg, 0, buf, ATW);
    free(buf);
}
static void rows_for(LL k) {           // caption + poem of section k go into rows 2/3 and 4/5
    Sec *s = plan(&PV, k);
    text_row(2 + (int)(k & 1), s->cap, "AvenirNext-Medium", 96, 14);
    text_row(4 + (int)(k & 1), s->poem, "Futura-Bold", 110, 2);
}
static void update_rows(LL k) {
    if (rowsFor >= k + 1) return;
    if (rowsFor < k) rows_for(k);
    rows_for(k + 1);
    rowsFor = k + 1;
    gen_mips(textTex);
}

static int gfx_init(void) {
    dev = MTLCreateSystemDefaultDevice();
    if (!dev) { fprintf(stderr, "no Metal device\n"); return 0; }
    queue = M(id)(dev, SL("newCommandQueue"));
    char *src = malloc(SH_LEN + 1);
    size_t n = compression_decode_buffer((uint8_t *)src, SH_LEN, SHZ, SHZ_LEN, 0, COMPRESSION_LZMA);
    src[n] = 0;
    id opt = newobj("MTLCompileOptions");
    M(void, BOOL)(opt, SL("setFastMathEnabled:"), 1);
    id err = 0;
    lib = M(id, id, id, id *)(dev, SL("newLibraryWithSource:options:error:"), nsstr(src), opt, &err);
    free(src);
    if (!lib) { fprintf(stderr, "shader: %s\n", err ? cstr(M(id)(err, SL("localizedDescription"))) : "?"); return 0; }
    pthread_t th[NFAM + 1];
    for (long i = 0; i <= NFAM; i++) pthread_create(&th[i], 0, mkpipe, (void *)i);
    textTex = newtex(10, ATW, ROWH * NROWS, 1, 1, 0);
    plan_init(&PV);
    text_row(0, "HYPERDRIFT", "Futura-Bold", 190, 34);
    text_row(1, "an endless voyage   /   no two worlds alike   /   esc returns you to earth", "AvenirNext-UltraLight", 100, 5);
    for (int i = 0; i <= NFAM; i++) pthread_join(th[i], 0);
    for (int i = 0; i <= NFAM; i++) if (!PSO[i]) return 0;
    return 1;
}
static void scene_size(int w, int h) {
    if (w == sceneW && h == sceneH) return;
    if (texA) { M(void)(texA, SL("release")); M(void)(texB, SL("release")); }
    texA = newtex(115, w, h, 1, 5, 2); texB = newtex(115, w, h, 1, 5, 2);
    sceneW = w; sceneH = h;
}
static void pass(id cb, id dst, int pipe, void *u, UL ulen, id t0, id t1, id t2) {
    id rp = M(id)(CL("MTLRenderPassDescriptor"), SL("renderPassDescriptor"));
    id a0 = idx0(M(id)(rp, SL("colorAttachments")));
    M(void, id)(a0, SL("setTexture:"), dst);
    M(void, UL)(a0, SL("setLoadAction:"), 0);
    M(void, UL)(a0, SL("setStoreAction:"), 1);
    id e = M(id, id)(cb, SL("renderCommandEncoderWithDescriptor:"), rp);
    M(void, id)(e, SL("setRenderPipelineState:"), PSO[pipe]);
    M(void, const void *, UL, UL)(e, SL("setFragmentBytes:length:atIndex:"), u, ulen, 0);
    if (t0) M(void, id, UL)(e, SL("setFragmentTexture:atIndex:"), t0, 0);
    if (t1) M(void, id, UL)(e, SL("setFragmentTexture:atIndex:"), t1, 1);
    if (t2) M(void, id, UL)(e, SL("setFragmentTexture:atIndex:"), t2, 2);
    M(void, UL, UL, UL)(e, SL("drawPrimitives:vertexStart:vertexCount:"), 3, 0, 3);
    M(void)(e, SL("endEncoding"));
}
static int force_fam = -1;
static void encode_frame(id cb, double P, id dst, int dw, int dh, float scale) {
    SU A, B; PU pu; int fa = 0, fb = 0;
    int ns = frame_state(P, &A, &B, &pu, &fa, &fb, (float)dw / dh);
    if (force_fam >= 0) fa = fb = force_fam;
    scene_size((int)(dw * scale + 0.5f), (int)(dh * scale + 0.5f));
    A.res[0] = B.res[0] = sceneW; A.res[1] = B.res[1] = sceneH;
    pass(cb, texA, fa, &A, sizeof A, 0, 0, 0);
    if (ns > 1) pass(cb, texB, fb, &B, sizeof B, 0, 0, 0);
    id bl = M(id)(cb, SL("blitCommandEncoder"));
    M(void, id)(bl, SL("generateMipmapsForTexture:"), texA);
    if (ns > 1) M(void, id)(bl, SL("generateMipmapsForTexture:"), texB);
    M(void)(bl, SL("endEncoding"));
    pu.res[0] = dw; pu.res[1] = dh;
    if (ns == 1) pu.x = 0;
    pass(cb, dst, P_POST, &pu, sizeof pu, texA, ns > 1 ? texB : texA, textTex);
}

// ============================================================================
//  AUDIO OUTPUT + CLOCK
// ============================================================================
static AudioQueueRef AQ;
static double t0_offset, clock_t0;
static int audio_ok;
static void aq_cb(void *ud, AudioQueueRef q, AudioQueueBufferRef b) {
    synth((float *)b->mAudioData, b->mAudioDataBytesCapacity / 8);
    b->mAudioDataByteSize = b->mAudioDataBytesCapacity;
    AudioQueueEnqueueBuffer(q, b, 0, 0);
}
static void audio_start(double start, int mute) {
    synth_init();
    if (start > 0) {                                     // jump ahead: events only, then silence the voices
        synth(0, (int)(start * SR));
        memset(VO, 0, sizeof VO); G.kt = G.ct = G.ht = G.ot = G.it = -1; G.fall = -1;
    }
    t0_offset = G.n / (double)SR;
    AudioStreamBasicDescription f = {SR, kAudioFormatLinearPCM, kLinearPCMFormatFlagIsFloat | kLinearPCMFormatFlagIsPacked, 8, 1, 8, 2, 32, 0};
    if (AudioQueueNewOutput(&f, aq_cb, 0, 0, 0, 0, &AQ)) return;
    for (int i = 0; i < 3; i++) { AudioQueueBufferRef b; AudioQueueAllocateBuffer(AQ, 1024 * 8, &b); aq_cb(0, AQ, b); }
    if (mute) AudioQueueSetParameter(AQ, kAudioQueueParam_Volume, 0);
    audio_ok = AudioQueueStart(AQ, 0) == 0;
}
static double now(void) {
    static mach_timebase_info_data_t tb; if (!tb.denom) mach_timebase_info(&tb);
    return mach_absolute_time() * (double)tb.numer / tb.denom * 1e-9;
}
static double play_pos(void) {                            // playback position in samples
    static double last;
    double t = (t0_offset + now() - clock_t0) * SR;
    if (audio_ok) {
        AudioTimeStamp ts;
        t = t0_offset * SR;
        if (AudioQueueGetCurrentTime(AQ, 0, &ts, 0) == 0 && (ts.mFlags & kAudioTimeStampSampleTimeValid)) t += ts.mSampleTime;
    }
    if (t < last) t = last;
    return last = t;
}

// ============================================================================
//  DEV TOOLS (offscreen frames, contact sheets, audio render, benchmark)
// ============================================================================
#ifdef DEV
static void save_png(const char *png, unsigned char *px, int w, int h) {
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(px, w, h, 8, w * 4, cs, kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
    CGImageRef img = CGBitmapContextCreateImage(ctx);
    CFStringRef ps = CFStringCreateWithCString(0, png, kCFStringEncodingUTF8);
    CFURLRef url = CFURLCreateWithFileSystemPath(0, ps, kCFURLPOSIXPathStyle, 0);
    CGImageDestinationRef d = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, 0);
    CGImageDestinationAddImage(d, img, 0); CGImageDestinationFinalize(d);
    CFRelease(d); CFRelease(url); CFRelease(ps); CGImageRelease(img); CGContextRelease(ctx); CGColorSpaceRelease(cs);
}
static double render_off(double t, int w, int h, float scale, unsigned char *dst) {
    void *pool = objc_autoreleasePoolPush();
    static id out; static int ow, oh;
    if (!out || ow != w || oh != h) { out = newtex(81, w, h, 0, 5, 0); ow = w; oh = h; }
    double P = t * SR;
    LL k = 0; while (P >= plan(&PV, k + 1)->start) k++;
    update_rows(k);
    id cb = M(id)(queue, SL("commandBuffer"));
    encode_frame(cb, P, out, w, h, scale);
    M(void)(cb, SL("commit")); M(void)(cb, SL("waitUntilCompleted"));
    double gpu = M(double)(cb, SL("GPUEndTime")) - M(double)(cb, SL("GPUStartTime"));
    if (dst) { Region rg = {0, 0, 0, w, h, 1}; M(void, void *, UL, Region, UL)(out, SL("getBytes:bytesPerRow:fromRegion:mipmapLevel:"), dst, w * 4, rg, 0); }
    objc_autoreleasePoolPop(pool);
    return gpu;
}
static int dev_main(int argc, char **argv) {
    const char *e = getenv("FAM"); if (e) force_fam = atoi(e);
    if (!strcmp(argv[1], "--plan")) {                   // list sections
        plan_init(&PV);
        for (LL k = 0; k < atoi(argv[2]); k++) {
            Sec *s = plan(&PV, k);
            fprintf(stderr, "%3lld t=%7.1f %-5s bpm=%3d key=%2d mode=%d pad=%d fam=%-14s trans=%d kal=%.0f crt=%d lead=%d  %s\n", k, s->start / (double)SR,
                    (const char *[]){"AMB", "BUILD", "DROP", "BRK"}[s->type], SR * 15 / s->stepS, s->root, s->mode, s->padType, FNAME[s->fam], s->trans, s->kal, s->crt, s->lead, s->poem);
        }
        return 0;
    }
    if (!strcmp(argv[1], "--wav")) {                    // seconds out.wav
        double secs = atof(argv[2]); synth_init();
        if (getenv("MUTE")) MUTE = strtoul(getenv("MUTE"), 0, 0);
        LL N = (LL)(secs * SR); float *buf = malloc(N * 8);
        for (LL i = 0; i < N; i += 1024) synth(buf + 2 * i, (int)fminl(1024, N - i));
        FILE *f = fopen(argv[3], "wb");
        unsigned hdr[11] = {0x46464952, 36 + N * 4, 0x45564157, 0x20746d66, 16, 0x00020001, SR, SR * 4, 0x00100004, 0x61746164, N * 4};
        fwrite(hdr, 4, 11, f);
        for (LL i = 0; i < 2 * N; i++) { short v = (short)lrintf(clampf(buf[i], -1, 1) * 32767); fwrite(&v, 2, 1, f); }
        fclose(f);
        for (LL a = 0; a < N; a += 10 * SR) {
            double s2 = 0, p = 0; LL b = a + 10 * SR < N ? a + 10 * SR : N;
            for (LL i = a; i < b; i++) for (int c = 0; c < 2; c++) { double x = buf[2 * i + c]; s2 += x * x; if (fabs(x) > p) p = fabs(x); }
            fprintf(stderr, "t=%4lld rms %6.1f dB peak %6.1f dB\n", a / SR, 10 * log10(s2 / (2 * (b - a)) + 1e-12), 20 * log10(p + 1e-12));
        }
        fprintf(stderr, "max voices %d stolen %d\n", MAXON, STOLEN);
        return 0;
    }
    if (!gfx_init()) return 1;
    if (!strcmp(argv[1], "--shot")) {                   // t out.png [w h]
        int w = argc > 5 ? atoi(argv[4]) : 1280, h = argc > 5 ? atoi(argv[5]) : 540;
        unsigned char *px = malloc((size_t)w * h * 4);
        fprintf(stderr, "gpu %.2f ms\n", render_off(atof(argv[2]), w, h, 1, px) * 1000);
        save_png(argv[3], px, w, h);
        return 0;
    }
    if (!strcmp(argv[1], "--sheet")) {                  // out cols rows w h t0 dt
        int cols = atoi(argv[3]), rows = atoi(argv[4]), w = atoi(argv[5]), h = atoi(argv[6]);
        double t0 = atof(argv[7]), dt = atof(argv[8]);
        int W = cols * (w + 4), H = rows * (h + 4);
        unsigned char *sh = calloc((size_t)W * H, 4), *fr = malloc((size_t)w * h * 4);
        for (int k = 0; k < cols * rows; k++) {
            render_off(t0 + k * dt, w, h, 1, fr);
            int ox = (k % cols) * (w + 4), oy = (k / cols) * (h + 4);
            for (int y = 0; y < h; y++) memcpy(sh + ((size_t)(oy + y) * W + ox) * 4, fr + (size_t)y * w * 4, w * 4);
        }
        save_png(argv[2], sh, W, H);
        return 0;
    }
    if (!strcmp(argv[1], "--bench")) {                  // w h : each family mid-scene
        int w = atoi(argv[2]), h = atoi(argv[3]);
        for (int f = 0; f < NFAM; f++) {
            force_fam = f; double sum = 0;
            for (int i = 0; i < 24; i++) { double g = render_off(40 + i / 60.0, w, h, 1, 0); if (i >= 4) sum += g; }
            fprintf(stderr, "%-15s %.2f ms @ %dx%d\n", FNAME[f], sum / 20 * 1000, w, h);
        }
        return 0;
    }
    return 1;
}
#endif

// ============================================================================
//  WINDOW + MAIN LOOP
// ============================================================================
static BOOL yes(id s, SEL c) { return 1; }

int main(int argc, char **argv) {
    int windowed = 0, mute = 0;
    double start = 0, quit_after = 0;
    RUNSEED = hsh((unsigned)mach_absolute_time() ^ (unsigned)(mach_absolute_time() >> 32));
#ifdef DEV
    RUNSEED = getenv("SEED") ? (unsigned)atoi(getenv("SEED")) : 1234;
    if (argc > 2 && argv[1][0] == '-' && argv[1][1] == '-') return dev_main(argc, argv);
#endif
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-w")) windowed = 1;
        else if (!strcmp(argv[i], "-m")) mute = 1;
        else if (!strcmp(argv[i], "-t") && i + 1 < argc) start = atof(argv[++i]);
        else if (!strcmp(argv[i], "-s") && i + 1 < argc) RUNSEED = (unsigned)strtoul(argv[++i], 0, 0);
        else if (!strcmp(argv[i], "-q") && i + 1 < argc) quit_after = atof(argv[++i]);
        else { fprintf(stderr, "usage: %s [-w windowed] [-m mute] [-t start_seconds] [-s seed]   (ESC quits)\n", argv[0]); return 1; }
    }

    id app = M(id)(CL("NSApplication"), SL("sharedApplication"));
    M(void, long)(app, SL("setActivationPolicy:"), 0);
    if (!gfx_init()) return 1;

    Class wc = objc_allocateClassPair((Class)objc_getClass("NSWindow"), "HDWindow", 0);
    class_addMethod(wc, SL("canBecomeKeyWindow"), (IMP)yes, "B@:");
    class_addMethod(wc, SL("canBecomeMainWindow"), (IMP)yes, "B@:");
    objc_registerClassPair(wc);
    id screen = M(id)(CL("NSScreen"), SL("mainScreen"));
    CGRect sf = M(CGRect)(screen, SL("frame"));
    CGRect rect = windowed ? CGRectMake(sf.origin.x + sf.size.width * 0.15, sf.origin.y + sf.size.height * 0.15, sf.size.width * 0.7, sf.size.height * 0.7) : sf;
    id win = M(id, CGRect, UL, UL, BOOL)(M(id)((id)wc, SL("alloc")), SL("initWithContentRect:styleMask:backing:defer:"), rect, windowed ? 15 : 0, 2, 0);
    M(void, BOOL)(win, SL("setReleasedWhenClosed:"), 0);
    M(void, id)(win, SL("setTitle:"), nsstr("HYPERDRIFT"));
    M(void, id)(win, SL("setBackgroundColor:"), M(id)(CL("NSColor"), SL("blackColor")));
    id layer = M(id)(CL("CAMetalLayer"), SL("layer"));
    M(void, id)(layer, SL("setDevice:"), dev);
    M(void, UL)(layer, SL("setPixelFormat:"), 81);
    M(void, BOOL)(layer, SL("setFramebufferOnly:"), 1);
    id view = M(id)(win, SL("contentView"));
    M(void, id)(view, SL("setLayer:"), layer);
    M(void, BOOL)(view, SL("setWantsLayer:"), 1);
    M(void)(app, SL("finishLaunching"));
    M(void, id)(win, SL("makeKeyAndOrderFront:"), 0);
    M(void, BOOL)(app, SL("activateIgnoringOtherApps:"), 1);
    if (!windowed) {
        M(void, long)(win, SL("setLevel:"), 25);
        M(void, UL)(app, SL("setPresentationOptions:"), (1 << 1) | (1 << 3));
        M(void)(CL("NSCursor"), SL("hide"));
    }
    id past = M(id)(CL("NSDate"), SL("distantPast"));
    double bs = M(double)(win, SL("backingScaleFactor"));
    CGRect vb = M(CGRect)(view, SL("bounds"));
    int lvl = 0; while (lvl < 6 && vb.size.height * bs * RSCALE[lvl] > 1250) lvl++;
    double gsum = 0; int gcount = 0, calm = 0;
    id prevcb = 0;

    audio_start(start, mute);
    clock_t0 = now();
    for (int quit = 0; !quit;) {
        void *pool = objc_autoreleasePoolPush();
        id ev;
        while ((ev = M(id, UL, id, id, BOOL)(app, SL("nextEventMatchingMask:untilDate:inMode:dequeue:"), ~0UL, past, NSDefaultRunLoopMode, 1))) {
            if (M(UL)(ev, SL("type")) == 10) {
#ifdef DEV
                fprintf(stderr, "key %d\n", M(unsigned short)(ev, SL("keyCode")));
#endif
                if (M(unsigned short)(ev, SL("keyCode")) == 53) quit = 1;
                continue;
            }
            M(void, id)(app, SL("sendEvent:"), ev);
        }
        if (windowed && !M(BOOL)(win, SL("isVisible"))) quit = 1;
        if (quit_after > 0 && now() - clock_t0 > quit_after) quit = 1;
#ifdef DEV
        if (quit) fprintf(stderr, "quit at %.2f\n", now() - clock_t0);
#endif
        double P = play_pos();
        { LL k = 0; static LL kc; if (P < plan(&PV, kc)->start) kc = 0; while (P >= plan(&PV, kc + 1)->start) kc++; k = kc; update_rows(k); }
        bs = M(double)(win, SL("backingScaleFactor"));
        vb = M(CGRect)(view, SL("bounds"));
        int dw = (int)(vb.size.width * bs), dh = (int)(vb.size.height * bs);
        if (dw > 0 && dh > 0 && !quit) {
            M(void, double)(layer, SL("setContentsScale:"), bs);
            M(void, CGSize)(layer, SL("setDrawableSize:"), CGSizeMake(dw, dh));
            if (prevcb) {
                if (M(UL)(prevcb, SL("status")) == 4) { gsum += M(double)(prevcb, SL("GPUEndTime")) - M(double)(prevcb, SL("GPUStartTime")); gcount++; }
                M(void)(prevcb, SL("release")); prevcb = 0;
            }
            if (gcount >= 20) {
                double g = gsum / gcount; gsum = 0; gcount = 0;
                if (g > 0.0075 && lvl < 6) { lvl++; calm = 0; }
                else if (g < 0.0033 && lvl > 0 && ++calm > 8) { lvl--; calm = 0; }
            }
            id drawable = M(id)(layer, SL("nextDrawable"));
            if (drawable) {
                id cb = M(id)(queue, SL("commandBuffer"));
                encode_frame(cb, P, M(id)(drawable, SL("texture")), dw, dh, RSCALE[lvl]);
                M(void, id)(cb, SL("presentDrawable:"), drawable);
                M(void)(cb, SL("commit"));
                prevcb = M(id)(cb, SL("retain"));
#ifdef DEV
                static int fr; static double ft; fr++;
                if (now() - ft > 1) { fprintf(stderr, "t=%.1f fps=%d scene=%dx%d\n", P / SR, fr, sceneW, sceneH); fr = 0; ft = now(); }
#endif
            }
        }
        objc_autoreleasePoolPop(pool);
    }
    if (AQ) AudioQueueDispose(AQ, 1);
    return 0;
}
