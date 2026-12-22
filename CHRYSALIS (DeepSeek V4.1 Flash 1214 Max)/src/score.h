// CHRYSALIS | shared rhythm, energy and chord map (112 BPM, 64 bars).
#ifndef SCORE_H
#define SCORE_H

#include <math.h>

#define BPM       112.0
#define BEAT_SEC  (60.0 / BPM)
#define BAR_SEC   (4.0 * BEAT_SEC)
#define SAMPLE_RATE 48000
#define SAMPLES_PER_BEAT  (SAMPLE_RATE * BEAT_SEC)
#define SAMPLES_PER_STEP  (SAMPLES_PER_BEAT * 0.25)
#define INV_STEP          (1.0 / SAMPLES_PER_STEP)

enum { ERA_BOOT = 0, ERA_CHIP, ERA_VECTOR, ERA_AWAKEN, ERA_BLOOM, ERA_SKYWAY, ERA_APOTHEOSIS, ERA_REBOOT };

static inline int era_of_bar(int bar) {
    if (bar < 4)  return ERA_BOOT;
    if (bar < 12) return ERA_CHIP;
    if (bar < 20) return ERA_VECTOR;
    if (bar < 30) return ERA_AWAKEN;
    if (bar < 42) return ERA_BLOOM;
    if (bar < 50) return ERA_SKYWAY;
    if (bar < 58) return ERA_APOTHEOSIS;
    return ERA_REBOOT;
}

// Chord progression, two bars per chord unless noted.
static inline int chord_of_bar(int bar) {
    // 0 Dm, 1 Bb(maj7), 2 F, 3 C(add9)
    if (bar < 12)  return (bar - 4) / 2;
    if (bar < 20)  return (bar - 12) / 2;
    if (bar < 28)  return (bar - 20) / 2;
    if (bar == 28) return 1;
    if (bar == 29) return 3;
    if (bar < 38)  return (int[]){2, 3, 0, 1}[((bar - 30) / 2) & 3]; // F C Dm Bb
    if (bar < 40)  return 2;                                        // F
    if (bar == 40) return 1;                                        // Bb (build)
    if (bar == 41) return 3;                                        // C  (build)
    if (bar < 50)  return (int[]){2, 3, 0, 1}[((bar - 42) / 2) & 3]; // F C Dm Bb
    if (bar < 58)  return (int[]){1, 2, 3, 0}[((bar - 50) / 2) & 3]; // Bb F C Dm
    return 0;
}

static inline float kick_at(int bar, int p) {
    int e = era_of_bar(bar);
    if (e == ERA_BOOT || e == ERA_REBOOT) return 0.f;
    if (e == ERA_CHIP) {
        if (bar < 6) return (p == 0 || p == 8) ? 0.9f : 0.f;
        return (p % 4 == 0) ? 1.f : 0.f;
    }
    if (e == ERA_VECTOR) return (p % 4 == 0) ? 1.f : 0.f;
    if (e == ERA_AWAKEN) {
        if (bar == 28) return (p == 0 || p == 8) ? 0.9f : 0.f;
        if (bar == 29) return (p == 0) ? 0.9f : 0.f;
        if (bar == 27 && p == 14) return 0.7f;
        return (p % 4 == 0) ? 1.f : 0.f;
    }
    if (e == ERA_BLOOM) {
        if (bar == 41) return (p == 0 || p == 4 || p == 8) ? 1.f : 0.f;
        if (p % 4 == 0) return 1.f;
        if (p == 14 && (bar & 1) && bar < 40) return 0.72f;
        return 0.f;
    }
    if (e == ERA_SKYWAY || e == ERA_APOTHEOSIS) {
        if (e == ERA_APOTHEOSIS && bar == 57) {
            if (p < 8) return (p % 4 == 0) ? 1.f : 0.f;
            if (p == 8) return 0.8f;
            return 0.f;
        }
        if (p % 4 == 0) return 1.f;
        if (p == 14 && !(bar & 1)) return 0.7f;
        return 0.f;
    }
    return 0.f;
}

static inline float snare_at(int bar, int p) {
    int e = era_of_bar(bar);
    if (e == ERA_BOOT || e == ERA_REBOOT) return 0.f;
    if (e == ERA_CHIP) {
        if (p == 4 || p == 12) return bar >= 6 ? 0.72f : 0.46f;
        if (bar == 11 && p >= 14) return p == 14 ? 0.45f : 0.66f;
        return 0.f;
    }
    if (e == ERA_VECTOR) {
        if (bar == 19 && p >= 10) return (p % 2 == 0) ? 0.30f + 0.08f * (p - 10) : 0.f;
        if (p == 4 || p == 12) return 0.85f;
        return 0.f;
    }
    if (e == ERA_AWAKEN) {
        if (bar == 29) return p >= 8 ? 0.20f + 0.10f * (p - 8) : 0.f;
        if (bar == 28) return p == 8 ? 0.7f : 0.f;
        if (bar == 27 && p >= 13) return 0.42f + 0.18f * (p - 13);
        return (p == 4 || p == 12) ? 0.9f : 0.f;
    }
    if (e == ERA_BLOOM) {
        if (bar == 41) {
            if (p >= 8) return 0.22f + 0.105f * (p - 8);
            return (p == 4 || p == 12) ? 0.72f : 0.f;
        }
        if (p == 4 || p == 12) return 0.95f;
        if (bar == 39 && p == 15) return 0.45f;
        if (bar == 40 && p == 14) return 0.5f;
        return 0.f;
    }
    if (e == ERA_SKYWAY) {
        if (bar == 49 && p >= 13) return 0.45f + 0.2f * (p - 13);
        return (p == 4 || p == 12) ? 0.95f : 0.f;
    }
    if (e == ERA_APOTHEOSIS) {
        if (bar == 57) {
            if (p >= 8) return 0.25f + 0.105f * (p - 8);
            return p == 4 ? 0.9f : 0.f;
        }
        return (p == 4 || p == 12) ? 1.0f : 0.f;
    }
    return 0.f;
}

static inline float hat_at(int bar, int p) {
    int e = era_of_bar(bar);
    if (e == ERA_BOOT || e == ERA_REBOOT) return 0.f;
    if (e == ERA_CHIP) return (p & 1) ? 0.18f : ((p % 4 == 2) ? 0.38f : 0.10f);
    if (e == ERA_VECTOR) return (bar == 19 && p >= 12) ? 0.f : ((p & 1) ? 0.16f : ((p % 4 == 2) ? 0.45f : 0.2f));
    if (e == ERA_AWAKEN) {
        if (bar == 28) return (p & 1) ? 0.12f : 0.28f;
        if (bar == 29) return (p >= 8 && (p & 1)) ? 0.2f : 0.f;
        return (p & 1) ? 0.18f : ((p % 4 == 2) ? 0.5f : 0.3f);
    }
    if (e == ERA_BLOOM) {
        if (bar == 41 && p >= 8) return 0.f;
        return (p & 1) ? 0.19f : ((p % 4 == 2) ? 0.52f : 0.32f);
    }
    if (e == ERA_SKYWAY) return (p & 1) ? 0.19f : ((p % 4 == 2) ? 0.52f : 0.32f);
    if (e == ERA_APOTHEOSIS) {
        if (bar == 57 && p >= 8) return 0.f;
        return (p & 1) ? 0.2f : ((p % 4 == 2) ? 0.55f : 0.33f);
    }
    return 0.f;
}

static inline float ohat_at(int bar, int p) {
    int e = era_of_bar(bar);
    if (e < ERA_VECTOR || e == ERA_REBOOT) return 0.f;
    if (e == ERA_VECTOR) return (p == 2 || p == 6 || p == 10 || p == 14) ? 0.5f : 0.f;
    if (e == ERA_AWAKEN) {
        if (bar == 29) return 0.f;
        return (p == 2 || p == 6 || p == 10 || p == 14) ? 0.48f : 0.f;
    }
    if (e == ERA_BLOOM && bar == 41 && p >= 8) return 0.f;
    if (e == ERA_APOTHEOSIS && bar == 57 && p >= 8) return 0.f;
    return (p == 2 || p == 6 || p == 10 || p == 14) ? 0.55f : 0.f;
}

static inline float energy_at(double beat) {
    double b = beat * 0.25;
    if (b < 4.0) return (float)(0.22 + 0.035 * b);
    if (b < 12.0) return 0.45f + 0.1f * (float)((b - 4.0) / 8.0);
    if (b < 20.0) return 0.58f + 0.22f * (float)((b - 12.0) / 8.0);
    if (b < 28.0) return 0.84f + 0.06f * (float)((b - 20.0) / 8.0);
    if (b < 30.0) return 0.55f + 0.35f * (float)((b - 28.0) / 2.0);
    if (b < 40.0) return 0.95f;
    if (b < 42.0) return 0.82f + 0.18f * (float)((b - 40.0) / 2.0);
    if (b < 58.0) return 1.0f;
    if (b < 62.0) return 0.88f - 0.55f * (float)((b - 58.0) / 4.0);
    return 0.33f;
}

static inline float kick_env_at(float beat) {
    float stepf = beat * 4.f;
    int s = (int)floorf(stepf), v = 0;
    for (int k = 0; k < 6; k++) {
        int ss = s - k;
        if (ss < 0 || ss >= 1024) continue;
        float kv = kick_at(ss >> 4, ss & 15);
        if (kv <= 0.f) continue;
        float dt = beat - ss * 0.25f;
        v += (int)(kv * expf(-dt * 7.2f) * 125.f);
    }
    return (float)(v > 100 ? 100 : v) * 0.01f;
}

static inline float snare_env_at(float beat) {
    float stepf = beat * 4.f;
    int s = (int)floorf(stepf), v = 0;
    for (int k = 0; k < 5; k++) {
        int ss = s - k;
        if (ss < 0 || ss >= 1024) continue;
        float sv = snare_at(ss >> 4, ss & 15);
        if (sv <= 0.f) continue;
        float dt = beat - ss * 0.25f;
        v += (int)(sv * expf(-dt * 9.5f) * 110.f);
    }
    return (float)(v > 100 ? 100 : v) * 0.01f;
}

#endif
