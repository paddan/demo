// CHRYSALIS | show timeline and GPU uniform layout shared by host and shaders.
#ifndef SHOW_H
#define SHOW_H

#include <stddef.h>
#include "score.h"

#define END_BEAT 259.0f
#define TOTAL_STEPS 1024

enum {
    SC_BOOT = 0, SC_RASTER, SC_VECTOR, SC_AWAKEN, SC_BLOOM, SC_SKYWAY, SC_APOTHEOSIS, SC_REBOOT, SC_COUNT
};

typedef struct {
    int id;
    float local;     // local beats
    float dur;       // scene length in beats
    float progress;  // 0..1
    float localSec;  // local seconds
    float startBeat;
} SceneTime;

static const float SCENE_START[SC_COUNT] = { 0.f, 16.f, 48.f, 80.f, 120.f, 168.f, 200.f, 232.f };
static const float SCENE_END[SC_COUNT]   = { 16.f, 48.f, 80.f, 120.f, 168.f, 200.f, 232.f, 256.f };

static inline SceneTime scene_time(float beat) {
    SceneTime s;
    int id = SC_REBOOT;
    if (beat < 0.f) beat = 0.f;
    for (int i = 0; i < SC_COUNT; i++) {
        if (beat < SCENE_END[i]) { id = i; break; }
    }
    float st = SCENE_START[id], en = SCENE_END[id], lb = beat - st;
    if (lb < 0.f) lb = 0.f;
    if (lb > en - st && id != SC_REBOOT) lb = en - st;
    if (id == SC_REBOOT && lb > en - st) lb = en - st;
    s.id = id; s.local = lb; s.dur = en - st; s.progress = lb / (en - st);
    s.localSec = lb * (float)BEAT_SEC; s.startBeat = st;
    return s;
}

#define NLAYERS 12

typedef struct {
    float H0[4]; // output res x, y, aspect, time
    float H1[4]; // beat, local beats, scene dur, local seconds
    float H2[4]; // kick, bassOn, energy, progress
    float H3[4]; // gridH (0 = smooth), quant levels (0 = off), crt curvature, scan strength
    float H4[4]; // bloom strength, chromatic aberration, grain, flash
    float H5[4]; // crt collapse 0..1, fade, scene id, trail decay
    float H6[4]; // trail zoom, trail spin, layer count, brightness
    float H7[4]; // scene-specific film extras
    float S[8][4]; // scene parameters (particle pass uses S[0..3])
    float T[NLAYERS][20]; // 5 float4 per text layer
} Uniform;

_Static_assert(sizeof(Uniform) == 1216, "Uniform layout must match gpu.metal");

#endif
