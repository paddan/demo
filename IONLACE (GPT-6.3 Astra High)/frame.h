#ifdef __METAL_VERSION__
#include <metal_stdlib>
using namespace metal;
#else
#include <simd/simd.h>
using float4 = simd_float4;
using uint4 = simd_uint4;
#endif

struct Frame {
    uint4 tag;      // space, form, material, dressing
    uint4 seed;     // both halves of the identity, longitudinal & transverse counts
    float4 res;     // pixel size, aspect, film grain
    float4 t;       // local seconds, local beats, passage fraction, bass envelope
    float4 hit;     // snare, upper voice, in, out
    float4 notes;   // position and decay of two recent arpeggio voices
    float4 a, b, c; // lighting
    float4 r, s;    // independent random parameters
    float4 eye, X, Y, Z;
    float4 sun;
    float4 mod; // swept time, gesture, chord, angular rate
};
