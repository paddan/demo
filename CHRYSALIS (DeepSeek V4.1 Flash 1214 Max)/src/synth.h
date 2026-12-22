// CHRYSALIS | the evolving synthesizer: 8-bit pulses -> analog pads -> widescreen synthwave.
// Everything is generated per sample from the shared score. 48 kHz stereo.
#ifndef SYNTH_H
#define SYNTH_H

#include <stdint.h>
#include <string.h>
#include <math.h>
#include "score.h"

#define TAU 6.28318530717958647692f
#define PI_F 3.14159265358979323846f
#define NSYNTHV 48
#ifndef MASTER_GAIN
#define MASTER_GAIN 0.72f
#endif
#ifndef MASTER_CURVE
#define MASTER_CURVE 1.0f
#endif

static inline float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static inline float satf(float x) { return clampf(x, 0.f, 1.f); }
static inline float lerpf(float a, float b, float t) { return a + (b - a) * t; }
static inline float mtof(float m) { return 440.f * powf(2.f, (m - 69.f) / 12.f); }

// --- oscillators ------------------------------------------------------------
static inline float blep(float t, float dt) {
    if (t < dt) { t /= dt; return t + t - t * t - 1.f; }
    if (t > 1.f - dt) { t = (t - 1.f) / dt; return t * t + t + t + 1.f; }
    return 0.f;
}
static inline float osc_saw(float *ph, float dt) {
    float p = *ph;
    float s = 2.f * p - 1.f - blep(p, dt);
    p += dt; if (p >= 1.f) p -= 1.f;
    *ph = p;
    return s;
}
// duty = fraction of the cycle spent high. Zero-mean band-limited pulse.
static inline float osc_pulse(float *ph, float dt, float duty) {
    float p = *ph, p2 = p + duty;
    if (p2 >= 1.f) p2 -= 1.f;
    float a = 2.f * p - 1.f - blep(p, dt);
    float b = 2.f * p2 - 1.f - blep(p2, dt);
    p += dt; if (p >= 1.f) p -= 1.f;
    *ph = p;
    return 0.5f * (a - b);
}
static inline float fast_g(float fc) {
    fc = clampf(fc, 25.f, 16500.f);
    float x = PI_F * fc / SAMPLE_RATE;
    float x2 = x * x;
    return x * (1.f + x2 * (0.3333333f + x2 * 0.1333333f));
}
typedef struct { float a, b; } SVF;
static inline float svf_lp(SVF *s, float x, float g, float k) {
    float a1 = 1.f / (1.f + g * (g + k)), a2 = g * a1, a3 = g * a2;
    float v3 = x - s->b, v1 = a1 * s->a + a2 * v3, v2 = s->b + a2 * s->a + a3 * v3;
    s->a = 2.f * v1 - s->a; s->b = 2.f * v2 - s->b;
    return v2;
}
static inline float svf_bp(SVF *s, float x, float g, float k) {
    float a1 = 1.f / (1.f + g * (g + k)), a2 = g * a1, a3 = g * a2;
    float v3 = x - s->b, v1 = a1 * s->a + a2 * v3, v2 = s->b + a2 * s->a + a3 * v3;
    s->a = 2.f * v1 - s->a; s->b = 2.f * v2 - s->b;
    return v1;
}

// --- music data -------------------------------------------------------------
static const int CH_ROOT[4] = { 38, 34, 41, 36 };       // D2, Bb1, F2, C2
static const int PADCH[4][5] = {
    { 50, 57, 62, 65, 69 }, // Dm(add9-ish)
    { 46, 53, 57, 62, 65 }, // Bbmaj7
    { 41, 48, 53, 57, 60 }, // F
    { 48, 55, 62, 64, 67 }, // C(add9)
};
static const int ARPCH[4][6] = {
    { 62, 65, 69, 74, 77, 81 }, // D F A D F A
    { 58, 62, 65, 70, 74, 77 }, // Bb D F Bb D F
    { 65, 69, 72, 77, 81, 84 }, // F A C F A C
    { 60, 64, 67, 72, 76, 79 }, // C E G C E G
};
static const unsigned char ARP16[16] = { 0, 2, 4, 1, 3, 5, 4, 2, 0, 2, 4, 1, 3, 5, 4, 2 };
static const float ARP_PAN[16] = { -0.55f, 0.35f, -0.25f, 0.55f, 0.10f, -0.45f, 0.50f, -0.20f,
                                    0.55f, -0.35f, 0.25f, -0.55f, -0.10f, 0.45f, -0.50f, 0.20f };

typedef struct { unsigned char bar, pos, note, len, vel; } Mel;
// The "Chrysalis" theme: used as a raw pulse melody in Age I and as an analog lead in Age II.
static const Mel MEL_MAIN[] = {
    {0,0,74,6,96},{0,6,77,2,84},{0,8,81,6,98},{0,14,79,2,84},
    {1,0,77,4,92},{1,4,76,4,88},{1,8,74,12,96},
    {2,0,74,4,92},{2,4,77,4,90},{2,8,82,6,98},{2,14,81,2,86},
    {3,0,79,4,92},{3,4,77,4,88},{3,8,74,10,94},{3,14,77,2,84},
    {4,0,81,4,98},{4,4,79,4,90},{4,8,77,6,94},{4,14,76,2,84},
    {5,0,77,4,92},{5,4,81,4,94},{5,8,84,6,100},{5,14,81,2,88},
    {6,0,79,4,94},{6,4,76,4,88},{6,8,79,4,92},{6,12,81,4,96},
    {7,0,79,8,98},{7,8,76,4,88},{7,12,74,4,88},
};
// Awakening: long, weightless notes over Dm Bb F C.
static const Mel MEL_AWK[] = {
    {0,0,81,8,98},{0,8,79,4,90},{0,12,77,4,88},
    {1,0,76,4,88},{1,4,77,4,90},{1,8,74,14,96},
    {2,0,77,8,96},{2,8,74,4,88},{2,12,77,4,90},
    {3,0,79,4,90},{3,4,81,4,92},{3,8,82,12,100},
    {4,0,81,4,98},{4,4,84,4,100},{4,8,81,4,92},{4,12,77,4,88},
    {5,0,79,4,92},{5,4,81,4,94},{5,8,79,4,90},{5,12,76,4,86},
    {6,0,74,4,90},{6,4,76,4,90},{6,8,79,4,94},{6,12,81,4,96},
    {7,0,79,14,98},
};
// Hyperbloom: bright syncopated lift over F C Dm Bb F.
static const Mel MEL_BLOOM[] = {
    {0,0,81,4,96},{0,4,79,2,86},{0,6,77,2,86},{0,8,81,4,94},{0,12,84,4,98},
    {1,0,81,4,92},{1,4,84,4,96},{1,8,86,6,100},{1,14,84,2,88},
    {2,0,79,4,94},{2,4,76,4,88},{2,8,79,4,92},{2,12,84,4,96},
    {3,0,86,4,98},{3,4,84,4,94},{3,8,79,8,94},{3,14,79,2,86},
    {4,0,81,4,94},{4,4,77,4,90},{4,8,81,4,94},{4,12,86,4,98},
    {5,0,84,4,96},{5,4,81,4,92},{5,8,77,6,90},{5,14,81,2,88},
    {6,0,82,4,94},{6,4,81,4,92},{6,8,77,4,88},{6,12,74,4,86},
    {7,0,77,4,90},{7,4,79,4,92},{7,8,82,6,96},{7,14,84,2,92},
    {8,0,81,4,96},{8,4,84,4,98},{8,8,86,6,100},{8,14,84,2,90},
    {9,0,81,4,94},{9,4,79,4,90},{9,8,77,8,92},
};
// Skyway: the widescreen theme, F C Dm Bb.
static const Mel MEL_SKY[] = {
    {0,0,77,4,94},{0,4,81,4,96},{0,8,84,6,100},{0,14,81,2,88},
    {1,0,79,4,94},{1,4,81,4,96},{1,8,77,10,96},
    {2,0,79,4,94},{2,4,76,4,88},{2,8,79,4,92},{2,12,84,4,98},
    {3,0,86,4,100},{3,4,84,4,96},{3,8,79,8,94},{3,14,79,2,86},
    {4,0,81,4,96},{4,4,77,4,90},{4,8,81,4,94},{4,12,86,4,100},
    {5,0,84,4,98},{5,4,81,4,94},{5,8,77,8,92},{5,14,81,2,88},
    {6,0,86,4,100},{6,4,84,4,96},{6,8,82,4,94},{6,12,81,4,92},
    {7,0,79,4,94},{7,4,77,4,90},{7,8,74,6,90},{7,14,79,2,88},
};
// Apotheosis: final ascent over Bb F C Dm.
static const Mel MEL_APO[] = {
    {0,0,86,4,98},{0,4,89,4,100},{0,8,86,4,96},{0,12,84,4,94},
    {1,0,82,4,92},{1,4,86,4,96},{1,8,89,8,100},
    {2,0,89,4,100},{2,4,84,4,94},{2,8,81,4,92},{2,12,84,4,96},
    {3,0,86,4,98},{3,4,84,4,94},{3,8,81,8,94},
    {4,0,84,4,96},{4,4,79,4,90},{4,8,76,4,88},{4,12,79,4,92},
    {5,0,84,4,96},{5,4,86,4,98},{5,8,88,8,100},
    {6,0,86,6,98},{6,6,81,2,88},{6,8,77,4,90},{6,12,81,4,94},
    {7,0,81,4,94},{7,4,84,4,96},{7,8,86,4,98},{7,12,81,4,92},
};

// --- voices -----------------------------------------------------------------
typedef struct {
    int on, type, wave;
    float t, amp, f, dur, dec, att, panL, panR, sendD, sendR;
    float ph, ph2;
    float duty, cut, fenv, cutDec, g;
    SVF flt;
    float fmRatio, fmIdx, fmDec;
    int midi[3];
} Voice;

typedef struct {
    int on, target, chord;
    float env, gain, t, g;
    float f[5], ph[5][7];
    SVF fltL, fltR;
} Pad;

typedef struct {
    long long n;
    int last_ev;
    uint32_t rng;
    float beat, en;
    // drums
    int kOn, sOn, hOn, hoOn, cOn, iOn, rOn, dataOn;
    float kt, kvel, kPh;
    float st, svel, sPh, sPh2, sDec, sGain, sRev; int sType;
    float ht, hvel, hot, hovel, hpLp;
    float ct, cvel, cPh[5], crashHp;
    float it, ivel, iPh;
    float rt, rDur, rvel, rPh; SVF rflt;
    float dtm, dvel, dHp, dLp;
    // toms
    int tmOn[3]; float tmT[3], tmVel[3], tmF[3], tmPh[3];
    // noise / hiss
    float hissLp, hissLp2, hissWarm, humPh;
    // bass
    int bOn, bMode; float bT, bDur, bF, bAmp, bPh, bPh2, bSubPh; SVF bflt; float bG;
    // lead
    int lOn, lWave; float lT, lDur, lF, lTarget, lAmp, lPh[4], lVib; SVF lfltL, lfltR; float lG;
    // pads
    Pad pad[3]; int padCur;
    // poly voices
    Voice v[NSYNTHV];
    // duck
    float duck, duckK;
    // ping-pong delay
    float dL[65536], dR[65536]; int dPos, dTime;
    float dlpL, dlpR;
    // freeverb-style hall
    float cbufL[8][1800], cbufR[8][1800]; int ciL[8], ciR[8]; float csL[8], csR[8];
    float abufL[4][700], abufR[4][700]; int aiL[4], aiR[4];
    // master
    float dcxL, dcxR, dcyL, dcyR;
} Synth;

static Synth GS;
static Synth *const TS = &GS;

static inline float rndu(void) {
    uint32_t x = TS->rng; x ^= x << 13; x ^= x >> 17; x ^= x << 5; TS->rng = x;
    return (float)(x & 0xffffffu) * (1.f / 16777216.f);
}
static inline float rndb(void) { return rndu() * 2.f - 1.f; }
static float hashf(uint32_t x) {
    x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
    return (float)(x & 0xffffffu) * (1.f / 16777216.f);
}

// --- delay line lengths (48 kHz) --------------------------------------------
static const int CMB_LEN[8] = { 1215, 1293, 1390, 1476, 1548, 1623, 1695, 1760 };
static const int CMB_OFF[8] = { 0, 23, 0, 23, 0, 23, 0, 23 };
static const int AP_LEN[4] = { 605, 480, 371, 245 };
static const int AP_OFF[4] = { 0, 23, 0, 23 };

static void pad_trigger(Synth *S, int chord, float gain) {
    int sel = 0; float least = 1e9f;
    for (int i = 0; i < 3; i++) {
        if (!S->pad[i].on) { sel = i; least = -1.f; break; }
        if (S->pad[i].env < least) { least = S->pad[i].env; sel = i; }
    }
    for (int i = 0; i < 3; i++) S->pad[i].target = 0;
    Pad *p = &S->pad[sel];
    p->on = 1; p->target = 1; p->chord = chord; p->gain = gain; p->env = 0.f; p->t = 0.f;
    for (int i = 0; i < 5; i++) {
        p->f[i] = mtof((float)PADCH[chord][i]);
        for (int j = 0; j < 7; j++) p->ph[i][j] = rndu();
    }
    p->fltL.a = p->fltL.b = p->fltR.a = p->fltR.b = 0.f;
    p->g = fast_g(1200.f);
    S->padCur = sel;
}

static float pad_cutoff_at(float beat) {
    int bar = (int)(beat * 0.25f);
    float p = beat - (float)bar * 4.f, x = clampf(p * 0.25f, 0.f, 1.f);
    if (bar < 12) return 800.f;
    if (bar < 20) return 700.f + 1000.f * ((float)(bar - 12) + x) / 8.f;
    if (bar < 28) return 1900.f + 600.f * energy_at(beat) + 300.f * sinf(beat * 0.35f);
    if (bar == 28) return 1050.f;
    if (bar == 29) return 1100.f + 4500.f * powf(x, 1.6f);
    if (bar < 40) return 2500.f + 1100.f * energy_at(beat) + 350.f * sinf(beat * 0.42f);
    if (bar == 40) return 2600.f + 1000.f * x;
    if (bar == 41) return 2800.f + 3200.f * powf(x, 1.5f);
    if (bar < 58) return 3200.f + 600.f * energy_at(beat) + 400.f * sinf(beat * 0.45f);
    float xx = clampf(((float)(bar - 58) + x) / 6.f, 0.f, 1.f);
    return fmaxf(520.f, 1900.f * (1.f - 0.68f * xx) + 150.f * sinf(beat * 0.4f));
}
static float pad_master_at(float beat) {
    int bar = (int)(beat * 0.25f);
    if (bar >= 58) {
        float x = clampf(((float)(bar - 58) + (beat - (float)bar * 4.f) * 0.25f) / 6.f, 0.f, 1.f);
        return fmaxf(0.10f, 1.f - 0.90f * x);
    }
    return 1.f;
}
static float pad_gain_for_bar(int bar) {
    int e = era_of_bar(bar);
    if (e == ERA_VECTOR) return 0.38f + 0.030f * (float)(bar - 12);
    if (e == ERA_AWAKEN) return bar < 28 ? 0.86f + 0.02f * (float)(bar - 20) : 1.08f;
    if (e == ERA_BLOOM) return 1.05f + 0.005f * (float)(bar < 41 ? bar - 30 : 1);
    if (e == ERA_SKYWAY) return 1.12f + 0.010f * (float)(bar - 42);
    if (e == ERA_APOTHEOSIS) return 1.20f;
    if (e == ERA_REBOOT) return 1.22f;
    return 0.f;
}

static Voice *voice_new(Synth *S) {
    Voice *best = &S->v[0];
    for (int i = 0; i < NSYNTHV; i++) {
        if (!S->v[i].on) { best = &S->v[i]; break; }
        float bi = best->t / (best->dur + 0.05f);
        float ci = S->v[i].t / (S->v[i].dur + 0.05f);
        if (ci > bi || !best->on) best = &S->v[i];
    }
    memset(best, 0, sizeof *best);
    best->on = 1;
    return best;
}
static void voice_pan(Voice *v, float pan) {
    float a = (clampf(pan, -1.f, 1.f) + 1.f) * 0.25f * PI_F;
    v->panL = cosf(a); v->panR = sinf(a);
}
static void voice_arp(Synth *S, int note, float amp, float durS, float dec, float pan, float duty, float cut, float fenv, float cutDec, int wave, float sendD, float sendR) {
    Voice *v = voice_new(S);
    v->type = 0; v->wave = wave; v->f = mtof((float)note); v->amp = amp; v->dur = durS; v->dec = dec;
    v->att = 40.f; v->duty = duty; v->cut = cut; v->fenv = fenv; v->cutDec = cutDec; v->g = 0.f;
    v->sendD = sendD; v->sendR = sendR; v->ph = 0.f; v->ph2 = 0.37f;
    voice_pan(v, pan);
}
static void voice_chiparp(Synth *S, int chord, float amp, float durS, float pan, float sendD) {
    Voice *v = voice_new(S);
    v->type = 2; v->amp = amp; v->dur = durS; v->dec = 9.f; v->sendD = sendD; v->sendR = 0.f;
    v->midi[0] = ARPCH[chord][0] + 12; v->midi[1] = ARPCH[chord][1] + 12; v->midi[2] = ARPCH[chord][2] + 12;
    v->ph = 0.f; voice_pan(v, pan);
}
static void voice_bell(Synth *S, int note, float amp, float pan, float dec, float sendD, float sendR) {
    Voice *v = voice_new(S);
    v->type = 1; v->f = mtof((float)note); v->amp = amp; v->dur = 2.4f; v->dec = dec; v->att = 250.f;
    v->fmRatio = 3.01f; v->fmIdx = 2.3f; v->fmDec = 5.2f;
    v->sendD = sendD; v->sendR = sendR; v->ph = 0.f; v->ph2 = 0.f;
    voice_pan(v, pan);
}
static void voice_blip(Synth *S, int note, float amp, float pan) {
    Voice *v = voice_new(S);
    v->type = 0; v->wave = 0; v->f = mtof((float)note); v->amp = amp; v->dur = 0.035f; v->dec = 32.f;
    v->att = 50.f; v->duty = 0.25f; v->sendD = 0.10f; v->sendR = 0.f; v->ph = 0.f; v->ph2 = 0.2f;
    voice_pan(v, pan);
}

// --- triggers ---------------------------------------------------------------
static void kick_trigger(Synth *S, float vel) { S->kOn = 1; S->kt = 0.f; S->kvel = vel; S->kPh = 0.f; S->duck = 1.f; }
static void snare_trigger(Synth *S, float vel, int type) {
    S->sOn = 1; S->st = 0.f; S->svel = vel; S->sType = type; S->sPh = 0.f; S->sPh2 = 0.f;
    S->sDec = type ? 11.f : 38.f; S->sGain = type ? 1.f : 0.52f; S->sRev = type ? 0.80f : 0.f;
}
static void hat_trigger(Synth *S, float vel) { S->hOn = 1; S->ht = 0.f; S->hvel = vel; }
static void ohat_trigger(Synth *S, float vel) { S->hoOn = 1; S->hot = 0.f; S->hovel = vel; }
static void crash_trigger(Synth *S, float vel) {
    S->cOn = 1; S->ct = 0.f; S->cvel = vel;
    static const float f[5] = { 3070.f, 4370.f, 5580.f, 6790.f, 8110.f };
    for (int i = 0; i < 5; i++) S->cPh[i] = f[i] / SAMPLE_RATE;
}
static void impact_trigger(Synth *S, float vel) { S->iOn = 1; S->it = 0.f; S->ivel = vel; S->iPh = 0.f; }
static void riser_trigger(Synth *S, float durBeats, float vel) {
    S->rOn = 1; S->rt = 0.f; S->rDur = durBeats * (float)BEAT_SEC; S->rvel = vel; S->rPh = 0.f;
    S->rflt.a = S->rflt.b = 0.f;
}
static void tom_trigger(Synth *S, int idx, float vel) {
    static const float f[3] = { 150.f, 112.f, 82.f };
    idx = idx % 3; S->tmOn[idx] = 1; S->tmT[idx] = 0.f; S->tmVel[idx] = vel; S->tmF[idx] = f[idx]; S->tmPh[idx] = 0.f;
}
static void data_trigger(Synth *S, float vel) { S->dataOn = 1; S->dtm = 0.f; S->dvel = vel; }
static void bass_trigger(Synth *S, int note, float vel, float durSteps, int era) {
    S->bOn = 1; S->bT = 0.f; S->bF = mtof((float)note); S->bAmp = vel; S->bDur = durSteps * (float)SAMPLES_PER_STEP / SAMPLE_RATE;
    S->bMode = era; S->bPh = 0.f; S->bPh2 = 0.3f; S->bSubPh = 0.f;
    S->bflt.a = S->bflt.b = 0.f;
    S->bG = (era == ERA_CHIP) ? 0.f : fast_g((era == ERA_VECTOR) ? 700.f : (era == ERA_REBOOT ? 420.f : 420.f + 1900.f * S->en));
}
static void lead_trigger(Synth *S, int note, float lenSteps, float vel, int mode) {
    if (!S->lOn) {
        S->lF = mtof((float)note); S->lPh[0] = 0.13f; S->lPh[1] = 0.57f; S->lPh[2] = 0.31f; S->lPh[3] = 0.0f; S->lVib = 0.f;
        S->lfltL.a = S->lfltL.b = S->lfltR.a = S->lfltR.b = 0.f;
    }
    S->lOn = 1; S->lWave = mode; S->lTarget = mtof((float)note); S->lDur = lenSteps * (float)SAMPLES_PER_STEP / SAMPLE_RATE;
    S->lAmp = vel * (mode == 0 ? 0.11f : mode == 1 ? 0.17f : 0.175f); S->lT = 0.f;
}

// --- event generator --------------------------------------------------------
static void lead_check(Synth *S, const Mel *arr, int n, int relBar, int pos, int mode, int pickup) {
    for (int i = 0; i < n; i++) {
        if (arr[i].bar == relBar && arr[i].pos == pos) {
            if (pickup && i + 1 < n && arr[i + 1].bar == relBar && arr[i + 1].pos < pos + 4) {
                float shortened = (float)((arr[i + 1].bar * 16 + arr[i + 1].pos) - (arr[i].bar * 16 + arr[i].pos));
                lead_trigger(S, arr[i].note, shortened * 0.95f, arr[i].vel * 0.01f, mode);
            } else {
                lead_trigger(S, arr[i].note, (float)arr[i].len, arr[i].vel * 0.01f, mode);
            }
        }
    }
}

static void synth_event(Synth *S, int step) {
    if (step < 0) return;
    int bar = step >> 4, pos = step & 15;
    if (bar >= 64) return;
    int era = era_of_bar(bar);
    int chord = chord_of_bar(bar);
    S->en = energy_at((float)step * 0.25f + 0.01f);

    // --- drums ---
    float kv = kick_at(bar, pos); if (kv > 0.f) kick_trigger(S, kv);
    float sv = snare_at(bar, pos); if (sv > 0.f) snare_trigger(S, sv, era == ERA_CHIP ? 0 : 1);
    float ho = ohat_at(bar, pos);
    if (ho > 0.f) ohat_trigger(S, ho);
    else { float hv = hat_at(bar, pos); if (hv > 0.f) hat_trigger(S, hv); }
    if (pos == 0) {
        static const float CR_V[8] = { 0, 0, 0, 0.42f, 0, 0.58f, 0.80f, 0.95f };
        // (Raster 0, Vector 0.42, Awakening .58, Bloom .80, Skyway .92, Apotheosis .96)
        float cv = 0.f;
        if (bar == 12) cv = CR_V[4 - 3] * 0.8f;
        else if (bar == 20) cv = CR_V[5];
        else if (bar == 30) cv = CR_V[6];
        else if (bar == 42) cv = 0.92f;
        else if (bar == 50) cv = 0.98f;
        else if (bar == 22 || bar == 32 || bar == 44 || bar == 52) cv = 0.22f;
        if (cv > 0.f) crash_trigger(S, cv);
        float iv = 0.f;
        if (bar == 30) iv = 0.65f; else if (bar == 42) iv = 0.85f; else if (bar == 50) iv = 1.0f; else if (bar == 20) iv = 0.45f; else if (bar == 58) iv = 0.5f;
        if (iv > 0.f) impact_trigger(S, iv);
        if (bar == 19) riser_trigger(S, 4.f, 0.55f);
        if (bar == 29) riser_trigger(S, 4.f, 0.88f);
        if (bar == 41) riser_trigger(S, 4.f, 1.0f);
        if (bar == 3) riser_trigger(S, 4.f, 0.6f);
    }
    // toms fill the gaps before the drops
    if (bar == 27 && pos >= 13) tom_trigger(S, pos - 13, 0.7f + 0.1f * (float)(pos - 13));
    if (bar == 41 && pos >= 12) tom_trigger(S, pos - 12, 0.75f + 0.08f * (float)(pos - 12));
    if (bar == 49 && pos >= 13) tom_trigger(S, pos - 13, 0.72f + 0.1f * (float)(pos - 13));
    if (bar == 57 && pos >= 8) {
        int k = pos - 8;
        float t = (float)k / 7.f;
        tom_trigger(S, k % 3, 0.55f + 0.42f * t);
    }

    // --- pads ---
    if (pos == 0 && bar >= 12 && bar < 59) {
        int trg = 0;
        if (bar < 28) trg = ((bar - 12) % 2 == 0);
        else if (bar == 28 || bar == 29) trg = 1;
        else if (bar < 40) trg = ((bar - 30) % 2 == 0);
        else if (bar == 40 || bar == 41) trg = 1;
        else if (bar < 50) trg = ((bar - 42) % 2 == 0);
        else if (bar < 58) trg = ((bar - 50) % 2 == 0);
        else trg = (bar == 58);
        if (trg) pad_trigger(S, chord, pad_gain_for_bar(bar));
    }

    // --- bass ---
    {
        int on = 0, note = CH_ROOT[chord]; float vel = 0.8f, dur = 0.85f;
        if (era == ERA_CHIP) {
            if (bar < 6) { if (pos % 4 == 0) { on = 1; vel = (pos == 0 || pos == 8) ? 0.92f : 0.72f; dur = 2.3f; } }
            else if (pos % 2 == 0) { on = 1; if (pos == 6 || pos == 14) note += 12; vel = (pos % 4 == 0) ? 0.95f : 0.68f; dur = 1.5f; }
        } else if (era == ERA_VECTOR) {
            static const unsigned short mask = (1<<0)|(1<<2)|(1<<3)|(1<<4)|(1<<6)|(1<<7)|(1<<8)|(1<<10)|(1<<11)|(1<<12)|(1<<14)|(1<<15);
            if (mask & (1u << pos)) {
                on = 1; dur = 0.86f;
                if (pos == 6 || pos == 14 || pos == 15) note += 12; else if (pos == 11) note += 7;
                vel = (pos % 4 == 0) ? 0.92f : 0.66f;
            }
        } else if (era == ERA_AWAKEN) {
            if (bar == 28) { if (pos % 4 == 0) { on = 1; vel = 0.82f; dur = 3.2f; } }
            else if (bar == 29) { if (pos == 0 || pos == 4 || pos == 8) { on = 1; vel = 0.85f; dur = 1.8f; } }
            else { on = 1; dur = 0.86f; if (pos == 6 || pos == 14) note += 12; else if (pos == 11) note += 7;
                vel = (pos % 4 == 0) ? 0.95f : ((pos % 4 == 2) ? 0.78f : 0.66f); }
        } else if (era == ERA_BLOOM) {
            if (bar == 41) { if (pos == 0 || pos == 4 || pos == 8) { on = 1; vel = 0.86f; dur = 1.7f; } }
            else {
                on = 1; dur = 0.88f;
                if (pos == 6 || pos == 14) note += 12; else if (pos == 11) note += 7; else if (pos == 15 && (bar & 1)) note += 12;
                vel = (pos % 4 == 0) ? 0.97f : ((pos & 1) ? 0.64f : 0.80f);
            }
        } else if (era == ERA_SKYWAY) {
            on = 1; dur = 0.86f;
            if (pos == 6 || pos == 14) note += 12; else if (pos == 3 || pos == 11) note += 7;
            vel = (pos % 4 == 0) ? 1.0f : ((pos % 4 == 2) ? 0.78f : 0.66f);
        } else if (era == ERA_APOTHEOSIS) {
            if (bar == 57) { if (pos == 0 || pos == 4 || pos == 8) { on = 1; vel = 0.92f; dur = 1.75f; } }
            else {
                on = 1; dur = 0.86f;
                if (pos == 6 || pos == 14) note += 12; else if (pos == 3 || pos == 11) note += 7;
                vel = (pos % 4 == 0) ? 1.0f : ((pos % 4 == 2) ? 0.78f : 0.66f);
            }
        } else if (era == ERA_REBOOT) {
            if (pos == 0 && bar >= 58 && bar <= 60) { on = 1; note = CH_ROOT[0]; vel = bar == 58 ? 0.78f : 0.64f; dur = 5.8f; }
        }
        if (on) bass_trigger(S, note, vel, dur, era);
    }

    // --- arpeggios ---
    if (era == ERA_CHIP) {
        if (bar >= 4) {
            float acc = (pos % 4 == 0) ? 1.15f : ((pos % 4 == 2) ? 0.95f : 0.8f);
            float pan = (pos & 1) ? 0.46f : -0.46f;
            voice_chiparp(S, chord, 0.066f * acc, 0.125f, pan, 0.17f);
        } else if (bar >= 2) {
            float t = (float)((bar - 2) * 16 + pos) / 32.f;
            float pan = (pos & 1) ? 0.42f : -0.42f;
            voice_chiparp(S, 0, 0.032f + 0.060f * t, 0.12f, pan, 0.15f);
        }
    } else if (era == ERA_VECTOR || era == ERA_AWAKEN || era == ERA_BLOOM || era == ERA_SKYWAY || era == ERA_APOTHEOSIS) {
        int play = 1;
        if (era == ERA_BLOOM && bar == 41 && pos >= 8) play = 0;
        if (era == ERA_APOTHEOSIS && bar == 57 && pos >= 8) play = 0;
        if (era == ERA_SKYWAY && bar == 49 && pos >= 13) play = 0;
        if (play) {
            int idx = ARP16[pos];
            int note = ARPCH[chord][idx];
            if (era >= ERA_BLOOM && (pos == 4 || pos == 12)) note += 12;
            float acc = (pos % 4 == 0) ? 1.0f : ((pos % 4 == 2) ? 0.82f : 0.62f);
            if (bar == 41 || bar == 29) acc *= 0.75f + 0.5f * ((float)pos / 16.f);
            float amp = (era == ERA_VECTOR ? 0.085f : 0.080f) * acc;
            float cut = (era == ERA_VECTOR) ? (950.f + 1900.f * S->en) : (1600.f + 3200.f * S->en);
            float dur = era == ERA_VECTOR ? 0.11f : 0.10f;
            float sendD = era == ERA_VECTOR ? 0.26f : 0.34f;
            voice_arp(S, note, amp, dur, era == ERA_VECTOR ? 17.f : 13.f, ARP_PAN[pos], 0.3f, cut, 2800.f, 28.f, era == ERA_VECTOR ? 1 : 2, sendD, 0.10f);
        }
    } else if (era == ERA_BOOT && (bar == 0 || bar == 1)) {
        // tape loader: sparse data chirps
        if (pos == 2 || pos == 5 || pos == 8 || pos == 11 || pos == 13) {
            float r = hashf((uint32_t)(step * 37 + 11));
            int note = 70 + (int)(r * 26.f);
            data_trigger(S, 0.6f + 0.4f * hashf((uint32_t)(step * 91 + 5)));
            voice_blip(S, note, 0.085f, r * 1.2f - 0.6f);
        }
    }

    // --- bells ---
    if (era == ERA_AWAKEN) {
        if (pos == 2 || pos == 6 || pos == 10 || pos == 14) {
            float r = hashf((uint32_t)(step * 23 + 7));
            if (r < 0.52f) {
                int idx = (int)(hashf((uint32_t)(step * 53 + 2)) * 5.99f);
                voice_bell(S, ARPCH[chord][idx] + 12, 0.060f + 0.025f * r, r * 1.4f - 0.7f, 3.0f, 0.5f, 0.55f);
            }
        }
    } else if (era == ERA_BLOOM || era == ERA_SKYWAY || era == ERA_APOTHEOSIS) {
        if (pos == 2 || pos == 5 || pos == 6 || pos == 10 || pos == 13 || pos == 14) {
            float r = hashf((uint32_t)(step * 23 + 7));
            if (r < 0.42f) {
                int idx = (int)(hashf((uint32_t)(step * 53 + 2)) * 5.99f);
                voice_bell(S, ARPCH[chord][idx] + 12, 0.065f + 0.03f * r, r * 1.5f - 0.75f, 3.0f, 0.5f, 0.55f);
            }
        }
    } else if (era == ERA_REBOOT) {
        int note = 0; float amp = 0.f, pan = 0.f;
        if (bar == 58 && pos == 0) { note = 86; amp = 0.125f; pan = -0.25f; }
        if (bar == 58 && pos == 8) { note = 81; amp = 0.110f; pan = 0.35f; }
        if (bar == 59 && pos == 2) { note = 89; amp = 0.102f; pan = 0.5f; }
        if (bar == 59 && pos == 10) { note = 77; amp = 0.090f; pan = -0.4f; }
        if (bar == 60 && pos == 0) { note = 84; amp = 0.088f; pan = 0.2f; }
        if (bar == 60 && pos == 8) { note = 81; amp = 0.074f; pan = -0.3f; }
        if (bar == 61 && pos == 4) { note = 74; amp = 0.068f; pan = 0.15f; }
        if (bar == 62 && pos == 0) { note = 86; amp = 0.056f; pan = 0.0f; }
        if (amp > 0.f) voice_bell(S, note, amp, pan, 2.2f, 0.55f, 0.7f);
    }

    // --- lead ---
    if (era == ERA_CHIP) {
        lead_check(S, MEL_MAIN, (int)(sizeof MEL_MAIN / sizeof MEL_MAIN[0]), bar - 4, pos, 0, 1);
        if (bar == 3) {
            static const int b3p[4] = { 8, 10, 12, 14 }, b3n[4] = { 74, 77, 81, 86 };
            for (int i = 0; i < 4; i++) if (pos == b3p[i]) lead_trigger(S, b3n[i], 2.f, 0.78f + 0.06f * (float)i, 0);
        }
    } else if (era == ERA_VECTOR) {
        lead_check(S, MEL_MAIN, (int)(sizeof MEL_MAIN / sizeof MEL_MAIN[0]), bar - 12, pos, 1, 1);
    } else if (era == ERA_AWAKEN) {
        if (bar < 28) lead_check(S, MEL_AWK, (int)(sizeof MEL_AWK / sizeof MEL_AWK[0]), bar - 20, pos, 2, 0);
    } else if (era == ERA_BLOOM) {
        if (bar < 40) lead_check(S, MEL_BLOOM, (int)(sizeof MEL_BLOOM / sizeof MEL_BLOOM[0]), bar - 30, pos, 2, 1);
    } else if (era == ERA_SKYWAY) {
        lead_check(S, MEL_SKY, (int)(sizeof MEL_SKY / sizeof MEL_SKY[0]), bar - 42, pos, 2, 1);
    } else if (era == ERA_APOTHEOSIS) {
        lead_check(S, MEL_APO, (int)(sizeof MEL_APO / sizeof MEL_APO[0]), bar - 50, pos, 2, 0);
    }
}

// --- pad rendering ----------------------------------------------------------
static const float DET[7] = { 0.9920f, 0.9962f, 0.9984f, 1.0f, 1.0016f, 1.0038f, 1.0080f };
static const float DPAN[7] = { -0.8f, -0.5f, -0.2f, 0.0f, 0.2f, 0.5f, 0.8f };
static const float DGAIN[7] = { 1.f, 1.f, 1.f, 0.9f, 1.f, 1.f, 1.f };

static void synth_init(Synth *S) {
    memset(S, 0, sizeof *S);
    S->rng = 0x1984c0deu;
    S->dTime = (int)(3.f * (float)SAMPLES_PER_STEP);
    S->dPos = 0; S->beat = 0.f; S->en = 0.25f;
    S->padCur = 0;
    for (int i = 0; i < 3; i++) { S->pad[i].on = 0; S->pad[i].env = 0.f; S->pad[i].target = 0; }
    // prime noise so voices are never correlated at start
    for (int i = 0; i < 8; i++) rndu();
}

static float master_trim_bar(int bar) {
    if (bar < 0) return 2.70f;
    if (bar <= 2) return 2.70f;
    if (bar == 3) return 1.35f;
    if (bar < 6) return 0.96f;
    int e = era_of_bar(bar);
    if (e == ERA_CHIP) return 0.78f;
    if (e == ERA_VECTOR) return 0.91f;
    if (e == ERA_AWAKEN) return 0.99f;
    if (e == ERA_BLOOM) return 1.07f;
    if (e == ERA_SKYWAY) return 1.11f;
    if (e == ERA_APOTHEOSIS) return 1.17f;
    return 1.25f;
}
static float master_trim_at(float beat) {
    float bf = beat * 0.25f;
    int bar = (int)bf; float inbar = bf - (float)bar;
    float cur = master_trim_bar(bar);
    if (inbar < 0.14f) return lerpf(master_trim_bar(bar - 1), cur, inbar / 0.14f);
    if (inbar > 0.86f) return lerpf(cur, master_trim_bar(bar + 1), (inbar - 0.86f) / 0.14f);
    return cur;
}

// Generate bands for the current synth sample, add into accumulators.
// (Kept in one monolithic function to keep the signal path tight and predictable.)
static void synth_sample(Synth *S, float beat, float *outL, float *outR) {
    const float dt = 1.f / SAMPLE_RATE;
    float dryL = 0.f, dryR = 0.f, dIn = 0.f, revInL = 0.f, revInR = 0.f;
    float nz = rndb();
    float duckBass = 1.f - 0.42f * S->duck;
    float duckPad = 1.f - 0.58f * S->duck;

    // control-rate updates (every 32 samples): pad filter cutoff + energy
    S->en = energy_at(beat);
    if ((S->n & 31) == 0) {
        float pc = pad_cutoff_at(beat);
        for (int i = 0; i < 3; i++) if (S->pad[i].on) S->pad[i].g = fast_g(pc);
        S->bG = (S->bMode == ERA_CHIP) ? 0.f : fast_g((float)(S->bMode == ERA_VECTOR ? 700.f : (S->bMode == ERA_REBOOT ? 420.f : 480.f + 2100.f * S->en + 1000.f * S->duck)));
    }

    // --- kick ------------------------------------------------------------
    if (S->kOn) {
        S->kt += dt; float t = S->kt;
        if (t > 0.62f) S->kOn = 0;
        else {
            float fr = 45.f + 124.f * expf(-t * 34.f) + 20.f * expf(-t * 8.f);
            S->kPh += fr * dt;
            float env = expf(-t * 8.2f);
            float body = sinf(TAU * S->kPh) * env;
            float click = expf(-t * 260.f) * 0.22f;
            float s = tanhf(body * 1.75f + click * nz) * 0.78f * S->kvel;
            dryL += s; dryR += s;
        }
    }
    // --- snare -----------------------------------------------------------
    if (S->sOn) {
        S->st += dt; float t = S->st;
        if (t > 0.85f) S->sOn = 0;
        else {
            float env = expf(-t * S->sDec) * (1.f - expf(-t * 420.f));
            float fr = (168.f + 95.f * expf(-t * 42.f));
            S->sPh += fr * dt; S->sPh2 += fr * 1.86f * dt;
            float tone = (sinf(TAU * S->sPh) + 0.55f * sinf(TAU * S->sPh2)) * expf(-t * 26.f) * 0.42f;
            float n = nz;
            if (S->sType == 0) n = (float)((int)(n * 5.f)) * 0.2f; // crunchy 8-bit-ish noise
            n = (n - S->hpLp) * 0.82f; S->hpLp += (nz - S->hpLp) * 0.24f;
            float s = (tone + n * 0.62f) * env * S->sGain * S->svel * 0.62f;
            dryL += s; dryR += s;
            revInL += s * S->sRev; revInR += s * S->sRev * 0.92f;
        }
    }
    // --- hats ------------------------------------------------------------
    {
        float hp = (nz - S->hissLp2) * 0.75f; S->hissLp2 += (nz - S->hissLp2) * 0.32f;
        float shC = 0.f, shO = 0.f;
        if (S->hOn) { S->ht += dt; if (S->ht > 0.16f) S->hOn = 0; else shC = hp * expf(-S->ht * 72.f) * S->hvel; }
        if (S->hoOn) { S->hot += dt; if (S->hot > 0.55f) S->hoOn = 0; else shO = hp * expf(-S->hot * 11.f) * S->hovel; }
        float h = (shC * 0.17f + shO * 0.16f);
        dryL += h * 0.88f; dryR += h * 1.0f;
        revInL += shO * 0.08f * S->hovel; revInR += shO * 0.08f * S->hovel;
    }
    // --- crash / impact / riser / toms ------------------------------------
    if (S->cOn) {
        S->ct += dt; float t = S->ct;
        if (t > 3.2f) S->cOn = 0;
        else {
            float env = expf(-t * 1.55f) * (1.f - expf(-t * 500.f));
            float met = 0.f;
            for (int i = 0; i < 5; i++) { S->cPh[i] += (i & 1 ? 1.0027f : 1.f) * dt; if (S->cPh[i] >= 1.f) S->cPh[i] -= 1.f; }
            for (int i = 0; i < 5; i++) met += sinf(TAU * S->cPh[i]) * 0.2f;
            float chp = nz - S->crashHp; S->crashHp += (nz - S->crashHp) * 0.30f;
            float c = (chp * 0.7f + met * 0.35f + nz * 0.2f) * env * S->cvel * 0.26f;
            dryL += c; dryR += c * 0.94f;
            revInL += c * 0.45f; revInR += c * 0.5f;
        }
    }
    if (S->iOn) {
        S->it += dt; float t = S->it;
        if (t > 3.5f) S->iOn = 0;
        else {
            float fr = 34.f + 38.f * expf(-t * 3.5f);
            S->iPh += fr * dt;
            float env = expf(-t * 1.7f) * (1.f - expf(-t * 200.f));
            float s = (sinf(TAU * S->iPh) * 0.8f + sinf(TAU * S->iPh * 0.5f) * 0.35f) * env * S->ivel * 0.55f;
            dryL += s; dryR += s;
        }
    }
    if (S->rOn) {
        S->rt += dt; float x = S->rt / S->rDur;
        if (x >= 1.f) S->rOn = 0;
        else {
            float cut = 280.f * powf(1.f + 42.f * x, 1.35f);
            float g = fast_g(cut);
            float bp = svf_bp(&S->rflt, nz, g, 0.55f);
            float sweepF = 95.f * powf(2.f, x * 2.8f);
            S->rPh += sweepF * dt; if (S->rPh >= 1.f) S->rPh -= 1.f;
            float sw = (2.f * S->rPh - 1.f);
            float s = (bp * 1.5f + sw * 0.20f) * x * x * S->rvel * (0.30f + 0.35f * sinf(TAU * x * 3.f) * sinf(TAU * x * 3.f));
            dryL += s * 0.9f; dryR += s;
            revInL += s * 0.25f; revInR += s * 0.30f;
        }
    }
    for (int i = 0; i < 3; i++) if (S->tmOn[i]) {
        S->tmT[i] += dt; float t = S->tmT[i];
        if (t > 0.5f) S->tmOn[i] = 0;
        else {
            float fr = S->tmF[i] * (1.f + 0.42f * expf(-t * 30.f));
            S->tmPh[i] += fr * dt;
            float env = expf(-t * 9.5f) * (1.f - expf(-t * 500.f));
            float s = sinf(TAU * S->tmPh[i]) * env * S->tmVel[i] * 0.42f;
            dryL += s * (i == 0 ? 0.72f : i == 2 ? 1.f : 0.9f);
            dryR += s * (i == 0 ? 1.f : i == 2 ? 0.72f : 0.9f);
            revInL += s * 0.30f; revInR += s * 0.30f;
        }
    }
    // --- data chirps (boot) ------------------------------------------------
    if (S->dataOn) {
        S->dtm += dt; float t = S->dtm;
        if (t > 0.05f) S->dataOn = 0;
        else {
            float hp = nz - S->dLp; S->dLp += (nz - S->dLp) * 0.4f;
            float s = hp * expf(-t * 80.f) * S->dvel * 0.09f * (0.6f + 0.4f * sinf(t * 1400.f));
            dryL += s; dryR += s;
        }
    }

    // --- bass ----------------------------------------------------------------
    if (S->bOn) {
        S->bT += dt; float t = S->bT;
        if (t > S->bDur + 0.35f) S->bOn = 0;
        else {
            float att = S->bMode == ERA_REBOOT ? satf(t / 0.10f) : satf(t / 0.004f);
            float gate = t < S->bDur ? 1.f : expf(-(t - S->bDur) * 46.f);
            float env = att * gate;
            float df = S->bF * dt;
            float raw;
            S->bSubPh += df; if (S->bSubPh >= 1.f) S->bSubPh -= 1.f;
            float sub = sinf(TAU * S->bSubPh);
            if (S->bMode == ERA_CHIP) {
                float a = osc_pulse(&S->bPh, df, 0.25f);
                raw = a * 1.45f + sub * 0.42f;
            } else {
                float saw = osc_saw(&S->bPh, df);
                float pul = osc_pulse(&S->bPh2, df, 0.5f);
                float mix = saw * 0.70f + pul * 0.34f;
                float lp = svf_lp(&S->bflt, mix, S->bG, 0.95f);
                raw = lp * (S->bMode == ERA_VECTOR ? 1.15f : 1.28f) + sub * 0.50f;
                if (S->bMode == ERA_REBOOT) raw *= 0.78f;
            }
            float bamp = (S->bMode == ERA_CHIP) ? 0.205f : (S->bMode == ERA_REBOOT ? 0.32f : 0.25f);
            float s = tanhf(raw * 1.25f) * env * S->bAmp * bamp * duckBass;
            dryL += s * 0.70f; dryR += s * 0.70f;
            if (S->bMode == ERA_REBOOT) { revInL += s * 0.25f; revInR += s * 0.25f; }
        }
    }

    // --- pads ----------------------------------------------------------------
    for (int pi = 0; pi < 3; pi++) {
        Pad *p = &S->pad[pi];
        if (!p->on) continue;
        p->t += dt;
        if (p->target) { p->env += dt / 0.36f; if (p->env > 1.f) p->env = 1.f; }
        else { p->env -= dt / 1.85f; if (p->env <= 0.0002f) { p->env = 0.f; p->on = 0; continue; } }
        float accL = 0.f, accR = 0.f;
        for (int i = 0; i < 5; i++) {
            float f = p->f[i];
            for (int j = 0; j < 7; j++) {
                float s = osc_saw(&p->ph[i][j], f * DET[j] * dt) * DGAIN[j];
                float a = (DPAN[j] + 1.f) * 0.25f * PI_F;
                accL += s * cosf(a); accR += s * sinf(a);
            }
        }
        accL *= 0.058f; accR *= 0.058f;
        float outl = svf_lp(&p->fltL, accL, p->g, 1.05f);
        float outr = svf_lp(&p->fltR, accR, p->g, 1.05f);
        float m = p->gain * p->env * pad_master_at(beat) * duckPad;
        outl *= m; outr *= m;
        dryL += outl * 0.88f; dryR += outr * 0.88f;
        revInL += outl * 0.62f; revInR += outr * 0.62f;
        dIn += (outl + outr) * 0.06f;
    }

    // --- lead ----------------------------------------------------------------
    if (S->lOn) {
        S->lT += dt; float t = S->lT;
        if (t > S->lDur + 0.8f) S->lOn = 0;
        else {
            float env = satf(t / 0.006f) * (t < S->lDur ? 1.f : expf(-(t - S->lDur) * 8.5f));
            S->lF += (S->lTarget - S->lF) * 0.0011f;
            S->lVib += 5.2f * dt; if (S->lVib >= 1.f) S->lVib -= 1.f;
            float vd = S->lWave == 0 ? 0.0018f : (0.003f + 0.0035f * satf(t * 0.8f));
            float f = S->lF * (1.f + sinf(TAU * S->lVib) * vd);
            float df = f * dt, sl = 0.f, sr = 0.f;
            if (S->lWave == 0) {
                float s = osc_pulse(&S->lPh[0], df, 0.25f) * 1.65f;
                sl = sr = s;
            } else if (S->lWave == 1) {
                float s1 = osc_saw(&S->lPh[0], df * 0.9965f);
                float s2 = osc_pulse(&S->lPh[1], df * 1.0032f, 0.5f) * 0.5f;
                float raw = s1 * 0.78f + s2;
                float g = fast_g(2100.f + 1800.f * S->en + 800.f * env);
                sl = sr = svf_lp(&S->lfltL, raw, g, 0.9f) * 1.15f;
            } else {
                float s1 = osc_saw(&S->lPh[0], df * 0.9935f);
                float s2 = osc_saw(&S->lPh[1], df);
                float s3 = osc_saw(&S->lPh[2], df * 1.0075f);
                S->lPh[3] += df * 0.5f; if (S->lPh[3] >= 1.f) S->lPh[3] -= 1.f;
                float sub = osc_pulse(&S->lPh[3], df * 0.5f, 0.5f) * 0.24f;
                float rawL = s1 * 0.45f + s2 * 0.32f + sub;
                float rawR = s3 * 0.45f + s2 * 0.32f + sub;
                float g = fast_g(2700.f + 900.f * S->en + 700.f * sinf(TAU * S->lVib));
                sl = svf_lp(&S->lfltL, rawL, g, 0.85f) * 1.12f;
                sr = svf_lp(&S->lfltR, rawR, g, 0.92f) * 1.12f;
            }
            float al = sl * env * S->lAmp, ar = sr * env * S->lAmp;
            dryL += al; dryR += ar;
            float sd = S->lWave == 0 ? 0.16f : (S->lWave == 1 ? 0.28f : 0.34f);
            float sr_ = S->lWave == 0 ? 0.02f : (S->lWave == 1 ? 0.22f : 0.32f);
            dIn += (al + ar) * 0.5f * sd;
            revInL += al * sr_; revInR += ar * sr_;
        }
    }

    // --- poly voices (arp, bell, blips) -------------------------------------
    for (int i = 0; i < NSYNTHV; i++) {
        Voice *v = &S->v[i];
        if (!v->on) continue;
        v->t += dt;
        float t = v->t, env = 0.f, s = 0.f;
        if (v->type == 1) {
            env = (1.f - expf(-t * 260.f)) * expf(-t * v->dec);
            if (env < 0.00025f) { v->on = 0; continue; }
            float df = v->f * dt;
            v->ph += df; if (v->ph >= 1.f) v->ph -= 1.f;
            v->ph2 += df * v->fmRatio; if (v->ph2 >= 1.f) v->ph2 -= 1.f;
            float idx = v->fmIdx * expf(-t * v->fmDec);
            s = sinf(TAU * v->ph + idx * sinf(TAU * v->ph2)) + 0.3f * sinf(TAU * v->ph * 2.f + idx * 0.4f * sinf(TAU * v->ph2)) * expf(-t * 2.5f);
        } else if (v->type == 2) {
            env = satf(t / 0.002f) * expf(-t * v->dec);
            float gate = t < v->dur ? 1.f : expf(-(t - v->dur) * 48.f);
            env *= gate;
            if (t > v->dur + 0.15f) { v->on = 0; continue; }
            int k = ((int)(t * 44.f)) % 3;
            v->f = mtof((float)v->midi[k]);
            float df = v->f * dt;
            s = osc_pulse(&v->ph, df, 0.25f) * 1.9f;
        } else {
            env = (1.f - expf(-t * 420.f)) * expf(-t * v->dec);
            float gate = t < v->dur ? 1.f : expf(-(t - v->dur) * v->att);
            env *= gate;
            if (t > v->dur + 0.25f || env < 0.0002f) { v->on = 0; continue; }
            float df = v->f * dt;
            if (v->wave == 0) s = osc_pulse(&v->ph, df, v->duty) * 1.45f;
            else if (v->wave == 1) s = osc_saw(&v->ph, df) + 0.28f * osc_pulse(&v->ph2, df, v->duty);
            else s = osc_saw(&v->ph, df) * 0.72f + osc_pulse(&v->ph2, df, v->duty) * 0.36f;
            if (v->cut > 0.f) {
                float fc = v->cut + v->fenv * expf(-t * v->cutDec);
                float g = fast_g(fc);
                s = svf_lp(&v->flt, s, g, 0.92f);
            }
        }
        s *= env * v->amp;
        dryL += s * v->panL; dryR += s * v->panR;
        if (v->sendD > 0.f) dIn += s * v->sendD;
        if (v->sendR > 0.f) { revInL += s * v->panL * v->sendR * 1.15f; revInR += s * v->panR * v->sendR * 1.15f; }
    }

    // --- tape hiss / CRT hum / vinyl warmth ---------------------------------
    {
        float hl = 0.f, hg = 0.004f;
        if (beat < 16.f) hg = 0.010f + 0.105f * satf(beat * 2.f) * satf((15.f - beat) * 0.35f);
        else if (beat >= 232.f) hg = 0.008f + 0.060f * satf((beat - 232.f) * 0.6f) * satf((250.f - beat) * 0.25f);
        if (hg > 0.0045f) {
            S->hissLp += (nz - S->hissLp) * 0.22f;
            S->hissWarm += ((nz - S->hissLp) - S->hissWarm) * 0.38f;
            hl = S->hissWarm * hg;
            dryL += hl; dryR += hl * 0.92f;
        }
        if (beat < 18.f || beat >= 232.f) {
            S->humPh += 60.f * dt; if (S->humPh >= 1.f) S->humPh -= 1.f;
            float he = (beat < 18.f ? satf((18.f - beat) * 0.5f) : satf((beat - 232.f) * 0.25f) * satf((252.f - beat) * 0.2f));
            float hum = (sinf(TAU * S->humPh) * 0.8f + sinf(TAU * 2.f * S->humPh) * 0.25f) * 0.040f * he;
            dryL += hum; dryR += hum;
        }
    }

    // --- ping-pong delay ----------------------------------------------------
    {
        int rd = S->dPos - S->dTime; if (rd < 0) rd += 65536;
        float rL = S->dL[rd], rR = S->dR[rd];
        S->dlpL += (rL - S->dlpL) * 0.42f;
        S->dlpR += (rR - S->dlpR) * 0.42f;
        S->dL[S->dPos] = dIn + S->dlpR * 0.50f;
        S->dR[S->dPos] = S->dlpL * 0.50f;
        S->dPos = (S->dPos + 1) & 65535;
        dryL += rL * 0.62f; dryR += rR * 0.62f;
    }

    // --- hall reverb ---------------------------------------------------------
    {
        float inl = revInL * 0.015f, inr = revInR * 0.015f;
        float outl = 0.f, outr = 0.f;
        const float fb = 0.90f, damp1 = 0.26f, damp2 = 0.74f;
        for (int i = 0; i < 8; i++) {
            int ll = CMB_LEN[i] + CMB_OFF[i], rl = CMB_LEN[i] + (23 - CMB_OFF[i]);
            int il = S->ciL[i], ir = S->ciR[i];
            float yl = S->cbufL[i][il], yr = S->cbufR[i][ir];
            S->csL[i] = yl * damp2 + S->csL[i] * damp1;
            S->csR[i] = yr * damp2 + S->csR[i] * damp1;
            S->cbufL[i][il] = inl + S->csL[i] * fb;
            S->cbufR[i][ir] = inr + S->csR[i] * fb;
            if (++il >= ll) il = 0; if (++ir >= rl) ir = 0;
            S->ciL[i] = il; S->ciR[i] = ir;
            outl += yl; outr += yr;
        }
        for (int i = 0; i < 4; i++) {
            int ll = AP_LEN[i] + AP_OFF[i], rl = AP_LEN[i] + (23 - AP_OFF[i]);
            int il = S->aiL[i], ir = S->aiR[i];
            float bl = S->abufL[i][il], br = S->abufR[i][ir];
            float ol = -outl + bl, or_ = -outr + br;
            S->abufL[i][il] = outl + bl * 0.5f;
            S->abufR[i][ir] = outr + br * 0.5f;
            outl = ol; outr = or_;
            if (++il >= ll) il = 0; if (++ir >= rl) ir = 0;
            S->aiL[i] = il; S->aiR[i] = ir;
        }
        float wetL = outl * 0.62f, wetR = outr * 0.62f;
        dryL += wetL * 0.86f + wetR * 0.14f;
        dryR += wetR * 0.86f + wetL * 0.14f;
    }

    // --- master bus ----------------------------------------------------------
    // gentle high-pass (DC blocker), fade-out, drive and soft limiting
    float fade = 1.f;
    if (beat > 253.f) fade = satf((258.f - beat) / 5.f);
    if (beat > 259.f) fade = 0.f;
    float trim = master_trim_at(beat) * MASTER_GAIN * fade;
    float xl = dryL * trim, xr = dryR * trim;
    float yl = xl - S->dcxL + 0.995f * S->dcyL; S->dcxL = xl; S->dcyL = yl;
    float yr = xr - S->dcxR + 0.995f * S->dcyR; S->dcxR = xr; S->dcyR = yr;
    *outL = tanhf(yl * MASTER_CURVE) * 0.88f;
    *outR = tanhf(yr * MASTER_CURVE) * 0.88f;
}

static void synth_render(Synth *S, float *out, int frames) {
    for (int i = 0; i < frames; i++) {
        long long n = S->n;
        int step = (int)((double)n * INV_STEP);
        if (step != S->last_ev) {
            S->last_ev = step;
            if (step >= 0 && step < 1024) synth_event(S, step);
        }
        float beat = (float)((double)n / SAMPLES_PER_BEAT);
        S->beat = beat;
        float l = 0.f, r = 0.f;
        if (beat < 259.5f) synth_sample(S, beat, &l, &r);
        S->duck *= 0.999884f;
        out[2 * i] = l; out[2 * i + 1] = r;
        S->n = n + 1;
    }
}

// Fast-forward to an arbitrary beat (for -t / scene jumps). Audio thread only.
static void synth_seek(Synth *S, float beat) {
    long long target = (long long)((double)beat * SAMPLES_PER_BEAT);
    float sink[2048];
    long long remain = target - S->n;
    while (remain > 0) {
        int chunks = remain > 1024 ? 1024 : (int)remain;
        synth_render(S, sink, chunks);
        remain -= chunks;
    }
}

#endif
