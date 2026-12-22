// SUPERNOVA — generative chiptune engine.
// CoreAudio HAL output unit, one render callback on the audio thread.
// A 16th-note step sequencer spawns short-lived voices (kick, snare, hat,
// bass, arp, pad, lead, crash). Sections (chords, tempo, patterns) are
// regenerated from a PRNG forever — the music never repeats either.
// Stereo feedback delay gives the "spaced out" space; auto-pan voices.

#import "supernova.h"
#include <AudioToolbox/AudioToolbox.h>
#include <math.h>
#include <string.h>
#include <time.h>
#include <stdatomic.h>

// ---------------------------------------------------------------------------
// Shared with the render thread (lock-free)
// ---------------------------------------------------------------------------
static _Atomic float g_beat   = 0.0f;
static _Atomic float g_bass   = 0.0f;
static _Atomic float g_energy = 0.0f;
static _Atomic int   g_cue    = 0;
static _Atomic int   g_sectionBeats = 32;

void SNAudioPoll(float *beat, float *bass, float *energy) {
    *beat = atomic_load(&g_beat);
    *bass = atomic_load(&g_bass);
    *energy = atomic_load(&g_energy);
}
void SNAudioCue(void) { atomic_store(&g_cue, 1); }
int SNAudioSectionBeats(void) { return atomic_load(&g_sectionBeats); }

// ---------------------------------------------------------------------------
// PRNG — xorshift32, seeded from clock each run
// ---------------------------------------------------------------------------
typedef struct { uint32_t s; } RNG;
static uint32_t rnd(RNG *r) {
    r->s ^= r->s << 13; r->s ^= r->s >> 17; r->s ^= r->s << 5;
    return r->s;
}
static float rndf(RNG *r) { return (rnd(r) >> 8) * (1.0f / 16777216.0f); }
static int   rndi(RNG *r, int n) { return (int)(rndf(r) * n) % n; }

// ---------------------------------------------------------------------------
// Voices
// ---------------------------------------------------------------------------
enum { V_KICK, V_SNARE, V_HAT, V_BASS, V_ARP, V_PAD, V_LEAD, V_CRASH, V_MAXT };
enum { MAX_VOICES = 28 };

typedef struct {
    int    active, type;
    double age;          // seconds since spawn
    double dur;          // envelope length hint
    double freq;
    float  amp, pan;     // pan -1..1
    double phase;        // oscillator phase (bass/arp/pad/lead)
    double phase2;       // detuned second osc (pad/lead)
    float  lp, hp, prev; // filter states
    float  duty;         // pulse width for arp
    int    note;         // midi note
    float  sendEcho;     // echo send amount
} Voice;

// ---------------------------------------------------------------------------
// Engine state (audio thread only)
// ---------------------------------------------------------------------------
typedef struct {
    RNG rng;
    double sampleRate, spb;      // seconds per beat
    double beat;                 // fractional beat position
    int    stepIndex;            // next 16th-note step to fire
    int    leadDeg;              // lead motif walk position

    // section (regenerated every sectionBeats beats)
    int    sectionBeats;
    int    sectionStep;          // steps since section start
    int    bpm;
    int    rootMidi;             // bass root
    int    prog[4];              // chord degrees (scale indices)
    int    chordType;            // 0 minor, 1 major-ish flavour
    unsigned arpMask[16];        // per-step: bit0..2 chord tone, bit3 octave
    int    hatDensity;           // 0..3
    int    leadOn;
    float  arpDuty;

    // running FX/transport
    Voice  v[MAX_VOICES];
    float  kickEnv;
    float  energy;
    float  delayL[65536], delayR[65536];
    int    delayW;
    float  delayTimeSamples;
    float  fbL, fbR;             // feedback filter states
    int    fillBeats;            // >0: snare roll countdown
    double t;                    // seconds since start
} Engine;

static Engine g_eng;
static AudioComponentInstance g_unit = NULL;

#define MIDI_HZ(m) (440.0 * pow(2.0, ((m) - 69) / 12.0))

// natural minor scale degrees, semitone offsets
static const int kScale[7] = {0, 2, 3, 5, 7, 8, 10};

static int scaleNote(int root, int degree) {
    int oct = degree / 7;
    int idx = degree % 7;
    return root + kScale[idx] + oct * 12;
}

// chord tones for degree d: root, third, fifth, seventh (stacked in scale)
static int chordTone(int root, int degree, int tone, int octaveJump) {
    int d = degree + tone * 2;             // thirds stacking in-scale
    return scaleNote(root, d) + octaveJump * 12;
}

// ---------------------------------------------------------------------------
// Voice spawning
// ---------------------------------------------------------------------------
static Voice *allocVoice(void) {
    for (int i = 0; i < MAX_VOICES; i++)
        if (!g_eng.v[i].active) return &g_eng.v[i];
    return NULL;
}

static void spawnKick(Engine *e) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_KICK; v->amp = 0.95; v->dur = 0.4;
}
static void spawnSnare(Engine *e, float amp) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_SNARE; v->amp = amp; v->dur = 0.25;
    v->pan = ((rndf(&e->rng) - 0.5f) * 0.3f);
}
static void spawnHat(Engine *e, float amp, float pan) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_HAT; v->amp = amp; v->dur = 0.12;
    v->pan = pan;
}
static void spawnCrash(Engine *e) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_CRASH; v->amp = 0.4; v->dur = 2.5;
    v->sendEcho = 0.5f;
}
static void spawnBass(Engine *e, int note, double lenBeats) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_BASS; v->note = note;
    v->freq = MIDI_HZ(note); v->amp = 0.5; v->dur = lenBeats * e->spb;
    v->pan = 0.0f;
}
static void spawnArp(Engine *e, int note, float pan) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_ARP; v->note = note;
    v->freq = MIDI_HZ(note); v->amp = 0.22; v->dur = 0.3;
    v->pan = pan; v->duty = e->arpDuty; v->sendEcho = 0.45f;
}
static void spawnPad(Engine *e, int root, int degree) {
    for (int tone = 0; tone < 3; tone++) {
        Voice *v = allocVoice(); if (!v) return;
        int note = chordTone(root, degree, tone, 1) + 12;
        memset(v, 0, sizeof(*v));
        v->active = 1; v->type = V_PAD; v->note = note;
        v->freq = MIDI_HZ(note);
        v->amp = 0.10f; v->dur = e->spb * 7.5;
        v->pan = (tone - 1) * 0.55f + (rndf(&e->rng) - 0.5f) * 0.3f;
        v->sendEcho = 0.6f;
        v->phase2 = rndf(&e->rng) * 0.01;
    }
}
static void spawnLead(Engine *e, int note) {
    Voice *v = allocVoice(); if (!v) return;
    memset(v, 0, sizeof(*v));
    v->active = 1; v->type = V_LEAD; v->note = note;
    v->freq = MIDI_HZ(note);
    v->amp = 0.16f; v->dur = e->spb * (1.5f + rndf(&e->rng) * 2.0f);
    v->pan = (rndf(&e->rng) - 0.5f) * 1.2f;
    v->sendEcho = 0.7f;
    v->phase2 = rndf(&e->rng) * 0.01;
}

// ---------------------------------------------------------------------------
// Section: regenerate chords, tempo, patterns. Runs forever, never repeats.
// ---------------------------------------------------------------------------
static int chordToneE(Engine *e, int root, int degree, int tone, int oct) {
    int note = scaleNote(root, degree + tone * 2) + oct * 12;
    if (tone == 1 && e->chordType) note += 1;   // major-ish third flavour
    return note;
}

static void newSection(Engine *e) {
    e->sectionBeats = 16 + rndi(&e->rng, 5) * 8;      // 16..48 beats
    e->bpm = 118 + rndi(&e->rng, 8) * 2;              // 118..132
    e->spb = 60.0 / e->bpm;
    e->rootMidi = 33 + rndi(&e->rng, 12);
    int first = rndi(&e->rng, 6);
    e->prog[0] = first;
    for (int i = 1; i < 4; i++) {
        int nd;
        do { nd = rndi(&e->rng, 6); } while (nd == e->prog[i - 1]);
        e->prog[i] = nd;
    }
    e->chordType = rndi(&e->rng, 2);
    e->hatDensity = rndi(&e->rng, 4);
    e->leadOn = rndi(&e->rng, 2);
    e->leadDeg = rndi(&e->rng, 7);
    static const float duties[] = {0.125f, 0.25f, 0.5f};
    e->arpDuty = duties[rndi(&e->rng, 3)];
    for (int i = 0; i < 16; i++) {
        unsigned m = 0;
        if (rndf(&e->rng) < 0.62f) {
            static const unsigned tones[] = {0, 2, 4, 6, 1, 3};
            m = tones[rndi(&e->rng, 6)];
            if (rndf(&e->rng) < 0.3f) m |= 8;         // octave up
        }
        e->arpMask[i] = m;
    }
    // dotted-eighth ping-pong delay, slightly different per channel
    e->delayTimeSamples = e->spb * 0.75 * e->sampleRate;
    atomic_store(&g_sectionBeats, e->sectionBeats);
}

// ---------------------------------------------------------------------------
// Step sequencer: one 16th-note per call
// ---------------------------------------------------------------------------
static void fireStep(Engine *e, int step) {
    int stepsPerSection = e->sectionBeats * 4;
    if (e->sectionStep >= stepsPerSection) {
        e->sectionStep = 0;
        newSection(e);
        stepsPerSection = e->sectionBeats * 4;
    }
    int local = e->sectionStep;
    e->sectionStep++;

    int degree = e->prog[(local / 16) % 4];
    RNG *r = &e->rng;

    // drums ---------------------------------------------------------------
    if (local % 4 == 0) spawnKick(e);
    if (local % 16 == 4 || local % 16 == 12) spawnSnare(e, 0.5f);
    if (e->fillBeats > 0) {
        spawnSnare(e, 0.2f + 0.3f * rndf(r));
    }
    int hatAmp = 0;
    if (e->hatDensity >= 1 && local % 2 == 0) hatAmp = 1;
    if (e->hatDensity >= 2 && local % 2 == 1) hatAmp = 1;
    if (e->hatDensity >= 3 && rndf(r) < 0.3f) hatAmp = 1;
    if (hatAmp)
        spawnHat(e, (local % 4 == 0 ? 0.22f : 0.13f) * (0.7f + rndf(r) * 0.6f),
                 ((local / 2) % 2 ? 0.65f : -0.65f));

    // bass ----------------------------------------------------------------
    if (local % 4 == 0 || (local % 16 == 14 && rndf(r) < 0.5f)) {
        int note = scaleNote(e->rootMidi, degree);
        if (local % 16 == 14) note += (rndf(r) < 0.5f ? 7 : 12);
        spawnBass(e, note, 0.45);
    }

    // arpeggio -------------------------------------------------------------
    unsigned m = e->arpMask[local % 16];
    if (m) {
        int tone = m & 7;
        int oct = 1 + ((m & 8) ? 1 : 0);
        int note = chordToneE(e, e->rootMidi, degree, tone, oct);
        float pan = ((local % 4) < 2 ? -0.6f : 0.6f) + (rndf(r) - 0.5f) * 0.2f;
        spawnArp(e, note, pan);
    }

    // pad every 2 bars ------------------------------------------------------
    if (local % 32 == 0) spawnPad(e, e->rootMidi, degree);

    // lead motif ------------------------------------------------------------
    if (e->leadOn && local % 2 == 0 && rndf(r) < 0.22f) {
        e->leadDeg += rndi(r, 3) - 1;
        if (e->leadDeg < 0) e->leadDeg = 0;
        if (e->leadDeg > 11) e->leadDeg = 11;
        int note = scaleNote(e->rootMidi, e->leadDeg + 7);
        spawnLead(e, note);
    }
}

// ---------------------------------------------------------------------------
// Per-sample voice rendering (audio thread, no allocation)
// ---------------------------------------------------------------------------
static void renderSample(Engine *e, float *outL, float *outR) {
    double dt = 1.0 / e->sampleRate;
    double sr = e->sampleRate;
    float sl = 0, sr_ = 0, sendL = 0, sendR = 0;

    e->kickEnv *= (float)exp(-dt * 9.0);

    for (int i = 0; i < MAX_VOICES; i++) {
        Voice *v = &e->v[i];
        if (!v->active) continue;
        v->age += dt;
        if (v->age > v->dur + 0.15f) { v->active = 0; continue; }

        float x = 0, env = 0;
        switch (v->type) {
        case V_KICK: {
            double f = 42.0 + 135.0 * exp(-v->age * 30.0);
            v->phase += f / sr;
            env = (float)exp(-v->age * 7.5);
            x = (float)sin(v->phase * 6.283185) * env;
            x += (rndf(&e->rng) - 0.5f) * (float)exp(-v->age * 350.0) * 0.5f;
            if (env > e->kickEnv) e->kickEnv = env;
            break;
        }
        case V_SNARE: {
            float n = rndf(&e->rng) - 0.5f;
            float x_ = n - v->prev * 0.7f;          // highpassed noise
            v->prev = n;
            v->phase += 190.0 / sr;                 // tonal body
            env = (float)exp(-v->age * 17.0);
            x = (x_ * 0.8f + (float)sin(v->phase * 6.283185) * 0.35f) * env * 1.3f;
            break;
        }
        case V_HAT: {
            float n = rndf(&e->rng) - 0.5f;
            x = (n - v->prev * 0.9f);
            v->prev = n;
            env = (float)exp(-v->age * 60.0);
            x *= env * 1.8f;
            break;
        }
        case V_CRASH: {
            float n = rndf(&e->rng) - 0.5f;
            x = n - v->prev * 0.85f;
            v->prev = n;
            env = (float)exp(-v->age * 2.0);
            x *= env;
            v->pan = 0.8f * sin(v->age * 1.7);        // swirl wide
            break;
        }
        case V_BASS: {
            v->phase += v->freq / sr;
            float saw = (float)fmod(v->phase, 1.0) * 2.0f - 1.0f;
            float fc = 180.0f + 900.0f * (float)exp(-v->age * 6.0);
            float al = (float)(1.0 - exp(-6.283185 * fc / sr));
            v->lp += al * (saw - v->lp);
            env = fminf((float)(v->age / 0.006), 1.0f);
            if (v->age > v->dur) env *= fmaxf(0.0f, (float)(v->dur + 0.12 - v->age) / 0.12);
            env *= 1.0f - 0.55f * e->kickEnv;          // sidechain pump
            x = v->lp * env * 1.6f;
            break;
        }
        case V_ARP: {
            v->phase += v->freq / sr;
            float ph = (float)fmod(v->phase, 1.0);
            x = (ph < v->duty ? 1.0f : -1.0f);
            env = (float)exp(-v->age * 9.0);
            x *= env * v->amp * 4.0f;
            break;
        }
        case V_PAD: {
            v->phase += v->freq / sr;
            v->phase2 += v->freq * 1.006 / sr;
            float saw = (float)fmod(v->phase, 1.0) * 2.0f - 1.0f
                      + ((float)fmod(v->phase2, 1.0) * 2.0f - 1.0f);
            float fc = 350.0f + 700.0f * (0.5f + 0.5f * sin(v->age * 0.9));
            float al = (float)(1.0 - exp(-6.283185 * fc / sr));
            v->lp += al * (saw * 0.5f - v->lp);
            env = fminf((float)(v->age / 0.9), 1.0f);
            if (v->age > v->dur) env *= fmaxf(0.0f, (float)(v->dur + 0.15 - v->age) / 0.15);
            x = v->lp * env;
            break;
        }
        case V_LEAD: {
            double vib = 1.0 + 0.005 * sin(v->age * 33.0);
            v->phase += v->freq * vib / sr;
            v->phase2 += v->freq * 1.008 / sr;
            float ph = (float)fmod(v->phase, 1.0);
            float sq = ph < 0.3f ? 1.0f : -1.0f;
            float saw2 = (float)fmod(v->phase2, 1.0) * 2.0f - 1.0f;
            float fc = 1200.0f + 2500.0f * (float)exp(-v->age * 2.0);
            float al = (float)(1.0 - exp(-6.283185 * fc / sr));
            v->lp += al * (sq * 0.6f + saw2 * 0.4f - v->lp);
            env = fminf((float)(v->age / 0.02), 1.0f);
            if (v->age > v->dur) env *= fmaxf(0.0f, (float)(v->dur + 0.2 - v->age) / 0.2);
            x = v->lp * env;
            break;
        }
        }

        // pan law + echo send
        float gL = cosf((v->pan + 1.0f) * 0.7853981f);
        float gR = sinf((v->pan + 1.0f) * 0.7853981f);
        float s = (v->type == V_ARP) ? x : x * v->amp;
        sl += s * gL;
        sr_ += s * gR;
        sendL += s * gL * v->sendEcho;
        sendR += s * gR * v->sendEcho;
    }

    // stereo ping-pong echo (the "spaced out" part)
    int size = (int)sizeof(e->delayL) / sizeof(e->delayL[0]);
    e->delayL[e->delayW] = sendL;
    e->delayR[e->delayW] = sendR;
    int rdL = (e->delayW - (int)e->delayTimeSamples + size * 2) % size;
    int rdR = (e->delayW - (int)(e->delayTimeSamples * 0.66) + size * 2) % size;
    float ol = e->delayL[rdL], orv = e->delayR[rdR];
    // dark feedback: one-pole lowpass inside the loop, slight cross-feed
    e->fbL += 0.35f * (ol * 0.42f - e->fbL);
    e->fbR += 0.35f * (orv * 0.42f - e->fbR);
    e->delayL[e->delayW] += e->fbR * 0.2f;
    e->delayR[e->delayW] += e->fbL * 0.2f;
    sl += e->fbL * 0.8f;
    sr_ += e->fbR * 0.8f;
    e->delayW = (e->delayW + 1) % size;

    // master: soft clip
    float l = tanhf(sl * 1.1f) * 0.9f;
    float r = tanhf(sr_ * 1.1f) * 0.9f;
    *outL = l;
    *outR = r;

    if (e->fillBeats > 0 && (int)(e->beat * 4) % 16 == 15) e->fillBeats--;
}

// ---------------------------------------------------------------------------
// Render callback
// ---------------------------------------------------------------------------
static OSStatus renderCB(void *refcon,
                         AudioUnitRenderActionFlags *ioActionFlags,
                         const AudioTimeStamp *inTimeStamp,
                         UInt32 inBusNumber,
                         UInt32 nFrames,
                         AudioBufferList *ioData) {
    (void)refcon; (void)ioActionFlags; (void)inTimeStamp; (void)inBusNumber;
    Engine *e = &g_eng;
    Float32 *L = (Float32 *)ioData->mBuffers[0].mData;
    Float32 *R = (Float32 *)ioData->mBuffers[1].mData;

    if (atomic_exchange(&g_cue, 0)) {
        spawnCrash(e);
        e->fillBeats = 2;
    }

    double dt = 1.0 / e->sampleRate;
    for (UInt32 n = 0; n < nFrames; n++) {
        e->t += dt;
        e->beat += dt / e->spb;
        while ((int)(e->beat * 4.0) >= e->stepIndex) {
            fireStep(e, e->stepIndex);
            e->stepIndex++;
        }
        renderSample(e, &L[n], &R[n]);
    }

    // energy estimate for the visuals
    int active = 0;
    for (int i = 0; i < MAX_VOICES; i++) active += e->v[i].active ? 1 : 0;
    float target = 0.45f + 0.55f * fminf(1.0f, active / 9.0f);
    e->energy += (target - e->energy) * (float)(dt * 1.5);

    atomic_store(&g_beat, (float)e->beat);
    atomic_store(&g_bass, e->kickEnv);
    atomic_store(&g_energy, e->energy);
    return noErr;
}

// ---------------------------------------------------------------------------
// Lifecycle
// ---------------------------------------------------------------------------
static double deviceRate(UInt32 dev) {
    AudioObjectPropertyAddress a = {
        kAudioDevicePropertyNominalSampleRate,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain};
    Float64 r = 44100;
    UInt32 sz = sizeof(r);
    if (AudioObjectGetPropertyData(dev, &a, 0, NULL, &sz, &r) != noErr)
        r = 44100;
    return r;
}

void SNAudioStart(void) {
    memset(&g_eng, 0, sizeof(g_eng));
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    g_eng.rng.s = (uint32_t)(ts.tv_nsec ^ (ts.tv_sec << 8)) | 1;
    for (int i = 0; i < 64; i++) rnd(&g_eng.rng);

    AudioComponentDescription desc;
    desc.componentType = kAudioUnitType_Output;
    desc.componentSubType = kAudioUnitSubType_HALOutput;
    desc.componentManufacturer = kAudioUnitManufacturer_Apple;
    desc.componentFlags = 0;
    desc.componentFlagsMask = 0;
    AudioComponent comp = AudioComponentFindNext(NULL, &desc);
    if (!comp) return;
    if (AudioComponentInstanceNew(comp, &g_unit) != noErr) { g_unit = NULL; return; }

    // route to the default output device, input off
    AudioObjectPropertyAddress a = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain};
    UInt32 dev = 0, sz = sizeof(dev);
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &sz, &dev) != noErr)
        dev = 0;
    g_eng.sampleRate = deviceRate(dev);
    g_eng.bpm = 124;
    g_eng.spb = 60.0 / g_eng.bpm;
    newSection(&g_eng);

    if (dev)
        AudioUnitSetProperty(g_unit, kAudioOutputUnitProperty_CurrentDevice,
                             kAudioUnitScope_Global, 0, &dev, sz);
    UInt32 inOff = 0;
    AudioUnitSetProperty(g_unit, kAudioOutputUnitProperty_EnableIO,
                         kAudioUnitScope_Input, 1, &inOff, sizeof(inOff));

    AudioStreamBasicDescription fmt;
    memset(&fmt, 0, sizeof(fmt));
    fmt.mSampleRate = g_eng.sampleRate;
    fmt.mFormatID = kAudioFormatLinearPCM;
    fmt.mFramesPerPacket = 1;
    fmt.mChannelsPerFrame = 2;
    fmt.mBitsPerChannel = 32;
    fmt.mBytesPerFrame = 8;
    fmt.mBytesPerPacket = 8;
    fmt.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsNonInterleaved;
    AudioUnitSetProperty(g_unit, kAudioUnitProperty_StreamFormat,
                         kAudioUnitScope_Input, 0, &fmt, sizeof(fmt));

    AURenderCallbackStruct cb;
    cb.inputProc = renderCB;
    cb.inputProcRefCon = NULL;
    AudioUnitSetProperty(g_unit, kAudioUnitProperty_SetRenderCallback,
                         kAudioUnitScope_Input, 0, &cb, sizeof(cb));

    if (AudioUnitInitialize(g_unit) == noErr &&
        AudioOutputUnitStart(g_unit) == noErr) {
        if (getenv("SN_DEBUG")) fprintf(stderr, "audio: running\n");
        return;
    }
    if (getenv("SN_DEBUG")) fprintf(stderr, "audio: start FAILED\n");
    AudioComponentInstanceDispose(g_unit);
    g_unit = NULL;
}

void SNAudioStop(void) {
    if (g_unit) {
        AudioOutputUnitStop(g_unit);
        AudioUnitUninitialize(g_unit);
        AudioComponentInstanceDispose(g_unit);
        g_unit = NULL;
    }
}