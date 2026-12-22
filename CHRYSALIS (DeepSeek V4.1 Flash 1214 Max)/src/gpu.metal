// CHRYSALIS | Metal shaders. Compiled at launch from this compressed source. (STAGE: harness)
#include <metal_stdlib>
using namespace metal;
typedef float2 V;
typedef float2 V2;
typedef float3 F;
typedef float4 Q;

struct U {
    Q H0, H1, H2, H3, H4, H5, H6, H7;
    Q S[8];
    Q T[60];
};
struct VOut { Q pos [[position]]; V uv; };
vertex VOut vs(uint id [[vertex_id]]) {
    V q = V((id << 1) & 2, id & 2);
    VOut o; o.pos = Q(q * V(2, -2) + V(-1, 1), 0, 1); o.uv = q; return o;
}

constant float TAU = 6.28318530718;
constant float NROWS = 28.0;
constant float ROWPAD = 128.0;
constant float ROWH = 96.0;
constant float ATLAS_H = NROWS * ROWPAD;
constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::linear);
constexpr sampler tsamp(coord::normalized, address::clamp_to_zero, filter::linear, mip_filter::linear);

static inline float sat(float x) { return clamp(x, 0.0, 1.0); }
static inline float sstep(float a, float b, float x) { float t = sat((x - a) / (b - a)); return t * t * (3.0 - 2.0 * t); }
static inline float hash21(V p) { p = fract(p * V(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
static inline F aces(F x) { x = max(x, F(0.0)); return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)); }
static inline F disp(F x) { return pow(saturate(aces(x)), F(1.0 / 2.2)); }
constant float BAYER[16] = { 0., 8., 2., 10., 12., 4., 14., 6., 3., 11., 1., 9., 15., 7., 13., 5. };
static inline float bayer4(V p) { int x = int(p.x) & 3, y = int(p.y) & 3; return (BAYER[x + y * 4] + 0.5) / 16.0 - 0.5; }

// ------------------------------ bloom --------------------------------------
fragment Q shrink(VOut in [[stage_in]], texture2d<float> src [[texture(0)]]) {
    V ts = 1.0 / V(src.get_width(), src.get_height());
    V uv = in.uv;
    F c = src.sample(smp, uv + ts * V(-0.5, -0.5)).rgb + src.sample(smp, uv + ts * V(0.5, -0.5)).rgb
        + src.sample(smp, uv + ts * V(-0.5, 0.5)).rgb + src.sample(smp, uv + ts * V(0.5, 0.5)).rgb;
    return Q(c * 0.25, 1);
}
fragment Q grow(VOut in [[stage_in]], texture2d<float> cur [[texture(0)]], texture2d<float> acc [[texture(1)]]) {
    V ts = 1.0 / V(acc.get_width(), acc.get_height());
    V uv = in.uv;
    F c = acc.sample(smp, uv).rgb * 4.0;
    c += (acc.sample(smp, uv + ts * V(1, 0)).rgb + acc.sample(smp, uv + ts * V(-1, 0)).rgb
        + acc.sample(smp, uv + ts * V(0, 1)).rgb + acc.sample(smp, uv + ts * V(0, -1)).rgb) * 2.0;
    c += acc.sample(smp, uv + ts * V(1, 1)).rgb + acc.sample(smp, uv + ts * V(-1, 1)).rgb
       + acc.sample(smp, uv + ts * V(1, -1)).rgb + acc.sample(smp, uv + ts * V(-1, -1)).rgb;
    c *= 1.0 / 16.0;
    return Q(cur.sample(smp, uv).rgb + c, 1);
}

// ------------------------------ temporal trail ------------------------------
fragment Q trail(VOut in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> cur [[texture(0)]], texture2d<float> prv [[texture(1)]]) {
    float aspect = u.H0.x / u.H0.y;
    V c = in.uv - 0.5;
    float sn = sin(u.H6.y), cs = cos(u.H6.y);
    V q = c * V(aspect, 1.0);
    q = V(q.x * cs - q.y * sn, q.x * sn + q.y * cs) * u.H6.x;
    q.x /= aspect; q += 0.5;
    F pc = prv.sample(smp, q).rgb;
    F cc = cur.sample(smp, in.uv).rgb;
    float keep = u.H7.y * u.H5.w;
    // keep highlights strongly (comet trails), let mid-tones feed back gently to avoid wall-of-light growth
    F fed = max(pc - 0.13, F(0.0)) * keep * 0.94 + min(pc, F(0.13)) * keep * 0.36;
    F col = cc + fed;
    col = max(col - 0.0008, F(0.0));
    return Q(min(col, F(16.0)), 1);
}

// ------------------------------ text overlay ------------------------------
static F draw_text(F col, V uv, constant U &u, texture2d<float> txt) {
    int nl = int(u.H6.z + 0.5);
    for (int k = 0; k < nl; k++) {
        Q a0 = u.T[k * 5 + 0], a1 = u.T[k * 5 + 1], a2 = u.T[k * 5 + 2], a3 = u.T[k * 5 + 3], a4 = u.T[k * 5 + 4];
        float row = a0.x, alpha = a1.z, reveal = a1.w, style = a2.w, glow = a4.w;
        if (alpha <= 0.001) continue;
        V q = (uv - a0.yz) / V(a0.w, a1.x);
        q.y += a2.x * sin(q.x * a2.y + a2.z);
        if (abs(q.x) > 1.05 || abs(q.y) > 1.03) continue;
        float wfrac = a1.y;
        float edge = -1.0 + 2.0 * reveal;
        float vis = 1.0 - smoothstep(edge - 0.006, edge + 0.006, q.x);
        V auv = V(0.5 + 0.5 * q.x * wfrac, (row * ROWPAD + ROWPAD * 0.5 + q.y * ROWH * 0.5) / ATLAS_H);
        float m = txt.sample(tsamp, auv).r * vis * alpha;
        F ca = a3.rgb, cb = a4.rgb;
        if (m <= 0.0005 && glow <= 0.0) { /* cursor may still show below */ }
        // soft shadow for chrome / large smooth type
        if (style == 2.0) {
            V qs = q - V(0.018, 0.035);
            V auvs = V(0.5 + 0.5 * qs.x * wfrac, (row * ROWPAD + ROWPAD * 0.5 + qs.y * ROWH * 0.5) / ATLAS_H);
            float sh = txt.sample(tsamp, auvs).r * vis;
            col *= 1.0 - 0.42 * sh * alpha;
        }
        F haloCol = style == 0.0 ? ca : mix(ca, cb, 0.45);
        if (glow > 0.0) {
            float hm = txt.sample(tsamp, auv, level(2.6)).r * vis;
            float hm2 = txt.sample(tsamp, auv, level(4.2)).r * vis;
            col += haloCol * (hm * 0.85 + hm2 * 0.65) * glow * alpha;
        }
        F tc = ca;
        if (style == 0.0) {
            tc = ca;
        } else if (style == 1.0) {
            float v = sat(q.y * 0.5 + 0.5);
            tc = mix(ca, cb, smoothstep(0.06, 0.94, v));
        } else if (style == 2.0) {
            float yy = sat(q.y * 0.5 + 0.5);
            float hz = 0.54 + 0.05 * sin(q.x * 2.7 + u.H0.w * 0.33) + 0.025 * sin(q.x * 7.0 - u.H0.w * 0.5);
            F sky = mix(cb * 0.82, ca * 1.04, smoothstep(0.0, hz, yy));
            F ground = mix(cb * 0.38, ca * 0.72, smoothstep(hz, 1.0, yy));
            tc = mix(sky, ground, smoothstep(hz - 0.025, hz + 0.025, yy));
            float bands = 0.5 + 0.5 * sin(yy * 19.0 + q.x * 1.8 + sin(q.x * 3.2 + u.H0.w * 0.25) * 1.4);
            tc *= 0.74 + 0.40 * bands;
            float sw = fract(u.H0.w * 0.18 - 0.2);
            float gx = q.x + 0.45 * q.y;
            float sweep = exp(-pow((gx - (-1.5 + 3.0 * sw)) * 5.2, 2.0));
            tc += F(1.0, 0.96, 0.88) * sweep * 1.25;
            tc += cb * 0.5 * smoothstep(0.60, 0.96, yy) * 0.45;
            tc = mix(tc, F(1.0), 0.10);
        } else if (style == 3.0) {
            float h = fract(0.60 + q.x * 0.28 + u.H0.w * 0.075 + u.H1.y * 0.022);
            tc = 0.62 + 0.52 * cos(TAU * (h + F(0.0, 0.33, 0.67)));
            tc = saturate(tc) * 1.25;
        }
        col = col * (1.0 - m) + tc * m;
        // block cursor at the reveal edge
        int flags = int(a3.w + 0.5);
        if ((flags & 1) != 0 && (reveal < 0.995 || fract(u.H0.w * 1.5) < 0.55)) {
            float cx = edge + 0.085;
            float cw = 0.11;
            float cur = (1.0 - smoothstep(cx - 0.03, cx + 0.03, q.x)) * smoothstep(edge - 0.03, edge + 0.03, q.x)
                      * smoothstep(-0.42, -0.32, q.y) * (1.0 - smoothstep(0.48, 0.58, q.y));
            // simpler rectangular block
            cur = step(edge + 0.035, q.x) * step(q.x, edge + 0.035 + cw) * step(-0.34, q.y) * step(q.y, 0.54);
            if (reveal < 0.995) cur = step(edge + 0.035, q.x) * step(q.x, edge + 0.035 + cw) * step(-0.34, q.y) * step(q.y, 0.54);
            col = mix(col, tc, cur * alpha * (style == 3.0 ? 1.0 : 1.0));
        }
    }
    return col;
}

// ------------------------------ final film pass ----------------------------
fragment Q film(VOut in [[stage_in]], constant U &u [[buffer(0)]],
                texture2d<float> scene [[texture(0)]], texture2d<float> bloomT [[texture(1)]], texture2d<float> txt [[texture(2)]]) {
    V uv0 = in.uv;
    if (u.H7.z > 0.5) return Q(saturate(disp(scene.sample(smp, uv0).rgb)), 1);
    float aspect = u.H0.z;
    float collapse = u.H5.x;
    float inside = 1.0;
    V uv = uv0;
    if (collapse < 0.999) {
        float halfh = max(collapse * 0.5, 0.0025);
        float d = abs(uv.y - 0.5);
        inside *= 1.0 - smoothstep(halfh - 0.002, halfh + 0.002, d);
        uv.y = 0.5 + (uv.y - 0.5) / max(collapse, 0.0025);
    }
    V c = uv - 0.5;
    if (u.H3.z > 0.0001) {
        V ca2 = c * V(aspect, 1.0);
        c *= 1.0 + u.H3.z * dot(ca2, ca2) * 1.15;
        uv = 0.5 + c;
        V e = abs(uv - 0.5) * 2.0;
        inside *= smoothstep(1.0, 0.955, e.x) * smoothstep(1.0, 0.955, e.y);
    }
    float gridH = u.H3.x;
    V uvS = uv;
    if (gridH > 0.001) { V g = V(aspect * gridH, gridH); uvS = (floor(uv * g) + 0.5) / g; }
    F colD;
    if (gridH > 0.001) {
        F base = scene.sample(smp, uvS).rgb;
        colD = disp(base * u.H6.w);
        colD = draw_text(colD, uvS, u, txt);
        if (u.H3.y > 1.5) {
            float q = u.H3.y - 1.0;
            V bp = floor(uvS * V(aspect * gridH, gridH));
            float b = bayer4(bp);
            colD = floor(colD * q + 0.5 + b * 0.72 + 0.001) / q;
            colD = saturate(colD);
        }
        if (u.H3.w > 0.001) {
            float scan = 0.5 + 0.5 * cos(TAU * uv.y * gridH);
            colD *= 1.0 - u.H3.w * 0.42 * scan;
        }
        F glowD = disp(bloomT.sample(smp, uvS).rgb * 0.22);
        colD += glowD * u.H4.x * 0.58;
    } else {
        F sc;
        if (u.H4.y > 0.001) {
            V cc = uv - 0.5;
            V off = cc * u.H4.y * (0.0035 + 0.010 * dot(cc, cc));
            sc.r = scene.sample(smp, uv + off).r;
            sc.g = scene.sample(smp, uv).g;
            sc.b = scene.sample(smp, uv - off).b;
        } else {
            sc = scene.sample(smp, uv).rgb;
        }
        F bl = bloomT.sample(smp, uv).rgb;
        F hdr = sc + bl * u.H4.x * 0.125;
        colD = disp(hdr * u.H6.w);
        colD = draw_text(colD, uv, u, txt);
    }
    colD *= inside;
    V vc = (uv0 - 0.5) * V(aspect, 1.0);
    float vig = 1.0 - smoothstep(0.34, 1.02, length(vc * V(0.72, 1.0)));
    colD *= mix(0.72, 1.0, vig);
    float g = hash21(uv0 * V(u.H0.x, u.H0.y) * 0.73 + fract(u.H0.w) * 17.0) - 0.5;
    colD += g * u.H4.z * (gridH > 0.001 ? 0.3 : 1.0);
    colD += u.H4.w * F(1.0, 0.94, 0.86);
    if (collapse < 0.999) {
        float dist = abs(uv0.y - 0.5) / max(0.004, collapse * 0.5 + 0.004);
        float lineGlow = exp(-dist * dist * 3.2) + 0.35 * exp(-dist * 2.5);
        colD *= inside;
        colD += F(0.58, 0.86, 1.0) * lineGlow * u.H7.x * (1.0 - 0.35 * collapse);
    }
    colD *= u.H5.y;
    return Q(saturate(max(colD, F(0.0))), 1);
}

// ------------------------------ particle butterfly -------------------------
static inline float h11(uint x) { x ^= x >> 16; x *= 0x7feb352dU; x ^= x >> 15; x *= 0x846ca68bU; x ^= x >> 16; return float(x & 0xffffffu) / 16777216.0; }
struct SparkOut { Q pos [[position]]; Q col; float size [[point_size]]; };

static inline F wing_pal(float t, float ly, float upper, float h) {
    F c0 = F(0.16, 0.72, 1.02);   // inner cyan
    F c1 = F(0.55, 0.42, 1.05);   // violet
    F c2 = F(1.02, 0.30, 0.66);   // magenta
    F c3 = F(1.08, 0.62, 0.24);   // gold
    t = sat(t);
    F a = mix(c0, c1, smoothstep(0.0, 0.42, t));
    F b = mix(c2, c3, smoothstep(0.55, 1.0, t + 0.10 * ly));
    F c = mix(a, b, smoothstep(0.32, 0.68, t));
    c = mix(c, c.bgr * 0.9 + 0.1, upper < 0.5 ? 0.20 : 0.0);
    return c * (0.78 + 0.45 * h);
}

vertex SparkOut spark_vs(uint vid [[vertex_id]], constant U &u [[buffer(0)]]) {
    SparkOut o;
    uint id = vid;
    uint mainN = uint(u.S[3].x + 0.5);
    float mode = u.S[0].x, morph = u.S[0].y, K = u.S[0].z, roll0 = u.S[0].w;
    V ctr = V(u.S[1].x, u.S[1].y);
    float D = u.S[1].z, explode = u.S[2].y, bright = u.S[2].z, aspect = u.S[2].x;
    float tm = u.H0.w, lb = u.H1.y, kick = u.H2.x, en = u.H2.z;
    float pxScale = u.H0.y / 1080.0;

    if (id >= mainN) {
        // drifting cosmic dust
        uint d = id - mainN + 700000u;
        float a = h11(d * 3u + 1u), b = h11(d * 5u + 2u), c = h11(d * 7u + 3u), e = h11(d * 11u + 4u), f = h11(d * 13u + 5u);
        float ang = TAU * a + tm * (0.025 + 0.03 * b);
        float rad = mix(0.18, 1.45, pow(b, 0.62));
        V ndc = ctr + V(cos(ang) * rad * 0.82, sin(ang) * rad * 0.64 + 0.03 * sin(tm * 0.7 + c * 20.0));
        ndc += V(e - 0.5, f - 0.5) * (explode * 0.8 + 0.05);
        F dc = mix(F(0.35, 0.65, 1.0), F(1.0, 0.58, 0.30), c);
        dc = mix(dc, F(0.95, 0.95, 1.0), e * 0.3);
        float tw = 0.6 + 0.4 * sin(tm * 2.1 + a * 37.0);
        float shape = smoothstep(0.16, 0.0, abs(ndc.y - (ctr.y + sin(ndc.x * 1.4 + tm * 0.2) * 0.06))) * 0.45 + 0.55;
        o.pos = Q(ndc.x, ndc.y, 0.5, 1.0);
        o.col = Q(dc * (0.30 + 0.75 * e) * tw * bright * shape * (0.45 + 0.55 * en) * 0.12, 1.0);
        o.size = (1.3 + 1.8 * f) * pxScale;
        return o;
    }

    // --- main butterfly particle ---
    float uA = h11(id * 747796405u + 2891336453u), uB = h11(id * 277803737u + 17u), uC = h11(id * 1597334677u + 71u);
    float uD = h11(id * 3812015801u + 29u), uE = h11(id * 668265263u + 5u), uF = h11(id * 2246822519u + 91u), uG = h11(id * 3266489917u + 43u);
    float side = (uA < 0.5 ? -1.0 : 1.0);
    float lx, ly, lz;
    F col; float amp, sz = 2.65 + 2.15 * uF;
    float isBody = uB < 0.065 ? 1.0 : 0.0;
    if (isBody > 0.5) {
        float k = uC;
        if (uD < 0.22) {
            // antennae: two curved golden filaments
            float t = uE;
            lx = 0.07 + 0.55 * pow(t, 1.45);
            ly = 1.06 + 0.64 * t - 0.20 * t * t;
            lz = 0.02 + 0.12 * sin(t * 3.14159) + (uF - 0.5) * 0.018;
            col = mix(F(1.0, 0.86, 0.50), F(1.0, 0.98, 0.85), uG);
            amp = 1.1 + 0.8 * uF; sz += 0.7;
        } else {
            // thorax / abdomen: slim glowing core
            float wide = 0.10 + 0.08 * smoothstep(-1.15, 0.55, 0.0);
            float yb = mix(-1.16, 1.08, uE);
            float tprof = sat((yb + 1.18) / 2.3);
            float hwBody = 0.035 + 0.075 * sin(tprof * 3.14159);
            lx = 0.03 * k + (uF - 0.5) * 2.0 * hwBody;
            ly = yb;
            lz = (uG - 0.5) * 0.06;
            col = mix(F(1.0, 0.72, 0.34), F(1.0, 0.97, 0.92), 0.45 + 0.4 * uF);
            amp = 1.25 + 0.9 * uG;
            if (uD > 0.88) { amp += 0.8; sz += 1.6; }
        }
    } else {
        float uw = sat((uB - 0.065) / 0.935);
        float kind = uC;
        int upper = (uD < 0.60) ? 1 : 0;
        V cen = upper == 1 ? V(1.00, 0.56) : V(0.74, -0.58);
        V rad = upper == 1 ? V(1.02, 0.70) : V(0.64, 0.66);
        float rot = upper == 1 ? -0.42 : 0.30;
        float rho, th;
        int partKind = 2; // 0 rim, 1 vein, 2 fill
        if (kind < 0.10) { partKind = 0; rho = 0.955 + 0.045 * sqrt(uE); th = TAU * uF; }
        else if (kind < 0.26) { partKind = 1; float vi = floor(uE * 5.0); th = TAU * (vi + 0.35 * (uF - 0.5)) / 5.0; rho = 0.12 + 0.86 * sqrt(uF); }
        else { partKind = 2; rho = sqrt(uE); th = TAU * uF; }
        float cx = cos(th), sy = sin(th);
        V e = V(cx * rad.x * rho, sy * rad.y * rho);
        float cr = cos(rot), sr = sin(rot);
        V w = cen + V(e.x * cr - e.y * sr, e.x * sr + e.y * cr);
        lx = max(w.x, 0.035); ly = w.y;
        // shimmering membrane
        lz = (uG - 0.5) * 0.045 + 0.055 * sin(lx * 3.0 - ly * 2.0 + tm * 2.6 + uF * 6.0);
        float tp = sat((lx - 0.10) / (upper == 1 ? 1.70 : 1.15));
        col = wing_pal(tp, ly, float(upper), uG);
        if (partKind == 0) { col = mix(F(1.0, 0.72, 0.28), F(1.0, 0.88, 0.62), uG * 0.55); col = mix(col, col * F(1.0, 0.50, 0.70), upper == 0 ? 0.35 : 0.1); amp = 1.35 + 0.95 * uF; sz += 0.65; }
        else if (partKind == 1) { col = mix(F(0.48, 0.86, 1.05), F(0.95, 0.88, 1.02), uG); amp = 1.0 + 0.8 * uF; sz += 0.20; }
        else { amp = 0.78 + 1.0 * uG; if (uG > 0.94) { amp *= 1.7; sz += 1.8; col = mix(col, F(1.0, 0.94, 0.86), 0.5); } }
    }

    // flap around the body axis (the classic butterfly hinge)
    float flapph = (mode < 0.5) ? (lb * 1.40 + 0.5) : (lb * 1.22 - 0.25);
    float ang = 0.16 + 0.58 * sin(flapph) + 0.10 * kick;
    float ca = cos(ang), sa = sin(ang);
    float x3 = lx * ca * side;
    float y3 = ly;
    float z3 = lx * sa + lz;
    // butterfly orientation
    float yaw = (mode < 0.5) ? (0.11 + 0.09 * sin(tm * 0.45)) : (0.26 * sin(tm * 0.55));
    float pit = (mode < 0.5) ? (0.045 + 0.035 * sin(tm * 0.41)) : (0.07 * sin(tm * 0.37));
    float rol = roll0 + ((mode < 0.5) ? 0.055 * sin(tm * 0.43 + 0.6) : 0.05 * sin(tm * 0.51));
    float cy_ = cos(yaw), sy_ = sin(yaw);
    float x1 = x3 * cy_ + z3 * sy_;
    float z1 = -x3 * sy_ + z3 * cy_;
    float cp = cos(pit), sp = sin(pit);
    float y2 = y3 * cp - z1 * sp;
    float z2 = y3 * sp + z1 * cp;
    float cr_ = cos(rol), sr_ = sin(rol);
    float xr = x1 * cr_ - y2 * sr_;
    float yr = x1 * sr_ + y2 * cr_;
    float fac = K * D / (D - z2);
    V ndc = ctr + V(xr * fac / aspect, yr * fac);

    // morph from luminous dust cloud (Apotheosis)
    if (mode >= 0.5) {
        float swirl = tm * 0.35 + uA * 6.0;
        float rad = mix(0.22, 1.25, sqrt(uD));
        V cloud = ctr + V(cos(swirl) * rad * 0.85, sin(swirl) * rad * 0.62 + (uE - 0.5) * 0.5);
        float pm = sat(morph * 1.45 - uC * 0.40);
        pm = pm * pm * (3.0 - 2.0 * pm);
        ndc = mix(cloud, ndc, pm);
        F cc = mix(F(0.72, 0.84, 1.0), F(1.0, 0.55, 0.65), uA) * (0.55 + 0.6 * uE);
        float dustAmp = (0.55 + 0.9 * uF) * (1.0 - 0.5 * pm);
        col = mix(cc, col, pm);
        amp = mix(dustAmp, amp, pm);
        sz = mix(2.0 + 1.8 * uG, sz, pm);
    }
    // dissolve at the very end
    if (explode > 0.0) {
        V dir = V(uE - 0.5, uF - 0.5 - (ndc.y - ctr.y) * 0.25);
        ndc += dir * explode * (0.55 + 1.15 * uG) + V(0.0, 0.30 * explode * (0.3 + uA));
        sz *= 1.0 + 0.5 * explode;
    }
    float tw = 0.82 + 0.18 * sin(tm * 4.0 + uA * 55.0 + uD * 13.0);
    o.pos = Q(ndc.x, ndc.y, 0.5, 1.0);
    o.col = Q(col * amp * tw * bright * (0.82 + 0.28 * en) * 0.060, 1.0);
    o.size = sz * pxScale;
    return o;
}
struct SparkIn { Q pos [[position]]; Q col; V pc [[point_coord]]; };
fragment Q spark_fs(SparkIn in [[stage_in]]) {
    V d = in.pc - 0.5;
    float r2 = dot(d, d);
    float a = max(0.0, 1.0 - r2 * 4.0);
    a *= a;
    return Q(in.col.rgb * a * 0.9, 1.0);
}
// Dark translucent silhouette drawn under the additive particles: makes the butterfly legible over the sun / halo.
fragment Q occ_fs(SparkIn in [[stage_in]]) {
    V d = in.pc - 0.5;
    float r2 = dot(d, d);
    float a = max(0.0, 1.0 - r2 * 4.0);
    a *= a;
    return Q(0.001, 0.001, 0.004, min(a * 1.45, 0.92));
}

// ------------------------------ shared pixel helpers ------------------------
static inline F rainbow(float h, float v) {
    F c = 0.62 + 0.48 * cos(TAU * (h + F(0.0, 0.33, 0.67)));
    return saturate(c) * v;
}
static inline float bf_mask(V q, float flap) {
    float x = abs(q.x) / max(0.42, 1.0 - 0.44 * flap);
    float y = q.y;
    // body + head
    if (x < 0.105 + 0.03 * smoothstep(-0.9, 0.3, y) && y > -1.14 && y < 1.04) return 1.0;
    // antennae
    float t = (y - 1.16) / 0.58;
    if (t > 0.0 && t < 1.0) { float xa = 0.14 + 0.50 * t * t + 0.07 * sin(t * 3.14159); if (abs(x - xa) < 0.07) return 1.0; }
    // upper wing
    V e = V(x - 1.00, y - 0.56);
    float cr = cos(-0.42), sr = sin(-0.42);
    V er = V(e.x * cr - e.y * sr, e.x * sr + e.y * cr);
    if (er.x * er.x / (1.02 * 1.02) + er.y * er.y / (0.70 * 0.70) < 1.0) return 2.0;
    // lower wing
    e = V(x - 0.74, y + 0.58);
    cr = cos(0.30); sr = sin(0.30);
    er = V(e.x * cr - e.y * sr, e.x * sr + e.y * cr);
    if (er.x * er.x / (0.64 * 0.64) + er.y * er.y / (0.66 * 0.66) < 1.0) return 3.0;
    return 0.0;
}
static F pixel_butterfly(V p, V center, float unit, float flap, float tm) {
    float cp = 0.165;
    V d = (p - center) / unit;
    float ix = floor(abs(d.x) / cp + 0.5), iy = floor(-d.y / cp + 0.5);
    V lq = V(ix * cp, iy * cp);
    float m = bf_mask(lq, flap);
    if (m < 0.5) return F(0.0);
    float en = 0.0;
    en += step(0.5, abs(bf_mask(lq + V(cp, 0.0), flap) - m));
    en += step(0.5, abs(bf_mask(lq - V(cp, 0.0), flap) - m));
    en += step(0.5, abs(bf_mask(lq + V(0.0, cp), flap) - m));
    en += step(0.5, abs(bf_mask(lq - V(0.0, cp), flap) - m));
    float r = sat(en * 0.65 - 0.35); // outline only where two or more neighbours differ
    float hue = fract(0.58 + lq.x * 0.30 + tm * 0.05 + (m > 2.5 ? 0.20 : 0.0));
    F c;
    if (m < 1.5) c = mix(F(0.95, 0.62, 0.22), F(1.30, 1.02, 0.64), r * 0.85);
    else if (r > 0.5) c = F(1.25, 0.90, 0.42);
    else {
        // radial rainbow: cyan near the body -> magenta -> gold at the tips
        float t = sat(lq.x / (m < 2.5 ? 1.95 : 1.35));
        F rb = rainbow(0.56 + 0.34 * t + 0.07 * sin(lq.y * 5.0 + tm * 0.4) + (m > 2.5 ? 0.32 : 0.0), 1.22);
        float chk = fmod(ix + iy, 2.0);
        c = rb * (0.62 + 0.36 * chk);
        // glowing eyespots
        V sp = (m < 2.5) ? V(1.06, 0.64) : V(0.76, -0.62);
        float sq = 0.0;
        for (int i = 0; i < 3; i++) { V o = V(float(i - 1) * 0.27, float((i == 1) ? -0.21 : 0.15)); V dd = (lq - sp - o) / 0.115; if (abs(dd.x) < 1.0 && abs(dd.y) < 1.0) sq = 1.0; }
        c = mix(c, F(1.32, 0.98, 0.55), sq * 0.85);
    }
    return c;
}

// ------------------------------ AGE 0 + REBOOT: the CRT ---------------------
static F scene_crt(V uv, constant U &u, float lb, int reboot) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x;
    float VG = 270.0;
    V q = (floor(uv * V(aspect * VG, VG)) + 0.5) / V(aspect * VG, VG) - 0.5;
    q *= V(aspect, 1.0);
    V c = abs(q);
    V ih = V(aspect * 0.5 - 0.060, 0.5 - 0.050);
    V d = c - ih;
    float rr = 0.020;
    float sd = length(max(d + V(rr), 0.0)) + min(max(d.x, d.y), 0.0) - rr;
    float frame = step(0.0, sd);
    float splash = reboot ? 1.0 : sstep(8.55, 8.95, lb);

    // screen background
    F bg = mix(F(0.007, 0.013, 0.105), F(0.003, 0.006, 0.036), splash);
    bg *= 0.80 + 0.45 * (0.5 - q.y) + 0.12 * sin((q.y + 0.5) * 26.0);
    // retained text screen: subtle phosphor wash
    bg += F(0.004, 0.010, 0.035) * splash;
    // pixel stars: one virtual pixel each, deterministic per cell
    V pc = floor(uv * V(aspect * VG, VG));
    float hs = hash21(pc + V(17.0, 9.0));
    if (hs > 0.9955) {
        float hs2 = hash21(pc + V(4.1, 7.7));
        float tw = 0.55 + 0.45 * sin(tm * (1.7 + hs2 * 4.0) + hs2 * 91.0);
        F st = mix(F(0.30, 0.55, 1.20), F(1.15, 0.72, 0.34), step(0.86, hs2));
        bg += st * (0.35 + 0.75 * hs2) * tw * splash;
    }
    // faint floor grid at the bottom of the splash screen
    if (splash > 0.01) {
        float gl = max(0.0, 1.0 - abs(fract(q.y * 12.0 + 0.1) - 0.5) * 16.0);
        bg += F(0.05, 0.16, 0.45) * gl * splash * smoothstep(-0.08, 0.45, q.y) * 0.35;
    }

    // cobalt frame
    F fb = mix(F(0.012, 0.042, 0.38), F(0.007, 0.024, 0.21), sat(q.y + 0.5));
    float bands = 0.5 + 0.5 * sin((q.x * 1.1 + q.y * 2.8) * 26.0 + tm * 1.6);
    fb *= 0.82 + 0.28 * bands;
    float ang = atan2(q.y, q.x * 0.82);
    float chase = (splash > 0.5 || reboot) ? 0.55 + 0.45 * sin(ang * 9.0 - tm * 5.2) : 0.0;
    F neon = rainbow(fract(ang / TAU + tm * 0.20 + q.x * 0.32), 1.28);
    fb += neon * chase * 0.30;
    float edge = exp(-abs(sd) * 230.0);
    F edgec = mix(F(0.26, 0.72, 1.30), neon * 1.18, sat(splash * 0.85 + (reboot ? 0.9 : 0.0)));
    F fr = fb + edgec * edge * 1.35;
    fr += F(0.05, 0.20, 0.62) * exp(-abs(sd + 0.021) * 390.0) * 0.55;
    if (reboot) {
        // little tape-spool ticks in the corners of the frame
        float tick = step(0.80, fract(ang * 1.4 + tm * 0.35)) * frame * 0.25;
        fr += neon * tick;
    }

    F col = mix(bg, fr, frame);

    // tape loader progress blocks (AGE 0)
    if (!reboot && lb > 5.0 && lb < 9.0) {
        float bx0 = -aspect * 0.5 + 0.105, by = 0.112, bw = 0.56, bh = 0.030;
        float u0 = (q.x - bx0) / bw, u1 = (q.y - by) / bh;
        if (u0 > 0.0 && u0 < 1.0 && abs(u1) < 0.65) {
            float nseg = 22.0, s0 = floor(u0 * nseg), fs = fract(u0 * nseg);
            float fill = sat((lb - 5.45) / 2.25);
            float on = step((s0 + 0.5) / nseg, fill) * step(0.16, fs) * step(fs, 0.84) * step(abs(u1), 0.36);
            float blink = 0.72 + 0.28 * sin(tm * 9.5 - s0 * 0.9);
            F bc = rainbow(s0 / nseg * 0.60 + tm * 0.17, 1.22);
            col = mix(col, bc * blink * 1.15, on);
            float fr1 = step(abs(u0 - 0.5), 0.508) * step(abs(u1), 0.5) * (1.0 - on);
            float fr2 = step(abs(u0 - 0.5), 0.488) * step(abs(u1), 0.32);
            float border = sat(fr1 - fr2);
            col = mix(col, F(0.16, 0.50, 1.20) * 1.1, border * 0.92);
        }
    }

    // mascot
    {
        V bc; float unit;
        if (!reboot) { bc = V(-0.015, -0.285); unit = 0.060; }
        else { bc = V(aspect * 0.5 - 0.23, -0.245); unit = 0.051; }
        float flap = 0.5 + 0.5 * sin(reboot ? (tm * 4.6 + 0.3) : (lb * 1.85 + 0.4));
        F pc = pixel_butterfly(q, bc, unit, flap, tm);
        if (!reboot) {
            float ba = sstep(8.72, 9.35, lb);
            col += pc * ba * (0.95 + 0.15 * kick);
            // a few orbiting pixel sparks
            for (int i = 0; i < 5; i++) {
                float a = tm * (0.6 + 0.12 * float(i)) + float(i) * 1.7;
                V sp = bc + V(cos(a) * (0.21 + 0.02 * float(i)), sin(a) * 0.115 - 0.02);
                V dsm = (q - sp) / (1.0 / VG) * 1.0;
                if (abs(dsm.x) < 1.6 && abs(dsm.y) < 1.6) col += rainbow(float(i) * 0.21 + tm * 0.12, 1.2) * 1.1 * ba;
            }
        } else {
            col += pc * (0.95 + 0.10 * sin(tm * 3.0));
            // drifting soft data motes in the corners
            for (int i = 0; i < 4; i++) {
                float a = tm * 0.35 + float(i) * 1.57;
                V sp = bc + V(cos(a) * 0.26, sin(a) * 0.13);
                V dsm = (q - sp) * VG;
                if (abs(dsm.x) < 1.5 && abs(dsm.y) < 1.5) col += F(0.9, 0.75, 0.45) * 0.8;
            }
        }
    }
    return col;
}

// ------------------------------ AGE I: 8-bit raster dream -------------------
static F scene_raster(V uv, constant U &u, float lb) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x;
    float VG = 270.0;
    V cellUV = floor(uv * V(aspect * VG, VG)) + 0.5;
    V q = cellUV / V(aspect * VG, VG) - 0.5;
    q *= V(aspect, 1.0);
    V pix = 1.0 / VG;
    float yh = 0.085;

    // sky
    float ty = sat((q.y + 0.5) / (yh + 0.5));
    F col = mix(F(0.012, 0.010, 0.085), F(0.065, 0.018, 0.26), smoothstep(0.0, 0.56, ty));
    col = mix(col, F(0.62, 0.075, 0.36), smoothstep(0.56, 1.0, ty));
    // stars
    float hs = hash21(cellUV + V(5.0, 13.0));
    if (hs > 0.9938 && q.y < yh - 0.03) {
        float hs2 = hash21(cellUV + V(3.1, 8.2));
        float tw = 0.55 + 0.45 * sin(tm * (2.0 + 4.0 * hs2) + hs2 * 77.0);
        col += mix(F(0.45, 0.65, 1.25), F(1.2, 0.74, 0.38), step(0.86, hs2)) * (0.45 + 0.7 * hs2) * tw;
    }

    // giant striped sun
    V sc = V(0.0, yh - 0.148);
    float R = 0.255 + 0.010 * kick + 0.007 * sin(lb * 0.55);
    V ds = q - sc;
    float d = length(ds);
    // soft halo (pixel rings)
    float halo = exp(-max(d - R, 0.0) * 10.5);
    col += F(0.50, 0.075, 0.28) * halo * (0.42 + 0.25 * kick) * (0.72 + 0.28 * sin(d * 140.0 - tm * 2.0) * 0.3);
    float v = sat((q.y - (sc.y - R)) / (2.0 * R));
    F sunc = mix(F(0.82, 0.58, 0.16), F(0.78, 0.26, 0.06), smoothstep(0.0, 0.50, v));
    sunc = mix(sunc, F(0.62, 0.055, 0.26), smoothstep(0.50, 1.0, v));
    float gap = 0.0;
    if (v > 0.38) {
        float sv = (v - 0.38) / 0.62;
        float rows = 6.0;
        float f = fract(sv * rows + 0.10);
        float thick = mix(0.12, 0.64, sv);
        gap = step(f, thick);
    }
    float sm = step(d, R) * (1.0 - gap);
    sunc *= 0.84 + 0.16 * smoothstep(R, R - 3.0 * pix.x, d);
    col = mix(col, sunc, sm);
    col += F(0.80, 0.22, 0.24) * exp(-abs(d - R) * 90.0) * 0.42;

    // distant mountains: two jagged layers
    if (q.y < yh) {
        float mx1 = q.x * 5.2 + 0.6;
        float h1 = 0.036 + 0.030 * abs(sin(mx1)) + 0.018 * sin(q.x * 13.7 + 0.4) + 0.010 * sin(q.x * 31.0 + tm * 0.05);
        float y1 = yh - h1;
        if (q.y > y1) {
            col = mix(col, F(0.026, 0.010, 0.095), step(0.0, q.y - y1));
            float rim1 = step(abs(q.y - y1), 1.2 * pix.x);
            col = mix(col, F(0.75, 0.16, 0.48) * 0.9, rim1);
        }
        float h2 = 0.014 + 0.020 * abs(sin(q.x * 8.6 + 2.3)) + 0.012 * sin(q.x * 21.0 + 1.1);
        float y2 = yh - h2;
        if (q.y > y2) {
            col = mix(col, F(0.020, 0.008, 0.070), 1.0);
            col = mix(col, F(0.95, 0.26, 0.52) * 0.85, step(abs(q.y - y2), 1.0 * pix.x));
        }
    }

    // perspective checker sea
    if (q.y > yh) {
        float dy = q.y - yh;
        float persp = 1.0 / (dy + 0.038);
        float wx = q.x * persp * 0.052 + 0.5;
        float wz = persp * 1.25 - tm * 1.35;
        float cx = step(0.5, fract(wx));
        float cz = step(0.5, fract(wz));
        float chk = abs(cx - cz);
        float fog = sat(dy / 0.17);
        F near = mix(F(0.014, 0.020, 0.12), F(0.065, 0.145, 0.52), chk);
        F farc = F(0.52, 0.075, 0.40);
        F sea = mix(farc, near, fog * 0.92 + 0.08);
        // horizon glow line
        sea += F(1.2, 0.4, 0.45) * exp(-dy * 95.0) * 0.55;
        // sun path reflection: shimmering stacked dashes
        float rw = 0.055 + 0.42 * dy;
        float rx = (q.x - sc.x * 0.35 * fog) / rw;
        float mirror = exp(-rx * rx * 2.6);
        float dash = step(0.35, fract(dy * 58.0 - tm * 2.2 + 0.18 * sin(q.x * 17.0 + tm * 2.4)));
        sea += F(1.15, 0.52, 0.22) * mirror * dash * (0.50 + 0.55 * kick) * (1.0 - 0.35 * fog);
        col = sea;
    }

    // classic copper raster bars, eight of them, riding a sine wave
    float ampB = 0.026 + 0.020 * kick + 0.007 * sin(lb * 0.33);
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float baseY = -0.052 + 0.008 * sin(tm * 0.85 + fi * 0.3);
        float yi = baseY + fi * 0.035 + ampB * (0.65 + 0.35 * sin(fi * 1.71 + tm * 0.5)) * sin(q.x * (1.65 + 0.08 * sin(fi)) + tm * (0.95 + 0.07 * fi) + fi * 0.62);
        float hh = 0.0175 + 0.0020 * sin(fi * 2.2 + tm * 1.4);
        float dyn = q.y - yi;
        if (abs(dyn) < hh) {
            float bv = dyn / hh;
            float hl = exp(-pow((bv + 0.20) * 1.9, 2.0));
            float hue = fract(0.585 + 0.125 * fi + 0.025 * tm);
            F barHue = rainbow(hue, 0.88);
            F barC = mix(F(0.006, 0.004, 0.032), barHue, 0.24 + 0.76 * hl);
            barC += F(0.86, 0.66, 0.42) * pow(hl, 4.0) * 0.42;
            float band = step(0.0, sin(bv * 13.0 + tm * 5.0 + fi));
            barC *= 0.86 + 0.14 * band;
            col = barC;
        }
    }

    // mascot: pixel butterfly looping through the scene
    {
        V bc = V(0.50 * sin(tm * 0.43 + 0.4), -0.190 + 0.075 * sin(tm * 0.86 + 0.2));
        // wing flap snaps in 8-bit steps
        float fp = lb * 2.45 + 0.5 + 0.3 * sin(tm * 1.1);
        float flap = 0.5 + 0.5 * sin(fp);
        F sprite = pixel_butterfly(q, bc, 0.056, flap, tm);
        if (max(sprite.r, max(sprite.g, sprite.b)) > 0.01) {
            float glowM = 1.0 + 0.2 * kick;
            col = mix(col, sprite * glowM, 0.96);
        }
        // pixel sparkle trail behind it
        for (int i = 1; i <= 7; i++) {
            float ti = tm - float(i) * 0.075;
            V tp = V(0.50 * sin(ti * 0.43 + 0.4), -0.190 + 0.075 * sin(ti * 0.86 + 0.2));
            V dd = (q - tp) * VG;
            if (abs(dd.x) < 0.6 + 0.2 * float(i % 2) && abs(dd.y) < 0.6 + 0.2 * float(i % 2))
                col += rainbow(0.55 + float(i) * 0.06 + tm * 0.06, 1.15) * (0.9 - 0.09 * float(i));
        }
    }
    return col;
}

// ------------------------------ AGE II: vector dream ------------------------
constant float2 VECV[26] = {
    float2(0.00, -1.05), float2(0.00, 0.92), float2(0.00, 1.06),
    float2(0.18, 1.34), float2(0.44, 1.48),
    float2(0.10, 0.42), float2(0.42, 0.86), float2(0.92, 1.18), float2(1.48, 1.22),
    float2(1.74, 0.95), float2(1.62, 0.58), float2(1.22, 0.34), float2(0.58, 0.22), float2(0.10, 0.24),
    float2(0.58, 0.08), float2(0.98, -0.22), float2(1.04, -0.68), float2(0.82, -1.04),
    float2(0.46, -1.08), float2(0.20, -0.72), float2(0.10, -0.30),
    float2(0.86, 0.82), float2(1.30, 0.66), float2(1.34, 0.50),
    float2(0.64, -0.36), float2(0.68, -0.82)
};
constant int2 VECS[28] = {
    int2(0, 1), int2(1, 2), int2(2, 3), int2(3, 4),
    int2(5, 6), int2(6, 7), int2(7, 8), int2(8, 9), int2(9, 10), int2(10, 11), int2(11, 12), int2(12, 13), int2(13, 5),
    int2(13, 14), int2(14, 15), int2(15, 16), int2(16, 17), int2(17, 18), int2(18, 19), int2(19, 20), int2(20, 13),
    int2(13, 21), int2(21, 22), int2(22, 23), int2(23, 10),
    int2(14, 24), int2(24, 25), int2(25, 17)
};
static inline float line_p(V p, V a, V b) {
    V ab = b - a;
    float h = sat(dot(p - a, ab) / max(dot(ab, ab), 1e-6));
    return length(p - (a + ab * h));
}

static F scene_vector(V uv, constant U &u, float lb) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x, en = u.H2.z;
    V p = (uv - 0.5) * V(aspect, 1.0);
    float r = max(length(p), 0.024);
    // log-polar neon tunnel: radial beams + infinite rings, slowly rotating
    float roll = 0.10 * sin(tm * 0.27) + 0.07 * tm;
    float ang = atan2(p.y, p.x) + 0.14 * log(r) + roll;
    float uu = ang / TAU * 8.0;
    float vv = 0.50 / r + tm * 1.55;
    float fu = fract(uu) - 0.5;
    float fv = fract(vv) - 0.5;
    float sw = 0.0018 + 0.0006 * en;
    float sdist = r * abs(fu) * (TAU / 8.0);
    float rdist = abs(fv) * r * r * 2.0;
    float spoke = exp(-pow(sdist / sw, 2.0)) + 0.12 * exp(-sdist / (sw * 4.0));
    float ring = exp(-pow(rdist / (sw * 1.10), 2.0)) + 0.11 * exp(-rdist / (sw * 4.5));
    float iu = floor(uu), iv = floor(vv);
    float ch = hash21(V(iu * 1.37 + 3.1, fmod(iv, 997.0) * 0.73 + 7.7));
    float depthFade = smoothstep(0.024, 0.10, r);
    F lineHue = rainbow(fract(0.235 + 0.105 * sin(iu * 0.8 + iv * 0.21 + tm * 0.2) + 0.14 * ch), 0.86);
    F lineCol = lineHue * (spoke * 0.34 + ring * 0.38) * (0.55 + 0.55 * ch) * depthFade;
    lineCol += F(0.65, 0.80, 1.05) * (pow(max(spoke, 0.0), 5.0) * 0.12 + pow(max(ring, 0.0), 5.0) * 0.10) * depthFade;
    // glowing wall cells and the far vortex
    F wall = rainbow(fract(0.265 + 0.10 * ch + 0.035 * sin(iv * 0.1 + tm * 0.2)), 0.26) * (0.30 + 0.70 * depthFade);
    wall *= 0.72 + 0.28 * sin(r * 34.0 - tm * 2.4 + ch * 6.0);
    float tmask = 0.22 + 0.78 * smoothstep(0.07, 0.32, r);
    F col = wall * 0.30 * tmask + lineCol * tmask;
    col += F(0.12, 0.30, 0.92) * exp(-r * 10.0) * (0.26 + 0.30 * kick + 0.08 * sin(tm * 2.0));
    // pulsing shock rings on the kick
    float shock = fract(tm * 0.9);
    col += F(0.70, 0.22, 0.92) * exp(-pow((r - shock * 0.5) * 34.0, 2.0)) * (1.0 - shock) * 0.16 * kick;

    // wireframe butterfly projected from 3D
    float flapph = lb * 1.35 + 0.25;
    float flap = 0.16 + 0.54 * sin(flapph) + 0.09 * kick;
    float cf = cos(flap), sf = sin(flap);
    float yaw = 0.34 * sin(tm * 0.50) + 0.10 * sin(tm * 0.23 + 0.4);
    float pit = 0.10 + 0.09 * sin(tm * 0.37);
    float rol = 0.06 * sin(tm * 0.61 + 1.0);
    float cyw = cos(yaw), syw = sin(yaw), cpt = cos(pit), spt = sin(pit), crl = cos(rol), srl = sin(rol);
    float Kv = 0.45 + 0.10 * sstep(0.0, u.H1.z, lb) + 0.018 * kick;
    V bc = V(0.012 * sin(tm * 0.53), 0.008 + 0.018 * sin(tm * 0.72));
    float D = 5.2;
    V sp[52];
    for (int si = 0; si < 2; si++) {
        float side = si == 0 ? -1.0 : 1.0;
        for (int i = 0; i < 26; i++) {
            V v = VECV[i];
            float x3 = v.x * cf * side, y3 = v.y, z3 = v.x * sf;
            float x1 = x3 * cyw + z3 * syw;
            float z1 = -x3 * syw + z3 * cyw;
            float y2 = y3 * cpt - z1 * spt;
            float z2 = y3 * spt + z1 * cpt;
            float xr = x1 * crl - y2 * srl;
            float yr = x1 * srl + y2 * crl;
            float fac = Kv * 0.5 * D / (D - z2);
            sp[si * 26 + i] = bc + V(xr * fac, -yr * fac);
        }
    }
    F fly = F(0.0);
    float lwid = 0.0019 + 0.0005 * kick;
    for (int si = 0; si < 2; si++) {
        for (int i = 0; i < 28; i++) {
            int2 sg = VECS[i];
            V a = sp[si * 26 + sg.x], b = sp[si * 26 + sg.y];
            float dl = line_p(p, a, b);
            float core = exp(-pow(dl / lwid, 2.0));
            float haloL = exp(-dl / (lwid * 4.2));
            F lc;
            if (i < 4) lc = F(1.15, 0.82, 0.38);
            else if (i < 21) {
                float t = float(i - 4) / 16.0;
                lc = rainbow(fract(0.20 + 0.27 * t + 0.035 * sin(tm * 0.35 + i * 0.55) + (si == 0 ? 0.035 : 0.0)), 1.0);
            } else lc = F(0.52, 0.88, 1.12);
            float gain = (i >= 21) ? 0.62 : 1.0;
            fly += lc * (core * 0.62 + haloL * 0.12) * gain;
        }
    }
    // node sparks at the wing joints
    for (int i = 5; i < 21; i++) {
        V v = sp[i];
        float dd = length(p - v);
        float tw = 0.55 + 0.45 * sin(tm * 4.0 + float(i) * 1.3);
        fly += F(1.0, 0.82, 0.62) * exp(-pow(dd / 0.010, 2.0)) * 0.16 * tw;
    }
    col += fly * (1.0 + 0.12 * kick);
    return col;
}

// ------------------------------ 3D utilities --------------------------------
typedef float3 P3;
static inline P3 rX(P3 p, float a) { float c = cos(a), s = sin(a); return P3(p.x, p.y * c - p.z * s, p.y * s + p.z * c); }
static inline P3 rY(P3 p, float a) { float c = cos(a), s = sin(a); return P3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c); }
static inline P3 rZ(P3 p, float a) { float c = cos(a), s = sin(a); return P3(p.x * c - p.y * s, p.x * s + p.y * c, p.z); }
static inline V r2(V p, float a) { float c = cos(a), s = sin(a); return V(p.x * c - p.y * s, p.x * s + p.y * c); }
static inline float smin(float a, float b, float k) { float h = sat(0.5 + 0.5 * (b - a) / k); return mix(b, a, h) - k * h * (1.0 - h); }
static inline float sdCap(P3 p, P3 a, P3 b, float r) { P3 pa = p - a, ba = b - a; float h = sat(dot(pa, ba) / dot(ba, ba)); return length(pa - ba * h) - r; }
static inline float vnoise(V p) {
    V i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i), b = hash21(i + V(1, 0)), c = hash21(i + V(0, 1)), d = hash21(i + V(1, 1));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
static inline float fbm2(V p) { float s = 0.0, a = 0.5; for (int i = 0; i < 3; i++) { s += a * vnoise(p); p = V(p.x * 2.03 + 3.1, p.y * 1.97 + 1.7); a *= 0.5; } return s; }

// ------------------------------ AGE III: awakening --------------------------
constant P3 BF_C = P3(0.0, 0.62, -2.25);
constant float BF_S = 0.86;
constant float SEA_Y = -0.95;
constant float SUN_R = 0.125;

static inline void bf_pose(float lb, float tm, float kick, thread float &flap, thread float &yaw, thread float &pit, thread float &rol) {
    flap = 0.16 + 0.52 * sin(lb * 1.12 - 0.35) + 0.08 * kick;
    yaw = 0.10 + 0.28 * sin(lb * 0.11 + 0.4);
    pit = 0.06 * sin(lb * 0.17 + 0.3);
    rol = 0.08 * sin(lb * 0.13 + 1.0);
}
static inline float ell2(V2 p, V2 c, V2 r, float rot) {
    V e = r2(p - c, -rot);
    return (length(V(e.x / r.x, e.y / r.y)) - 1.0) * min(r.x, r.y);
}
static inline float bf_wing2(V2 w) {
    float du = ell2(w, V(1.00, 0.56), V(1.02, 0.70), -0.42);
    float dl = ell2(w, V(0.74, -0.58), V(0.64, 0.66), 0.30);
    return smin(du, dl, 0.22);
}
// mirrored wing-local coordinates (lx>=0, ly up, lz normal) from a world point
static inline P3 bf_local(P3 pw, float flap, float yaw, float pit, float rol, thread float &lx, thread float &lz) {
    P3 q = (pw - BF_C) / BF_S;
    q = rZ(q, -rol); q = rX(q, -pit); q = rY(q, -yaw);
    float ax = abs(q.x), cf = cos(flap), sf = sin(flap);
    lx = ax * cf + q.z * sf;
    lz = -ax * sf + q.z * cf;
    return P3(lx, q.y, lz);
}
static float bf_sdf(P3 pw, float flap, float yaw, float pit, float rol, float tm) {
    P3 q = (pw - BF_C) / BF_S;
    q = rZ(q, -rol); q = rX(q, -pit); q = rY(q, -yaw);
    float yb = clamp(q.y, -1.12, 0.94);
    float rad = 0.105 + 0.025 * sin((yb + 1.12) * 2.7);
    float db = length(P3(q.x, q.y - yb, q.z)) - rad;
    db = smin(db, length(q - P3(0.0, 1.05, 0.0)) - 0.15, 0.08);
    P3 qa = P3(abs(q.x), q.y, q.z);
    float da = sdCap(qa, P3(0.04, 1.15, 0.02), P3(0.24, 1.45, 0.08), 0.028);
    da = smin(da, sdCap(qa, P3(0.24, 1.45, 0.08), P3(0.50, 1.56, 0.10), 0.030), 0.04);
    da = smin(da, length(qa - P3(0.50, 1.56, 0.10)) - 0.062, 0.04);
    float ax = abs(q.x), cf = cos(flap), sf = sin(flap);
    float lx = ax * cf + q.z * sf, lz = -ax * sf + q.z * cf;
    float dw = bf_wing2(V(lx, q.y));
    // lift the wing surfaces into a shallow cupped dome so reflections sweep across them
    float dome = 0.075 * lx * lx - 0.045 * lx + 0.030 * sin(lx * 3.4 + q.y * 1.8 + tm * 1.5);
    float dz = abs(lz - dome) - 0.036;
    float dwing = max(dw * 0.92, dz);
    return smin(dwing, min(db, da), 0.055) * BF_S;
}
static P3 bf_normal(P3 p, float flap, float yaw, float pit, float rol, float tm) {
    float e = 0.0045;
    float d1 = bf_sdf(p + P3(e, -e, -e), flap, yaw, pit, rol, tm);
    float d2 = bf_sdf(p + P3(-e, -e, e), flap, yaw, pit, rol, tm);
    float d3 = bf_sdf(p + P3(-e, e, -e), flap, yaw, pit, rol, tm);
    float d4 = bf_sdf(p + P3(e, e, e), flap, yaw, pit, rol, tm);
    return normalize(P3(1, -1, -1) * d1 + P3(-1, -1, 1) * d2 + P3(-1, 1, -1) * d3 + P3(1, 1, 1) * d4);
}
static int march_bf(P3 ro, P3 rd, float tmax, float flap, float yaw, float pit, float rol, float tm, thread float &tHit) {
    P3 oc = ro - BF_C;
    float b = dot(oc, rd), c = dot(oc, oc) - 2.72 * 2.72, h = b * b - c;
    if (h < 0.0) return 0;
    h = sqrt(h);
    float t = max(-b - h, 0.0), t1 = min(-b + h, tmax);
    if (t > t1) return 0;
    for (int i = 0; i < 64; i++) {
        float d = bf_sdf(ro + rd * t, flap, yaw, pit, rol, tm);
        if (d < 0.0014 * t + 0.0006) { tHit = t; return 1; }
        t += d * 0.86;
        if (t > t1) return 0;
    }
    return 0;
}

static F sky_core(P3 d, P3 sun, float tm, float kick) {
    float y = d.y;
    float sd = max(dot(d, sun), 0.0);
    F zen = F(0.0020, 0.004, 0.024), mid = F(0.032, 0.008, 0.082), hor = F(0.28, 0.034, 0.060);
    F col = mix(hor, mid, smoothstep(0.0, 0.16, y));
    col = mix(col, zen, smoothstep(0.13, 0.58, y));
    col = mix(col, F(0.014, 0.006, 0.034), smoothstep(0.0, -0.26, y));
    col += F(0.68, 0.21, 0.055) * pow(sd, 14.0) * 0.55 + F(0.24, 0.035, 0.085) * pow(sd, 3.0) * 0.30;
    float ca = dot(d, sun);
    float e0 = cos(SUN_R + 0.004), e1 = cos(SUN_R - 0.004);
    float inside = smoothstep(e0, e1, ca);
    float ang = acos(clamp(ca, -1.0, 1.0));
    col += F(0.88, 0.27, 0.10) * exp(-max(ang - SUN_R, 0.0) * 17.0) * (0.46 + 0.20 * kick);
    P3 sr = normalize(cross(sun, P3(0, 1, 0)));
    P3 su = cross(sr, sun);
    float v = 0.5 - 0.5 * dot(d, su) / SUN_R;
    F sc = mix(F(1.32, 0.90, 0.30), F(1.12, 0.36, 0.075), smoothstep(0.0, 0.50, v));
    sc = mix(sc, F(0.78, 0.065, 0.24), smoothstep(0.50, 1.0, v));
    float gap = 0.0;
    if (v > 0.36) {
        float sv = sat((v - 0.36) / 0.64);
        float f = fract(sv * 5.0 + 0.12);
        gap = step(f, mix(0.10, 0.62, sv));
    }
    col = mix(col, sc, inside * (1.0 - gap));
    return col;
}
static F sky_rich(P3 d, P3 sun, float tm, float kick, float en) {
    F col = sky_core(d, sun, tm, kick);
    float y = d.y;
    if (y > -0.03) {
        float ar = atan2(d.x, -d.z);
        float sd = max(dot(d, sun), 0.0);
        // layered sunset stratus
        float cl = fbm2(V(ar * 2.6 + tm * 0.016, y * 11.0 - 0.5));
        float cl2 = fbm2(V(ar * 5.2 - tm * 0.010 + 3.7, y * 21.0 + 1.8));
        float band = smoothstep(-0.015, 0.035, y) * (1.0 - smoothstep(0.045, 0.36, y));
        F shadow = F(0.020, 0.008, 0.055), lit = F(0.62, 0.15, 0.10);
        F cc = mix(shadow, lit, pow(sat(0.28 + sd * 0.72 + (y - 0.05) * 0.8), 1.7));
        col = mix(col, cc, sat(cl * 1.45 - 0.32) * band * 0.78);
        col += cc * sat(cl2 * 1.5 - 0.55) * band * 0.22;
        // high ice clouds lit from below
        float hi = fbm2(V(ar * 1.8 + 1.3, y * 5.5 + 7.0));
        col += F(0.16, 0.04, 0.10) * sat(hi * 1.4 - 0.55) * smoothstep(0.20, 0.50, y) * 0.55;
        // stars: tiny points inside angular cells (never whole cells)
        V sc = V(ar * 56.0 + 3.0, y * 56.0);
        V cell = floor(sc);
        V f = abs(fract(sc) - 0.5);
        float hs = hash21(cell + 2.7);
        if (hs > 0.986 && max(f.x, f.y) < 0.13) {
            float tw = 0.55 + 0.45 * sin(tm * (2.0 + 4.0 * hs) + hs * 91.0);
            col += mix(F(0.30, 0.52, 1.10), F(1.10, 0.70, 0.38), step(0.74, hash21(cell + 8.3))) * (0.35 + 0.65 * hash21(cell + 1.9)) * tw * smoothstep(0.06, 0.36, y) * 1.25;
        }
    }
    return col;
}

static F shade_bf(P3 p, P3 rd, P3 sun, float tm, float lb, float kick, float en, float trace, int reflection) {
    float flap, yaw, pit, rol;
    bf_pose(lb, tm, kick, flap, yaw, pit, rol);
    P3 n = bf_normal(p, flap, yaw, pit, rol, tm);
    P3 v = -rd;
    float ndv = sat(dot(n, v));
    float lx, lz;
    P3 q = bf_local(p, flap, yaw, pit, rol, lx, lz);
    float dw2 = bf_wing2(V(lx, q.y));
    int isWing = (lx > 0.10 && q.y < 1.04 && q.y > -1.18 && dw2 < -0.012) ? 1 : 0;
    P3 rr = normalize(reflect(rd, n));
    F env = sky_core(rr, sun, tm, kick);
    float fres = pow(1.0 - ndv, 5.0);
    // local sun glints on curved surfaces
    F glint = F(0.95, 0.55, 0.26) * pow(max(dot(rr, sun), 0.0), 55.0) * 0.22;
    if (isWing) {
        F tint = mix(F(0.72, 0.84, 1.03), F(1.0, 0.78, 0.60), sat(rr.y * 1.3 + 0.35));
        F irid = rainbow(fract(0.28 + 0.16 * lx + 0.08 * q.y + 0.07 * lb + 0.14 * ndv), 0.62);
        float sheen = 0.78 + 0.22 * sin(lx * 5.2 + q.y * 3.4 + tm * 0.35 + ndv * 3.0);
        F chrome = env * tint * 0.74 * sheen + glint;
        chrome += irid * (0.035 + 0.28 * fres);
        chrome += mix(F(0.75, 0.42, 0.16), F(0.25, 0.62, 0.90), sat(lx / 1.6)) * exp(dw2 * 30.0) * 0.30;
        // dark stained-glass depth + neon filigree, ignited while she wakes
        V rel = V(lx, q.y) - V(0.14, 0.02);
        float ra = length(rel), aa = atan2(rel.y, rel.x);
        float nv = 10.0;
        float da = (fract((aa - 0.22) / (TAU / nv)) - 0.5) * (TAU / nv);
        float radial = exp(-pow(ra * da / 0.024, 2.0));
        float arc = exp(-pow((fract(ra * 2.25 + 0.16 * sin(aa * 3.0 + 0.6)) - 0.5) * (0.82 / 2.25) / 0.018, 2.0));
        float edge = exp(dw2 * 24.0);
        F vcol = mix(F(0.10, 0.46, 0.80), F(0.78, 0.42, 0.12), sat((lx - 0.18) / 1.55));
        vcol = mix(vcol, F(0.72, 0.16, 0.36), sat(0.5 + 0.5 * sin(aa * 2.0 + lb * 0.4)) * 0.26);
        float veins = (radial * 0.62 + arc * 0.40) * sat(1.0 - ra * 0.32) + edge * 0.30;
        F emis = vcol * veins * trace * (0.85 + 0.55 * kick) * (reflection ? 0.55 : 1.0);
        chrome += emis * 0.62;
        return chrome * (0.92 + 0.08 * ndv);
    } else {
        F gold = env * F(0.88, 0.62, 0.30) * 0.78 + glint * 0.6;
        float bands = 0.84 + 0.16 * sin(q.y * 29.0 + tm * 1.2);
        F body = gold * bands;
        float tip = length(V(abs(q.x), q.y) - V(0.50, 1.56));
        body += F(0.85, 0.40, 0.12) * exp(-tip * tip * 22.0) * (0.35 + 0.28 * trace);
        body += F(0.62, 0.28, 0.10) * (smoothstep(0.98, 1.15, q.y) * 0.22 + 0.06);
        body += F(0.75, 0.34, 0.16) * fres * 0.18;
        return body * (0.92 + 0.08 * ndv);
    }
}

static F scene_awaken(V uv, constant U &u, float lb) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x, en = u.H2.z, pr = u.H2.w, dur = u.H1.z;
    V pp = (uv - 0.5) * V(aspect, 1.0);
    float zp = sstep(dur - 10.0, dur - 0.1, lb);
    float orb = tm * 0.19 + 0.4;
    P3 ro = P3(0.58 * sin(orb), 0.33 + 0.07 * sin(tm * 0.21), 2.95 - 0.36 * cos(orb * 0.7) - 1.25 * zp);
    P3 ta = P3(0.0, 0.62 + 0.05 * zp, -2.25);
    P3 fwd = normalize(ta - ro);
    P3 rgt = normalize(cross(fwd, P3(0, 1, 0)));
    P3 upv = cross(rgt, fwd);
    P3 rd = normalize(fwd + rgt * pp.x - upv * pp.y);
    P3 sun = normalize(P3(-0.30 + 0.04 * sin(tm * 0.11), 0.085 + 0.035 * pr, -1.0));
    float flap, yaw, pit, rol;
    bf_pose(lb, tm, kick, flap, yaw, pit, rol);
    float trace = sstep(0.5, 9.5, lb);
    float th;
    if (march_bf(ro, rd, 30.0, flap, yaw, pit, rol, tm, th)) {
        P3 hp = ro + rd * th;
        return shade_bf(hp, rd, sun, tm, lb, kick, en, trace, 0);
    }
    if (rd.y < -0.0005) {
        float tsea = (SEA_Y - ro.y) / rd.y;
        if (tsea > 0.0) {
            P3 hp = ro + rd * tsea;
            float att = 0.35 + 0.65 / (1.0 + 0.10 * tsea);
            float w1 = sin(hp.x * 2.3 + tm * 1.35 + sin(hp.z * 1.9 - tm * 0.8) * 1.2);
            float w2 = sin(hp.z * 3.2 - tm * 1.7 + hp.x * 1.3);
            float w3 = sin((hp.x + hp.z) * 5.3 + tm * 2.3);
            V dn = V(0.072 * w1 + 0.034 * w2 + 0.020 * w3, 0.038 * w1 + 0.060 * w2 + 0.028 * w3) * att;
            P3 n = normalize(P3(-dn.x, 1.0, -dn.y));
            P3 rr = normalize(reflect(rd, n));
            if (rr.y < 0.015) rr.y = 0.015 + (0.015 - rr.y);
            rr = normalize(rr);
            F refl;
            P3 ror = hp + P3(0.0, 0.012, 0.0);
            float th2;
            if (march_bf(ror, rr, 36.0, flap, yaw, pit, rol, tm, th2)) {
                refl = shade_bf(ror + rr * th2, rr, sun, tm, lb, kick, en, trace, 1);
            } else {
                refl = sky_core(rr, sun, tm, kick);
                // a touch of reflected cloud colour
                float ar = atan2(rr.x, -rr.z);
                float cl = fbm2(V(ar * 2.6 + tm * 0.016, rr.y * 11.0 - 0.5));
                refl = mix(refl, F(0.34, 0.09, 0.10), sat(cl * 1.2 - 0.35) * 0.35 * (1.0 - smoothstep(0.05, 0.3, rr.y)));
            }
            float fresW = 0.035 + 0.965 * pow(1.0 - sat(dot(-rd, n)), 5.0);
            F deep = F(0.003, 0.010, 0.028) + F(0.010, 0.028, 0.052) * (0.5 + 0.5 * w1);
            F water = mix(deep, refl * 0.92, sat(fresW * 0.94 + 0.07));
            // slow glowing swells
            water += F(0.018, 0.060, 0.10) * pow(sat(w2 * 0.5 + 0.5), 6.0) * 0.30 * (1.0 - sat(tsea / 18.0));
            float fog = 1.0 - exp(-tsea * 0.022);
            water = mix(water, F(0.30, 0.062, 0.10), fog * 0.76);
            return water;
        }
    }
    if (rd.y < 0.0) return F(0.055, 0.020, 0.08);
    return sky_rich(rd, sun, tm, kick, en);
}

// ------------------------------ AGE IV: hyperbloom --------------------------
constant float BL_L = 13.0;
struct BRes { float d; float mat; float cid; V2 pp; float leaf; };
static inline float cell_hash(float c) { return fract(sin(c * 127.1 + 311.7) * 43758.5453); }

static BRes map_bloom(P3 p, float tm, float lb) {
    float L = BL_L;
    float cid = floor((p.z - 5.5) / L + 0.5);
    float zl = p.z - (cid * L + 5.5);
    float r = length(p.xy);
    float ang = atan2(p.y, p.x) + 0.06 * tm + 0.10 * sin(cid * 1.3 + tm * 0.3) + (fmod(cid, 2.0) < 0.5 ? 0.0 : 0.314159);
    float w = TAU / 10.0;
    // layer 1: big outer petals
    float la = ang - floor(ang / w + 0.5) * w;
    V2 pp1 = V(r * cos(la), r * sin(la));
    float tilt = 0.34 + 0.12 * sin(cid * 0.9 + tm * 0.45) + 0.08 * sin(lb * 0.5 + cid * 0.7);
    float lz1 = zl - 0.05 - tilt * (pp1.x - 1.15) - 0.09 * pp1.y * pp1.y;
    float leaf1 = ell2(pp1, V(2.95, 0.0), V(1.72, 0.78), 0.0);
    float d1 = max(leaf1, abs(lz1) - 0.100);
    float d = d1; float mat = 1.0; V2 pp = pp1; float leaf = leaf1;
    // layer 2: inner petals, half a petal out of phase
    float a2 = ang + w * 0.5;
    float lb2 = a2 - floor(a2 / w + 0.5) * w;
    V2 pp2 = V(r * cos(lb2), r * sin(lb2));
    float lz2 = zl - 0.18 - (tilt + 0.20) * (pp2.x - 0.90) - 0.14 * pp2.y * pp2.y;
    float leaf2 = ell2(pp2, V(1.88, 0.0), V(0.86, 0.40), 0.0);
    float d2 = max(leaf2, abs(lz2) - 0.064);
    if (d2 < d) { d = d2; mat = 2.0; pp = pp2; leaf = leaf2; }
    // inner neon rim (torus around the flight hole)
    float d3 = length(V(r - 1.06, zl - 0.02)) - 0.068;
    if (d3 < d) { d = d3; mat = 3.0; pp = V(r, 0.0); leaf = 0.0; }
    // outer thin halo ring
    float d4 = length(V(r - 4.56, zl - 0.58)) - 0.050;
    if (d4 < d) { d = d4; mat = 4.0; pp = V(r, 0.0); leaf = 0.0; }
    BRes o; o.d = d; o.mat = mat; o.cid = cid; o.pp = pp; o.leaf = leaf;
    return o;
}

static F bloom_bg(V pp, float tm, float kick, float en) {
    float r = length(pp);
    float ar = atan2(pp.y, pp.x);
    F c = F(0.0025, 0.0025, 0.012) + F(0.010, 0.003, 0.032) * exp(-r * 3.0);
    // swirling nebula ribbons
    float sw = 0.5 + 0.5 * sin(ar * 7.0 + 2.2 * sin(ar * 3.0 + tm * 0.25) + r * 5.0);
    c += rainbow(fract(0.20 + 0.14 * sin(ar * 2.0 + tm * 0.15)), 0.24) * sw * exp(-r * 3.6) * 0.48;
    // stars in angle/radius space
    V sc = V(ar * 18.0, r * 26.0);
    V ce = floor(sc); V f = abs(fract(sc) - 0.5);
    float hs = hash21(ce + 5.1);
    if (hs > 0.975 && max(f.x, f.y) < 0.16) c += mix(F(0.4, 0.6, 1.2), F(1.2, 0.75, 0.4), step(0.7, hash21(ce + 2.2))) * (0.5 + 0.5 * hs) * (0.5 + 0.5 * sin(tm * 3.0 + hs * 80.0)) * 1.1;
    // far vortex glow
    c += F(0.16, 0.055, 0.42) * exp(-r * 11.0) * (0.45 + 0.25 * kick + 0.15 * en);
    c += F(0.50, 0.26, 0.85) * exp(-r * 36.0) * (0.22 + 0.18 * kick);
    return c;
}

static P3 bloom_normal(P3 p, float tm, float lb) {
    float e = 0.0035;
    float d1 = map_bloom(p + P3(e, -e, -e), tm, lb).d;
    float d2 = map_bloom(p + P3(-e, -e, e), tm, lb).d;
    float d3 = map_bloom(p + P3(-e, e, -e), tm, lb).d;
    float d4 = map_bloom(p + P3(e, e, e), tm, lb).d;
    return normalize(P3(1, -1, -1) * d1 + P3(-1, -1, 1) * d2 + P3(-1, 1, -1) * d3 + P3(1, 1, 1) * d4);
}

static F scene_bloom(V uv, constant U &u, float lb) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x, en = u.H2.z, ls = u.H1.w, dur = u.H1.z;
    V pp = (uv - 0.5) * V(aspect, 1.0);
    float build = sstep(dur - 6.0, dur, lb);
    // camera rushes down the axis, accelerating into the build
    float zc = -(4.05 * ls + 0.088 * ls * ls + 2.6 * build * build) - 0.25;
    P3 ro = P3(0.36 * sin(tm * 0.25), 0.24 * sin(tm * 0.33 + 1.0), zc);
    float roll = 0.22 * sin(tm * 0.21 + 0.3) + 0.10 * sin(tm * 0.47);
    P3 fwd = normalize(P3(0.055 * sin(tm * 0.28), 0.040 * sin(tm * 0.31 + 0.7), 1.0));
    P3 rgt = normalize(cross(P3(0, 1, 0), fwd));
    P3 upv = cross(fwd, rgt);
    P3 r2v = rgt * cos(roll) + upv * sin(roll);
    P3 u2v = upv * cos(roll) - rgt * sin(roll);
    P3 rd = normalize(fwd + r2v * pp.x - u2v * pp.y);

    float t = 0.02, tmax = 92.0;
    int hit = 0; float mat = 0.0, cid = 0.0; V2 hpp = V(0); float hleaf = 0.0;
    for (int i = 0; i < 96; i++) {
        P3 p = ro + rd * t;
        if (length(p.xy) > 6.2) break;
        BRes b = map_bloom(p, tm, lb);
        if (b.d < 0.0016 + 0.0007 * t) { hit = 1; mat = b.mat; cid = b.cid; hpp = b.pp; hleaf = b.leaf; break; }
        t += b.d * 0.74;
        if (t > tmax) break;
    }
    F col = bloom_bg(pp, tm, kick, en);
    // volumetric warm glow from the flight core (behind everything)
    col += F(0.12, 0.04, 0.30) * exp(-abs(length(pp) - 0.05) * 5.0) * 0.25 * (0.5 + 0.5 * en);
    if (!hit) return col;
    P3 hp = ro + rd * t;
    P3 n = bloom_normal(hp, tm, lb);
    P3 rr = normalize(reflect(rd, n));
    float ndv = sat(dot(n, -rd));
    float hueCell = fract(0.145 + 0.225 * cell_hash(cid) + 0.028 * sin(cid * 0.6 + tm * 0.2));
    float fog = 1.0 - exp(-t * 0.017);
    F fogc = F(0.010, 0.006, 0.028) + bloom_bg(pp, tm, kick, en) * 0.18;
    F lit;
    if (mat > 2.5) {
        // neon rings: pure emissive plasma
        float pulse = 0.80 + 0.18 * sin(tm * 5.0 + cid * 1.7) + 0.22 * kick;
        F rc = rainbow(fract(hueCell + (mat > 3.5 ? 0.25 : 0.10) + 0.24 * ndv), 0.78);
        lit = rc * pulse * (0.64 + 0.28 * ndv) + F(0.80, 0.74, 0.95) * pow(ndv, 8.0) * 0.20;
    } else {
        F hueC = rainbow(fract(hueCell + 0.05 * hpp.x), 0.86);
        float rim = pow(1.0 - ndv, 3.0);
        // glossy obsidian / crystal base with a cool key reflection and coloured rim
        P3 keyDir = normalize(P3(0.25, 0.35, -1.0));
        float spec = pow(max(dot(rr, keyDir), 0.0), 42.0);
        F envRef = F(0.004, 0.005, 0.018) + F(0.045, 0.028, 0.115) * pow(sat(rr.z * 0.5 + 0.5), 2.4) + hueC * 0.065 * pow(1.0 - abs(rr.z), 3.0);
        float sx = hpp.x, sy = hpp.y;
        if (mat < 1.5) {
            // outer petals: dark iridescent glass, luminous filigree, coloured edges
            lit = (F(0.0025, 0.0035, 0.012) + rainbow(fract(hueCell + 0.08), 0.26) * 0.17 + envRef * 0.30 + F(0.85, 0.75, 0.95) * spec * 0.34) * 0.16;
            lit += envRef * (1.3 * rim) + hueC * (0.008 + 0.22 * rim);
            float rib = exp(-pow(sy / 0.060, 2.0)) * smoothstep(1.34, 1.62, sx) * (1.0 - smoothstep(4.22, 4.62, sx));
            float side = exp(-pow((abs(sy) - 0.25 * sin((sx - 1.25) * 3.1 + 0.5)) / 0.040, 2.0)) * smoothstep(1.50, 1.92, sx) * (1.0 - smoothstep(3.75, 4.25, sx));
            float edge = exp(hleaf * 30.0);
            F emis = rainbow(fract(hueCell + 0.105 + 0.04 * sin(tm * 0.6)), 0.64);
            lit += emis * (rib * 0.94 + side * 0.42 + edge * 0.44) * (0.80 + 0.38 * kick);
            // small studs along the rib
            float stud = exp(-pow((fract(sx * 2.6 + 0.15) - 0.5) * 0.385 / 0.042, 2.0)) * exp(-pow(sy / 0.065, 2.0)) * smoothstep(1.6, 1.9, sx) * (1.0 - smoothstep(4.0, 4.3, sx));
            lit += F(0.62, 0.42, 0.22) * stud * (0.30 + 0.15 * kick);
        } else {
            // inner petals: stained glass, lit from within
            lit = rainbow(fract(hueCell + 0.10), 0.34) * (0.20 + 0.42 * rim) * 0.44 + envRef * 0.36 * 0.40 + F(0.85, 0.78, 0.92) * spec * 0.24 * 0.35;
            lit += envRef * (1.1 * rim) + hueC * (0.010 + 0.30 * rim);
            float rib = exp(-pow(sy / 0.034, 2.0)) * smoothstep(1.10, 1.30, sx) * (1.0 - smoothstep(2.55, 2.74, sx));
            float edge = exp(hleaf * 38.0);
            F emis = rainbow(fract(hueCell + 0.05 + 0.04 * sin(tm * 0.5)), 0.72);
            lit += emis * (rib * 0.96 + edge * 0.52) * (0.84 + 0.38 * kick);
            lit += rainbow(fract(hueCell + 0.16), 0.22) * 0.10;
        }
    }
    lit = mix(lit, fogc, fog * 0.58);
    float nf = smoothstep(0.10, 1.45, t);
    col = mix(col, lit + bloom_bg(pp, tm, kick, en) * 0.06, nf);
    return col;
}

// ------------------------------ AGE V: skyway ---------------------------------
static F scene_skyway(V uv, constant U &u, float lb) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x, en = u.H2.z, pr = u.H2.w, dur = u.H1.z;
    V p = (uv - 0.5) * V(aspect, 1.0);
    float yh = 0.080;
    float ty = sat((p.y + 0.5) / (yh + 0.5));
    // deep sunset sky
    F col = mix(F(0.0035, 0.0045, 0.028), F(0.038, 0.010, 0.105), smoothstep(0.0, 0.55, ty));
    col = mix(col, F(0.36, 0.048, 0.12), smoothstep(0.48, 1.0, ty));
    // stars, tiny and crisp
    V sc = floor(uv * V(aspect * 90.0, 90.0));
    V sf = fract(uv * V(aspect * 90.0, 90.0)) - 0.5;
    float hs = hash21(sc + V(3.3, 8.8));
    if (hs > 0.982 && max(abs(sf.x), abs(sf.y)) < 0.14 && p.y < yh - 0.02) {
        float tw = 0.5 + 0.5 * sin(tm * (1.8 + 4.0 * hs) + hs * 77.0);
        col += mix(F(0.35, 0.58, 1.15), F(1.1, 0.72, 0.38), step(0.74, hash21(sc + V(9.1, 2.3)))) * (0.35 + 0.65 * hash21(sc + V(1.7, 5.2))) * tw * 0.95 * smoothstep(yh, yh - 0.12, p.y + 0.1);
    }
    // aurora curtains rising from the horizon
    float up = yh - p.y;
    if (up > 0.0) {
        float band = smoothstep(0.0, 0.05, up) * exp(-up * 3.5);
        float wav = p.x * 8.2 + 1.8 * sin(p.y * 6.5 + tm * 0.55) + tm * 0.20 + 0.5 * sin(p.x * 2.0 + 1.0);
        float cur = pow(0.5 + 0.5 * sin(wav), 8.0);
        float wav2 = p.x * 5.1 - 1.3 * sin(p.y * 8.0 + tm * 0.4 - 0.8) - tm * 0.16;
        float cur2 = pow(0.5 + 0.5 * sin(wav2), 12.0);
        F ac = rainbow(fract(0.23 + 0.07 * sin(p.x * 1.7 + tm * 0.2)), 0.95);
        col += ac * (cur * 0.62 + cur2 * 0.42) * band * (0.34 + 0.22 * kick + 0.16 * en);
    }
    // striped retro sun ahead
    V sunC = V(0.0, yh - 0.145);
    float R = 0.245 + 0.020 * pr + 0.010 * kick;
    V ds = p - sunC;
    float d = length(ds);
    col += F(0.42, 0.10, 0.10) * exp(-max(d - R, 0.0) * 14.0) * (0.38 + 0.20 * kick);
    float v = sat((p.y - (sunC.y - R)) / (2.0 * R));
    F sunc = mix(F(0.98, 0.64, 0.20), F(0.82, 0.27, 0.060), smoothstep(0.0, 0.50, v));
    sunc = mix(sunc, F(0.58, 0.055, 0.21), smoothstep(0.50, 1.0, v));
    float gap = 0.0;
    if (v > 0.38) {
        float sv = (v - 0.38) / 0.62;
        float f = fract(sv * 6.0 + 0.10);
        gap = step(f, mix(0.10, 0.60, sv));
    }
    float sm = smoothstep(R + 0.0015, R - 0.0015, d) * (1.0 - gap);
    col = mix(col, sunc, sm);
    col += F(0.82, 0.28, 0.16) * exp(-abs(d - R) * 80.0) * 0.42;
    // mountain silhouettes
    if (p.y < yh) {
        float h1 = 0.040 + 0.032 * abs(sin(p.x * 4.1 + 0.7)) + 0.020 * sin(p.x * 11.3 + 0.5) + 0.008 * sin(p.x * 27.0 + tm * 0.12);
        float y1 = yh - h1;
        float m1 = smoothstep(y1 - 0.0015, y1 + 0.0015, p.y);
        col = mix(col, F(0.012, 0.008, 0.045), m1);
        col += F(0.52, 0.14, 0.56) * exp(-abs(p.y - y1) * 320.0) * 0.42;
        float h2 = 0.016 + 0.023 * abs(sin(p.x * 7.3 + 2.1)) + 0.012 * sin(p.x * 19.0 + 1.2 + tm * 0.08);
        float y2 = yh - h2;
        float m2 = smoothstep(y2 - 0.0015, y2 + 0.0015, p.y);
        col = mix(col, F(0.007, 0.006, 0.030), m2);
        col += F(0.32, 0.30, 0.95) * exp(-abs(p.y - y2) * 360.0) * 0.32;
    }
    // neon grid ocean
    if (p.y > yh) {
        float dy = p.y - yh;
        float persp = 1.0 / (dy + 0.036);
        float wx = p.x * persp * 0.050 + 0.5;
        float wz = persp * 1.25 - tm * 1.45;
        float gxw = max(fwidth(wx), 0.0005), gzw = max(fwidth(wz), 0.0005);
        float lx = 1.0 - smoothstep(0.0, 2.4 * gxw + 0.006, min(fract(wx), 1.0 - fract(wx)));
        float lz = 1.0 - smoothstep(0.0, 2.4 * gzw + 0.006, min(fract(wz), 1.0 - fract(wz)));
        float depthFade = 1.0 - smoothstep(0.10, 0.34, dy) * 0.82;
        float grid = max(lx, lz) * depthFade;
        float cw = floor(wx), cz = fmod(floor(wz), 61.0);
        float cell = hash21(V(cw * 1.3 + 1.0, cz * 0.7 + 2.0));
        F base = mix(F(0.007, 0.010, 0.040), F(0.016, 0.030, 0.085), 0.45 + 0.55 * cell);
        F gc = mix(F(0.10, 0.48, 0.92), F(0.72, 0.16, 0.74), sat(0.5 + 0.5 * sin(wx * 1.8 + wz * 1.1 + tm * 0.35)));
        F sea = base * (0.55 + 0.45 * sat(dy * 6.0)) + gc * grid * 0.82;
        // sun path
        float rw = 0.055 + 0.42 * dy;
        float rx = (p.x - sunC.x * 0.25 * sat(dy * 3.0)) / rw;
        float mir = exp(-rx * rx * 2.4);
        float dash = step(0.36, fract(dy * 55.0 - tm * 2.35 + 0.18 * sin(p.x * 19.0 + tm * 2.2)));
        sea += F(1.00, 0.44, 0.15) * mir * dash * (0.45 + 0.40 * kick) * (1.0 - 0.35 * sat(dy * 4.0));
        sea += F(0.90, 0.30, 0.34) * exp(-dy * 85.0) * 0.55;
        col = sea;
    }
    return col;
}

// ------------------------------ AGE VI: apotheosis ----------------------------
static F scene_apotheosis(V uv, constant U &u, float lb) {
    float aspect = u.H0.z, tm = u.H0.w, kick = u.H2.x, en = u.H2.z, pr = u.H2.w;
    V p = (uv - 0.5) * V(aspect, 1.0);
    V hc = V(0.0, -0.095);
    V d = p - hc;
    float r = length(d), ar = atan2(d.y, d.x);
    F col = F(0.003, 0.003, 0.015) + F(0.010, 0.004, 0.034) * exp(-r * 1.7);
    // deep-space nebula swirl
    float z1 = fbm2(V(ar * 1.4 + 0.55 * sin(r * 4.0 - tm * 0.12), r * 5.2 - tm * 0.035));
    float z2 = fbm2(V(ar * 2.3 - 0.4 * sin(r * 3.0 + tm * 0.10) + 4.0, r * 9.0 + tm * 0.025));
    F nebA = rainbow(fract(0.20 + 0.10 * sin(ar * 1.5 + tm * 0.10)), 0.42);
    F nebB = rainbow(fract(0.34 + 0.10 * sin(ar * 2.0 - tm * 0.07)), 0.34);
    float neb = pow(sat(z1 * 1.55 - 0.38), 2.0);
    col += nebA * neb * (0.38 + 0.16 * en) * exp(-r * 1.15);
    col += nebB * pow(sat(z2 * 1.5 - 0.55), 2.0) * 0.34 * exp(-r * 0.9);
    // starburst rays
    float ray1 = pow(0.5 + 0.5 * sin(ar * 18.0 + 2.2 * sin(ar * 5.0 + tm * 0.22) + tm * 0.15), 7.0);
    float ray2 = pow(0.5 + 0.5 * sin(ar * 31.0 - 1.3 * sin(ar * 3.0 - tm * 0.18) - tm * 0.10), 12.0);
    F rayC = rainbow(fract(0.19 + 0.16 * (0.5 + 0.5 * sin(ar + tm * 0.05))), 0.80);
    float rayFall = exp(-r * 3.0) * smoothstep(0.05, 0.16, r);
    col += rayC * (ray1 * 0.36 + ray2 * 0.24) * rayFall * (0.36 + 0.24 * kick);
    // stars
    for (int k = 0; k < 2; k++) {
        V sc = V(uv.x * aspect, uv.y) * (85.0 + 55.0 * float(k)) + V(3.1 * float(k), 8.2);
        V ce = floor(sc); V f = abs(fract(sc) - 0.5);
        float hs = hash21(ce + 3.7 * float(k) + 1.9);
        if (hs > 0.988 && max(f.x, f.y) < 0.14) {
            float tw = 0.55 + 0.45 * sin(tm * (2.0 + 5.0 * hs) + hs * 80.0);
            col += mix(F(0.38, 0.60, 1.15), F(1.10, 0.74, 0.40), step(0.72, hash21(ce + 8.1))) * (0.4 + 0.6 * hash21(ce + 2.2)) * tw * (0.95 - 0.3 * float(k));
        }
    }
    // the evolving eclipse halo: expands and ignites
    float form = sstep(0.05, 2.8, lb);
    float Rh = 0.300 + 0.040 * form + 0.006 * kick + 0.003 * sin(tm * 0.7);
    float dr = r - Rh;
    F haloHue = rainbow(fract(0.175 + 0.30 * (0.5 + 0.5 * sin(ar + tm * 0.06)) + 0.05 * sin(ar * 3.0 - tm * 0.2)), 1.05);
    float halo = exp(-pow(dr / 0.0065, 2.0)) * 1.35 + exp(-abs(dr) * 28.0) * 0.42 + exp(-abs(dr) * 9.0) * 0.11;
    float haloPulse = (0.70 + 0.30 * form) * (0.82 + 0.26 * kick + 0.08 * sin(tm * 2.0));
    // dark eclipse disc inside the halo
    col *= 1.0 - 0.55 * smoothstep(Rh - 0.004, Rh - 0.09, r) * smoothstep(0.02, 0.12, r);
    col += haloHue * halo * haloPulse * 1.15;
    col += F(1.0, 0.93, 0.82) * exp(-pow(dr / 0.0026, 2.0)) * haloPulse * 0.55;
    // outer astrolabe ring: dashed, turning slowly
    float R2 = 0.405 + 0.012 * sin(tm * 0.4);
    float dash = step(0.35, fract(ar / TAU * 26.0 - tm * 0.10));
    col += haloHue * exp(-pow((r - R2) / 0.0040, 2.0)) * dash * 0.42 * (0.6 + 0.3 * form);
    col += haloHue * exp(-abs(r - R2) * 42.0) * dash * 0.12;
    // glyph ticks between rings
    float tick = step(0.90, fract(ar / TAU * 12.0 + tm * 0.04));
    col += F(0.85, 0.65, 0.42) * exp(-pow((r - (R2 - 0.035)) / 0.0025, 2.0)) * tick * 0.5;
    // expanding kick shockwaves
    float sw = fract(lb * 0.22);
    float shockR = Rh + sw * 0.34;
    col += haloHue * exp(-pow((r - shockR) / 0.007, 2.0)) * (1.0 - sw) * (1.0 - sw) * 0.38 * kick;
    // luminous pollen near the wing region
    col += haloHue * pow(sat(0.5 + 0.5 * sin(ar * 41.0 + r * 35.0 - tm * 1.2)), 18.0) * smoothstep(0.12, 0.28, r) * (1.0 - smoothstep(Rh - 0.02, Rh + 0.05, r)) * 0.16;
    return col;
}

// ------------------------------ scene dispatch --------------------------------
fragment Q scene(VOut in [[stage_in]], constant U &u [[buffer(0)]]) {
    int id = int(u.H5.z + 0.5);
    V p = (in.uv - 0.5) * V(u.H0.z, 1.0);
    if (id == 0) return Q(scene_crt(in.uv, u, u.H1.y, 0), 1);
    if (id == 7) return Q(scene_crt(in.uv, u, u.H1.y, 1), 1);
    if (id == 1) return Q(scene_raster(in.uv, u, u.H1.y), 1);
    if (id == 2) return Q(scene_vector(in.uv, u, u.H1.y), 1);
    if (id == 3) return Q(scene_awaken(in.uv, u, u.H1.y), 1);
    if (id == 4) return Q(scene_bloom(in.uv, u, u.H1.y), 1);
    if (id == 5) return Q(scene_skyway(in.uv, u, u.H1.y), 1);
    if (id == 6) return Q(scene_apotheosis(in.uv, u, u.H1.y), 1);
    return Q(F(0.0), 1);
}
