// IONLACE • all distances are in the same right-handed camera space.
#define F constant Frame& u [[buffer(0)]]
#define N texture2d<float> noise [[texture(0)]]
#define A u.a.xyz
#define B u.b.xyz
#define C u.c.xyz
#define K u.tag.x
#define M u.tag.y
#define T u.mod.x
#define P u.t.w
#define O u.eye.xyz
#define TAU 6.28318530718
#define PI 3.14159265359
constexpr sampler wrap(filter::linear, address::repeat);
constexpr sampler edge(filter::linear, address::clamp_to_edge);
float sq(float a) {
    return a * a;
}
float cube(float a) {
    return a * a * a;
}
float2 circle(float a) {
    return float2(cos(a), sin(a));
}
float2 turn(float2 p, float a) {
    float2 cs = circle(a);
    return p * cs.x + float2(-p.y, p.x) * cs.y;
}
float3 flip(float3 p, float2 a) {
    p.xz = turn(p.xz, a.x);
    p.yz = turn(p.yz, a.y);
    return p;
}
float ridge(float x, float w) {
    return w / (w + x * x);
}
float tri(float x) {
    return abs(fract(x) - .5) * 2.;
}
float stripe(float v, float w) {
    float f = fwidth(v);
    return 1. - smoothstep(w, w + f + .0001, abs(fract(v) - .5));
}
uint mix32(uint x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    return x ^ (x >> 16);
}
float rnd(uint x) {
    return mix32(x) * 2.32830643e-10;
}
float3 rand3(uint x) {
    return float3(rnd(x), rnd(x + 1621), rnd(x + 39283));
}
float3 sphere(float u, float v) {
    float z = 2 * v - 1;
    return float3(sqrt(max(0., 1. - z * z)) * circle(TAU * u), z);
}
float4 proj(float3 p, constant Frame& u) {
    float3 d = p - O;
    float z = dot(u.Z.xyz, d);
    return float4(dot(d, u.X.xyz) * u.eye.w / u.res.z, dot(d, u.Y.xyz) * u.eye.w, z * 1.00015 - .042, z);
}
struct Quad {
    float4 pos [[position]];
    float2 uv;
};
vertex Quad flat(uint id [[vertex_id]]) {
    float2 q = float2((id << 1) & 2, id & 2);
    return {float4(q * float2(2, -2) + float2(-1, 1), .99999, 1), q};
}
float2 pane(float2 uv, constant Frame& u) {
    return (uv * 2. - 1) * float2(u.res.z, -1);
}
float3 ray(float2 uv, constant Frame& u) {
    float2 p = pane(uv, u);
    return normalize(u.X.xyz * p.x + u.Y.xyz * p.y + u.Z.xyz * u.eye.w);
}
float2 fb(texture2d<float> noise, float2 p) {
    float2 c = 0;
    for (int i = 0; i < 5; i++) {
        c += noise.sample(wrap, p * (1. / 512)).xy * (.508 * exp2(float(-i)));
        p = float2(1.63 * p.x - 1.29 * p.y, 1.29 * p.x + 1.63 * p.y) + 37.;
    }
    return c;
}
float3 skyColour(float3 d, constant Frame& u, texture2d<float> noise) {
    bool ocean = (K == 2 || K == 10 || K == 8);
    float2 q = d.xy + d.z * float2(.35, -.3);
    q = turn(q, u.r.z * TAU);
    float2 base = q * (2.5 + u.s.z * 3.) + u.r.xy * 345. + T * float2(.032, .021);
    float2 mist = fb(noise, base + .5);
    float2 wisps = fb(noise, (base + mist * 1.8) * 3. - T * .081);
    float vein = q.y + .19 + mist.x - .48 + .21 * (wisps.x - .5);
    float film = pow(saturate(1. - abs(vein)), 4.) * sq(wisps.y) * sq(mist.y + .32);
    float3 col = A * (.009 + .036 * sq(mist.x)) * (1. - .55 * d.y);
    col += mix(A, B, .52 * wisps.x) * film * (.21 + u.s.z * .4);
    col += C * (.23 * ridge(vein, .003) * film * wisps.x);
    float2 star = (d.xy + d.z * .57) * 490.;
    float2 v = fract(star) - .5;
    float4 h = noise.read(uint2(int2(floor(star)) & 511));
    float size = .00038 + .0025 * h.x;
    float st =
        step(.967, h.z) * ridge(dot(v, v), size * size) * (1.2 + .65 * sin(17 * h.y + T * 1.9)) * h.w;
    col += st * mix(B + 1., C + 1., h.y) * .45;
    float r = distance(d, u.sun.xyz);
    if (K == 10) {
        // Polar curtains, cut by sweeping harmonics.
        float lon = atan2(d.x, d.z);
        float sheet = 0., rays = 0.;
        for (int j = 0; j < 4; j++) {
            float y =
                d.y - .16 - .16 * sin(4 * lon + j * 1.6 + u.Z.w + T * .38) - .055 * cos(lon * 15. + T);
            float3 curtain =
                noise.sample(wrap, float2(242. * lon + T + j * 19., T * .8 + d.y * .8) / 512.).rgb;
            float sweep = exp2(-abs(y) * 8.5) * smoothstep(-.13, .076, y);
            rays += sweep * (.35 + .65 * curtain.x);
            sheet += ridge(y, .00068) * (.27 + .5 * curtain.y);
        }
        col += mix(B, A, smoothstep(.04, .5, d.y)) * (.2 * rays + .079 * sheet);
        col += C * .43 * exp2(-abs(d.y) * 18.);
        col += B * .6 * ridge(d.y, .000017);
    } else if (K == 8) {
        float fog = exp2(-abs(d.y) * 5.);
        float arc = length((d.xy - u.sun.xy) * float2(1., 1.4));
        col += A * fog * .37 + B * .28 * ridge(arc, .052) + C * .55 * sq(fog);
        col += C * .28 * ridge(d.x - u.sun.x, .00011) * smoothstep(-.3, .21, d.y);
        float hum = atan2(d.x, d.z) * 2.;
        float ring = tri((arc + .11 * sin(hum * 1.4 + T * .41)) * 8. + .45 * T);
        col += mix(C, B, arc) * .24 * ridge(ring, .00084) * ridge(d.y, .045);
    } else if (ocean) {
        float fog = exp2(-abs(d.y) * 6.5);
        col += A * .074 + C * (.14 + .72 * mist.x) * fog;
        col += B * (.27 + .55 * fog) * ridge(r, .066);
        col += C * .026 * ridge(d.y, .000028) * 13.;
        float radius = u.sun.w * .93;
        float contact = r - radius;
        float2 n = (d.xy - u.sun.xy) / radius;
        float bands = smoothstep(.57, .60, sin(n.y * 24 + T * .35));
        float e = saturate(sqrt(abs(1. - dot(n, n))));
        float3 planet =
            mix(.035 * A + .024 * B, .6 * C + 1.85 * B, sq(saturate(.24 + e * .72 - n.y * .71)));
        planet += C * (1. - e) * .67;
        if ((M % 3) == 1) planet *= .69 + .31 * bands;
        if (M % 3 == 2) planet *= .018;
        col = mix(planet, col, smoothstep(-.0006, .0006, contact));
        col += (1.2 * C + .56 * B) * (4. * ridge(contact, .000001) + .25 * ridge(contact, .00032));
        col += .04 * B * sq(wisps.x);
    } else {
        col += .13 * mix(A, C, .55) * ridge(r, .037) * (.3 + mist.y);
        if ((u.tag.w == 2 || u.tag.w == 5 || K == 11) && K != 7) {
            float radius = .215 + .34 * u.s.z;
            float dist = r - radius;
            float2 q = float2(dot(d - u.sun.xyz, u.X.xyz), dot(d - u.sun.xyz, u.Y.xyz)) / radius;
            float2 uv = turn(q, .71 + u.r.x);
            float c = sqrt(saturate(1. - sq(r / radius)));
            float rings = length(uv * float2(.71, 3.8));
            float side = uv.x * .78 - .61 * c;
            float veins = sin(uv.y * 57. + 8. * wisps.x + 2. * mist.y);
            float3 body = mix(.007 * A, .16 * C + .21 * A, smoothstep(-.28, .83, side)) *
                          (.8 + .41 * wisps.y + .11 * veins);
            col = mix(body, col, smoothstep(-.001, .001, dist));
            col += (B + .11) * (.15 + smoothstep(-.6, .88, side)) *
                   (ridge(dist, .000004) * 2. + .13 * ridge(dist, .00052));
            if (dist > 0. || uv.y < 0.) {
                float band = smoothstep(.91, 1.26, rings) * (1. - smoothstep(1.33, 1.88, rings));
                col += band * (.19 * B + .06 + C * .16) *
                       (.67 + .22 * cos(rings * 145.) + .14 * cos(rings * 59. + T));
                col += C * ridge(rings - 1.63, .00004) * .84;
            }
        }
        col += B * sq(ridge(r, .00013)) * (1. + P);
        col += .07 * B * ridge(d.y - u.sun.y, .000001) * ridge(r, .12);
    }
    return col;
}
fragment float4 sky(Quad in [[stage_in]], F, N) {
    return float4(skyColour(ray(in.uv, u), u, noise), 1);
}

// A reflecting cavity, cut into angular sectors. Each refraction chooses a
// new set of edges. The moving spectral seams remain sharp at 8K.
fragment float4 prism(Quad in [[stage_in]], F, N) {
    float2 pos = pane(in.uv, u), p = turn(pos, .2 * T * u.mod.w);
    float az = atan2(p.y, p.x), len = length(p);
    float slices = 3 + floor(8 * u.r.x), a = TAU / slices;
    float halfAngle = (fract(az / a + .5) - .5) * a;
    p = circle(abs(halfAngle)) * len;
    float3 rgb = A * .009;
    float f = 1;
    p *= .77 + .3 * sin(T * .45) + .06 * P;
    for (int j = 0; j < 7; j++) {
        float l = clamp(dot(p, p), .29, 1.26);
        p = abs(p) / l - float2(.68 + .25 * cos(.26 * T + u.Z.w), .44 + .27 * u.s.x);
        p = turn(p, u.r.y * 2.9 + T * .091 + j * .31 + .031 * u.mod.y);
        float2 q = abs(p);
        float d = min(q.y, abs(q.x - .34)) - .011;
        if (M % 3 == 1) d = min(abs(length(q) - .36), q.x) - .006;
        if (M % 3 == 2) d = min(q.y, abs(q.x + .8 * q.y - .37)) - .008;
        float sweep = .5 + .5 * cos(T * 2. - j + q.y * 8.);
        float3 tint = mix(B, C, .5 + .48 * cos(q.x * 4. + j * .87 + T * .61));
        rgb += f * (mix(A, tint, .1) * ridge(d, .0015) * .24 +
                    tint * (.16 + .86 * sweep) * ridge(d, .000012) * 1.6);
        rgb += f * tint * .04 * pow(saturate(1. - abs(q.y - .31)), 6.);
        f *= .795;
    }
    rgb *= .51 + .45 * ridge(len - .63, .17);
    rgb += (C + B) * ridge(len, .002) * (.7 + P);
    return float4(rgb, 1);
}

// Loft a changing cross-section along each analytic rail. The expensive
// part happens just once per station, regardless of the number of faces.
struct Station {
    float4 p, n, b;
};
// Bilateral fins. Each rib departs from a common keel with its own
// phase lag and ends on the same travelling wave as the luminous veins.
float3 glide(float x, float v, float side, constant Frame& u) {
    float wing = .54 + sin(v * PI) * .57;
    float beat = T * (1.56 + .61 * u.r.w) - x * (2.5 + u.r.y) - 2.36 * v;
    float span = 4.82 - .25 * cos(T * .38);
    float taper = pow(saturate(1. - x), .71);
    float sweep = mix(-1.63, 2.1, v) * taper;
    sweep += x * x * (.2 + 1.6 * u.r.x) + .33 * cos(beat + .71);
    float lift = 1.47 * sin(beat) * x + .33 * sin(v * PI) + .37 * cos(T) * (.47 + x);
    lift += .19 * sin(14. * x + v * 5. - 3. * T) * x * wing;
    if (v > .89) {
        float tail = smoothstep(.89, 1., v);
        sweep += tail * (5. - 2. * x) * x;
        lift += tail * sin(x * 5. - T * 3.) * x;
        span *= 1. - .75 * tail;
    }
    return float3(side * (x * span * (.57 + .43 * wing) + .047 * sin(v * PI)), lift, sweep);
}
// A note's pitch gives its starting point along a string. Both the
// pressure wave and the reflected highlight travel with that note.
float wake(float x, constant Frame& u) {
    float2 d = fract(x - u.notes.xz + .5) - .5;
    return dot(u.notes.yw, .0012 / (.0012 + d * d));
}
float3 path(float x, float i, float v, constant Frame& u) {
    float q = x * TAU, f = v * TAU, t = T * u.mod.w, a = u.Z.w;
    float spark = wake(x + .085 * v, u);
    if (K == 12) {
        float side = fmod(i, 2.) < .5 ? -1. : 1.;
        return glide(x, floor(i * .5) * 2. / u.seed.z, side, u);
    }
    if (K == 13) {
        float y = (v - .5) * 3.;
        float stretch = x * 15. - 7.5;
        float g = stretch * (.45 + .53 * u.r.w) + 2.36 * v - t * .66;
        float amp = .67 + .31 * cos(.57 * T - .62 * stretch + v * 1.52);
        float pitch = sin(g + u.a.w) * amp + sin(g * 1.63 + t * 1.52) * .36;
        float2 crossSection = float2(y * .83, pitch * (1.12 + .32 * sin(f + T)));
        crossSection = turn(crossSection, .48 * stretch + 1.66 * sin(g + t * .68) + u.r.y * TAU);
        if (M % 2) crossSection += .51 * circle(g * 1.57 + v * 5. + T * .53);
        return float3(stretch, crossSection + float2(pitch, .51 * sin(2. * g)));
    }
    if (K == 14) {
        float z = x * 64. - 1.;
        float a = f + (z + O.z) * (.15 + .04 * sin(t * .4)) + .4 * sin((z + O.z) * .36 + t);
        return float3(circle(a) * (3.07 + .56 * cos((z + O.z) * .73 + t)), O.z + z);
    }
    if (K == 0) {
        float w = 2 + floor(u.r.x * 2.);
        float b = q * (w + 1) + .72 * t;
        float radius = 1.5 + .55 * cos(b);
        float3 p = float3(radius * circle(q * w), .85 * sin(b));
        if (M == 1) {
            float k = 3. + floor(u.r.x * 4);
            p = float3((1.44 + .61 * cos(k * q + t * .51)) * circle(2 * q),
                       .79 * sin(k * q + t * .51) + .38 * sin(2 * q + t));
        } else if (M == 2) {
            p = float3(1.65 * sin(2 * q + t * .24), 1.42 * cos(q * 3 + t * .52), 1.54 * sin(q * 5));
        } else if (M == 3) {
            p = float3((1.36 + .18 * cos(f * 3 + t)) * circle(q), sin(4 * q + t + f) * .69);
            p = flip(p, float2(f, .63 * sin(2 * f + t)));
        } else if (M == 4) {
            p = float3(1.8 * circle(q), sin(3 * q + t) * .36);
            p = flip(p, float2(sin(f + t), f + sin(q * 2. + t) * .5));
        } else if (M == 5) {
            p = float3(1.6 * sin(q * 3), 1.62 * cos(q), .95 * cos(q * 4 - t * .66));
        }
        float angle = f + (2. + floor(u.r.w * 5.)) * q + t;
        float span = .28 + .13 * spark + .13 * sin(q * 4. - t) + .083 * sin(f * 2. + t) + .05 * P;
        p += float3(circle(w * q) * cos(angle), sin(angle)) * span;
        p.xy = turn(p.xy, t * .42);
        return flip(p, float2(.28 * sin(t * .4), .15 * cos(t)));
    }
    if (K == 1) {
        float z = x * 72. - 2.;
        float d = z + u.X.w;
        float angle = f + d * (.092 + .18 * u.r.z) + .48 * cos(.45 * d + t + 3 * f);
        if (M % 3 == 1) angle = f - .12 * d + sin(f * 3. + t) * cos(.19 * d);
        if (M % 3 == 2) angle = f + .47 * sin(d * .32 + t) + .1 * t;
        float radius = 3.1 + .28 * spark + .68 * sin(f * 5. + t + .5 * d) + .38 * cos(.98 * d) +
                       .43 * sin(f * 2 + .3 * d);
        float2 xy = radius * circle(angle) +
                    float2(.91 * sin(.19 * d), .78 * cos(.13 * d + .7 * t)) * smoothstep(0., 13., z);
        return float3(xy, z + O.z);
    }
    if (K == 2) {
        float z = 6. + v * 38. - 5. * u.t.z;
        float rad = (3.1 + v * 4.2) * (1. + .13 * cos(q * (3 + floor(u.r.z * 7)) + t + f));
        float3 p = float3(rad * circle(q + t * .39), sin(q * 3. + t + f));
        p.xz = turn(p.xz, .56 * sin(t * .4 + f));
        p.y += .4;
        p.z += O.z + z;
        return p;
    }
    if (K == 6) {
        float rr = sqrt(v);
        float ang = i * 2.39996323;
        float twist = ang + (u.r.z * 4. - 2.) * x + 1.1 * x * sin(x * 5. - t * 1.4 + rr * 3.);
        float2 root = rr * 1.68 * circle(ang);
        float2 curl = root * (1. - x * .62) + x * (.58 + rr) * circle(twist + t * .71);
        float3 p =
            float3(curl.x, (x - .5) * 3.56 + x * (.78 * cos(t + ang + .45 * sin(t)) + .4 * rr), curl.y);
        if (M % 2 == 1) p = flip(p, float2(.47 * sin(f), .85 * cos(t * .27 + f)));
        return p;
    }
    if (K == 9) {
        float layer = floor(i / 8), ang = i * (TAU / 8) + layer * .37;
        float stretch = 1.04 + v * 1.29 + .23 * sin(t * .79 + f);
        float2 leaf = float2(stretch * (1. - cos(q)) * .52, (.13 + .32 * v) * sin(q));
        float depth = .62 * cos(q + f + t * .5) + .46 * cos(q * 2. - t) * v + .38 * sin(f + t * .73);
        float3 p = float3(leaf, depth);
        p.xz = turn(p.xz, .62 * cos(t * .7 + f) + .47 * sin(t + q));
        p.xy = turn(p.xy, ang + t * .27 + v + .31 * sin(q + t + f));
        return p;
    }
    float g = 1.15 + v * 1.55;
    float3 p = float3(g * circle(q), .09 * cos(q * (4. + floor(u.s.z * 8.)) + t + f));
    return flip(p, float2(t * (.17 + v * .44) + f, .52 * sin(f + t * .6) + i * .145));
}
kernel void guides(F, device Station* guide [[buffer(1)]], uint2 id [[thread_position_in_grid]]) {
    float i = id.y, v = i / u.seed.z, x = id.x / 512.;
    float3 p = path(x, i, v, u);
    float3 dir = normalize(path(x + .00025, i, v, u) - path(x - .00025, i, v, u));
    float3 ref = K == 1 ? float3(p.xy, 0) : p;
    if (K == 2) ref.z -= O.z + 14. + v * 35.;
    if (K == 6) ref = float3(1, 0, 0);
    if (K == 12 || K == 13) ref = float3(0, 1, 0);
    if (K == 14) ref = float3(p.xy, 0);
    float3 right = normalize(cross(dir, ref) + float3(.000001, 0, 0)), up = cross(dir, right);
    float rot = x * TAU * (1 + floor(u.s.w * 4.)) + .57 * T + i * .31;
    float w = (.14 + .085 * sin(x * TAU * 3. + T * .95 + i * .64)) * (1. + .08 * P);
    float ratio = .31 + .12 * cos(T * .34 + i);
    if (K == 12) {
        w = (.005 + .041 * pow(1. - x, .84)) * (.63 + .42 * sin(v * 93.));
        ratio = .41;
        rot = .24 * cos(7 * x + v * 26. + T);
    } else if (K == 13) {
        w = (.019 + .013 * sq(sin(v * 31. + T * .5))) * (.58 + .33 * cos(v * 76.));
        ratio = .64;
    } else if (K == 14) {
        w = .042;
        ratio = .69;
    } else if (K == 0) {
        if ((id.y % 3) == 2) {
            w *= .37;
            ratio = .84;
        } else if (M > 2)
            w *= .8;
    } else if (K == 1) {
        rot = .26 * sin(.4 * p.z + i + T);
        w = (10.6 / u.seed.z) * (.84 + .19 * sin(p.z + i));
        ratio = .28;
    } else if (K == 2) {
        w = .072 + .042 * sin(i + T);
        ratio = .5;
    } else if (K == 6) {
        w = (.026 + .031 * sq(sin(i * 56.))) * (.016 + sqrt(max(0., 1. - x)));
        ratio = .58;
    } else if (K == 9) {
        w = .032 + .072 * sq(sin(x * PI));
        ratio = .23;
    } else {
        w = .022 + .062 * sq(cos(i * 7.));
        ratio = .57;
    }
    w *= 1. + .21 * wake(x + .085 * v, u);
    float3 n = right * cos(rot) + up * sin(rot);
    guide[id.y * 513 + id.x] = {float4(p, w), float4(n, ratio), float4(cross(dir, n), v)};
}
struct Surface {
    float4 pos [[position]];
    float3 world;
    float3 normal;
    float3 uv;
    float m;
};
vertex Surface rail(uint id [[vertex_id]], uint inst [[instance_id]], F,
                    device Station* guide [[buffer(1)]]) {
    uint i = id % 513;
    Station g = guide[inst * 513 + i];
    float v = (id / 513) / float(u.seed.w), x = i / 512.;
    float2 cs = circle(v * TAU);
    float3 pos = g.p.xyz + g.p.w * (g.n.xyz * cs.x + g.n.w * g.b.xyz * cs.y);
    float3 n = g.n.w * g.n.xyz * cs.x + g.b.xyz * cs.y;
    if (K == 1) x = (pos.z + T) * .011;
    return {proj(pos, u), pos, n, float3(x, v, g.b.w), 0};
}

constant float2 corners[] = {{-1, -1}, {1, -1}, {-1, 1}, {1, -1}, {1, 1}, {-1, 1}};
vertex Surface block(uint id [[vertex_id]], uint inst [[instance_id]], F) {
    float3 h = rand3(inst ^ u.seed.x);
    float j = inst, t = T * u.mod.w;
    float ang = TAU * h.x;
    float r = h.y;
    float3 p;
    float2 size = .026 + float2(.055, .105) * sq(h.z);
    float2 angles = float2(t + h.z * TAU, t * .82 + h.y * TAU);

    if (K == 14) {
        float band = floor(j / 96.);
        float z0 = band * .59;
        float z = z0 + 63.72 * floor((O.z - z0 + 61.) / 63.72);
        float q = fmod(j, 96.) / 96. * TAU;
        float clock = z * .14 + sin(z * .23 + t) + q + .22 * sin(t);
        float flutes = 3. + floor(u.r.y * 9.);
        float wall = 3.81 + .38 * cos(q * flutes) + .17 * sin(z * 1.42 + T) + .13 * P;
        if (M % 2) wall += .51 * cos(z * .31 + q * 4. + t);
        float depth = .2 + .63 * h.y + .55 * sq(cos(z * .42 + q * 3. + t));
        p = float3((wall + .18 * depth) * circle(clock), z);
        float2 coord = corners[id % 6];
        uint face = id / 6;
        float3 n = float3(0, 0, (face & 1) ? 1. : -1.), o = float3(coord, n.z);
        if (face < 2) {
            n = n.zxy;
            o = o.zxy;
        } else if (face < 4) {
            n = n.yzx;
            o = o.yzx;
        }
        o *= float3(depth, .15, .235);
        o.xy = turn(o.xy, clock);
        n.xy = turn(n.xy, clock);
        return {proj(p + o, u), p + o, n, float3(coord, h.z), 1};
    } else if (K == 15) {
        float d = r * 2.7;
        p = float3(circle(ang + t * .43) * (d + .38), .61 * cos(d * 3. - T) + .42 * cos(ang * 7. + t));
        size *= .45 + .33 * cos(ang * 4. + t);
        angles = float2(ang + t * .43, d + t);
    } else if (K == 8 || K == 2) {
        float lane = floor(j / 160.);
        float z = 1.35 * (fmod(j, 160.) - 20);
        float side = (h.y < .5 ? -1. : 1.);
        float x = side * (4. + lane * .93 + h.x * 1.1);
        float y = .18 + sq(h.z) * (1.87 + lane * .23) + 1.14 * sq(cos(.51 * x + .37 * z + t));
        if (K == 2) {
            x *= 2.6;
            y *= 1.14;
        } else if (M % 2)
            y *= 1. + .88 * sin(z * .078 + x * .43 + T);
        y *= 1. + .08 * P;
        p = float3(x, y - .33, z + 216. * floor((O.z - z + 195.) / 216.));
        size = float2(.28 + .26 * h.x, y);
        angles = float2(.13, 0);
    } else if (K == 1) {
        float z = floor(j / 48.) * 1.47;
        float a = j * (TAU / 48) + z * .09 + t * .22;
        p = float3((3.75 + .3 * sin(z)) * circle(a), z);
        p.z += 70.56 * floor((O.z - z + 68.) / 70.56);
        size = float2(.23, .24 + h.z * .55);
        angles = float2(a, 0);
    } else if (K == 11) {
        p = sphere(h.x, h.y) * (.74 + .21 * h.z + .06 * sin(ang * 8. + t));
        p = flip(p, float2(t, .5 * t));
        size *= .73;
    } else {
        float f = t * .54 + h.x * TAU;
        float e = 1. + .27 * cos(5 * ang + t * .5);
        float3 o = sphere(h.x, h.y);
        float z = 2 * r - 1.;
        p = o * (2.15 + .39 * sin(ang * 6. + t + z * 2) + .18 * h.z);
        switch (M) {
        case 0:
            p = float3((1.2 + e) * circle(ang), .75 * cos(ang * 4. + t) + z * .82);
            break;
        case 1:
            p = float3(circle(ang + z * 3. + t) * (.69 + .72 * sq(z) + .21 * cos(ang * 6.)), z * 3.);
            break;
        case 2:
            p = float3(circle(j * 2.39996323 + t * .23) * 2.9 * sqrt(r), sin(6. * ang + f + 10 * r) * .81);
            break;
        case 3:
            p = sign(o) * pow(abs(o), float3(.28)) * 1.56;
            break;
        case 4:
            p = float3(circle(ang) * (.36 + .14 * sin(t + ang * 6.)), z * 2.4);
            p.xy += 1.55 * circle(t + z * 4.);
            break;
        default:
            break;
        }
        float blow = .31 + .23 * sin(T * 1.04 + sin(f)) + P * .19 + 2.55 * (u.hit.z + u.hit.w);
        p += o * blow * sq(h.z);
        p = flip(p, float2(t * .48, t * .61));
        if (K != 3) {
            p *= 1.42;
            size *= .47;
        } else
            size *= .88 + .42 * sin(T + ang * 3. + z);
        angles = float2(f, t + h.z * TAU);
        if (u.tag.z == 3) angles = float2(.37, t);
    }
    uint face = id / 6;
    float2 coord = corners[id % 6];
    float3 norm = float3(0, 0, (face & 1) ? 1. : -1.), offset = float3(coord, norm.z);
    if (face < 2) {
        norm = norm.zxy;
        offset = offset.zxy;
    } else if (face < 4) {
        norm = norm.yzx;
        offset = offset.yzx;
    }
    if (K == 3 && (u.tag.w % 2) == 1) offset.xz *= .51;
    offset *= size.xyx;
    float3 world = p + flip(offset, angles);
    return {proj(world, u), world, flip(norm, angles), float3(coord, h.z), 1};
}

// The light rig is evaluated in reflection space. Narrow emitters for edge
// glints are layered over a broad coloured skybox and a dark ground.
float3 studio(float3 r, float3 p, constant Frame& u) {
    float2 a = turn(r.xy, .41 * sin(.37 * T) + u.r.z * TAU);
    float k = a.y + .24 * r.z + .07 * sin(p.z * 1.9 + r.x * 5.);
    float soft = smoothstep(-.32, .93, k);
    float3 hue = mix(B, C, smoothstep(-.58, .42, a.x));
    float3 col = .007 * A + .012 * hue + .009;
    col *= .16 + 1.1 * soft;
    col += mix(A, hue, .44) * (.052 * soft + .41 * ridge(k + .28, .003));
    col += hue * (.12 * ridge(k - .5, .043) + 1.55 * ridge(k - .5, .0018));
    col += (.18 + .82 * hue) * (3.2 * ridge(k - .58, .00014) + .54 * ridge(k + .35, .00016));
    col += float3(2.6, 2.4, 2.22) * ridge(a.x + .31, .0007) * smoothstep(.38, .57, r.z);
    col += mix(C, B, soft) * ridge(abs(a.x) - .78, .005) * 1.32;
    col += (.34 + C) * ridge(k + .79, .00096) * .6;
    return col;
}
fragment float4 metallic(Surface in [[stage_in]], F) {
    float3 eye = O - in.world, view = normalize(eye), n = normalize(in.normal);
    float ndv = dot(n, view);
    n *= ndv < 0 ? -1. : 1.;
    float fres = 1. - abs(ndv);
    float3 r = reflect(-view, n);
    float3 uv = in.uv;
    float i = uv.z;
    float3 tint = mix(B, C, smoothstep(.34, .66, fract(i * 3 + .083)));
    float3 rgb = studio(r, in.world, u);
    float anchor = length(in.world);
    if (in.m > .5) {
        float edgeD = 1. - max(abs(uv.x), abs(uv.y));
        float wire = 1. - smoothstep(.025, .045 + fwidth(edgeD) * .62, edgeD);
        float blink = sq(saturate(1. - tri(i * 6. - T * .42) * 6.)) + .55 * wake(i, u);
        float shade = .24 + .76 * sq(i);
        rgb *= shade * (.21 + .53 * tint);
        if (K == 8 || K == 2) {
            float2 tile = fract(in.world.xy * float2(7., 11.) + in.world.zy * float2(7., .04));
            float windows = step(.73, tile.y) * step(.38, tile.x) * step(.64, i);
            float lit = smoothstep(.07, .6, fract(.183 * in.world.y + uv.z * 13. + T * .07));
            rgb = rgb * .066 + (.067 + .34 * blink) * wire * tint +
                  tint * windows * (.26 + .54 * blink) * lit;
            if (in.normal.y > .65) rgb += A * .24;
        }
        rgb += tint * ((.064 + .82 * blink) * wire + step(.964, i) * 1.23);
        if (K == 3) rgb += tint * blink * .58;
    } else {
        float x = uv.x, v = uv.y;
        float a = tri(v * 2.);
        float run = fract(x * (3. + floor(u.s.y * 7.)) + .087 * i - .41 * T);
        float chase = pow(saturate(1. - run), 5.);
        float wire = stripe(2. * v + .5, .013);
        float filament = stripe(v * 2. + .34, .009) + stripe(v * 2. - .34, .009);
        float rib = stripe(x * 104, .027);
        float ink = fract(5. * i + .11);
        float3 metal = mix(.84 + .16 * tint, .086 + .49 * tint, smoothstep(.28, .65, ink));
        rgb *= metal * (.35 + .65 * smoothstep(.015, .54, a));
        if (u.tag.z == 1) rgb *= .21 + .65 * tint;
        if (u.tag.z == 2) rgb *= .56 + .44 * sin(18. * abs(ndv) + float3(0, 2.1, 4.2) + i * 6.);
        if (u.tag.z == 4) rgb *= .14 + .66 * rib;
        rgb *= 1. - .16 * rib;
        float shine = .32 + .92 * sq(fres);
        float heat = wake(x + .085 * i, u);
        rgb += heat * mix(B, C, x) * (.43 + wire * 2.6);
        if (K != 1 && K != 2 && K != 6) {
            float exposure = smoothstep(-.65, 1.48, dot(in.world, n)) * .82 + .18;
            float ao = smoothstep(.44, 1.95, anchor) * .85 + .15;
            rgb *= exposure * (.13 + .87 * ao);
        }
        rgb += wire * tint * (shine + .62 + chase * 3.2 + .65 * P);
        rgb += filament * (tint + .05) * (.39 + .75 * chase);
        rgb += chase * tint * (.065 + .12 * u.hit.y);
        rgb += sq(saturate(1. - 32. * abs(run - .5))) * tint * .45;
        if (K == 6 || K == 9) rgb += tint * pow(saturate(x), 5.) * (1.9 + P);
        if (K == 1) rgb *= .64;
    }
    rgb += cube(fres) * mix(A, tint, .64) * .42;
    float d = length(eye);
    float fog = K == 1 ? .047 : (K == 2 || K == 8 ? .029 : .044);
    float fade = exp2(-fog * d);
    if (K == 1) fade *= 1. - smoothstep(42., 65., d);
    return float4(mix(A * .042, rgb, fade), 1);
}

// A very wide projected mesh. Vertical scale and spatial frequencies are
// independent, so the waterline can open up into a valley of moving dunes.
vertex Surface terrain(uint id [[vertex_id]], F, N) {
    float2 g = float2(id % 513, id / 513) / float2(512., 256.);
    float d = .18 + g.y * (16. + g.y * 110.);
    float2 p = float2((g.x * 2 - 1) * (d * 2.35 + 3.) + O.x, d + O.z);
    float bank = smoothstep(.04, .77, abs(p.x) / (6. + .44 * d));
    float2 terrain = fb(noise, p * float2(.47, .38) + u.r.zw * 347.);
    float ripple = .013 * cos(p.x * 3.1 + T) * sin(p.y * 6.2 + T * .97) + .016 * sin(p.y * 2. + T);
    float height = ripple + .14 * (terrain.x - .5) + .043 * wake(d * .05, u);
    float plain = height;
    if (K == 2) {
        float scarp = pow(saturate(terrain.y), 2.65) * 1.46;
        height += bank * scarp * (.91 + .22 * d) * smoothstep(4., 24., d);
    }
    if (K == 10) {
        height += bank * (.7 + 3.46 * terrain.x) + .29 * sin(.8 * p.x + .38 * p.y + T) + .03 * P;
        height += .21 * cos(p.y * 1.6 + p.x * .72 + T) + .32 * sin(p.y * .35 + p.x * 1.3 + T * .4);
    }
    float3 pos = float3(p.x, height, p.y);
    return {proj(pos, u), pos, float3(terrain, bank), float3(p, plain), 0};
}
fragment float4 sea(Surface in [[stage_in]], F, N) {
    float3 view = normalize(in.world - O), n = normalize(cross(dfdx(in.world), dfdy(in.world)));
    float2 p = in.world.xz;
    float2 coord = p * float2(2.4, 7.3);
    float2 ripple =
        noise.sample(wrap, (coord + T) / 512.).xy + noise.sample(wrap, (coord * 3.1 - T) / 512.).xy - 1.;
    n *= sign(n.y);
    float bank = in.normal.z;
    n.xz += ripple * (.097 + .11 * bank);
    float3 r = reflect(view, normalize(n));
    float d = distance(O, in.world);
    float glint = length(r - u.sun.xyz);
    float l = exp2(-abs(r.y) * 6.5);
    float3 rgb = A * (.056 + .13 * l) + C * .075 * l;
    rgb += C * (2.14 * ridge(glint, .006) + .62 * ridge(glint, .055));
    rgb += B * .51 * ridge(glint - u.sun.w, .0021);
    float2 q = p * float2(.75, 1.55);
    float2 uvw = abs(fract(q + .5) - .5);
    float2 aa = fwidth(q) + .0001;
    float2 marks = (1. - smoothstep(.002, .003 + aa, uvw)) * saturate(.009 / aa);
    float line = max(marks.x, marks.y);
    if (K == 10) {
        float band = tri(in.world.y * 2.8 + T * .62);
        rgb = .17 * rgb + mix(A, B, ridge(band, .016)) * (.062 + .85 * line);
        rgb += C * ridge(band, .001) * (.015 + line * .58);
    } else {
        rgb += line * (.037 + .4 * bank) * mix(A, B, .52);
        rgb *= 1. - bank * .86;
    }
    if (K == 8) {
        float streak = abs(sin(p.x * 3.1));
        float lines = sin(p.x * .22 + p.y * .047) * .25 + .75;
        rgb = rgb * .31 +
              mix(B, C, lines) * (.32 * line + .54 * ridge(streak, .00048)) * smoothstep(.0, .56, abs(p.x));
        rgb += .14 * A * ridge(view.x, .014);
        rgb += mix(C, B, step(0., p.x)) * 1.18 * ridge(abs(p.x) - 2.5, .004);
    }
    float3 air = mix(C, A, .62) * (.35 + .42 * ridge(view.x - u.sun.x, .052));
    rgb = mix(rgb, air, smoothstep(12., 98., d));
    return float4(rgb, 1);
}

struct Flare {
    float4 pos [[position]];
    float2 uv;
    half3 col;
};
float3 flow(float x, float i, float angle, float v, float3 h, constant Frame& u) {
    float t = T * u.mod.w;
    float q = x * TAU;
    float r = 2. + .57 * sin(6. * x + t * .6 + angle);
    if (K == 12) {
        float3 vtx = glide(x, h.y, h.x < .5 ? -1. : 1., u);
        vtx.y += .018 + .056 * cos(q * 2. + angle + T * 1.8);
        return vtx;
    }
    if (K == 15) {
        float j = floor(h.x * 16.);
        float a = j * TAU / 16. + t * .42 + .59 * cos(q * 2. + t);
        float2 petal = float2(.7 + 1.06 * (1. - cos(q)) + .17 * v, (.36 + .19 * v) * sin(q * 2. + t * .53));
        float z = .47 * sin(a * 4. + T + v * .63) + .55 * cos(3 * q + t) + .38 * v;
        return float3(turn(petal, a), z);
    }
    if (K == 7) {
        float radius = .65 + 6.6 * x * x;
        float a = angle + (16. + 11. * u.s.y) * x + t * (1. + 3. * x) + .17 * sin(15. * x + v);
        float3 p = float3(radius * cos(a), .16 * sin(2. * a + t) + .06 * v, radius * sin(a));
        p.y += .31 * sin(a * 3. + t) * smoothstep(1.7, 6., radius);
        return p;
    }
    if (K == 10) {
        float z = x * 62.;
        float a = h.x < .5 ? -1. : 1.;
        float lateral = 2.7 + 2.6 * h.z + 1.85 * cos(.24 * z + t + v);
        return float3(lateral * a, .8 + .55 * v + .73 * sin(.3 * z + t + v), z + O.z);
    }
    float3 p;
    switch (M) {
    case 0:
        p = float3((1.68 + .98 * cos(3 * q + t + v)) * circle(q * 2 + v * .45), .86 * sin(3 * q + t + v));
        break;
    case 1:
        p = float3(1.86 * cos(3 * q + t) + .55 * v, 1.16 * sin(4 * q + t + v), 1.2 * sin(2 * q + v + t));
        break;
    case 2:
        p = float3(circle(angle * .35 + q * 2. + t * .84 + v * .54) * (.46 + 2.3 * x),
                   4. * (x - .5) + .57 * sin(angle + 4 * q));
        break;
    case 3:
        p = float3(circle(angle + sin(q + t) * .87) * 2.22 * sin(q * .5),
                   2.64 * cos(q * .5) + .63 * cos(4 * q + angle + t));
        break;
    case 4:
        p = float3(2.75 * cos(q + t * .28 + v * .9), 1.25 * sin(2. * q + v * 1.7 + t),
                   1.8 * cos(3 * q + t + v));
        break;
    default:
        p = float3(circle(angle + 3 * x + t) * r, 2.4 * sin(q + angle) + .43 * sin(angle * 7 + t));
        break;
    }
    p += .26 * sphere(h.y, h.x) * sin(q * 7. + t * .8 + h.z);
    p = flip(p, float2(.45 * t, .36 * cos(t + 1.7)));
    return p * (K == 4 ? 1.12 : 1.32);
}
vertex Flare threadV(uint id [[vertex_id]], uint inst [[instance_id]], F) {
    float3 h = rand3(inst ^ u.seed.y);
    float v = h.y * 2. - 1., x = (id >> 1) / 256., side = (id & 1) ? 1. : -1.;
    float angle = h.x * TAU;
    float3 p = flow(x, inst, angle, v, h, u), p2 = flow(x + .001, inst, angle, v, h, u);
    float4 a = proj(p, u), b = proj(p2, u);
    float2 axis = (a.xy * b.w - b.xy * a.w) * float2(u.res.z, 1);
    float2 tangent = normalize(axis + float2(1e-8, 0));
    float width = (.00046 + .00146 * sq(h.z)) * (K == 7 ? .54 : 1.);
    a.xy += side * float2(-tangent.y / u.res.z, tangent.x) * max(1.45 / u.res.y, width) * a.w;
    float head = fract(h.x + T * (.12 + .17 * h.z));
    float beam = pow(fract(x - head), 10.) + .27 * wake(x + v * .083, u);
    float br = (.036 + .79 * beam) * (.37 + .64 * h.z);
    float3 colour = mix(B, C, smoothstep(-.4, .4, v + .4 * sin(T * .77 + x * 5.)));
    if (K == 7) br *= .55 * (1. - x * x);
    if (K == 0) br *= .88;
    if (K == 12) br *= .55 + .36 * sin(13. * x - T);
    br *= smoothstep(0., .025, x) * smoothstep(0., .025, 1. - x);
    return {a, float2(x, side), half3(br * colour)};
}
fragment half4 silk(Flare in [[stage_in]]) {
    return half4(in.col * half(1. - abs(in.uv.y)), 1);
}

vertex Flare dust(uint id [[vertex_id]], uint inst [[instance_id]], F) {
    float2 q = corners[id];
    float3 h = rand3(inst ^ u.seed.x);
    float rnd4 = rnd(inst + u.seed.y);
    float3 col = mix(B, C, h.x);
    float twinkle = .63 + .37 * sin(T * (.87 + h.y * 1.4) + h.z * 152.);
    float size = 1. + 1.47 * sq(h.y) + 19. * pow(rnd4, 18.);
    float3 p;
    bool fly = K == 1 || K == 8 || K == 2 || K == 10 || K == 14;
    if (fly) {
        float z = fract(h.z - u.X.w * .013) * 76. - 2.;
        p = float3((h.x - .5) * 38., (h.y - .5) * (K == 1 ? 20. : 13.) + 1., z + O.z);
        p.xy += .12 * circle(T + inst);
    } else if (K == 7) {
        float r = .81 + 7. * sq(h.y), a = (inst % 4) * 1.570796 + T * .54 + 9. * h.y + h.x * .94;
        p = float3(circle(a) * r, (h.z - .5) * (.12 + .47 * h.y)).xzy;
        p.y += .22 * sin(a * 2. + T * u.mod.w);
        size *= .51;
        col = mix(C, B, saturate(h.y + .37 * h.z));
        twinkle *= .91;
    } else {
        float d = 1.7 + 13. * h.z;
        if (K == 4) d = 2.34 + 5.62 * h.z;
        p = sphere(h.x, h.y) * d;
        p = flip(p, float2(.064 * T, .05 * T));
        p += .33 * float3(cos(T + h.y * TAU), sin(.38 * T + inst), sin(h.x * 21 + T));
    }
    float4 v = proj(p, u);
    float z = max(.35, v.w);
    float blur = saturate(1. - z * .42);
    float radius = (.00066 * size + .009 * blur) * min(3., 7. / z);
    float bright = (.38 + .96 * rnd4) * twinkle * (1. - blur * .97);
    if (K == 5) bright *= .32;
    if (K == 4) bright *= .43;
    if (fly) bright *= smoothstep(0., 4., z);
    float2 delta = q;
    if (K == 1 || K == 14) {
        float2 n = normalize(v.xy + .00001);
        delta = q.x * n * (1. + .42 * size + blur * 14.) + q.y * float2(-n.y, n.x);
    }
    v.xy += delta * max(2.1 / u.res.y, radius) * float2(1. / u.res.z, 1) * v.w;
    return {v, q, half3((.17 + col) * bright)};
}
fragment half4 speck(Flare in [[stage_in]]) {
    half r = saturate(1.h - half(dot(in.uv, in.uv)));
    return half4(in.col * r * r, 1);
}
struct Hole {
    float4 rgb [[color(0)]];
    float z [[depth(any)]];
};
fragment Hole core(Quad in [[stage_in]], F) {
    float3 d = ray(in.uv, u);
    float3 centre = O - d * dot(O, d);
    float r = length(centre);
    float R = 1. + .073 * P;
    float a = atan2(dot(centre, u.Y.xyz), dot(centre, u.X.xyz));
    float edgeR = abs(r - R);
    if (r > R + .092) discard_fragment();
    float flare = 2. + 1.2 * sin(5. * a + T * 1.8) + .68 * sin(a * 12. + T);
    float3 col = (C + .047) * ridge(edgeR, .00011) * flare * 1.92 + B * ridge(edgeR, .0011);
    float z = max(.3, -dot(O, d) - sqrt(max(.0, R * R - r * r)));
    return {float4(col, 1), 1.00015 - .042 / z};
}

fragment half4 down(Quad in [[stage_in]], texture2d<half> src [[texture(0)]]) {
    float2 s = 1.1 / float2(src.get_width(), src.get_height());
    float2 p = in.uv;
    half3 a = src.sample(edge, p + s).rgb + src.sample(edge, p - s).rgb;
    s.x *= -1.;
    a += src.sample(edge, p + s).rgb + src.sample(edge, p - s).rgb;
    a += src.sample(edge, p).rgb * 2.h;
    return half4(min(a * (1.h / 6.h), half3(11.)), 1);
}
// Both worlds are still moving under the transition. A travelling wavefront
// exchanges sectors of the two projections and refracts their borders.
half3 splice(float2 xy, constant Frame& u, texture2d<half> next, texture2d<half> prev) {
    float2 q = xy * float2(u.res.z, 1);
    float r = length(q), a = atan2(q.y, q.x);
    float f = saturate(u.t.y / 1.6);
    float ticket = smoothstep(.0, 1., f);
    float bend = 4. * f * (1. - f), blade;
    switch (u.seed.x % 5) {
    case 0:
        blade = .66 * r + .1 * sin(6. * a + 7. * r - 5. * f);
        break;
    case 1:
        blade = .5 + xy.x * .74 + .12 * sin(14. * xy.y + 5. * f + sin(25. * xy.y));
        break;
    case 2:
        blade = .48 + .22 * cos(4 * a + 5. * r - 3. * f) + .17 * sin(8. * r + 6. * f);
        break;
    case 3:
        blade = .92 - .69 * r + .095 * cos(10. * a + 8. * f);
        break;
    default:
        blade = .5 + xy.y * .69 + .13 * tri(xy.x * 17. + 3. * f) - .09 * cos(7. * r - 5. * f);
    }
    float d = blade - (ticket * 1.54 - .25);
    float flare = ridge(d, .0031) * bend;
    float ratio = 1. - .53 * flare;
    float spin = flare * (u.r.z - .5) * .81;
    float2 cut = turn(xy, spin) * ratio;
    half3 p = prev.sample(edge, .5 + cut * (1. - .33 * ticket)).rgb;
    half3 n = next.sample(edge, .5 + cut * (.72 + .28 * ticket)).rgb;
    half3 mixin = mix(n, p, half(smoothstep(-.095, .095, d)));
    return mixin + half3(mix(B, C, .5 + .49 * sin(r * 4. + a * 2.))) *
                       half(bend * (ridge(d, .000046) * 1.8 + .28 * flare));
}

fragment half4 halation(Quad in [[stage_in]], texture2d<half> b0 [[texture(0)]],
                        texture2d<half> b1 [[texture(1)]], texture2d<half> b2 [[texture(2)]],
                        texture2d<half> b3 [[texture(3)]], texture2d<half> b4 [[texture(4)]]) {
    float2 uv = in.uv;
    half3 glow = b0.sample(edge, uv).rgb * .18h + b1.sample(edge, uv).rgb * .13h +
                 b2.sample(edge, uv).rgb * .154h + b3.sample(edge, uv).rgb * .21h +
                 b4.sample(edge, uv).rgb * .31h;
    return half4(glow, 1);
}
fragment half4 finish(Quad in [[stage_in]], F, texture2d<half> src [[texture(0)]],
                      texture2d<half> halo [[texture(1)]], texture2d<half> prev [[texture(2)]]) {
    float2 q = in.uv - .5;
    float edgeR = dot(q, q);
    float gate = u.hit.z + u.hit.w;
    float envelope = gate * gate;
    float2 uv = in.uv;
    if (gate > 0.) {
        float sign = u.hit.z > 0. ? 1. : -1.;
        uv = .5 + turn(q, sign * .15 * envelope * edgeR) * (1. - envelope * (.29 + edgeR * .64));
    }
    if (u.c.w < .24 && K != 5 && K != 7) {
        float gate = smoothstep(.09, .38, u.t.z) * (1. - smoothstep(.66, .95, u.t.z));
        float2 bd = pane(uv, u);
        float a = atan2(bd.y, bd.x), l = length(bd);
        float arc = TAU / (3. + floor(u.s.y * 7.));
        float spin = T * u.mod.w * .31 + .38 * sin(u.t.x * .81);
        float angle = abs(fract((a + spin) / arc + .5) - .5) * arc;
        float2 mirror = l * circle(angle + spin) * .72;
        mirror = 1. - abs(fract(mirror * float2(.25 / u.res.z, .25) + .25) * 2. - 1.);
        uv = mix(uv, mirror, gate);
    }
    float2 shift = q * ((.00065 + .00057 * P + .00048 * u.hit.x) * edgeR * 3. + envelope * .046);
    half3 base;
    half3 light = halo.sample(edge, uv).rgb;
    if (u.hit.z > 0.) {
        base = splice(uv - .5, u, src, prev);
        light *= half(1. - u.hit.z * .77);
    } else {
        base = src.sample(edge, uv).rgb;
        base.r = src.sample(edge, uv + shift).r;
        base.b = src.sample(edge, uv - shift).b;
    }
    if (K == 7) {
        float2 offset =
            float2(dot(-O, u.X.xyz) / u.res.z, -dot(-O, u.Y.xyz)) * u.eye.w / dot(-O, u.Z.xyz) * .5;
        float coreRadius = length((q - offset) * float2(u.res.z, 1.)) * 2. * length(O) / u.eye.w;
        light *= half(.015 + .98 * smoothstep(.75, 1.49, coreRadius));
        base *= half(.008 + .99 * smoothstep(.69, .985, coreRadius));
    }
    half3 col = base + light * half(.35 + .073 * u.hit.y + .56 * envelope);
    col *= half((1.06 - min(.69, edgeR * 1.41)) * (.79 + .065 * P + .041 * u.hit.x));
    if (gate > 0.)
        col += half3((B + C + .6) * float3(.84, .9, 1.) * cube(envelope) *
                     (.042 + .28 * exp2(-abs(q.y) * 15.)));
    if (K == 3 || K == 4 || K == 6 || K == 9 || K == 14 || K == 15) col *= .74h;
    if (K == 7) col *= .52h;
    col = clamp(col - .004h, 0.h, 24.h);
    col = saturate((col * (2.44h * col + .063h)) / (col * (2.36h * col + .65h) + .23h));
    col = sqrt(col);
    float grain =
        fract(52.982 * .999 * fract(dot(in.pos.xy + u.res.ww, float2(.06711056, .00583715)))) - .5;
    return half4(col + half(grain * .011), 1);
}
