// HYPERDRIFT — every world is a parametric fragment shader: p[16] random
// parameters + a 3-colour palette make each instance unique. fs post blends two
// worlds through a transition, adds bloom, CRT, glitch, text, tonemap & grain.
#include <metal_stdlib>
using namespace metal;

struct SU { float res[2]; float t, dur, beat, bar, kick, snare, hat, bass, energy, lead, kal, fish, roll, seed; float p[16]; float pal[9]; float gt, x, pad; };
struct PU { float res[2]; float gt, x, trans, flash, glitch, fade, kick, snare, energy, ca, grain, crt, bloom, pad; float tx[3][8]; float tw[8]; };
struct VO { float4 p [[position]]; };
#define P(i) u.p[i]
#define CP(i) float3(u.pal[(i) * 3], u.pal[(i) * 3 + 1], u.pal[(i) * 3 + 2])
#define FS(n) fragment float4 n(VO in [[stage_in]], constant SU& u [[buffer(0)]])
#define TAU 6.2831853
#define PI 3.14159265

vertex VO vs(uint i [[vertex_id]]) {
    VO o; float2 q = float2(float((i << 1) & 2), float(i & 2));
    o.p = float4(q * 2.0 - 1.0, 0.0, 1.0); return o;
}

// ---------------------------------------------------------------- helpers
static float2x2 rot(float a) { float c = cos(a), s = sin(a); return float2x2(float2(c, s), float2(-s, c)); }
static float h11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
static float h21(float2 p) { float3 q = fract(float3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
static float h31(float3 q) { q = fract(q * 0.1031); q += dot(q, q.zyx + 31.32); return fract((q.x + q.y) * q.z); }
static float3 h33(float3 q) { q = fract(q * float3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yxx) * q.zyx); }
static float vnoise(float3 x) {
    float3 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(h31(i), h31(i + float3(1,0,0)), f.x), mix(h31(i + float3(0,1,0)), h31(i + float3(1,1,0)), f.x), f.y),
               mix(mix(h31(i + float3(0,0,1)), h31(i + float3(1,0,1)), f.x), mix(h31(i + float3(0,1,1)), h31(i + float3(1,1,1)), f.x), f.y), f.z);
}
static float n2(float2 x) {
    float2 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h21(i), h21(i + float2(1,0)), f.x), mix(h21(i + float2(0,1)), h21(i + float2(1,1)), f.x), f.y);
}
static float fbm3(float3 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = p * 2.03 + 1.7; a *= 0.5; } return s; }
static float fbm2(float2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * n2(p); p = rot(0.6) * p * 2.03 + 1.7; a *= 0.5; } return s; }
static float3 camdir(float3 ro, float3 ta, float2 uv, float fl, float roll) {
    float3 f = normalize(ta - ro);
    float3 r = normalize(cross(float3(sin(roll), cos(roll), 0.0), f));
    return normalize(uv.x * r + uv.y * cross(f, r) + fl * f);
}
static float3 stars(float3 rd, float t, float dens) {
    float3 c = 0.0;
    for (int i = 0; i < 3; i++) {
        float3 p = rd * (90.0 + 110.0 * float(i)), id = floor(p), f = p - id;
        float3 r = h33(id + float(i) * 17.0);
        if (r.x < dens) {
            float d = length(f - (0.25 + 0.5 * h33(id + 3.7)));
            float b = (0.2 + r.y) * (0.65 + 0.35 * sin(t * (1.5 + r.z * 4.0) + r.x * 60.0));
            c += mix(float3(0.6, 0.75, 1.0), float3(1.0, 0.8, 0.6), r.z) * b * (0.0003 / (d * d + 0.0003)) * smoothstep(0.5, 0.2, d);
        }
    }
    return c;
}
static float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
static float2 sph(float3 ro, float3 rd, float r) {
    float b = dot(ro, rd), c = dot(ro, ro) - r * r, h = b * b - c;
    if (h < 0.0) return float2(-1.0);
    h = sqrt(h); return float2(-b - h, -b + h);
}
static float ridge(float x, float seed) {
    float h = 0.0, a = 1.0;
    for (int i = 0; i < 5; i++) { float n = 1.0 - abs(n2(float2(x, seed)) * 2.0 - 1.0); h += a * n * n; x = x * 2.03 + 1.3; a *= 0.5; }
    return h;
}
// screen coords with the per-world camera modifiers: roll, fisheye, kaleidoscope
static float2 suv(float2 fc, constant SU& u) {
    float2 r = float2(u.res[0], u.res[1]);
    float2 q = (2.0 * fc - r) / r.y; q.y = -q.y;
    q = rot(u.roll + 0.04 * sin(u.t * 0.23)) * q;
    if (u.fish > 0.0) q *= 1.0 + u.fish * 0.18 * dot(q, q);
    if (u.kal > 0.0) {
        float n = u.kal, a = atan2(q.y, q.x) + u.t * 0.04, l = length(q);
        a = abs(fmod(a + 100.0 * PI / n, TAU / n) - PI / n);
        q = float2(cos(a), sin(a)) * l;
    }
    return q;
}

// ======================================================= NEBULA — kaliset volume + fbm clouds
FS(f_nebula) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float warp = P(6) > 0.55 ? smoothstep(u.dur - 9.0, u.dur - 1.0, t) : 0.0;
    float3 rd = normalize(float3(uv, 1.9 - warp * 0.9));
    rd.xy = rot(P(1) * TAU + t * (P(2) - 0.5) * 0.04) * rd.xy;
    rd.xz = rot(P(3) * TAU + t * 0.011) * rd.xz;
    rd.yz = rot(P(4) * TAU - t * 0.007) * rd.yz;
    float zt = t * (0.008 + 0.01 * P(5)) + warp * warp * 0.25 + P(7) * 9.0;
    float3 ro = float3(1.0 + P(8) * 2.0, 0.5 + P(9) * 2.0, 0.5) + float3(0.15, 0.1, 1.0) * zt;
    float3 cA = CP(0), cB = CP(1);
    float kc = 0.5 + 0.06 * P(10);
    float3 vol = 0.0; float s = 0.1, fd = 1.0;
    for (int r = 0; r < 18; r++) {
        float3 p = ro + rd * s * 0.5;
        p = abs(0.9 - (p - 1.8 * floor(p / 1.8)));
        float pa = 0.0, a = 0.0;
        for (int i = 0; i < 15; i++) { p = abs(p) / dot(p, p) - kc; float l = length(p); a += abs(l - pa); pa = l; }
        float dm = max(0.0, 0.3 - a * a * 0.001);
        a *= a * a;
        if (r > 6) fd *= 1.0 - dm;
        vol += mix(cB, cA * 1.2 + 0.2, clamp(s * 0.6 - 0.2, 0.0, 1.0)) * a * fd * (0.15 + s * s * 0.4);
        fd *= 0.74; s += 0.1;
    }
    vol *= 0.000012;
    vol = min(vol * vol * (3.0 + 5.0 * P(11)), 2.5);
    float3 q = rd * (1.4 + P(12)) + float3(0.0, 0.0, zt * 0.6) + P(13) * 10.0;
    float f1 = fbm3(q), f2 = fbm3(q * 1.9 + 4.1 + f1 * 2.0);
    float3 neb = mix(cA, cB, smoothstep(0.3, 0.7, f2)) * pow(smoothstep(0.42, 0.95, f1 * 0.7 + f2 * 0.6), 2.2) * 1.4;
    neb += mix(float3(1.0, 0.9, 0.8), CP(2), 0.3) * pow(smoothstep(0.7, 1.0, f1 * 0.6 + f2 * 0.6), 6.0) * 2.0;
    float dust = smoothstep(0.42, 0.7, fbm3(q * 2.6 + 9.0 + f2));
    float3 col = (vol + neb) * mix(1.0, 0.08, dust);
    col += stars(rd, u.gt, 0.2) * (1.0 - dust * 0.85) * (1.0 + warp * 3.0);
    if (warp > 0.0) {
        float a = atan2(uv.y, uv.x), l = length(uv), id = floor(a * 90.0);
        float st = pow(h11(id), 30.0) * smoothstep(0.2, 1.2, l);
        col += mix(float3(0.6, 0.8, 1.0), CP(2), 0.4) * st * warp * 6.0 * fract(-l * 0.5 + u.t * 3.0 + h11(id + 0.5));
    }
    return float4(min(col, 8.0), 1.0);
}

// ======================================================= CONDUIT — polygonal neon tunnel
static float2 tpath(float z, float a) { return float2(sin(z * 0.12) * 2.2 + sin(z * 0.043 + 1.3) * 2.6, cos(z * 0.095) * 1.7 + sin(z * 0.057) * 1.1) * a; }
struct TH { float d, m, dn, ds; };
static TH tmap(float3 p, constant SU& u) {
    p.xy -= tpath(p.z, 0.4 + P(3));
    float N = floor(3.0 + P(0) * 7.0), seg = TAU / N, TR = 1.6 + 0.7 * P(2), RS = 3.0 + 3.0 * P(1);
    float a = atan2(p.y, p.x);
    float aa = a - seg * floor(a / seg + 0.5);
    float r = length(p.xy) * cos(aa);
    float zz = abs(fract(p.z) - 0.5);
    float g = max(smoothstep(0.44, 0.49, zz), smoothstep(seg * 0.5 - 0.03, seg * 0.5 - 0.01, abs(aa)));
    float wall = TR + 0.03 * g - r;
    float rz = p.z - RS * floor(p.z / RS + 0.5);
    float rib = max(abs(rz) - 0.14, (TR - 0.3) - r);
    float dn = length(float2(rz, r - (TR - 0.31))) - 0.03;
    float sa = aa * TR;
    float ds = length(float2(abs(sa) - 0.6, r - (TR - 0.01))) - 0.012;
    TH h; h.d = min(min(wall, rib), min(dn, ds)); h.dn = dn; h.ds = ds;
    h.m = h.d == dn ? 2.0 : h.d == ds ? 3.0 : h.d == rib ? 1.0 : 0.0;
    return h;
}
static float3 tnorm(float3 p, constant SU& u) {
    const float2 e = float2(0.0015, -0.0015);
    return normalize(e.xyy * tmap(p + e.xyy, u).d + e.yyx * tmap(p + e.yyx, u).d + e.yxy * tmap(p + e.yxy, u).d + e.xxx * tmap(p + e.xxx, u).d);
}
static float3 ringcol(float ri, constant SU& u) {
    if (P(5) > 0.7) return 0.55 + 0.45 * cos(TAU * (ri * 0.11 + u.t * 0.15 + float3(0.0, 0.33, 0.67)));
    return fmod(abs(ri), 2.0) < 1.0 ? CP(0) : CP(1);
}
static float ringI(float ri, constant SU& u) {
    float w = 0.5 + 0.5 * sin(ri * 0.7 - u.t * 5.0);
    return (1.0 + 4.0 * u.kick + 2.0 * u.snare + 2.0 * u.bass) * (0.4 + 0.6 * w * w);
}
static float3 tglow(float3 p, TH h, constant SU& u) {
    float RS = 3.0 + 3.0 * P(1), ri = floor(p.z / RS + 0.5);
    float pulse = pow(0.5 + 0.5 * sin(p.z * 0.4 - u.t * 9.0), 12.0);
    return ringcol(ri, u) * ringI(ri, u) * exp(-h.dn * 14.0) * 0.05 + (CP(2) * 0.6 + 0.3) * (0.2 + 3.0 * pulse) * exp(-h.ds * 30.0) * 0.03;
}
FS(f_tunnel) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t, pa = 0.4 + P(3), RS = 3.0 + 3.0 * P(1);
    float z = t * (4.0 + 7.0 * P(4)) + t * t * 0.03 * P(6) + P(7) * 500.0;
    float3 ro = float3(tpath(z, pa), z), ta = float3(tpath(z + 3.0, pa), z + 3.0);
    float roll = (tpath(z + 6.0, pa).x - tpath(z, pa).x) * 0.12 + sin(t * 0.4) * 0.15 + (P(8) > 0.7 ? t * 0.3 : 0.0);
    float3 rd = camdir(ro, ta, uv, 1.2, roll);
    float3 col = 0.0, glow = 0.0;
    float tt = 0.05; TH h; bool hit = false;
    for (int i = 0; i < 120; i++) {
        float3 p = ro + rd * tt;
        h = tmap(p, u);
        glow += tglow(p, h, u);
        if (h.d < 0.0006 * tt) { hit = true; break; }
        tt += h.d * 0.85;
        if (tt > 90.0) break;
    }
    float3 p = ro + rd * tt;
    if (hit) {
        float3 n = tnorm(p, u);
        float ri = floor(p.z / RS + 0.5), rz = p.z - RS * ri;
        if (h.m > 2.5) col = (CP(2) * 0.6 + 0.3) * 3.0;
        else if (h.m > 1.5) col = ringcol(ri, u) * ringI(ri, u) * 2.5;
        else {
            float sd = rz > 0.0 ? 1.0 : -1.0;
            float3 L = ringcol(ri, u) * ringI(ri, u) / (1.0 + rz * rz * 1.5)
                     + ringcol(ri + sd, u) * ringI(ri + sd, u) / (1.0 + (RS - abs(rz)) * (RS - abs(rz)) * 1.5);
            float2 q = p.xy - tpath(p.z, pa);
            float N = floor(3.0 + P(0) * 7.0), sa = atan2(q.y, q.x) / TAU * N * 1.5, si = floor(sa + 0.5);
            float pid = h21(float2(floor(p.z), si));
            float3 base = h.m > 0.5 ? float3(0.1) : float3(0.05, 0.055, 0.07) * (0.4 + pid);
            col = base * L * 0.9;
            float2 lq = abs(float2(fract(p.z) - 0.5, sa - si));
            if (pid > 0.8 && h.m < 0.5) col += mix(CP(2), CP(0), step(0.9, pid)) * 3.0
                * smoothstep(0.2, 0.17, lq.x) * smoothstep(0.08, 0.06, lq.y) * (0.6 + 0.4 * sin(u.t * 4.0 + pid * 50.0));
            float3 rr = reflect(rd, n), rg = 0.0, ro2 = p + n * 0.02;
            float t2 = 0.02;
            for (int i = 0; i < 40; i++) {
                float3 q2 = ro2 + rr * t2;
                TH h2 = tmap(q2, u);
                rg += tglow(q2, h2, u);
                if (h2.d < 0.002) { float r2 = floor(q2.z / RS + 0.5); if (h2.m > 1.5) rg += (h2.m > 2.5 ? CP(2) * 2.0 : ringcol(r2, u) * ringI(r2, u) * 2.0); break; }
                t2 += h2.d;
                if (t2 > 30.0) break;
            }
            float fr = 0.04 + 0.96 * pow(1.0 - max(dot(-rd, n), 0.0), 5.0);
            col += rg * (0.3 + 0.7 * fr) * 0.7 * exp(-t2 * 0.04);
        }
    }
    col = col * exp(-tt * 0.035) + glow;
    return float4(col, 1.0);
}

// ======================================================= CATHEDRAL — apollonian gasket flythrough
static float3 fpath(float z) { return float3(0.32 * sin(z * 0.61) + 0.1 * sin(z * 1.3), 0.22 * cos(z * 0.47), z); }
static float fmap(float3 p, float s, float3 bx, thread float& orb) {
    float3 q = p; float sc = 1.0; orb = 1e4;
    for (int i = 0; i < 8; i++) {
        q = -bx + 2.0 * bx * fract(0.5 * q / bx + 0.5);
        float r2 = dot(q, q);
        orb = min(orb, r2);
        float k = s / r2; q *= k; sc *= k;
    }
    return max(0.25 * abs(q.y) / sc, 0.1 - length(p.xy - fpath(p.z).xy));
}
FS(f_fract) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float s = 1.08 + 0.1 * P(0) + 0.04 * sin(t * 0.13);
    float3 bx = float3(1.0);
    float z = t * (0.16 + 0.16 * P(1)) + P(2) * 40.0;
    float3 ro = fpath(z), ta = fpath(z + 0.4);
    float3 rd = camdir(ro, ta, uv, 1.1, sin(t * 0.21) * 0.6 + P(5) * 3.0);
    float tt = 0.002, orb = 0.0, d = 0.0; float3 glow = 0.0;
    float3 gcol = CP(0);
    bool hit = false;
    for (int i = 0; i < 140; i++) {
        d = fmap(ro + rd * tt, s, bx, orb);
        glow += gcol * exp(-d * 600.0) * 0.0022 * (0.4 + u.kick * 2.0);
        if (d < 0.00025 * (1.0 + tt * 3.0)) { hit = true; break; }
        tt += d;
        if (tt > 8.0) break;
    }
    float3 fogc = CP(1) * 0.025;
    float3 col = fogc;
    if (hit) {
        float3 p = ro + rd * tt;
        const float2 e = float2(0.0002, -0.0002); float dum;
        float3 n = normalize(e.xyy * fmap(p + e.xyy, s, bx, dum) + e.yyx * fmap(p + e.yyx, s, bx, dum) + e.yxy * fmap(p + e.yxy, s, bx, dum) + e.xxx * fmap(p + e.xxx, s, bx, dum));
        float ao = 0.0, sca = 1.0;
        for (int i = 1; i <= 5; i++) { float hh = 0.004 * float(i); ao += (hh - fmap(p + n * hh, s, bx, dum)) * sca; sca *= 0.7; }
        ao = clamp(1.0 - ao * 60.0, 0.0, 1.0);
        float3 ld = ro + float3(0.0, 0.05, 0.25) - p; float ll = length(ld); ld /= ll;
        float dif = max(dot(n, ld), 0.0) / (1.0 + ll * ll * 6.0);
        float spe = pow(max(dot(reflect(rd, n), ld), 0.0), 24.0) / (1.0 + ll * ll * 12.0);
        float3 stone = P(6) > 0.6 ? float3(0.3, 0.27, 0.3) : float3(0.95, 0.85, 0.7);
        float3 base = mix(stone, stone * (0.5 + 0.6 * CP(2)), clamp(orb * 1.2, 0.0, 1.0));
        float3 lc = mix(float3(1.0, 0.9, 0.8), CP(1) * 0.5 + 0.5, 0.5);
        col = base * (dif * lc * 4.5 + 0.1 * ao * (0.5 + 0.5 * n.y)) * ao + spe * lc * 1.5 * ao;
        float vein = smoothstep(0.12, 0.0, orb);
        col += gcol * vein * (0.3 + 3.0 * u.kick + 1.0 * u.snare) * pow(0.5 + 0.5 * sin(p.z * 20.0 - u.t * 4.0), 3.0);
        col = mix(fogc, col, exp(-tt * tt * 0.25));
    }
    col += glow;
    return float4(col, 1.0);
}

// ======================================================= LATTICE — KIFS beams with energy pulses
static float3 kpath(float z) { return float3(sin(z * 0.15) * 0.9, cos(z * 0.11) * 0.7, z); }
static float kmap(float3 p, constant SU& u, thread float2& info) {
    float3 q = p;
    q.z = q.z - 8.0 * floor(q.z / 8.0 + 0.5);
    float s = 1.0, tr = 1e4, sc = 1.36 + 0.05 * P(5);
    float2x2 r1 = rot(0.52 + 0.14 * P(3) + 0.15 * sin(u.t * 0.21)), r2 = rot(0.38 + 0.12 * P(4) + 0.1 * cos(u.t * 0.17));
    float3 off = float3(1.4 + 0.2 * P(0), 1.0 + 0.2 * P(1), 1.8 + 0.2 * P(2));
    for (int i = 0; i < 6; i++) {
        q = abs(q) - off;
        q.xy = r1 * q.xy; q.xz = r2 * q.xz;
        q *= sc; s *= sc;
        tr = min(tr, length(q.xy));
    }
    info = float2(tr, q.y / s);
    return max((length(q.xz) - 0.09) / s, 0.5 - length(p.xy - kpath(p.z).xy));
}
FS(f_kifs) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float z = t * (1.8 + 1.8 * P(6)) + P(7) * 100.0;
    float3 ro = kpath(z), ta = kpath(z + 1.0);
    float3 rd = camdir(ro, ta, uv, 1.0, t * (0.3 * P(8) - 0.15) + sin(t * 0.3));
    float tt = 0.01, d = 0.0; float2 info = 0.0; float3 glow = 0.0; bool hit = false;
    float3 c1 = CP(0), c2 = CP(1);
    float en = 0.4 + 2.2 * u.kick + 0.8 * u.snare;
    float pf = 24.0 + 12.0 * P(9);
    for (int i = 0; i < 120; i++) {
        d = kmap(ro + rd * tt, u, info);
        float pulse = pow(0.5 + 0.5 * sin(info.y * pf - u.t * 6.0 + info.x * 2.0), 8.0);
        glow += mix(c2, c1, pulse) * exp(-d * 30.0) * 0.004 * en * (0.3 + 2.0 * pulse) * exp(-tt * 0.13);
        if (d < 0.0004 * tt) { hit = true; break; }
        tt += d * 0.85;
        if (tt > 30.0) break;
    }
    float3 col = 0.0;
    if (hit) {
        float3 p = ro + rd * tt; float2 dum;
        const float2 e = float2(0.0008, -0.0008);
        float3 n = normalize(e.xyy * kmap(p + e.xyy, u, dum) + e.yyx * kmap(p + e.yyx, u, dum) + e.yxy * kmap(p + e.yxy, u, dum) + e.xxx * kmap(p + e.xxx, u, dum));
        float3 ld = normalize(ro + float3(0.0, 0.3, 1.0) - p);
        float dif = max(dot(n, ld), 0.0);
        float fr = pow(1.0 - max(dot(-rd, n), 0.0), 4.0);
        float pulse = pow(0.5 + 0.5 * sin(info.y * pf - u.t * 6.0 + info.x * 2.0), 8.0);
        col = float3(0.02, 0.022, 0.03) * (0.3 + dif * 2.0) + fr * c2 * 0.5 + pow(max(dot(reflect(rd, n), ld), 0.0), 30.0) * 0.6;
        col += mix(c2, c1, pulse) * pulse * 3.0 * en;
        col *= exp(-tt * 0.22);
    }
    col += glow;
    return float4(col, 1.0);
}

// ======================================================= MERCURY GARDEN — chrome metaballs, mirror floor
static float blob(float3 p, float t, float k, constant SU& u) {
    float bb = length(p - float3(0.0, 0.2, 0.0)) - 3.4;
    if (bb > 0.3) return bb;
    float d = 1e9; int nb = 4 + int(P(0) * 5.0);
    for (int i = 0; i < nb; i++) {
        float fi = float(i) + P(1) * 10.0;
        float3 c = float3(sin(t * 0.7 + fi * 1.7) * 1.5, sin(t * 0.9 + fi * 2.3) * 0.8 + 0.2, cos(t * 0.6 + fi * 1.1) * 1.5);
        d = smin(d, length(p - c) - (0.45 + 0.18 * sin(fi * 3.0 + t)), 0.7 + 0.5 * P(2));
    }
    return d + 0.035 * sin(p.x * 9.0 + t * 3.0) * sin(p.y * 9.0) * sin(p.z * 9.0 + t) * k;
}
static float bmap(float3 p, float t, float k, constant SU& u, thread int& m) {
    float b = blob(p, t, k, u), f = p.y + 1.5;
    m = b < f ? 1 : 0; return min(b, f);
}
static float3 benv(float3 rd, float t, constant SU& u) {
    float3 c = mix(float3(0.004, 0.003, 0.01), CP(1) * 0.06, smoothstep(-0.3, 1.0, rd.y));
    float a = atan2(rd.z, rd.x);
    c += CP(0) * smoothstep(0.014, 0.0, abs(rd.y - 0.22)) * 5.0;
    c += CP(1) * smoothstep(0.01, 0.0, abs(rd.y - 0.04)) * 4.0;
    float pa = fract(a * (0.32 * floor(1.0 + P(3) * 4.0)) + t * 0.03);
    c += float3(1.0, 0.95, 0.9) * smoothstep(0.07, 0.06, abs(pa - 0.5)) * smoothstep(0.26, 0.24, abs(rd.y - 0.5)) * 2.5;
    c += float3(0.8, 0.85, 1.0) * smoothstep(0.92, 0.94, rd.y) * 3.0;
    return c;
}
FS(f_blobs) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t + P(4) * 50.0, k = u.kick * 2.0 + u.snare;
    float ca = t * (0.15 + 0.2 * P(5)), cr = 3.8 + 1.4 * P(6);
    float3 ro = float3(sin(ca) * cr, 0.3 + 1.2 * P(7) + 0.4 * sin(t * 0.3), cos(ca) * cr);
    float3 rd = camdir(ro, float3(0.0, -0.1, 0.0), uv, 1.6, 0.1 * sin(t * 0.4));
    float3 col = 0.0, thr = 1.0;
    for (int b = 0; b < 3; b++) {
        float tt = 0.01; int m = 0; bool hit = false;
        for (int i = 0; i < 100; i++) {
            float d = bmap(ro + rd * tt, t, k, u, m);
            if (d < 0.0008 * tt) { hit = true; break; }
            tt += d * 0.9;
            if (tt > 40.0) break;
        }
        if (!hit) { col += thr * benv(rd, t, u); break; }
        float3 p = ro + rd * tt;
        int dm;
        const float2 e = float2(0.001, -0.001);
        float3 n = normalize(e.xyy * bmap(p + e.xyy, t, k, u, dm) + e.yyx * bmap(p + e.yyx, t, k, u, dm) + e.yxy * bmap(p + e.yxy, t, k, u, dm) + e.xxx * bmap(p + e.xxx, t, k, u, dm));
        float fr = pow(1.0 - max(dot(-rd, n), 0.0), 5.0);
        if (m == 1) {
            float3 iri = 0.5 + 0.5 * cos(TAU * (fr * 1.2 + n.y * 0.35 + t * 0.05 + float3(0.0, 0.33, 0.67)));
            float3 tint = mix(mix(float3(0.92), CP(2) * 0.5 + 0.5, P(8)), iri, 0.55 * P(9));
            thr *= tint * (0.6 + 0.4 * fr);
        } else {
            float r = length(p.xz), w = 0.03 + tt * 0.002;
            for (int j = 0; j < 2; j++) {
                float ph = fract(u.beat * 0.5 + float(j) * 0.5);
                col += thr * CP(2) * smoothstep(w, 0.0, abs(r - ph * 9.0)) * (1.0 - ph) * (0.4 + 2.0 * u.energy) * 1.5;
            }
            thr *= 0.03 + 0.7 * fr;
        }
        rd = reflect(rd, n); ro = p + n * 0.003;
    }
    return float4(col, 1.0);
}

// ======================================================= OUTRUN — grid, sun, ridges
FS(f_synth) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float beat = exp(-fract(u.beat) * 4.0);
    float3 ro = float3(0.0, 0.7 + 0.05 * sin(t * 0.5), t * (4.0 + 5.0 * P(0)));
    float3 rd = normalize(float3(uv.x, uv.y + 0.1, 1.7));
    rd.xy = rot(sin(t * 0.25) * 0.035) * rd.xy;
    float2 sp = rd.xy / rd.z;
    float hz = sp.y;
    float3 cS = CP(0), cT = mix(CP(1), float3(1.0, 0.8, 0.2), 0.5), cG = CP(2);
    float3 col = mix(cS * 0.4, cS * 0.06 + float3(0.02, 0.0, 0.05), smoothstep(0.0, 0.15, hz));
    col = mix(col, float3(0.004, 0.0, 0.02), smoothstep(0.12, 0.55, hz));
    col += stars(rd, u.gt, 0.15) * smoothstep(0.1, 0.3, hz);
    float2 so = sp - float2((P(1) - 0.5) * 0.7, 0.2);
    float sr = length(so), SR = 0.26 + 0.14 * P(2);
    float3 sun = mix(cS, cT, smoothstep(-SR * 0.7, SR, so.y)) * 1.5;
    float cut = so.y < 0.06 ? step(0.5 - 0.42 * smoothstep(0.06, -SR, so.y), fract(so.y * (16.0 + 12.0 * P(3)) + t * 0.6)) : 1.0;
    float sm = smoothstep(SR, SR - 0.005, sr) * cut;
    col = mix(col, sun, sm);
    col += cS * exp(-max(sr - SR, 0.0) * 5.0) * 0.25 * (1.0 - sm) * (1.0 + 0.5 * beat);
    for (int k = 1; k >= 0; k--) {
        float fk = float(k);
        float x = sp.x * (2.5 - fk) + fk * 7.0 + t * 0.01 * (1.0 + fk) + P(4) * 30.0;
        float side = smoothstep(0.05, 0.9, abs(sp.x)) * (1.0 - 0.3 * fk);
        float mh = ridge(x, fk * 5.0) * (0.035 + 0.17 * side) * (1.0 - 0.35 * fk);
        if (hz > 0.0 && hz < mh) {
            float3 lc = k == 1 ? CP(1) : cS;
            float gx = abs(fract(x * 6.0) - 0.5), gy = abs(fract((hz / max(mh, 1e-3)) * 5.0) - 0.5);
            float wire = smoothstep(0.08, 0.0, 0.5 - max(gx, gy)) * (0.15 + 0.85 * hz / mh);
            col = lc * (k == 1 ? 0.06 : 0.02) + lc * wire * 0.5 + lc * smoothstep(0.004, 0.0, mh - hz) * 2.0;
        }
    }
    float tt = -ro.y / min(rd.y, -1e-4);
    float3 p = ro + rd * tt;
    float2 fw = fwidth(p.xz) + 1e-4, ga = p.xz + 0.5 * fw, gb = p.xz - 0.5 * fw;
    float2 gi = (floor(ga) + min(fract(ga) * 30.0, 1.0) - floor(gb) - min(fract(gb) * 30.0, 1.0)) / (30.0 * fw);
    float line = (1.0 - (1.0 - gi.x) * (1.0 - gi.y)) * 2.5 / (1.0 + tt * 0.02);
    if (rd.y < 0.0) {
        float3 lc = mix(cS, cG, smoothstep(0.0, 25.0, tt));
        float3 gc = cS * 0.01 + lc * line * (1.0 + 1.5 * beat);
        gc += lc * smoothstep(0.04, 0.0, abs(fract(p.z * 0.05 - t * 0.35) - 0.5)) * line * 3.0;
        gc += cS * exp(-abs(p.x - so.x * tt) * 0.3) * exp(-tt * 0.01) * 0.04;
        col = mix(gc, cS * 0.3, 1.0 - exp(-tt * 0.018));
    }
    col += cS * exp(-abs(hz) * 70.0) * 0.4;
    return float4(col, 1.0);
}

// ======================================================= GAS GIANT — bands, rings, moon
static float ringd(float r, float r0, float r1, float g) {
    if (r < r0 || r > r1) return 0.0;
    float d = 0.55 + 0.45 * sin(r * 41.0) * sin(r * 13.0 + 1.0);
    d *= smoothstep(r0, r0 + 0.15, r) * smoothstep(r1, r1 - 0.17, r);
    d *= 1.0 - 0.92 * smoothstep(0.035, 0.0, abs(r - g));
    d *= 0.55 + 0.45 * n2(float2(r * 95.0, 0.5));
    return clamp(d, 0.0, 1.0);
}
FS(f_planet) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float ca = P(0) * TAU + t * 0.03, dist = 5.6 - t * 0.012 * P(1) * 8.0;
    float3 ro = float3(sin(ca) * dist, 0.5 + 1.2 * P(2) - t * 0.01, cos(ca) * dist);
    float3 rd = camdir(ro, float3(0.0), uv + float2(0.55 * (P(3) > 0.5 ? 1.0 : -1.0), 0.05), 2.4, 0.12 * sin(t * 0.2) + (P(4) - 0.5) * 0.6);
    float3 L = normalize(float3(sin(ca + 2.2 + P(5)), 0.2 + 0.3 * P(6), cos(ca + 2.2 + P(5))));
    float r0 = 1.35 + 0.25 * P(7), r1 = r0 + 0.6 + 0.6 * P(8), gp = mix(r0, r1, 0.45 + 0.2 * P(9));
    bool rings = P(10) > 0.2;
    float3 col = stars(rd, u.gt, 0.22) * 0.8;
    col += CP(2) * 0.4 * pow(fbm3(rd * 2.5 + 3.0 + P(11) * 9.0), 3.0) * 0.25;
    float sd = max(dot(rd, L), 0.0);
    col += float3(1.0, 0.85, 0.6) * (pow(sd, 3000.0) * 30.0 + pow(sd, 60.0) * 0.4 + pow(sd, 6.0) * 0.05);
    // moon
    float3 mc = float3(sin(P(12) * TAU) * 3.2, 0.3 + 0.6 * P(13), cos(P(12) * TAU) * 3.2);
    float2 mh = sph(ro - mc, rd, 0.16);
    float2 hp = sph(ro, rd, 1.0);
    float cd = length(ro - rd * dot(ro, rd));
    float3 atm = mix(float3(0.3, 0.55, 1.0), CP(1), 0.5);
    if (hp.x < 0.0 && dot(ro, rd) < 0.0) col += atm * exp(-(cd - 1.0) * 30.0) * 0.6 * smoothstep(-0.6, 0.6, dot(normalize(ro - rd * dot(ro, rd)), L));
    if (mh.x > 0.0 && (hp.x < 0.0 || mh.x < hp.x)) {
        float3 n = normalize(ro + rd * mh.x - mc);
        float cr = fbm3(n * 6.0 + 2.0);
        col = float3(0.6, 0.58, 0.55) * (0.5 + 0.6 * cr) * smoothstep(-0.05, 0.3, dot(n, L)) * 0.9;
    }
    if (hp.x > 0.0) {
        float3 n = normalize(ro + rd * hp.x);
        float lon = atan2(n.z, n.x);
        float w = fbm3(n * 3.0 + float3(0.0, 0.0, t * 0.03));
        float b = n.y * (9.0 + 9.0 * P(14)) + w * 2.2 + 0.3 * sin(lon * 3.0 + t * 0.05 + n.y * 25.0) + 0.15 * fbm3(n * 12.0 + w);
        float3 c1 = mix(float3(0.9, 0.72, 0.5), CP(0), 0.45), c2 = mix(float3(0.75, 0.38, 0.16), CP(1), 0.45);
        float3 c3 = float3(0.32, 0.16, 0.1), c4 = mix(float3(0.4, 0.5, 0.7), CP(2), 0.5);
        float3 base = mix(mix(c1, c2, smoothstep(-0.4, 0.4, sin(b))), mix(c3, c4, 0.5 + 0.5 * sin(b * 0.31)), smoothstep(0.2, 0.9, sin(b * 0.53 + 1.0)));
        float2 so = float2(lon - 1.2 - t * 0.01, (n.y + 0.32) * 2.6);
        base = mix(base, c2 * 1.1, smoothstep(0.35, 0.0, length(so * float2(1.0, 1.6)) + 0.08 * fbm3(n * 9.0)) * 0.8);
        float dif = smoothstep(-0.12, 0.5, dot(n, L));
        float3 pp = ro + rd * hp.x;
        float sh = 1.0;
        if (rings && L.y * pp.y < 0.0) { float st = -pp.y / L.y; sh = 1.0 - 0.85 * ringd(length((pp + L * st).xz), r0, r1, gp); }
        float fr = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        col = base * dif * sh * 0.9 + base * 0.004 + atm * fr * 1.5 * smoothstep(-0.35, 0.4, dot(n, L));
    }
    float tr = -ro.y / rd.y;
    if (rings && tr > 0.0 && (hp.x < 0.0 || tr < hp.x)) {
        float3 rp = ro + rd * tr; float rr = length(rp.xz);
        float dn = ringd(rr, r0, r1, gp);
        if (dn > 0.0) {
            float lit = sph(rp, L, 1.0).x > 0.0 ? 0.04 : 1.0;
            float3 rc = mix(float3(0.85, 0.75, 0.6), mix(float3(0.55, 0.5, 0.48), CP(0), 0.3), n2(float2(rr * 30.0, 1.0)));
            float sp = step(0.985, h21(floor(float2(rr * 700.0, atan2(rp.z, rp.x) * 600.0)))) * (0.5 + 3.0 * u.hat);
            col = mix(col, rc * lit * (0.7 + pow(sd, 4.0) * 2.0) * 0.8 + sp * lit, dn * 0.92);
        }
    }
    return float4(col, 1.0);
}

// ======================================================= EVENT HORIZON — lensed black hole + accretion disk
static float3 hbg(float3 d, constant SU& u) {
    float3 c = stars(d, u.gt, 0.3);
    float g = exp(-abs(dot(d, normalize(float3(0.3, 1.0, P(9) - 0.5)))) * 6.0);
    c += mix(CP(1), CP(2), fbm3(d * 3.0)) * pow(fbm3(d * 2.0 + 5.0), 2.0) * (0.04 + 0.25 * g);
    return c;
}
FS(f_hole) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float ca = P(0) * TAU + t * 0.05 * (P(1) - 0.5), el = 0.05 + 0.28 * P(2);
    float dist = 15.0 + 6.0 * P(3) - t * 0.06 * P(4);
    float3 ro = float3(sin(ca) * cos(el), sin(el), cos(ca) * cos(el)) * dist;
    float3 rd = camdir(ro, float3(0.0, 0.0, 0.0), uv + float2((P(5) - 0.5) * 0.5, 0.0), 1.5 + 0.8 * P(6), (P(7) - 0.5) * 0.5);
    float Rin = 2.6 + 0.6 * P(8), Rout = 7.0 + 5.0 * P(10);
    float3 pos = ro, vel = rd, col = 0.0;
    float tr = 1.0;
    float h2 = dot(cross(pos, vel), cross(pos, vel));
    float3 hot = mix(float3(1.0, 0.9, 0.8), CP(0), 0.3), cool = CP(0) * 0.7 + CP(1) * 0.3;
    for (int i = 0; i < 200; i++) {
        float r2 = dot(pos, pos), r = sqrt(r2);
        if (r < 1.0) { tr = 0.0; break; }
        if (r > 30.0 && dot(pos, vel) > 0.0) break;
        float dt = clamp(0.08 * r - 0.03, 0.03, 1.5);
        vel += -1.5 * h2 * pos / (r2 * r2 * r) * dt;
        float3 np = pos + vel * dt;
        if (pos.y * np.y < 0.0) {
            float3 x = mix(pos, np, pos.y / (pos.y - np.y));
            float rr = length(x.xz);
            if (rr > Rin && rr < Rout) {
                float om = 2.2 * pow(rr, -1.5), a0 = atan2(x.z, x.x) + t * om * (0.6 + P(11));
                float n = fbm3(float3(cos(a0) * 1.6, sin(a0) * 1.6, rr * (1.5 + 1.5 * P(14))) + P(13) * 20.0);
                float n2b = fbm3(float3(cos(a0) * 4.0, sin(a0) * 4.0, rr * 6.0) + 3.0);
                float dens = pow(n * 0.7 + n2b * 0.5, 2.0) * 1.6 * smoothstep(Rin, Rin + 0.6, rr) * smoothstep(Rout, Rout - 3.0, rr);
                float3 vd = normalize(cross(float3(0.0, 1.0, 0.0), x)) * sqrt(0.5 / rr);
                float g = 1.0 / max(1.0 - dot(vd, -normalize(vel)) * 1.6, 0.2);
                float temp = pow(Rin / rr, 1.4);
                float3 dc = (cool * temp * 1.3 + hot * temp * temp * temp * 0.9) * g * g * g * (1.0 + 1.5 * u.kick * u.energy);
                float a = clamp(dens * 1.1, 0.0, 0.95);
                col += tr * dc * a;
                tr *= 1.0 - a;
            }
        }
        pos = np;
        if (tr < 0.01) break;
    }
    col += tr * hbg(normalize(vel), u);
    return float4(min(col, 12.0), 1.0);
}

// ======================================================= GYROID REEF — bioluminescent lattice caves
static float gyr(float3 p, float s) { p *= s; return dot(sin(p), cos(p.zxy)) / s; }
static float3 rpath(float z, constant SU& u) { return float3(sin(z * 0.21) * 1.3 * P(5), cos(z * 0.17) * 0.9 * P(6), z); }
static float rmap(float3 p, constant SU& u, thread float& em) {
    float s = 0.9 + 0.8 * P(0);
    float g = gyr(p, s);
    float d = abs(g) - (0.12 + 0.2 * P(1)) / s;
    d += 0.1 * gyr(p + 1.3, s * 3.3) / (1.0 + P(2));
    em = gyr(p + float3(0.0, 0.0, u.t * 0.4), s * 2.1);
    return max(d * 0.55, 0.7 - length(p.xy - rpath(p.z, u).xy));
}
FS(f_reef) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float z = t * (0.8 + 1.2 * P(3)) + P(4) * 300.0;
    float3 ro = rpath(z, u), ta = rpath(z + 1.5, u);
    float3 rd = camdir(ro, ta, uv, 1.1, sin(t * 0.17) * 0.5 + P(7) * 2.0);
    float3 fogc = CP(1) * 0.012;
    float tt = 0.05, em = 0.0, d = 0.0; bool hit = false; float3 glow = 0.0;
    for (int i = 0; i < 110; i++) {
        float3 p = ro + rd * tt;
        d = rmap(p, u, em);
        float spark = smoothstep(0.08, 0.0, abs(em));
        glow += CP(0) * spark * exp(-d * 20.0) * 0.015 * (0.5 + 2.0 * u.kick + u.snare) * exp(-tt * 0.15);
        if (d < 0.001 * tt) { hit = true; break; }
        tt += d;
        if (tt > 25.0) break;
    }
    float3 col = fogc;
    if (hit) {
        float3 p = ro + rd * tt; float e2;
        const float2 e = float2(0.002, -0.002);
        float3 n = normalize(e.xyy * rmap(p + e.xyy, u, e2) + e.yyx * rmap(p + e.yyx, u, e2) + e.yxy * rmap(p + e.yxy, u, e2) + e.xxx * rmap(p + e.xxx, u, e2));
        rmap(p, u, em);
        float ao = clamp(rmap(p + n * 0.15, u, e2) / 0.15, 0.0, 1.0);
        float3 ld = normalize(ro + float3(0.3, 0.4, 0.8) - p);
        float ll = length(ro - p);
        float dif = max(dot(n, ld), 0.0);
        float spe = pow(max(dot(reflect(rd, n), ld), 0.0), 40.0);
        float3 base = CP(2) * 0.1 + 0.025;
        col = base * (dif * 1.1 / (1.0 + ll * ll * 0.3) + 0.03) * (0.3 + 0.7 * ao) + spe * 0.35 / (1.0 + ll * ll * 0.2);
        col += CP(1) * 0.12 * pow(1.0 - max(dot(-rd, n), 0.0), 3.0) * ao;
        float3 sc = p * 7.0, sid = floor(sc);
        float spots = step(0.85, h31(sid)) * smoothstep(0.2, 0.1, length(fract(sc) - 0.5));
        float vein = smoothstep(0.06, 0.0, abs(em));
        float pulse = 0.5 + 0.5 * sin(p.z * 1.5 - u.t * 3.0);
        col += CP(0) * vein * (0.3 + 2.5 * u.kick + 2.0 * pulse * pulse) * 0.9;
        col += CP(1) * spots * (0.6 + 0.4 * sin(u.gt * 3.0 + h31(sid) * 40.0)) * 2.0;
        col = mix(fogc, col, exp(-tt * tt * 0.012));
    }
    col += glow;
    float2 pq = in.p.xy / u.res[1] * 30.0;            // drifting plankton
    float pk = h21(floor(pq + float2(0.0, u.t * 0.6)));
    col += CP(0) * step(0.997, pk) * smoothstep(0.3, 0.0, length(fract(pq + float2(0.0, u.t * 0.6)) - 0.5)) * 0.6;
    return float4(col, 1.0);
}

// ======================================================= CITADEL — mandelbox
static float mbox(float3 p, float s, thread float& trap) {
    float4 z = float4(p, 1.0); trap = 1e4;
    for (int i = 0; i < 9; i++) {
        z.xyz = clamp(z.xyz, -1.0, 1.0) * 2.0 - z.xyz;
        float r2 = dot(z.xyz, z.xyz);
        trap = min(trap, r2);
        z *= clamp(max(0.25 / r2, 0.25), 0.0, 1.0) * 4.0;
        z = float4(z.xyz * s, z.w * abs(s)) + float4(p, 1.0);
    }
    return (length(z.xyz) - abs(s - 1.0)) / z.w - pow(abs(s), -8.0);
}
FS(f_box) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float s = -1.9 - 0.35 * P(1);
    float B = s > 0.0 ? 2.0 * (s + 1.0) / (s - 1.0) : 2.2;
    float ca = P(2) * TAU + t * 0.035 * (P(3) - 0.4), el = 0.25 + 0.5 * P(4);
    float dist = B * (2.3 - 0.8 * smoothstep(0.0, u.dur, t) * P(5));
    float3 ro = float3(sin(ca) * cos(el), sin(el), cos(ca) * cos(el)) * dist;
    float3 ta = float3(sin(t * 0.07), cos(t * 0.05), 0.0) * B * 0.15 * P(6);
    float3 rd = camdir(ro, ta, uv, 1.6 + P(7), (P(8) - 0.5) * 0.6);
    float tt = 0.0, trap = 0.0, d = 0.0; bool hit = false; float3 glow = 0.0;
    float2 bb = sph(ro, rd, B * 1.8);
    if (bb.y > 0.0) {
        tt = max(bb.x, 0.0);
        for (int i = 0; i < 100; i++) {
            float3 p = ro + rd * tt;
            d = mbox(p, s, trap);
            glow += CP(0) * exp(-trap * 4.0) * exp(-d * 40.0 / B) * 0.006 * (0.4 + 2.0 * u.kick);
            if (d < 0.0006 * tt) { hit = true; break; }
            tt += d;
            if (tt > bb.y) break;
        }
    }
    float3 col = mix(CP(1) * 0.012, CP(2) * 0.03, 0.5 + 0.5 * rd.y) + stars(rd, u.gt, 0.12) * 0.5;
    if (hit) {
        float3 p = ro + rd * tt; float dum;
        float2 e = float2(0.0005, -0.0005) * tt;
        float3 n = normalize(e.xyy * mbox(p + e.xyy, s, dum) + e.yyx * mbox(p + e.yyx, s, dum) + e.yxy * mbox(p + e.yxy, s, dum) + e.xxx * mbox(p + e.xxx, s, dum));
        float ao = 0.0, sca = 1.0, st = B * 0.01;
        for (int i = 1; i <= 5; i++) { float hh = st * float(i); ao += (hh - mbox(p + n * hh, s, dum)) * sca; sca *= 0.6; }
        ao = clamp(1.0 - ao / st * 0.6, 0.0, 1.0);
        float3 l1 = normalize(float3(0.6, 0.8, 0.3)), l2 = normalize(float3(-0.7, -0.2, -0.5));
        float sh = 1.0, st2 = 0.01 * B;               // soft shadow
        for (int i = 0; i < 14; i++) { float h = mbox(p + l1 * st2, s, dum); sh = min(sh, 8.0 * h / st2); st2 += clamp(h, 0.005 * B, 0.2 * B); if (sh < 0.01) break; }
        sh = clamp(sh, 0.0, 1.0);
        float3 base = mix(float3(0.13, 0.13, 0.14), CP(2) * 0.18 + 0.02, smoothstep(0.2, 1.5, trap));
        col = base * (max(dot(n, l1), 0.0) * sh * float3(1.4, 1.3, 1.2) + max(dot(n, l2), 0.0) * CP(1) * 0.6 + 0.06) * ao;
        col += pow(max(dot(reflect(rd, n), l1), 0.0), 30.0) * sh * 0.6;
        float win = smoothstep(0.06, 0.0, trap) * (0.5 + 0.5 * sin(p.y * 3.0 - u.t * 2.0));
        col += CP(0) * win * (1.0 + 4.0 * u.kick) * 2.0;
        col = mix(col, CP(1) * 0.012, 1.0 - exp(-max(tt - B, 0.0) * 0.08 / B));
    }
    col += glow;
    return float4(col, 1.0);
}

// ======================================================= CUBE OCEAN — DDA columns breathing with the music
static float fh(float2 c, constant SU& u) {
    float t = u.t, f = 0.08 + 0.12 * P(0);
    float w = sin(c.x * f * 1.3 + t * 1.1) * cos(c.y * f + t * 0.8) + 0.5 * sin(dot(c, float2(0.7, 0.4)) * f * 2.0 - t * 1.7);
    float2 cc = c - u.p[1] * 40.0 - float2(u.t * (2.0 + 3.0 * P(2)), u.t * (3.0 + 4.0 * P(3)));
    float r = length(cc + float2(0.0, -14.0));
    float ph = fract(u.beat);
    float rip = exp(-pow(r - ph * 26.0, 2.0) * 0.08) * (1.0 - ph) * u.energy * 3.0;
    float n = h21(c) * 0.3 * P(4);
    return w * (0.9 + 0.8 * P(5)) + rip + n + 2.0 * u.bass * smoothstep(5.0, 0.0, r);
}
FS(f_field) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float2 mv = float2(t * (2.0 + 3.0 * P(2)), t * (3.0 + 4.0 * P(3))) + P(1) * 40.0;
    float3 ro = float3(mv.x, 3.5 + 3.0 * P(6) + sin(t * 0.2), mv.y);
    float3 ta = ro + float3(normalize(float2(2.0 + 3.0 * P(2), 3.0 + 4.0 * P(3))), 0.0).xzy * 10.0 + float3(0.0, -2.5 - 2.5 * P(7), 0.0);
    float3 rd = camdir(ro, ta, uv, 1.3, sin(t * 0.3) * 0.08);
    float3 sky = mix(CP(1) * 0.08, CP(1) * 0.004, smoothstep(-0.05, 0.3, rd.y));
    sky += CP(0) * exp(-abs(rd.y - 0.02) * 40.0) * 0.35;
    sky += stars(rd, u.gt, 0.2) * smoothstep(0.05, 0.3, rd.y);
    float g = 0.07;
    float2 cell = floor(ro.xz), st = sign(rd.xz), dd = abs(1.0 / rd.xz);
    float2 sd = (st * (cell - ro.xz) + st * 0.5 + 0.5) * dd;
    float3 col = sky; float hit = -1.0; float3 n = 0.0; float hh = 0.0;
    for (int i = 0; i < 180; i++) {
        float h = fh(cell, u);
        float3 bmin = float3(cell.x + g, -30.0, cell.y + g), bmax = float3(cell.x + 1.0 - g, h, cell.y + 1.0 - g);
        float3 t0 = (bmin - ro) / rd, t1 = (bmax - ro) / rd, tn = min(t0, t1), tf = max(t0, t1);
        float a = max(max(tn.x, tn.y), tn.z), b = min(min(tf.x, tf.y), tf.z);
        if (a < b && b > 0.0) { hit = a; hh = h; n = a == tn.y ? float3(0.0, 1.0, 0.0) : a == tn.x ? float3(-st.x, 0.0, 0.0) : float3(0.0, 0.0, -st.y); break; }
        if (sd.x < sd.y) { sd.x += dd.x; cell.x += st.x; } else { sd.y += dd.y; cell.y += st.y; }
        if (min(sd.x, sd.y) > 140.0) break;
    }
    if (hit > 0.0) {
        float3 p = ro + rd * hit;
        float3 rr = reflect(rd, n);
        float fr = 0.04 + 0.96 * pow(1.0 - max(dot(-rd, n), 0.0), 5.0);
        float3 env = mix(CP(1) * 0.08, CP(1) * 0.004, smoothstep(0.0, 0.3, rr.y)) + CP(0) * exp(-abs(rr.y - 0.02) * 30.0) * 0.4;
        float lvl = smoothstep(0.9, 2.6, hh);
        float3 em = mix(CP(2), CP(0), lvl) * lvl * lvl * (1.2 + 3.0 * u.kick);
        if (n.y > 0.5) {
            float2 q = abs(fract(p.xz) - 0.5);
            float edge = smoothstep(0.5 - g - 0.05, 0.5 - g, max(q.x, q.y));
            col = float3(0.006) + env * fr * 2.0 + em * (0.35 + 1.2 * edge) + CP(2) * edge * 0.04;
        } else {
            float vy = hh - p.y;
            col = float3(0.003) + env * fr * 0.8 + em * exp(-vy * 2.0) * 0.5;
        }
        col = mix(col, sky, 1.0 - exp(-hit * hit * 0.00012));
    }
    return float4(col, 1.0);
}

// ======================================================= TWISTER — retro rasterbars + raymarched twister
static float wmap(float3 p, constant SU& u, thread float3& lq) {
    float d = 1e9; int nt = 1 + int(P(0) * 2.99);
    for (int i = 0; i < nt; i++) {
        float x0 = (float(i) - float(nt - 1) * 0.5) * 2.2;
        float3 q = p - float3(x0 + sin(p.y * 0.4 + u.t + float(i)) * 0.4 * P(1), 0.0, 0.0);
        float a = q.y * (0.4 + 0.6 * P(2)) * sin(u.t * 0.5 + float(i) + P(3) * 6.0) + u.t * (1.0 + P(4)) + u.kick * 0.4 + float(i);
        q.xz = rot(a) * q.xz;
        float w = 0.55 - 0.1 * float(nt - 1);
        float3 b = abs(q) - float3(w, 50.0, w);
        float db = length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.04;
        if (db < d) { d = db; lq = q / w; }
    }
    return d * 0.5;
}
FS(f_twist) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float3 col = 0.0;
    // copper bars
    for (int i = 0; i < 9; i++) {
        float fi = float(i);
        float y = sin(t * (0.9 + 0.5 * P(5)) + fi * (0.35 + 0.3 * P(6))) * 0.75;
        float dy = abs(uv.y - y), w = 0.075;
        float3 bc = i % 3 == 0 ? CP(0) : i % 3 == 1 ? CP(1) : CP(2);
        float sh = clamp(1.0 - dy / w, 0.0, 1.0);
        col = mix(col, bc * (0.06 + 0.7 * sh * sh) + pow(sh, 16.0) * 0.4, step(dy, w) * 0.9);
    }
    // parallax starfield
    for (int l = 0; l < 3; l++) {
        float2 q = uv * (8.0 + 6.0 * float(l)) + float2(u.gt * (1.0 + float(l)) * (0.5 + P(7)), float(l) * 13.0);
        float2 id = floor(q), f = fract(q) - 0.5;
        float h = h21(id + float(l) * 7.0);
        col += step(0.93, h) * smoothstep(0.08, 0.0, length(f * float2(0.4, 1.0))) * (0.4 + 0.3 * float(l));
    }
    float3 ro = float3(0.0, t * 0.6, -6.0), rd = normalize(float3(uv, 2.0));
    float tt = 0.0; float3 lq = 0.0; bool hit = false;
    for (int i = 0; i < 100; i++) {
        float d = wmap(ro + rd * tt, u, lq);
        if (d < 0.001) { hit = true; break; }
        tt += d;
        if (tt > 14.0) break;
    }
    if (hit) {
        float3 p = ro + rd * tt, dq;
        const float2 e = float2(0.002, -0.002);
        float3 n = normalize(e.xyy * wmap(p + e.xyy, u, dq) + e.yyx * wmap(p + e.yyx, u, dq) + e.yxy * wmap(p + e.yxy, u, dq) + e.xxx * wmap(p + e.xxx, u, dq));
        wmap(p, u, lq);
        int face = abs(lq.x) > abs(lq.z) ? (lq.x > 0.0 ? 0 : 2) : (lq.z > 0.0 ? 1 : 3);
        float3 fc = face == 0 ? CP(0) : face == 1 ? CP(1) : face == 2 ? CP(2) : float3(0.9);
        float stripe = step(0.5, fract(p.y * (1.0 + 2.0 * P(8)) + (face == 1 || face == 3 ? 0.5 : 0.0)));
        fc *= 0.55 + 0.45 * stripe;
        float3 ld = normalize(float3(-0.5, 0.6, -1.0));
        float dif = max(dot(n, ld), 0.0);
        float spe = pow(max(dot(reflect(rd, n), ld), 0.0), 50.0);
        float rim = pow(1.0 - max(dot(-rd, n), 0.0), 3.0);
        col = fc * (0.12 + 1.3 * dif) + spe * 1.4 + rim * CP(1) * 0.8 + fc * u.kick * 0.6;
    }
    return float4(col, 1.0);
}

// ======================================================= AURORA — curtains over a mirror lake
static float3 aurora(float3 ro, float3 rd, constant SU& u, float dj) {
    float3 acc = 0.0;
    if (rd.y < 0.01) return acc;
    for (int i = 0; i < 30; i++) {
        float fi = (float(i) + dj) / 30.0;
        float h = 2.5 + fi * 10.0;
        float tt = (h - ro.y) / rd.y;
        float3 pt = ro + rd * tt;
        for (int c = 0; c < 2; c++) {
            float fc = float(c);
            float x = pt.x * (0.05 + 0.04 * P(0)) + fc * 5.0 + P(1) * 20.0;
            float zc = ro.z + 16.0 + 12.0 * fc + (4.0 + 5.0 * P(2)) * sin(x * 1.2 + u.t * 0.06 + fc * 2.0) + 7.0 * (n2(float2(x * 0.9, u.t * 0.03 + fc * 3.0)) + 0.5 * n2(float2(x * 2.1, fc * 7.0)) - 0.75);
            float line = exp(-abs(pt.z - zc) * (0.5 + 0.5 * P(3)));
            float rays = 0.25 + 0.75 * pow(n2(float2(pt.x * 1.6 + fc * 9.0, u.t * 0.35)), 2.0);
            float3 cc = mix(c == 0 ? CP(0) : CP(1), CP(2), smoothstep(0.3, 1.0, fi));
            acc += cc * line * rays * pow(1.0 - fi, 1.6) * exp(-tt * 0.015);
        }
    }
    return acc * 0.23 * smoothstep(0.01, 0.08, rd.y) * (1.0 + u.snare * 0.4 + u.kick * 0.3);
}
FS(f_aurora) {
    float2 uv = suv(in.p.xy, u);
    float t = u.t;
    float3 ro = float3(t * 0.25 * P(4), 0.3, t * 0.15);
    float3 rd = normalize(float3(uv.x, uv.y + 0.35 + 0.1 * P(5), 1.4));
    rd.xz = rot((P(6) - 0.5) * 0.8 + sin(t * 0.03) * 0.2) * rd.xz;
    bool lake = rd.y < 0.0;
    float3 rdr = rd;
    if (lake) {
        rdr.y = -rd.y;
        float2 lp = (ro + rd * (-ro.y / rd.y)).xz;
        rdr.xz += (float2(n2(lp * 3.0 + t * 0.3), n2(lp * 3.0 - t * 0.2)) - 0.5) * 0.015 * (1.0 + 3.0 * u.bass);
        rdr = normalize(rdr);
    }
    float3 col = mix(CP(2) * 0.02 + float3(0.004, 0.006, 0.012), float3(0.001, 0.002, 0.006), smoothstep(0.0, 0.5, rdr.y));
    col += stars(rdr, u.gt, 0.35) * 0.9 * smoothstep(0.0, 0.1, rdr.y);
    col += aurora(ro, rdr, u, h21(in.p.xy + fract(u.gt) * 91.0));
    float ang = atan2(rdr.x, rdr.z);
    float mh = 0.015 + ridge(ang * 2.5 + P(7) * 20.0, 3.0) * 0.045 * (0.6 + P(8));
    if (rdr.y < mh) {
        float snow = smoothstep(mh - 0.025, mh - 0.004, rdr.y) * smoothstep(0.3, 0.6, n2(float2(ang * 60.0, rdr.y * 80.0)));
        col = mix(float3(0.002, 0.003, 0.006), (CP(0) * 0.5 + 0.5) * 0.05, snow);
    }
    if (lake) col *= 0.6;
    return float4(col, 1.0);
}

// ======================================================= POST
static float4 cubicw(float v) {
    float4 n = float4(1.0, 2.0, 3.0, 4.0) - v, s = n * n * n;
    float x = s.x, y = s.y - 4.0 * s.x, z = s.z - 4.0 * s.y + 6.0 * s.x;
    return float4(x, y, z, 6.0 - x - y - z) / 6.0;
}
static float3 bicubic(texture2d<float> t, sampler sm, float2 uv, uint lod) {
    float2 ts = float2(t.get_width(lod), t.get_height(lod));
    float2 st = uv * ts - 0.5, i = floor(st), f = st - i;
    float4 xc = cubicw(f.x), yc = cubicw(f.y);
    float4 c = i.xxyy + float4(-0.5, 1.5, -0.5, 1.5);
    float4 s = float4(xc.x + xc.y, xc.z + xc.w, yc.x + yc.y, yc.z + yc.w);
    float4 o = (c + float4(xc.y, xc.w, yc.y, yc.w) / s) / ts.xxyy;
    float l = float(lod);
    float3 s0 = t.sample(sm, o.xz, level(l)).rgb, s1 = t.sample(sm, o.yz, level(l)).rgb;
    float3 s2 = t.sample(sm, o.xw, level(l)).rgb, s3 = t.sample(sm, o.yw, level(l)).rgb;
    float sx = s.x / (s.x + s.y), sy = s.z / (s.z + s.w);
    return mix(mix(s3, s2, sx), mix(s1, s0, sx), sy);
}
static float3 aces(float3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }
static float3 scene(texture2d<float> sc, sampler ls, float2 uv, float ca, float bloom, float fl) {
    float2 d = uv - 0.5;
    float3 col = float3(sc.sample(ls, uv - d * ca, level(0.0)).r, sc.sample(ls, uv, level(0.0)).g, sc.sample(ls, uv + d * ca, level(0.0)).b);
    if (fl > 0.04) {
        float3 acc = 0.0;
        for (int k = 0; k < 10; k++) acc += sc.sample(ls, 0.5 + d * (1.0 - float(k) * 0.02 * fl), level(1.0)).rgb;
        col = mix(col, acc * 0.1, min(fl * 1.5, 1.0));
    }
    float3 bl = bicubic(sc, ls, uv, 2) * 0.15 + bicubic(sc, ls, uv, 3) * 0.2 + bicubic(sc, ls, uv, 4) * 0.25
              + bicubic(sc, ls, uv, 5) * 0.2 + bicubic(sc, ls, uv, 6) * 0.15 + bicubic(sc, ls, uv, 7) * 0.1;
    return col + bl * bloom;
}
#define ATW 16384.0
#define ATH 2048.0
static float3 text_layer(float3 col, int sl, float2 p, constant PU& u, texture2d<float> tx, sampler ls) {
    float a = u.tx[sl][4];
    if (a <= 0.001) return col;
    int row = int(u.tx[sl][0]); float size = u.tx[sl][3]; int style = int(u.tx[sl][5]);
    float w = u.tw[row];
    float2 q = (p - float2(u.tx[sl][1], u.tx[sl][2])) / size;
    float qy = q.y, ax;
    if (style == 2) { qy += 0.1 * sin(q.x * 1.6 + u.gt * 2.4); ax = q.x * 256.0 + u.tx[sl][6]; }
    else if (style == 4) ax = q.x * 256.0;
    else ax = q.x * 256.0 + w * 0.5;
    float inside = step(abs(qy), 0.5) * step(-30.0, ax) * step(ax, w + 30.0);
    float2 tc = float2(clamp(ax, -240.0, w + 240.0) + 256.0, (float(row) + 0.5 - clamp(qy, -0.5, 0.5)) * 256.0) / float2(ATW, ATH);
    float c = tx.sample(ls, tc).r * inside;
    float fe = smoothstep(0.75, 0.45, abs(qy));
    float g1 = tx.sample(ls, tc, level(3.0)).r * fe, g2 = 0.0;
    for (int k = 0; k < 4; k++) g2 += tx.sample(ls, tc + float2((k & 1) ? 18.0 : -18.0, (k & 2) ? 18.0 : -18.0) / float2(ATW, ATH), level(4.5)).r;
    g2 *= 0.25 * fe;
    if (style == 0) {
        float m = clamp((u.tx[sl][6] * (w + 200.0) - ax) / 200.0, 0.0, 1.0) * a;
        col += float3(0.3, 0.55, 1.0) * (g1 * 0.4 + g2 * 0.5) * m;
        return mix(col, float3(1.0, 0.97, 0.94) * 1.8, c * m);
    }
    if (style == 4) {                                    // HUD: typed reveal with a block cursor
        float r = u.tx[sl][6] * (w + 60.0);
        float vis = step(ax, r) * a;
        float hot = exp(-max(r - ax, 0.0) * 0.01);
        float3 hc = float3(0.75, 0.92, 1.0);
        col += hc * g2 * 0.25 * vis;
        col = mix(col, hc * (1.4 + 2.0 * hot), c * vis);
        float cur = step(r, ax) * step(ax, r + 50.0) * step(abs(qy), 0.36) * step(0.5, fract(u.gt * 2.5));
        col = mix(col, hc * 1.6, cur * a * 0.85);
        float ln = smoothstep(0.03, 0.0, abs(qy + 0.62)) * step(0.0, ax) * step(ax, r * 1.15) * a;
        return col + hc * ln * 0.5;
    }
    float y = style == 2 ? (qy + 0.05) / 0.17 : qy / 0.28;
    float3 top = mix(float3(0.9, 0.95, 1.0), float3(0.02, 0.1, 0.55), pow(clamp(y, 0.0, 1.0), 0.7));
    float3 bot = mix(float3(0.12, 0.02, 0.08), float3(1.0, 0.55, 0.15), pow(clamp(-y, 0.0, 1.0), 0.8));
    float3 ch = y > 0.0 ? top : bot;
    float e = 5.0 / ATW, ev = 5.0 / ATH;
    float sx = tx.sample(ls, tc + float2(e, 0.0), level(2.0)).r - tx.sample(ls, tc - float2(e, 0.0), level(2.0)).r;
    float sy = tx.sample(ls, tc - float2(0.0, ev), level(2.0)).r - tx.sample(ls, tc + float2(0.0, ev), level(2.0)).r;
    float3 n = normalize(float3(-sx, -sy, 0.35));
    float spec = pow(max(dot(n, normalize(float3(-0.4, 0.6, 0.7))), 0.0), 12.0);
    float sw = exp(-pow((ax / max(w, 1.0) - fract(u.gt * 0.2) * 1.8 + 0.4 - qy * 0.4) * 9.0, 2.0));
    float3 cc = ch * (0.8 + 0.3 * n.y) + spec * 0.8 + sw * 1.2 + (1.0 - n.z) * float3(1.0, 0.3, 0.8) * 0.9;
    col *= 1.0 - 0.6 * g1 * a;
    col += (float3(1.0, 0.15, 0.6) * g2 * 1.6 + float3(0.2, 0.4, 1.0) * g1 * 0.4) * a;
    return mix(col, cc, c * a);
}

fragment float4 f_post(VO in [[stage_in]], constant PU& u [[buffer(0)]],
                       texture2d<float> A [[texture(0)]], texture2d<float> B [[texture(1)]], texture2d<float> tx [[texture(2)]]) {
    constexpr sampler ls(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float2 res = float2(u.res[0], u.res[1]);
    float2 uv = in.p.xy / res;
    float asp = res.x / res.y;
    float crt = u.crt;
    if (crt > 0.01) { float2 d = uv - 0.5; uv = 0.5 + d * (1.0 + crt * 0.12 * dot(d, d) * float2(1.0, 1.4)); }
    float gl = u.glitch, tq = floor(u.gt * 24.0);
    if (gl > 0.02) {
        float band = floor(uv.y * 18.0 + h11(tq) * 7.0);
        float h = h21(float2(band, tq));
        if (h < gl * 0.8) uv.x = fract(uv.x + (h21(float2(band, tq + 7.0)) - 0.5) * 0.25 * gl);
    }
    uv = 0.5 + (uv - 0.5) * (1.0 - 0.012 * u.kick * u.energy);
    float m = u.x; int tr = int(u.trans);
    float2 uvA = uv, uvB = uv;
    if (m > 0.0 && tr == 4) { uvA = 0.5 + (uv - 0.5) / (1.0 + m * m * 3.0); uvB = 0.5 + (uv - 0.5) * (0.35 + 0.65 * m); }
    if (m > 0.0 && tr == 1) uvB = 0.5 + (uv - 0.5) * (0.6 + 0.4 * m);
    float ca = (0.0015 + 0.006 * u.kick * u.energy) * u.ca + 0.03 * gl;
    float bloom = u.bloom * (1.0 + 0.9 * u.kick * u.energy);
    float3 col = scene(A, ls, uvA, ca, bloom, u.flash);
    float2 p = (2.0 * in.p.xy - res) / res.y; p.y = -p.y;
    if (m > 0.0) {
        float3 cb = scene(B, ls, uvB, ca, bloom, 0.0);
        float w = 0.0, edge = 0.0;
        if (tr == 0) {                                     // light dissolve: B's highlights arrive first
            float k = 0.55 * fbm2(uv * float2(asp, 1.0) * 3.0) + 0.45 * (1.0 - clamp(dot(cb, float3(0.3, 0.5, 0.2)), 0.0, 1.0));
            float th = m * 1.3 - 0.15;
            w = smoothstep(k + 0.06, k - 0.06, th) ; w = 1.0 - w; edge = exp(-abs(k - th) * 30.0) * (1.0 - m);
        } else if (tr == 1) {                              // portal
            float r = length(p), R = m * m * (asp + 0.3) * 1.15;
            w = smoothstep(R + 0.01, R - 0.01, r); edge = exp(-abs(r - R) * 25.0) * 2.0 * sin(m * PI);
        } else if (tr == 2) {                              // glitch slices
            float hs = h21(float2(floor(uv.y * 30.0), floor(uv.x * 3.0) + floor(m * 14.0) * 0.0));
            w = step(hs, m * 1.15 - 0.05); edge = 0.0;
        } else if (tr == 3) {                              // burning noise
            float k = fbm2(uv * float2(asp, 1.0) * 2.5 + 3.0), th = m * 1.2 - 0.1;
            w = smoothstep(k - 0.015, k + 0.015, th); edge = exp(-abs(k - th) * 70.0) * 3.0 * sin(m * PI);
        } else if (tr == 4) {                              // zoom through a flash
            w = smoothstep(0.38, 0.62, m); edge = exp(-pow((m - 0.5) * 7.0, 2.0)) * 0.8;
        } else {                                           // diagonal blinds
            float q = (uv.x * asp + uv.y * 0.6) * 7.0, f = fract(q), m2 = clamp(m * 1.7 - h11(floor(q)) * 0.7, 0.0, 1.0);
            w = step(f, m2); edge = exp(-abs(f - m2) * 80.0) * sin(m * PI) * step(0.001, m2) * step(m2, 0.999);
        }
        col = mix(col, cb, w);
        col += float3(1.0, 0.85, 0.75) * edge;
    }
    col = text_layer(col, 0, p, u, tx, ls);
    col = text_layer(col, 1, p, u, tx, ls);
    col = text_layer(col, 2, p, u, tx, ls);
    col *= 1.0 + 0.18 * u.snare * u.energy;
    col += u.flash * float3(1.0, 0.95, 0.9) * 1.5;
    col = aces(col);
    if (crt > 0.01) {
        float sl = 0.5 + 0.5 * sin(uv.y * min(360.0, res.y / 3.0) * TAU);
        float3 mask = float3(0.8);
        int mx = int(in.p.x) % 3; mask[mx] = 1.15;
        col = mix(col, col * (0.6 + 0.55 * sl) * mask * 1.15, crt);
        float2 d = abs(uv - 0.5);
        col *= mix(1.0, smoothstep(0.5, 0.49, max(d.x, d.y)), crt);
    }
    float2 dv = in.p.xy / res - 0.5;
    col *= 1.0 - 0.9 * dot(dv, dv);
    col += (h21(in.p.xy + fract(u.gt * 7.13) * 517.0) - 0.5) * (0.004 + 0.025 * col) * u.grain;
    col *= u.fade;
    return float4(max(col, 0.0), 1.0);
}
