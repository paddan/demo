#pragma once
#include "score.h"
#include "frame.h"
using V = simd_float3;
inline float4 v4(V v, float s = 0) {
    return simd_make_float4(v, s);
}
inline float4 pigment(unsigned n) {
    return float4{float(n >> 16), float((n >> 8) & 255), float(n & 255), 255} / 255.f;
}
inline Frame direct(const Part& p, double now, int w, int h) {
    Frame u = {};
    float beat = now - p.start, progress = beat / p.length, t = beat * Beat / Rate, ar = float(w) / h;
    int tick = int(beat * 4), slot = 0;
    float kick = 0, snare = 0, pluck = 0;
    for (int q = tick; q >= 0 && q >= tick - 7; --q) {
        float age = beat - q * .25f;
        if (p.kick(q)) kick += expf(-age * 5.7f);
        if (p.snare(q)) snare += expf(-age * 7);
        if (int note = p.arpeggio(q)) {
            pluck += expf(-age * 8);
            if (slot < 4) {
                u.notes[slot++] = fmodf((note - 53) * .061f + age * .48f, 1.f);
                u.notes[slot++] = expf(-age * 2.7f);
            }
        }
    }
    float in = smooth(1 - beat / 1.6f),
          out = smooth(1 - (p.length - beat) / 1.8f) * (1 - smooth((beat - p.length) / 1.6f));
    if (!p.number) in = 0;
    u.t = {t, beat, progress, kick};
    u.hit = {snare, pluck, in, out};
    u.res = {float(w), float(h), ar, float(int(t * 120) % 1024)};
    u.tag = {U32(p.space), U32(p.form), U32(p.pick(17, 5)), U32(p.pick(18, 6))};
    u.seed = {U32(p.key), U32(p.key >> 32), 512, 24};
    // Linear-light pigment triplets: cold reflection, emission, counterlight.
    static constexpr unsigned palette[][3] = {
        {0x1234ff, 0x24eeff, 0xff3e18}, {0x3309c9, 0x15eaff, 0xff6317}, {0x0516bc, 0xff1562, 0x5bffff},
        {0x4c0bf4, 0xfd1756, 0xffa52f}, {0x04279c, 0x04ffba, 0xb429ff}, {0x4005f9, 0x2da4ff, 0xff108b},
        {0x14187f, 0xff3514, 0xffab5a}, {0x1b0977, 0xff1673, 0xff6922}, {0x003366, 0x09ffd2, 0xff5115},
        {0x011adb, 0x15b8ff, 0xff2063}, {0x032848, 0xbcff12, 0x12dfff}};
    auto col = palette[p.colour];
    u.a = pigment(col[0]);
    u.b = pigment(col[1]);
    u.c = pigment(col[2]);
    u.r = {p.f(8), p.f(9), p.f(10), p.f(11)};
    u.s = {p.f(12), p.f(13), p.f(14), p.f(15)};
    if (!p.number) {
        u.tag.z = 0;
        u.tag.w = 0;
    }
    float phase = u.r.y * Tau, sign = u.s.x < .5f ? -1 : 1;
    int bar = int(beat * .25f);
    float chord = p.chord(bar), prior = p.chord(bar > 0 ? bar - 1 : 0);
    float motion = smooth(fmodf(beat, 4.f) * .78f);
    chord = prior + (chord - prior) * motion;
    // The upper chord tones also set the frequencies of the travelling waves.
    int n = p.chord(bar);
    float prev = p.pitch(int(prior) + 4), pitch5 = p.pitch(n + 4);
    float glaze = .059f + .047f * sinf(.15f * t + u.r.x * Tau);
    u.b.xyz = u.b.xyz * (1.f - glaze) + glaze * u.b.zxy;
    u.c.xyz = u.c.xyz * (1.f - glaze * .6f) + glaze * .6f * u.c.yzx;
    u.a.w = exp2f((prev + (pitch5 - prev) * motion - 45.f) / 12.f);
    u.b.w = p.f(1143);
    u.c.w = p.number > 2 ? p.f(1144) : .5f;
    float jump = floorf(beat * .25f) + smooth(fmodf(beat * .25f, 1.f) * 3.5f);
    float move = t + .15f * jump, swing = move * (.55f + u.s.z * .4f) + phase;
    u.mod = {move, jump, chord, sign * (.34f + u.r.z * .47f)};
    float yaw = phase + sign * move * (.16f + .15f * u.s.y), pitch = .48f * sinf(swing * .47f);
    float roll = .14f * sinf(swing * .67f), dist = 6.7f + 1.6f * sinf(.6f * swing), focal = 1.86f;
    float travel = move * (5 + u.r.w * 4);
    V eye = {}, look = {};
    bool orbital = true;
    switch (p.space) {
    case Weave:
        if (!p.number) {
            yaw = .46f * sinf(.65f * t) + .18f * t;
            pitch = .26f * cosf(.86f * t);
            dist = 5.28f + 1.24f * sinf(.86f * t) - 1.12f * smooth((progress - .48f) * 2.8f);
        }
        dist -= out * 2.6f;
        break;
    case Runway:
        orbital = false;
        eye = {0, 0, travel};
        look = eye + V{.12f * sinf(swing), .09f * cosf(swing * .74f), 1};
        roll = sign * (move * (.23f + .31f * u.s.y) + .11f * jump);
        focal = 1.28f + .24f * cosf(.65f * swing);
        break;
    case Sounding:
    case Current:
    case Towers: {
        orbital = false;
        eye = {.85f * sinf(swing * .36f), 1.25f + .54f * cosf(.8f * swing) + .68f * in, travel};
        look = eye + V{.08f * cosf(.54f * swing), -.032f + .06f * sinf(.55f * swing), 1};
        roll *= p.space == Sounding ? .23f : 1.55f;
        focal = 1.49f + .18f * sinf(.65f * swing);
        if (p.space == Towers) {
            eye.y += 1.2f;
            look.y += 1.39f;
        }
        break;
    }
    case Facet:
        roll = move * .24f;
        break;
    case Anemone:
        pitch = .28f + .38f * cosf(swing * .31f);
        dist = 6.8f + 1.12f * sinf(swing * .59f);
        break;
    case Fracture:
        dist += .88f;
        break;
    case Well:
        yaw = sign * move * .13f;
        pitch = .21f + .32f * sinf(swing * .39f);
        roll = sign * (.27f + .32f * cosf(swing * .41f));
        dist = 7.8f + 1.3f * sinf(.48f * swing);
        break;
    case Calyx:
        yaw = .75f * sinf(swing * .29f);
        pitch *= .46f;
        dist -= .52f;
        break;
    case Tracer:
        dist += 1.4f;
        break;
    case Armillary:
        dist += .22f;
        break;
    case Ray:
        pitch = .54f + .35f * sinf(.42f * swing);
        yaw = .64f * sinf(.38f * swing);
        dist = 6.9f + .88f * cosf(.48f * swing);
        break;
    case Aeolian:
        pitch = .16f + .33f * sinf(.63f * swing);
        yaw = .25f * cosf(.54f * swing);
        roll = .34f * cosf(swing * .57f);
        dist = 5.1f + .89f * sinf(.44f * swing);
        break;
    case Engine:
        orbital = false;
        eye = {0, 0, travel};
        look = eye + V{.11f * sinf(swing), .14f * cosf(swing * .54f), 1};
        roll = sign * (.23f * move + .28f * jump);
        focal = 1.42f + .19f * sinf(swing);
        break;
    case Crown:
        pitch = .26f + .31f * cosf(.49f * swing);
        yaw = .55f * sinf(.35f * swing);
        dist = 6.6f + 1.54f * sinf(.52f * swing);
        break;
    }
    if (orbital) {
        dist += .68f * in - .48f * out;
        dist *= fmaxf(1, 1.35f / ar);
        eye = dist * V{sinf(yaw) * cosf(pitch), sinf(pitch), -cosf(yaw) * cosf(pitch)};
        look = {.39f * sinf(swing * .46f), .18f * cosf(.67f * swing), 0};
    }
    V Z = simd_normalize(look - eye), right = simd_normalize(simd_cross(V{0, 1, 0}, Z)),
      up = simd_cross(Z, right);
    V X = right * cosf(roll) + up * sinf(roll), Y = simd_cross(Z, X);
    focal *= 1 + .011f * kick + .004f * snare + .14f * (in + out);
    u.eye = v4(eye, focal);
    u.X = v4(X, travel);
    u.Y = v4(Y, roll);
    u.Z = v4(Z, phase);
    V sun = simd_normalize(V{.5f * (u.r.x - .5f), .205f + .16f * u.s.z, 1});
    if (orbital)
        sun = simd_normalize(Z + X * (.88f * sign + .15f * cosf(swing * .26f)) + Y * (u.s.z - .5f));
    u.sun = v4(sun, .118f + .122f * u.r.y);
    return u;
}
