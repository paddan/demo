// CHRYSALIS | native macOS host: C -> Cocoa / Metal / AudioQueue through the runtime ABI.
// One executable: procedural score, textures text atlas, compressed Metal source, post pipeline.
#include <objc/runtime.h>
#include <objc/message.h>
#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>
#ifdef DEV
#include <ImageIO/ImageIO.h>
#endif
#include <AudioToolbox/AudioToolbox.h>
#include <mach/mach_time.h>
#include <zlib.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "show.h"
#include "synth.h"
#include "gpu.h"

extern id MTLCreateSystemDefaultDevice(void);
typedef unsigned long UL;
#define CL(x) ((id)objc_getClass(x))
#define EXP(...) __VA_ARGS__
// O0: zero-argument ObjC message. O: message with argument types T and argument values A (both parenthesised lists).
#define O0(R, o, nm) ((R (*)(id, SEL))objc_msgSend)(o, sel_registerName(nm))
#define O(R, T, o, nm, A) ((R (*)(id, SEL, EXP T))objc_msgSend)(o, sel_registerName(nm), EXP A)
#define GET(o, name) O0(id, o, name)
#define V0(o, name) O0(void, o, name)
#define VI(o, name, a) O(void, (id), o, name, ((id)(a)))
#define VU(o, name, a) O(void, (UL), o, name, ((UL)(a)))
#define VL(o, name, a) O(void, (long), o, name, ((long)(a)))
#define VD(o, name, a) O(void, (double), o, name, ((double)(a)))
#define VB(o, name, a) O(void, (BOOL), o, name, ((BOOL)(a)))
#define NS(x) O(id, (const char *), CL("NSString"), "stringWithUTF8String:", ((x)))

static id ns(const char *s) { return NS(s); }
static const char *cstr(id s) { return s ? O0(const char *, s, "UTF8String") : "?"; }
static id idx0(id arr) { return O(id, (UL), arr, "objectAtIndexedSubscript:", (0UL)); }
static id newobj(const char *cls) { return O0(id, O0(id, CL(cls), "alloc"), "init"); }
static double now_s(void) {
    static mach_timebase_info_data_t tb;
    if (!tb.denom) mach_timebase_info(&tb);
    return (double)mach_absolute_time() * 1e-9 * (double)tb.numer / (double)tb.denom;
}
static float sstep(float a, float b, float x) { float t = (x - a) / (b - a); t = t < 0.f ? 0.f : t > 1.f ? 1.f : t; return t * t * (3.f - 2.f * t); }

// ---------------------------------------------------------------------------
//  Typography: one grayscale atlas rendered once by CoreText, no external assets.
// ---------------------------------------------------------------------------
#define ATW 4096
#define ROWH 96
#define ROWPAD 128

enum {
    R_TITLE, R_SUB, R_TAG,
    R_BOOT1, R_BOOT2, R_READY, R_LOAD, R_SEARCH, R_LOADING, R_FOUND, R_RUN,
    R_BIGTITLE, R_BOOTSUB,
    R_AGE1, R_AGE2, R_AGE3, R_AGE4, R_AGE5, R_AGE6,
    R_SCROLL,
    R_REBOOT1, R_REBOOT2, R_REBOOT3, R_REBOOT4,
    R_CRED1, R_CRED2, R_VECSUB, R_END, NROWS
};

typedef struct { const char *s, *font; float size, kern; } TxtDef;
static const TxtDef TXT[NROWS] = {
    [R_TITLE]   = { "CHRYSALIS", "AvenirNext-Heavy", 78.f, 24.f },
    [R_SUB]     = { "THE DEMO THAT EVOLVES", "AvenirNext-Medium", 42.f, 16.f },
    [R_TAG]     = { "A DREAM IN FOUR DIMENSIONS", "AvenirNext-DemiBold", 36.f, 12.f },
    [R_BOOT1]   = { "**** CHRYSALIS 64K  //  DREAMSOFT 1984 ****", "Menlo-Bold", 56.f, 1.f },
    [R_BOOT2]   = { "38911 BASIC BYTES FREE", "Menlo-Bold", 56.f, 1.f },
    [R_READY]   = { "READY.", "Menlo-Bold", 56.f, 1.f },
    [R_LOAD]    = { "LOAD \"CHRYSALIS\",8,1", "Menlo-Bold", 56.f, 1.f },
    [R_SEARCH]  = { "SEARCHING FOR CHRYSALIS", "Menlo-Bold", 56.f, 1.f },
    [R_LOADING] = { "LOADING", "Menlo-Bold", 56.f, 1.f },
    [R_FOUND]   = { "FOUND: A DEMO IN FOUR DIMENSIONS", "Menlo-Bold", 56.f, 1.f },
    [R_RUN]     = { "RUN", "Menlo-Bold", 56.f, 1.f },
    [R_BIGTITLE]= { "CHRYSALIS", "Menlo-Bold", 82.f, 8.f },
    [R_BOOTSUB] = { "1984 :: EVOLUTION IN PROGRESS", "Menlo-Bold", 50.f, 1.f },
    [R_AGE1]    = { "AGE I  //  8-BIT DREAM", "Menlo-Bold", 44.f, 2.f },
    [R_AGE2]    = { "AGE II  //  VECTOR DREAM", "Menlo-Bold", 44.f, 2.f },
    [R_AGE3]    = { "AGE III  //  AWAKENING", "Menlo-Bold", 44.f, 2.f },
    [R_AGE4]    = { "AGE IV  //  HYPERBLOOM", "Menlo-Bold", 44.f, 2.f },
    [R_AGE5]    = { "AGE V  //  SKYWAY", "Menlo-Bold", 44.f, 2.f },
    [R_AGE6]    = { "AGE VI  //  APOTHEOSIS", "Menlo-Bold", 44.f, 2.f },
    [R_SCROLL]  = { "*** CHRYSALIS *** THE DEMO THAT EVOLVES *** FROM 8 BITS TO INFINITY *** KEEP YOUR EYES OPEN ***", "Menlo-Bold", 52.f, 2.f },
    [R_REBOOT1] = { "THE DREAM HAS EVOLVED.", "Menlo-Bold", 56.f, 1.f },
    [R_REBOOT2] = { "THANK YOU FOR WATCHING", "Menlo-Bold", 56.f, 1.f },
    [R_REBOOT3] = { "1984  ->  FOREVER", "Menlo-Bold", 56.f, 1.f },
    [R_REBOOT4] = { "PRESS RESET TO DREAM AGAIN", "Menlo-Bold", 56.f, 1.f },
    [R_CRED1]   = { "CODE / GRAPHICS / MUSIC : GENERATED LIVE IN C + METAL", "Menlo-Bold", 42.f, 0.4f },
    [R_CRED2]   = { "NO TEXTURES  /  NO SAMPLES  /  NO ASSETS  /  ONE BINARY", "Menlo-Bold", 42.f, 0.4f },
    [R_VECSUB]  = { "WIREFRAME DREAMS IN A NEON UNIVERSE", "Menlo-Bold", 42.f, 2.f },
    [R_END]     = { "END OF TRANSMISSION", "Menlo-Bold", 54.f, 3.f },
};
static float ROWW[NROWS];
static id textTex;

enum { P_SCENE = 0, P_TRAIL, P_SHRINK, P_GROW, P_FILM, P_OCC, P_SPARK, NPIPE };
static const char *PNAME[NPIPE] = { "scene", "trail", "shrink", "grow", "film", "occ_fs", "spark_fs" };
static const char *PVERT[NPIPE] = { "vs", "vs", "vs", "vs", "vs", "spark_vs", "spark_vs" };
static const int PFMT[NPIPE] = { 115, 115, 115, 115, 80, 115, 115 };

static id dev, queue, lib, PSO[NPIPE];
static int SW, SH, histIdx, histValid, histLastId;
static id sceneTex, trailTex[2], bdn[7], bup[7];
static float RSCALE[] = { 0.35f, 0.42f, 0.50f, 0.60f, 0.72f, 0.85f, 1.0f };
#define NRSCALE 7

static id newtex(int fmt, int w, int h, int mips, int usage, int storage) {
    if (w < 1) w = 1; if (h < 1) h = 1;
    id d = O(id, (UL, UL, UL, BOOL), CL("MTLTextureDescriptor"), "texture2DDescriptorWithPixelFormat:width:height:mipmapped:", (fmt, (UL)w, (UL)h, (BOOL)mips));
    VU(d, "setUsage:", usage); VU(d, "setStorageMode:", storage);
    return O(id, (id), dev, "newTextureWithDescriptor:", (d));
}
static void rel(id o) { if (o) V0(o, "release"); }

static void make_text(int verbose) {
    size_t H = (size_t)ROWPAD * NROWS;
    unsigned char *buf = calloc((size_t)ATW * H, 1);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(buf, ATW, H, 8, ATW, cs, kCGImageAlphaNone);
    CGContextSetGrayFillColor(ctx, 1.0, 1.0);
    for (int r = 0; r < NROWS; r++) {
        CFStringRef fn = CFStringCreateWithCString(NULL, TXT[r].font, kCFStringEncodingUTF8);
        CTFontRef font = CTFontCreateWithName(fn, TXT[r].size, NULL);
        float kern = TXT[r].kern;
        CFNumberRef kn = CFNumberCreate(NULL, kCFNumberFloatType, &kern);
        const void *keys[] = { kCTFontAttributeName, kCTForegroundColorFromContextAttributeName, kCTKernAttributeName };
        const void *vals[] = { font, kCFBooleanTrue, kn };
        CFDictionaryRef attr = CFDictionaryCreate(NULL, keys, vals, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFStringRef str = CFStringCreateWithCString(NULL, TXT[r].s, kCFStringEncodingUTF8);
        CFAttributedStringRef as = CFAttributedStringCreate(NULL, str, attr);
        CTLineRef line = CTLineCreateWithAttributedString(as);
        double w = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
        ROWW[r] = (float)fmin(w, ATW - 64);
        if (verbose) fprintf(stderr, "text row %2d: %6.1f px  %s\n", r, w, TXT[r].s);
        if (w > ATW - 64) fprintf(stderr, "WARNING: text row %d too wide (%.0f)\n", r, w);
        double yy = (double)(NROWS - 1 - r) * ROWPAD + (ROWPAD - ROWH) * 0.5 + (ROWH - CTFontGetCapHeight(font)) * 0.5;
        CGContextSetTextPosition(ctx, (ATW - w) * 0.5, yy);
        CTLineDraw(line, ctx);
        CFRelease(line); CFRelease(as); CFRelease(str); CFRelease(attr); CFRelease(kn); CFRelease(font); CFRelease(fn);
    }
    CGContextRelease(ctx); CGColorSpaceRelease(cs);
    if (getenv("CHRYSALIS_ATLAS")) {
        FILE *af = fopen(getenv("CHRYSALIS_ATLAS"), "wb");
        if (af) { fprintf(af, "P5\n%d %d\n255\n", ATW, (int)H); fwrite(buf, 1, (size_t)ATW * H, af); fclose(af); }
    }
    textTex = newtex(10, ATW, (int)H, 1, 1, 0); // R8Unorm, shaderRead, shared (128 px row pitch = 16 px guard bands)
    typedef struct { UL x, y, z, w, h, d; } Region;
    Region rg = { 0, 0, 0, ATW, H, 1 };
    O(void, (Region, UL, const void *, UL), textTex, "replaceRegion:mipmapLevel:withBytes:bytesPerRow:", (rg, 0, buf, (UL)ATW));
    id cb = GET(queue, "commandBuffer");
    id bl = GET(cb, "blitCommandEncoder");
    VI(bl, "generateMipmapsForTexture:", textTex);
    V0(bl, "endEncoding"); V0(cb, "commit"); V0(cb, "waitUntilCompleted");
    free(buf);
}

static int gfx_init(int verbose) {
    dev = MTLCreateSystemDefaultDevice();
    if (!dev) { fprintf(stderr, "CHRYSALIS: no Metal device\n"); return 0; }
    queue = GET(dev, "newCommandQueue");
    histLastId = -1;
    static unsigned char src[262144];
    uLongf len = sizeof(src) - 1;
    int zr = uncompress(src, &len, gpu_z, (uLong)GPU_ZLEN);
    if (zr != Z_OK) { fprintf(stderr, "CHRYSALIS: shader uncompress failed (%d)\n", zr); return 0; }
    src[len] = 0;
    id opt = newobj("MTLCompileOptions");
    VB(opt, "setFastMathEnabled:", YES);
    id err = nil;
    double t0 = now_s();
    lib = O(id, (id, id, id *), dev, "newLibraryWithSource:options:error:", (ns((const char *)src), opt, &err));
    if (!lib) { fprintf(stderr, "CHRYSALIS: Metal compile error:\n%s\n", err ? cstr(GET(err, "localizedDescription")) : "unknown"); return 0; }
    if (verbose) fprintf(stderr, "shader compile: %.0f ms (%lu bytes source)\n", (now_s() - t0) * 1e3, (unsigned long)len);
    for (int i = 0; i < NPIPE; i++) {
        id vf = O(id, (id), lib, "newFunctionWithName:", (ns(PVERT[i])));
        id ff = O(id, (id), lib, "newFunctionWithName:", (ns(PNAME[i])));
        id pd = newobj("MTLRenderPipelineDescriptor");
        VI(pd, "setVertexFunction:", vf); VI(pd, "setFragmentFunction:", ff);
        id ca = idx0(GET(pd, "colorAttachments"));
        VU(ca, "setPixelFormat:", PFMT[i]);
        if (i == P_SPARK) {
            VB(ca, "setBlendingEnabled:", YES);
            VU(ca, "setSourceRGBBlendFactor:", 1); VU(ca, "setDestinationRGBBlendFactor:", 1);
            VU(ca, "setSourceAlphaBlendFactor:", 1); VU(ca, "setDestinationAlphaBlendFactor:", 1);
        } else if (i == P_OCC) {
            VB(ca, "setBlendingEnabled:", YES);
            VU(ca, "setSourceRGBBlendFactor:", 4); VU(ca, "setDestinationRGBBlendFactor:", 5);
            VU(ca, "setSourceAlphaBlendFactor:", 0); VU(ca, "setDestinationAlphaBlendFactor:", 1);
        }
        err = nil;
        PSO[i] = O(id, (id, id *), dev, "newRenderPipelineStateWithDescriptor:error:", (pd, &err));
        if (!PSO[i]) { fprintf(stderr, "CHRYSALIS: pipeline %s failed: %s\n", PNAME[i], err ? cstr(GET(err, "localizedDescription")) : "?"); return 0; }
        rel(vf); rel(ff); rel(pd);
    }
    rel(lib);
    make_text(verbose);
    return 1;
}

// ---------------------------------------------------------------------------
//  Timeline -> uniform -> text layers -> look ("era") parameters
// ---------------------------------------------------------------------------
static const float COL_ICE[3] = { 0.72f, 0.93f, 1.0f };
static const float COL_WHITE[3] = { 1.0f, 1.0f, 0.96f };
static const float COL_GOLD[3] = { 1.0f, 0.84f, 0.46f };
static const float COL_PINK[3] = { 1.0f, 0.42f, 0.66f };
static const float COL_CYAN[3] = { 0.36f, 0.93f, 1.0f };
static const float COL_VIOLET[3] = { 0.68f, 0.55f, 1.0f };
static const float COL_HOT[3] = { 1.0f, 0.60f, 0.36f };

static float *layer_new(Uniform *u, int *n, int row, float cy, float dispH, float alpha, int style, const float a[3], const float b[3], float glow) {
    if (*n >= NLAYERS || alpha <= 0.001f) return NULL;
    int k = (*n)++;
    float *L = &u->T[k][0];
    memset(L, 0, 20 * sizeof(float));
    float aspect = u->H0[2];
    float hh = dispH * 0.5f;
    float hw = hh * (ROWW[row] / (float)ROWH) / aspect;
    L[0] = (float)row; L[1] = 0.5f; L[2] = cy; L[3] = hw;
    L[4] = hh; L[5] = ROWW[row] / (float)ATW; L[6] = alpha; L[7] = 1.0f;
    L[8] = 0.f; L[9] = 0.f; L[10] = 0.f; L[11] = (float)style;
    L[12] = a[0]; L[13] = a[1]; L[14] = a[2]; L[15] = 0.f;
    L[16] = b[0]; L[17] = b[1]; L[18] = b[2]; L[19] = glow;
    return L;
}
static float *layer_center(Uniform *u, int *n, int row, float cx, float cy, float dispH, float alpha, int style, const float a[3], const float b[3], float glow) {
    float *L = layer_new(u, n, row, cy, dispH, alpha, style, a, b, glow);
    if (L) L[1] = cx;
    return L;
}
static float *layer_left(Uniform *u, int *n, int row, float left, float cy, float dispH, float alpha, int style, const float a[3], const float b[3], float glow) {
    float *L = layer_new(u, n, row, cy, dispH, alpha, style, a, b, glow);
    if (L) L[1] = left + L[3];
    return L;
}
static void L_reveal(float *L, float r) { if (L) L[7] = r < 0.f ? 0.f : r > 1.f ? 1.f : r; }
static void L_wave(float *L, float amp, float freq, float phase) { if (L) { L[8] = amp; L[9] = freq; L[10] = phase; } }
static void L_flags(float *L, float f) { if (L) L[15] = f; }
static void L_glow(float *L, float g) { if (L) L[19] = g; }

static float cut_flash(float beat) {
    static const float cuts[7] = { 16.f, 48.f, 80.f, 120.f, 168.f, 200.f, 232.f };
    static const float amps[7] = { 0.70f, 0.72f, 0.92f, 1.00f, 0.95f, 1.00f, 0.95f };
    float f = 0.f;
    for (int i = 0; i < 7; i++) {
        float d = beat - cuts[i];
        if (d >= 0.f && d < 2.0f) f += amps[i] * expf(-d * 4.4f);
    }
    return f;
}

static void build_frame(Uniform *u, const SceneTime *s, float beat, int W, int H) {
    memset(u, 0, sizeof *u);
    float aspect = (float)W / (float)H;
    float kick = kick_env_at(beat), en = energy_at(beat);
    float lb = s->local, dur = s->dur, pr = s->progress, ls = s->localSec;
    float tm = beat * (float)BEAT_SEC;
    u->H0[0] = (float)W; u->H0[1] = (float)H; u->H0[2] = aspect; u->H0[3] = tm;
    u->H1[0] = beat; u->H1[1] = lb; u->H1[2] = dur; u->H1[3] = ls;
    float bassOn = (s->id == SC_BOOT || s->id == SC_REBOOT) ? 0.f : 1.f;
    if (s->id == SC_AWAKEN && beat >= 112.f && beat < 120.f) bassOn = 0.45f;
    u->H2[0] = kick; u->H2[1] = bassOn; u->H2[2] = en; u->H2[3] = pr;
    u->H5[0] = 1.f; u->H5[1] = 1.f; u->H5[2] = (float)s->id; u->H5[3] = 0.f;
    u->H6[0] = 1.f; u->H6[1] = 0.f; u->H6[2] = 0.f; u->H6[3] = 1.f;
    int nl = 0, particles = 0;

    // default look
    float gridH = 0.f, quant = 0.f, crt = 0.f, scan = 0.f, bloom = 1.f, ca = 0.f, grain = 0.018f, flash = cut_flash(beat), collapse = 1.f, fade = 1.f, lineGlow = 0.f;
    float trailDecay = 0.f, trailZoom = 1.f, trailSpin = 0.f, bright = 1.f;

    switch (s->id) {
    case SC_BOOT: {
        gridH = 270.f; quant = 5.f; crt = 0.30f; scan = 0.45f; bloom = 0.50f; grain = 0.012f;
        flash = 0.f;
        collapse = sstep(0.04f, 0.85f, lb);
        lineGlow = 1.f;
        float fl = 1.f - sstep(8.6f, 9.2f, lb);
        if (fl > 0.002f) {
            struct { int row, r0, r1; float cy, c0, c1; const float *col; } ln[] = {
                { R_BOOT1, 6, 14, 0.075f, 0.6f, 1.4f, COL_GOLD },
                { R_BOOT2, 16, 22, 0.158f, 1.6f, 2.2f, COL_ICE },
                { R_READY, 24, 28, 0.241f, 2.4f, 2.8f, COL_WHITE },
                { R_LOAD, 31, 38, 0.324f, 3.1f, 3.8f, COL_ICE },
                { R_SEARCH, 42, 48, 0.432f, 4.2f, 4.8f, COL_CYAN },
                { R_LOADING, 52, 57, 0.545f, 5.2f, 5.7f, COL_GOLD },
                { R_FOUND, 68, 75, 0.705f, 6.8f, 7.5f, COL_GOLD },
                { R_RUN, 78, 82, 0.815f, 7.8f, 8.2f, COL_WHITE },
            };
            for (int i = 0; i < 8; i++) {
                float rev = (lb - ln[i].c0) / (ln[i].c1 - ln[i].c0);
                if (rev <= 0.f) continue;
                float *L = layer_left(u, &nl, ln[i].row, 0.075f, ln[i].cy, 0.079f, fl, 0, ln[i].col, ln[i].col, 0.f);
                L_reveal(L, rev); if (ln[i].r0 == 31 || ln[i].r0 == 78) L_flags(L, 1.f);
            }
        }
        if (lb > 8.65f) {
            float a = sstep(8.65f, 9.25f, lb);
            float *T = layer_center(u, &nl, R_BIGTITLE, 0.5f, 0.475f, 0.185f, a, 3, COL_GOLD, COL_PINK, 0.f);
            L_reveal(T, (lb - 8.65f) / 1.0f);
            L_wave(T, 0.065f + 0.05f * kick, 4.6f, lb * 1.55f);
            float *S = layer_center(u, &nl, R_BOOTSUB, 0.5f, 0.700f, 0.084f, sstep(9.4f, 10.2f, lb) * (1.f - sstep(15.2f, 15.8f, lb)), 1, COL_GOLD, COL_PINK, 0.f);
            L_wave(S, 0.08f, 5.2f, lb * 1.25f); L_reveal(S, (lb - 9.4f) / 0.7f);
        }
        flash += 0.25f * sstep(14.5f, 16.f, lb);
        break;
    }
    case SC_RASTER: {
        gridH = 270.f; quant = 5.f; crt = 0.28f; scan = 0.42f; bloom = 0.55f; grain = 0.012f; bright = 1.05f;
        float *A = layer_left(u, &nl, R_AGE1, 0.030f, 0.058f, 0.058f, sstep(0.8f, 1.8f, lb) * (1.f - sstep(31.0f, 31.8f, lb)), 0, COL_ICE, COL_ICE, 0.f);
        L_reveal(A, (lb - 0.8f) / 0.8f);
        float ta = sstep(0.25f, 1.0f, lb) * (1.f - sstep(10.2f, 12.2f, lb));
        float *T = layer_center(u, &nl, R_BIGTITLE, 0.5f, 0.160f, 0.150f, ta, 3, COL_GOLD, COL_PINK, 0.f);
        L_reveal(T, (lb - 0.25f) / 0.9f); L_wave(T, 0.085f + 0.045f * kick, 5.0f, lb * 2.2f);
        float sa = sstep(1.5f, 2.4f, lb) * (1.f - sstep(9.0f, 11.0f, lb));
        float *S = layer_center(u, &nl, R_BOOTSUB, 0.5f, 0.742f, 0.058f, sa, 1, COL_GOLD, COL_HOT, 0.f);
        L_wave(S, 0.07f, 5.5f, lb * 1.8f); L_reveal(S, (lb - 1.5f) / 0.6f);
        // sine scroller
        {
            float dispH = 0.108f, hh = dispH * 0.5f;
            float hw = hh * (ROWW[R_SCROLL] / (float)ROWH) / aspect;
            float span = 1.f + 2.f * hw + 0.25f;
            float speed = span / (dur * (float)BEAT_SEC * 0.86f);
            float off = 1.1f * hw;
            float pos = fmodf(off + ls * speed, span);
            float cx = 1.f + hw - pos;
            float *C = layer_center(u, &nl, R_SCROLL, cx, 0.892f, dispH, sstep(0.4f, 1.4f, lb), 1, COL_GOLD, COL_HOT, 0.f);
            L_wave(C, 0.42f, 12.0f, lb * 1.15f);
        }
        flash += 0.75f * sstep(dur - 1.8f, dur, lb);
        break;
    }
    case SC_VECTOR: {
        gridH = 540.f; quant = 7.f; crt = 0.14f; scan = 0.28f; bloom = 0.68f; ca = 0.12f; grain = 0.014f; bright = 1.04f;
        float ba = sstep(0.5f, 1.4f, lb) * (1.f - sstep(11.0f, 13.5f, lb));
        float *T = layer_center(u, &nl, R_AGE2, 0.5f, 0.125f, 0.080f, ba, 1, COL_ICE, COL_CYAN, 0.25f);
        L_reveal(T, (lb - 0.5f) / 0.8f); L_wave(T, 0.05f + 0.03f * kick, 5.0f, lb * 1.6f);
        float *A = layer_left(u, &nl, R_AGE2, 0.030f, 0.058f, 0.056f, sstep(13.0f, 15.0f, lb) * 0.96f, 0, COL_ICE, COL_CYAN, 0.20f);
        L_reveal(A, (lb - 13.0f) / 1.0f);
        float *S = layer_center(u, &nl, R_VECSUB, 0.5f, 0.918f, 0.055f, sstep(2.0f, 3.0f, lb) * (1.f - sstep(29.0f, 31.0f, lb)), 0, COL_ICE, COL_VIOLET, 0.20f);
        L_wave(S, 0.06f, 6.0f, lb * 1.1f);
        flash += 0.70f * sstep(dur - 1.7f, dur, lb);
        break;
    }
    case SC_AWAKEN: {
        float e = sstep(0.f, 8.f, lb);
        gridH = (e >= 0.9995f) ? 0.f : 540.f / (1.f + e * 0.75f);
        float qv = 7.f - 6.f * sstep(0.30f, 0.92f, e);
        quant = (qv < 1.6f) ? 0.f : qv;
        crt = 0.14f * (1.f - e); scan = 0.28f * (1.f - e);
        bloom = 0.62f + 0.28f * e; ca = 0.18f + 0.55f * e; grain = 0.014f + 0.005f * e;
        flash += 1.0f * sstep(dur - 3.6f, dur - 0.1f, lb) * sstep(dur - 3.6f, dur - 0.1f, lb);
        layer_left(u, &nl, R_AGE3, 0.032f, 0.058f, 0.056f, sstep(6.5f, 9.0f, lb) * 0.94f * (1.f - sstep(37.f, 39.f, lb)), 0, COL_ICE, COL_CYAN, 0.30f);
        float *S = layer_center(u, &nl, R_SUB, 0.5f, 0.928f, 0.043f, sstep(12.f, 15.f, lb) * (1.f - sstep(31.f, 35.f, lb)) * 0.92f, 0, COL_ICE, COL_VIOLET, 0.22f);
        L_wave(S, 0.0f, 0.f, 0.f);
        break;
    }
    case SC_BLOOM: {
        bloom = 0.75f; ca = 0.72f; grain = 0.020f; trailDecay = 0.46f; trailZoom = 0.9940f; trailSpin = 0.0010f;
        float p = sstep(dur - 3.6f, dur - 0.1f, lb);
        flash += 1.05f * p * p;
        layer_left(u, &nl, R_AGE4, 0.032f, 0.058f, 0.056f, sstep(1.f, 3.f, lb) * 0.94f * (1.f - sstep(45.f, 47.f, lb)), 0, COL_ICE, COL_CYAN, 0.32f);
        layer_center(u, &nl, R_SUB, 0.5f, 0.935f, 0.041f, sstep(14.f, 18.f, lb) * (1.f - sstep(34.f, 38.f, lb)) * 0.9f, 0, COL_ICE, COL_VIOLET, 0.28f);
        break;
    }
    case SC_SKYWAY: {
        bloom = 0.72f; ca = 0.60f; grain = 0.019f; trailDecay = 0.46f; trailZoom = 0.9960f; trailSpin = -0.0007f;
        float p = sstep(dur - 3.2f, dur - 0.1f, lb);
        flash += 0.95f * p * p;
        layer_left(u, &nl, R_AGE5, 0.032f, 0.058f, 0.056f, sstep(0.8f, 2.2f, lb) * 0.94f * (1.f - sstep(29.f, 31.f, lb)), 0, COL_ICE, COL_CYAN, 0.32f);
        layer_center(u, &nl, R_SUB, 0.5f, 0.935f, 0.041f, sstep(4.f, 7.f, lb) * (1.f - sstep(24.f, 28.f, lb)) * 0.88f, 0, COL_GOLD, COL_ICE, 0.25f);
        // particles: fly ahead into the sun
        float k = sstep(0.f, 1.f, pr);
        u->S[0][0] = 0.f; u->S[0][1] = 1.f; u->S[0][2] = 0.43f + 0.09f * k; u->S[0][3] = 0.10f * sinf(tm * 0.65f);
        u->S[1][0] = 0.03f * sinf(tm * 0.5f); u->S[1][1] = 0.24f + 0.025f * sinf(tm * 0.9f); u->S[1][2] = 7.0f; u->S[1][3] = 0.f;
        u->S[2][0] = aspect; u->S[2][1] = 0.35f * p; u->S[2][2] = 1.0f; u->S[2][3] = 0.f;
        u->S[3][0] = 190000.f; u->S[3][1] = 36000.f; u->S[3][2] = 0.f; u->S[3][3] = 0.f;
        particles = 226000;
        break;
    }
    case SC_APOTHEOSIS: {
        float de = sstep(0.f, 1.f, (lb - 27.3f) / 4.7f);
        if (lb >= 27.3f) {
            gridH = de > 0.02f ? 1080.f / (1.f + 3.f * de) : 0.f;
            quant = de > 0.42f ? 5.f : 0.f;
            crt = 0.30f * de; scan = 0.45f * de;
            bloom = 0.80f * (1.f - 0.52f * de); ca = 0.85f * (1.f - de); grain = 0.020f;
            trailDecay = 0.52f * (1.f - sstep(27.5f, 29.5f, lb));
        } else {
            bloom = 0.80f; ca = 0.85f; grain = 0.020f; trailDecay = 0.52f;
        }
        trailZoom = 0.9960f; trailSpin = 0.0007f;
        bright = 1.02f;
        layer_left(u, &nl, R_AGE6, 0.032f, 0.058f, 0.056f, sstep(0.5f, 1.5f, lb) * 0.94f * (1.f - sstep(25.f, 27.f, lb)), 0, COL_ICE, COL_CYAN, 0.32f);
        float *T = layer_center(u, &nl, R_TITLE, 0.5f, 0.765f, 0.168f, sstep(3.0f, 4.0f, lb), 2, COL_ICE, COL_HOT, 0.45f);
        L_reveal(T, (lb - 3.0f) / 1.2f);
        layer_center(u, &nl, R_SUB, 0.5f, 0.885f, 0.047f, sstep(4.4f, 5.4f, lb) * 0.95f, 1, COL_ICE, COL_GOLD, 0.28f);
        // particles: dust condenses into the glowing butterfly
        float morph = sstep(0.10f, 2.9f, lb);
        float explode = sstep(28.0f, 32.0f, lb);
        u->S[0][0] = 1.f; u->S[0][1] = morph; u->S[0][2] = 0.495f + 0.050f * sstep(2.5f, 27.f, lb); u->S[0][3] = 0.065f * sinf(tm * 0.5f);
        u->S[1][0] = 0.f; u->S[1][1] = 0.185f; u->S[1][2] = 8.0f; u->S[1][3] = 0.f;
        u->S[2][0] = aspect; u->S[2][1] = explode * 0.42f; u->S[2][2] = 1.08f * (1.0f - 0.62f * sstep(0.25f, 1.f, de)); u->S[2][3] = 0.f;
        u->S[3][0] = 500000.f; u->S[3][1] = 70000.f; u->S[3][2] = 0.f; u->S[3][3] = 0.f;
        particles = 570000;
        break;
    }
    case SC_REBOOT: {
        gridH = 270.f; quant = 5.f; crt = 0.30f; scan = 0.45f; bloom = 0.50f; grain = 0.012f;
        flash = 0.f;
        if (lb < 18.3f) { collapse = 1.f; }
        else if (lb < 21.3f) { collapse = 1.f - sstep(18.3f, 21.3f, lb); }
        else { collapse = 0.f; }
        lineGlow = (collapse > 0.0005f && collapse < 0.999f) ? sstep(0.02f, 0.10f, collapse) : 0.f;
        if (collapse <= 0.0005f) fade = 0.f;
        float fl = 1.f - sstep(13.0f, 13.8f, lb);
        if (fl > 0.002f && lb < 15.f) {
            struct { int row, r0, r1; float cy, c0, c1; int style; const float *a, *b; } ln[] = {
                { R_BOOT1, 0, 8, 0.075f, 0.3f, 1.0f, 0, COL_GOLD, COL_GOLD },
                { R_READY, 16, 24, 0.158f, 1.1f, 1.5f, 0, COL_WHITE, COL_WHITE },
                { R_REBOOT1, 28, 36, 0.286f, 1.9f, 2.6f, 1, COL_ICE, COL_CYAN },
                { R_REBOOT2, 42, 49, 0.390f, 2.8f, 3.5f, 0, COL_GOLD, COL_GOLD },
                { R_REBOOT3, 54, 60, 0.494f, 3.7f, 4.2f, 1, COL_GOLD, COL_PINK },
                { R_CRED1, 64, 70, 0.628f, 4.5f, 5.2f, 0, COL_ICE, COL_ICE },
                { R_CRED2, 72, 79, 0.726f, 5.0f, 5.7f, 0, COL_CYAN, COL_CYAN },
                { R_REBOOT4, 80, 86, 0.840f, 6.2f, 6.9f, 0, COL_WHITE, COL_ICE },
            };
            for (int i = 0; i < 8; i++) {
                float rev = (lb - ln[i].c0) / (ln[i].c1 - ln[i].c0);
                if (rev <= 0.f) continue;
                float dispH = (ln[i].row == R_CRED1 || ln[i].row == R_CRED2) ? 0.078f : 0.079f;
                float *L = layer_left(u, &nl, ln[i].row, 0.075f, ln[i].cy, dispH, fl, ln[i].style, ln[i].a, ln[i].b, 0.f);
                L_reveal(L, rev);
                if (ln[i].row == R_REBOOT4) L_flags(L, 1.f);
            }
        }
        float ea = sstep(14.0f, 14.8f, lb) * (1.f - sstep(18.2f, 18.7f, lb));
        if (ea > 0.002f) {
            float *E = layer_center(u, &nl, R_END, 0.5f, 0.48f, 0.095f, ea, 3, COL_GOLD, COL_PINK, 0.f);
            L_reveal(E, (lb - 14.0f) / 0.9f); L_wave(E, 0.055f + 0.03f * kick, 5.0f, lb * 1.5f); L_flags(E, 1.f);
            float *C = layer_center(u, &nl, R_BOOTSUB, 0.5f, 0.665f, 0.068f, sstep(14.8f, 15.5f, lb) * (1.f - sstep(18.2f, 18.7f, lb)) * 0.95f, 1, COL_GOLD, COL_PINK, 0.f);
            L_reveal(C, (lb - 14.8f) / 0.7f);
        }
        break;
    }
    default: break;
    }

    u->H3[0] = gridH; u->H3[1] = quant; u->H3[2] = crt; u->H3[3] = scan;
    u->H4[0] = bloom; u->H4[1] = ca; u->H4[2] = grain;
    float fl2 = flash > 1.45f ? 1.45f : flash;
    u->H4[3] = fl2;
    u->H5[0] = collapse; u->H5[1] = fade; u->H5[3] = trailDecay;
    u->H6[0] = trailZoom; u->H6[1] = trailSpin; u->H6[2] = (float)nl; u->H6[3] = bright;
    u->H7[0] = lineGlow;
    (void)particles;
}

static int particle_count_of(const Uniform *u) { return (int)(u->S[3][0] + u->S[3][1] + 0.5f); }

// ---------------------------------------------------------------------------
//  Metal encoding
// ---------------------------------------------------------------------------
static void alloc_targets(int w, int h) {
    if (sceneTex && w == SW && h == SH) return;
    rel(sceneTex); rel(trailTex[0]); rel(trailTex[1]);
    for (int i = 1; i <= 6; i++) { rel(bdn[i]); rel(bup[i]); bdn[i] = bup[i] = nil; }
    SW = w; SH = h;
    sceneTex = newtex(115, w, h, 0, 5, 2);
    trailTex[0] = newtex(115, w, h, 0, 5, 2); trailTex[1] = newtex(115, w, h, 0, 5, 2);
    for (int i = 1; i <= 6; i++) {
        int bw = w >> i, bh = h >> i; if (bw < 1) bw = 1; if (bh < 1) bh = 1;
        bdn[i] = newtex(115, bw, bh, 0, 5, 2);
        bup[i] = newtex(115, bw, bh, 0, 5, 2);
    }
    histValid = 0; histIdx = 0; histLastId = -1;
}
static id enc_begin(id cmd, id dst) {
    id rp = GET(CL("MTLRenderPassDescriptor"), "renderPassDescriptor");
    id at = idx0(GET(rp, "colorAttachments"));
    VI(at, "setTexture:", dst);
    VU(at, "setStoreAction:", 1);
    return O(id, (id), cmd, "renderCommandEncoderWithDescriptor:", (rp));
}
static void bind_tex(id e, id t, UL idx) { if (t) O(void, (id, UL), e, "setFragmentTexture:atIndex:", (t, idx)); }

static void pass_plain(id cmd, id dst, int pipe, const Uniform *u, id t0, id t1, id t2) {
    id e = enc_begin(cmd, dst);
    VI(e, "setRenderPipelineState:", PSO[pipe]);
    if (u) O(void, (const void *, UL, UL), e, "setFragmentBytes:length:atIndex:", ((const void *)u, (UL)sizeof *u, 0UL));
    bind_tex(e, t0, 0); bind_tex(e, t1, 1); bind_tex(e, t2, 2);
    O(void, (UL, UL, UL), e, "drawPrimitives:vertexStart:vertexCount:", (3UL, 0UL, 3UL));
    V0(e, "endEncoding");
}
static void pass_scene(id cmd, id dst, const Uniform *u, int particles) {
    id e = enc_begin(cmd, dst);
    VI(e, "setRenderPipelineState:", PSO[P_SCENE]);
    O(void, (const void *, UL, UL), e, "setFragmentBytes:length:atIndex:", ((const void *)u, (UL)sizeof *u, 0UL));
    O(void, (UL, UL, UL), e, "drawPrimitives:vertexStart:vertexCount:", (3UL, 0UL, 3UL));
    if (particles > 0) {
        O(void, (const void *, UL, UL), e, "setVertexBytes:length:atIndex:", ((const void *)u, (UL)sizeof *u, 0UL));
        O(void, (const void *, UL, UL), e, "setFragmentBytes:length:atIndex:", ((const void *)u, (UL)sizeof *u, 0UL));
        VI(e, "setRenderPipelineState:", PSO[P_OCC]);
        int mainN = (int)(u->S[3][0] + 0.5f);
        O(void, (UL, UL, UL), e, "drawPrimitives:vertexStart:vertexCount:", (0UL, 0UL, (UL)mainN));
        VI(e, "setRenderPipelineState:", PSO[P_SPARK]);
        O(void, (UL, UL, UL), e, "drawPrimitives:vertexStart:vertexCount:", (0UL, 0UL, (UL)particles));
    }
    V0(e, "endEncoding");
}

// Render one frame of the show at `beat` into `dst` (BGRA8Unorm) with output size W x H.
static void encode_frame(id cmd, float beat, id dst, int W, int H, float sceneScale) {
    SceneTime s = scene_time(beat);
    Uniform u;
    build_frame(&u, &s, beat, W, H);
    int sw = (int)(W * sceneScale), sh = (int)(H * sceneScale);
    sw &= ~1; sh &= ~1; if (sw < 2) sw = 2; if (sh < 2) sh = 2;
    alloc_targets(sw, sh);
    int particles = particle_count_of(&u);

    // history validity across cuts or timeline jumps
    if (s.id != histLastId || beat < 0.f) histValid = 0;
    histLastId = s.id;

#ifdef DEV
    if (getenv("CHX_NO_TEXT")) u.H6[2] = 0.f;
    if (getenv("CHX_NO_BLOOM")) u.H4[0] = 0.f;
    if (getenv("CHX_RAW")) u.H7[2] = 1.f;
#endif
    Uniform us = u;
    us.H0[0] = (float)sw; us.H0[1] = (float)sh; us.H0[2] = (float)sw / (float)sh;
#ifdef DEV
    if (getenv("CHX_NO_SPARK")) particles = 0;
#endif
    pass_scene(cmd, sceneTex, &us, particles);

    id src = sceneTex;
    if (u.H5[3] > 0.001f) {
        int nxt = histIdx ^ 1;
        Uniform ut = u;
        ut.H7[1] = histValid ? 1.f : 0.f;
        // trail(cur -> prev, prev -> dst)
        id e = enc_begin(cmd, trailTex[nxt]);
        VI(e, "setRenderPipelineState:", PSO[P_TRAIL]);
        O(void, (const void *, UL, UL), e, "setFragmentBytes:length:atIndex:", ((const void *)&ut, (UL)sizeof ut, 0UL));
        bind_tex(e, sceneTex, 0); bind_tex(e, trailTex[histIdx], 1);
        O(void, (UL, UL, UL), e, "drawPrimitives:vertexStart:vertexCount:", (3UL, 0UL, 3UL));
        V0(e, "endEncoding");
        histIdx = nxt; histValid = 1; src = trailTex[histIdx];
    } else {
        histValid = 0;
    }

    // bloom: 6-level dual filter pyramid
    id prev = src;
    for (int i = 1; i <= 6; i++) { pass_plain(cmd, bdn[i], P_SHRINK, NULL, prev, NULL, NULL); prev = bdn[i]; }
    id acc = bdn[6];
    for (int i = 5; i >= 1; i--) { pass_plain(cmd, bup[i], P_GROW, NULL, bdn[i], acc, NULL); acc = bup[i]; }
    id bloom = acc;

    Uniform uf = u;
    uf.H0[0] = (float)W; uf.H0[1] = (float)H; uf.H0[2] = (float)W / (float)H;
    pass_plain(cmd, dst, P_FILM, &uf, src, bloom, textTex);
}

#ifdef DEV
static id outTex; static int outW, outH;
static void offscreen_target(int w, int h) {
    if (outTex && outW == w && outH == h) return;
    rel(outTex);
    outTex = newtex(80, w, h, 0, 5, 0);
    outW = w; outH = h;
}
static unsigned char *render_frame_bgra(float beat, int w, int h, float scale, int warm) {
    offscreen_target(w, h);
    id pool = GET(CL("NSAutoreleasePool"), "new");
    (void)pool;
    // warm history for temporal trail scenes
    if (warm > 0) {
        SceneTime s = scene_time(beat);
        if (s.id >= SC_BLOOM) histValid = 0, histLastId = -1;
        float chain = 0.f;
        for (int k = warm; k >= 1; k--) {
            SceneTime s2 = scene_time(beat - k * 0.011f);
            if (s2.id != s.id) continue;
            if (s2.id >= SC_BLOOM && (s2.id == SC_BLOOM || s2.id == SC_SKYWAY || (s2.id == SC_APOTHEOSIS && s2.local < 27.3f))) {
                chain = 1.f;
                id cb = GET(queue, "commandBuffer");
                encode_frame(cb, beat - k * 0.011f, outTex, w, h, scale);
                V0(cb, "commit"); V0(cb, "waitUntilCompleted");
            }
        }
        if (!chain) histValid = 0, histLastId = -1;
    }
    id cb = GET(queue, "commandBuffer");
    encode_frame(cb, beat, outTex, w, h, scale);
    V0(cb, "commit"); V0(cb, "waitUntilCompleted");
    unsigned char *px = malloc((size_t)w * h * 4);
    typedef struct { UL x, y, z, w, h, d; } Region;
    Region rg = { 0, 0, 0, (UL)w, (UL)h, 1 };
    O(void, (void *, UL, Region, UL), outTex, "getBytes:bytesPerRow:fromRegion:mipmapLevel:", (px, (UL)w * 4, rg, 0));
    return px;
}
static void save_png(const char *path, const unsigned char *px, int w, int h) {
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate((void *)px, w, h, 8, w * 4, cs, kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst);
    CGImageRef img = CGBitmapContextCreateImage(ctx);
    CFStringRef ps = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
    CFURLRef url = CFURLCreateWithFileSystemPath(NULL, ps, kCFURLPOSIXPathStyle, 0);
    CGImageDestinationRef d = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
    CGImageDestinationAddImage(d, img, NULL);
    CGImageDestinationFinalize(d);
    CFRelease(d); CFRelease(url); CFRelease(ps); CGImageRelease(img); CGContextRelease(ctx); CGColorSpaceRelease(cs);
}
static void warm_and_save(float beat, const char *path, int w, int h, float scale) {
    unsigned char *px = render_frame_bgra(beat, w, h, scale, 16);
    save_png(path, px, w, h);
    free(px);
}

#endif

// ---------------------------------------------------------------------------
//  AudioQueue output
// ---------------------------------------------------------------------------
static AudioQueueRef AQ;
static void aq_cb(void *ud, AudioQueueRef q, AudioQueueBufferRef b) {
    (void)ud;
    int frames = (int)(b->mAudioDataBytesCapacity / 8);
    synth_render(&GS, (float *)b->mAudioData, frames);
    b->mAudioDataByteSize = (UInt32)(frames * 8);
    AudioQueueEnqueueBuffer(q, b, 0, NULL);
}
static AudioQueueRef audio_start(float startBeat) {
    if (AQ) { AudioQueueDispose(AQ, 1); AQ = NULL; }
    synth_init(&GS);
    if (startBeat > 0.01f) synth_seek(&GS, startBeat);
    AudioStreamBasicDescription fmt = { 48000.0, kAudioFormatLinearPCM, kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, 8, 1, 8, 2, 32, 0 };
    AudioQueueRef q = NULL;
    if (AudioQueueNewOutput(&fmt, aq_cb, NULL, NULL, NULL, 0, &q) != 0 || !q) return NULL;
    for (int i = 0; i < 6; i++) {
        AudioQueueBufferRef b = NULL;
        if (AudioQueueAllocateBuffer(q, 16384, &b) != 0) { AudioQueueDispose(q, 1); return NULL; }
        aq_cb(NULL, q, b);
    }
    if (AudioQueueStart(q, NULL) != 0) { AudioQueueDispose(q, 1); return NULL; }
    AQ = q;
    return q;
}

#ifdef DEV
static void write_wav(const char *path, double seconds, double t0) {
    int frames = (int)(seconds * SAMPLE_RATE);
    synth_init(&GS);
    if (t0 > 0.0) synth_seek(&GS, (float)(t0 / BEAT_SEC));
    FILE *f = fopen(path, "wb");
    if (!f) { perror(path); return; }
    uint32_t data = (uint32_t)frames * 4;
    #define W16(v) do { int _v = (v); fputc(_v & 255, f); fputc((_v >> 8) & 255, f); } while (0)
    #define W32(v) do { uint32_t _w = (uint32_t)(v); W16(_w & 65535); W16((_w >> 16) & 65535); } while (0)
    fwrite("RIFF", 1, 4, f); W32(36 + data); fwrite("WAVEfmt ", 1, 8, f);
    W32(16); W16(1); W16(2); W32(SAMPLE_RATE); W32(SAMPLE_RATE * 4); W16(4); W16(16);
    fwrite("data", 1, 4, f); W32(data);
    float *buf = malloc(4096 * 2 * sizeof(float));
    int left = frames;
    while (left > 0) {
        int n = left > 4096 ? 4096 : left;
        synth_render(&GS, buf, n);
        for (int i = 0; i < n * 2; i++) {
            float x = buf[i] < -1.f ? -1.f : buf[i] > 1.f ? 1.f : buf[i];
            W16((int)(x * 32767.f + (x >= 0 ? 0.5f : -0.5f)));
        }
        left -= n;
    }
    free(buf); fclose(f);
    fprintf(stderr, "audio: wrote %s (%.2f s)\n", path, seconds);
}
#endif

// ---------------------------------------------------------------------------
//  Live show
// ---------------------------------------------------------------------------
static BOOL canKey(id self, SEL cmd) { (void)self; (void)cmd; return YES; }

int main(int argc, char **argv) {
#ifdef DEV
    if (argc > 1) {
        if (!strcmp(argv[1], "shot") && argc >= 4) {
            float t = (float)atof(argv[2]); int w = argc > 4 ? atoi(argv[4]) : 1600, h = argc > 5 ? atoi(argv[5]) : 900; float sc = argc > 6 ? (float)atof(argv[6]) : 1.f;
            if (!gfx_init(1)) return 1;
            warm_and_save(t / (float)BEAT_SEC, argv[3], w, h, sc);
            fprintf(stderr, "shot beat %.2f -> %s\n", t / (float)BEAT_SEC, argv[3]);
            return 0;
        }
        if (!strcmp(argv[1], "sheet") && argc >= 9) {
            const char *out = argv[2]; int cols = atoi(argv[3]), rows = atoi(argv[4]), w = atoi(argv[5]), h = atoi(argv[6]);
            float t0 = (float)atof(argv[7]), dt = (float)atof(argv[8]); float sc = argc > 9 ? (float)atof(argv[9]) : 0.75f;
            if (!gfx_init(1)) return 1;
            int pad = 4, W = cols * (w + pad) - pad, H = rows * (h + pad) - pad;
            unsigned char *sheet = calloc((size_t)W * H, 4);
            for (int k = 0; k < cols * rows; k++) {
                float t = t0 + k * dt;
                unsigned char *px = render_frame_bgra(t / (float)BEAT_SEC, w, h, sc, 14);
                int ox = (k % cols) * (w + pad), oy = (k / cols) * (h + pad);
                for (int y = 0; y < h; y++) memcpy(sheet + ((size_t)(oy + y) * W + ox) * 4, px + (size_t)y * w * 4, (size_t)w * 4);
                free(px);
            }
            save_png(out, sheet, W, H); free(sheet);
            fprintf(stderr, "sheet -> %s (%dx%d)\n", out, W, H);
            return 0;
        }
        if (!strcmp(argv[1], "audio") && argc >= 3) {
            double sec = argc > 3 ? atof(argv[3]) : 140.0, t0 = argc > 4 ? atof(argv[4]) : 0.0;
            write_wav(argv[2], sec, t0);
            return 0;
        }
        if (!strcmp(argv[1], "bench") && argc >= 3) {
            float t = (float)atof(argv[2]); int w = argc > 3 ? atoi(argv[3]) : 1600, h = argc > 4 ? atoi(argv[4]) : 900; float sc = argc > 5 ? (float)atof(argv[5]) : 1.f;
            if (!gfx_init(0)) return 1;
            offscreen_target(w, h);
            double best = 1e9, sum = 0; int n = 12;
            for (int k = 0; k < n + 3; k++) {
                id cb = GET(queue, "commandBuffer");
                encode_frame(cb, t / (float)BEAT_SEC + k * 0.008f, outTex, w, h, sc);
                V0(cb, "commit"); V0(cb, "waitUntilCompleted");
                double g = O0(double, cb, "GPUEndTime") - O0(double, cb, "GPUStartTime");
                if (k >= 3 && g > 0) { sum += g; if (g < best) best = g; }
            }
            fprintf(stderr, "bench t=%.2fs %dx%d scale=%.2f: avg %.2f ms, best %.2f ms\n", t, w, h, sc, 1000.0 * sum / n, 1000.0 * best);
            return 0;
        }
        if (!strcmp(argv[1], "info")) { gfx_init(1); return 0; }
    }
#endif
    int windowed = 0, mute = 0, loop = 0, verbose = 0;
    float startSec = 0.f, quitAfter = -1.f;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "-w")) windowed = 1;
        else if (!strcmp(argv[i], "-m")) mute = 1;
        else if (!strcmp(argv[i], "-l")) loop = 1;
        else if (!strcmp(argv[i], "-v")) verbose = 1;
        else if (!strcmp(argv[i], "-t") && i + 1 < argc) startSec = (float)atof(argv[++i]);
        else if (!strcmp(argv[i], "-q") && i + 1 < argc) quitAfter = (float)atof(argv[++i]);
        else if (!strcmp(argv[i], "-h") || !strcmp(argv[i], "--help")) {
            printf("CHRYSALIS - the demo that evolves\nusage: %s [-w] [-m] [-l] [-t seconds] [-q seconds] [-v]\n"
                   "  -w  play in a window (default: full screen)   -m  mute\n  -l  loop forever   -t  start at time (seconds)\n  -q  quit after given wall seconds   -v  print fps/GPU stats\n"
                   "controls: Esc or Q quits. Flashing lights warning: start at a comfortable volume.\n", argv[0]);
            return 0;
        }
    }
    int restart = 1;
    id mem = NULL, app = NULL, window = NULL, layer = NULL;
    double runStart = now_s();
    float startBeat = startSec / (float)BEAT_SEC;
    if (startBeat < 0.f) startBeat = 0.f;
    if (!gfx_init(verbose)) return 1;

    if (!windowed) {
        app = GET(CL("NSApplication"), "sharedApplication");
        VL(app, "setActivationPolicy:", 0);
        V0(app, "finishLaunching");
        mem = GET(CL("NSAutoreleasePool"), "new");
    } else {
        app = GET(CL("NSApplication"), "sharedApplication");
        VL(app, "setActivationPolicy:", 0);
        V0(app, "finishLaunching");
        mem = GET(CL("NSAutoreleasePool"), "new");
    }

    id screen = GET(CL("NSScreen"), "mainScreen");
    CGRect sf = O0(CGRect, screen, "frame");
    CGRect rect = windowed ? CGRectMake(sf.origin.x + (sf.size.width - 1280.0) * 0.5, sf.origin.y + (sf.size.height - 720.0) * 0.5, 1280.0, 720.0) : sf;
    Class wc = objc_allocateClassPair((Class)CL("NSWindow"), "ChrysalisWindow", 0);
    class_addMethod(wc, sel_registerName("canBecomeKeyWindow"), (IMP)canKey, "B@:");
    class_addMethod(wc, sel_registerName("canBecomeMainWindow"), (IMP)canKey, "B@:");
    objc_registerClassPair(wc);
    window = O(id, (CGRect, UL, UL, BOOL), O0(id, (id)wc, "alloc"), "initWithContentRect:styleMask:backing:defer:", (rect, windowed ? 3UL : 0UL, 2UL, NO));
    if (!window) { fprintf(stderr, "CHRYSALIS: could not create window\n"); return 1; }
    VB(window, "setReleasedWhenClosed:", NO);
    VI(window, "setTitle:", ns("CHRYSALIS"));
    VI(window, "setBackgroundColor:", GET(CL("NSColor"), "blackColor"));
    if (windowed) V0(window, "center");
    layer = GET(CL("CAMetalLayer"), "layer");
    VI(layer, "setDevice:", dev);
    VU(layer, "setPixelFormat:", 80);
    VB(layer, "setFramebufferOnly:", YES);
    id view = GET(window, "contentView");
    VI(view, "setLayer:", layer);
    VB(view, "setWantsLayer:", YES);
    O(void, (id), window, "makeKeyAndOrderFront:", (nil));
    O(void, (BOOL), app, "activateIgnoringOtherApps:", (YES));
    if (!windowed) {
        VL(window, "setLevel:", 25);
        O(void, (UL), app, "setPresentationOptions:", ((UL)((1 << 1) | (1 << 3))));
        V0(CL("NSCursor"), "hide");
    }
    id past = GET(CL("NSDate"), "distantPast");
    id activity = windowed || mute ? nil : O(id, (UL, id), GET(CL("NSProcessInfo"), "processInfo"), "beginActivityWithOptions:reason:", ((UL)(1UL << 40), ns("CHRYSALIS full-screen playback")));

    // Output resolution: native pixels capped at 5120 wide for a fast 120 Hz film pass.
    CGRect vb = O0(CGRect, view, "bounds");
    double bs = O0(double, window, "backingScaleFactor");
    int natW = (int)(vb.size.width * bs + 0.5), natH = (int)(vb.size.height * bs + 0.5);
    double cap = 1.0;
    if (natW > 5120) cap = 5120.0 / natW;
    int outw = (int)(natW * cap) & ~1, outh = (int)(natH * cap) & ~1;
    if (outw < 64 || outh < 64) { fprintf(stderr, "CHRYSALIS: bad view size\n"); return 1; }
    O(void, (CGSize), layer, "setDrawableSize:", (CGSizeMake(outw, outh)));
    if (verbose) fprintf(stderr, "view %.0fx%.0f pt, backing %.2f, native %dx%d -> output %dx%d\n", vb.size.width, vb.size.height, bs, natW, natH, outw, outh);

    // choose initial scene level such that scene height is about 1100-1250
    int lvl = NRSCALE - 1; while (lvl > 0 && outh * RSCALE[lvl] > 1250.f) lvl--;

restart_show:;
    double tStart = now_s();
    double startWall = tStart, syncWall = tStart, syncBeat = startBeat, beat = startBeat;
    AudioQueueRef q = mute ? NULL : audio_start(startBeat);
    float startOffset = startBeat;
    histValid = 0; histLastId = -1;
    id pend[4] = { nil, nil, nil, nil }; int phead = 0;
    double gsum = 0, lastGa = 0; int gcount = 0, calm = 0, fpsN = 0; double fpsT = now_s(); int frameNo = 0;
    (void)restart;
    // pre-roll one frame at current beat before timing loop
    {
        id pool = GET(CL("NSAutoreleasePool"), "new");
        id drawable = GET(layer, "nextDrawable");
        if (drawable) {
            id cb = GET(queue, "commandBuffer");
            encode_frame(cb, beat, GET(drawable, "texture"), outw, outh, RSCALE[lvl]);
            VI(cb, "presentDrawable:", drawable);
            V0(cb, "commit"); V0(cb, "waitUntilCompleted");
        }
        rel(pool);
        startWall = now_s(); syncWall = startWall;
    }
    int quit = 0;
    while (!quit) {
        id pool = GET(CL("NSAutoreleasePool"), "new");
        id ev;
        while ((ev = O(id, (UL, id, id, BOOL), app, "nextEventMatchingMask:untilDate:inMode:dequeue:", (~0UL, past, ns("kCFRunLoopDefaultMode"), YES)))) {
            if (O0(UL, ev, "type") == 10) {
                unsigned short kc = O0(unsigned short, ev, "keyCode");
                if (kc == 53 || kc == 12) { quit = 1; break; }
            }
            O(void, (id), app, "sendEvent:", (ev));
        }
        if (quit) { rel(pool); break; }
        if (windowed && !O0(BOOL, window, "isVisible")) { quit = 1; rel(pool); break; }
        double wall = now_s();
        if (quitAfter > 0.f && wall - runStart > quitAfter) { quit = 1; rel(pool); break; }
        AudioTimeStamp ts; memset(&ts, 0, sizeof ts);
        if (q) {
            if (AudioQueueGetCurrentTime(q, NULL, &ts, NULL) == 0 && ts.mSampleTime > 0.0) {
                syncBeat = startOffset + ts.mSampleTime / SAMPLES_PER_BEAT;
                syncWall = wall;
            }
        } else {
            syncBeat = startOffset; syncWall = startWall;
        }
        double cand = syncBeat + (wall - syncWall) / BEAT_SEC;
        if (cand > (double)beat) beat = cand;
        if (!q && beat > syncBeat + 100.0) beat = cand;
        if (beat >= END_BEAT) {
            if (loop) { quit = 2; rel(pool); break; }
            quit = 1; rel(pool); break;
        }
        for (int i = 0; i < 4; i++) if (pend[i]) {
            if (O0(UL, pend[i], "status") == 4) {
                double g = O0(double, pend[i], "GPUEndTime") - O0(double, pend[i], "GPUStartTime");
                if (g > 0) { gsum += g; gcount++; }
                rel(pend[i]); pend[i] = nil;
            }
        }
        if (gcount >= 16 && frameNo > 24) {
            double ga = gsum / gcount; lastGa = ga; gsum = 0; gcount = 0;
            if (ga > 0.0075 && lvl > 0) { lvl--; calm = 0; }
            else if (ga < 0.0042 && lvl < NRSCALE - 1) { if (++calm >= 4) { lvl++; calm = 0; } }
            else calm = 0;
        }
        id drawable = GET(layer, "nextDrawable");
        if (drawable) {
            id cb = GET(queue, "commandBuffer");
            encode_frame(cb, (float)beat, GET(drawable, "texture"), outw, outh, RSCALE[lvl]);
            VI(cb, "presentDrawable:", drawable);
            V0(cb, "commit");
            pend[phead] = O0(id, cb, "retain"); phead = (phead + 1) & 3;
            frameNo++;
        }
        if (verbose) {
            fpsN++;
            double ww = now_s();
            if (ww - fpsT > 1.0) {
                fprintf(stderr, "t=%6.2fs beat=%6.2f fps=%3d gpu=%.2fms lvl=%d scene=%dx%d\n", ww - tStart, beat, fpsN, lastGa * 1e3, lvl, (int)(outw * RSCALE[lvl]) & ~1, (int)(outh * RSCALE[lvl]) & ~1);
                fpsN = 0; fpsT = ww;
            }
        }
        rel(pool);
    }
    for (int i = 0; i < 4; i++) if (pend[i]) { rel(pend[i]); pend[i] = nil; }
    if (quit == 2) {
        if (AQ) { AudioQueueDispose(AQ, 1); AQ = NULL; }
        goto restart_show;
    }
    if (AQ) { AudioQueueDispose(AQ, 1); AQ = NULL; }
    if (activity) O(void, (id), GET(CL("NSProcessInfo"), "processInfo"), "endActivity:", (activity));
    if (!windowed) V0(CL("NSCursor"), "unhide");
    if (verbose) fprintf(stderr, "CHRYSALIS done after %.2fs\n", now_s() - runStart);
    if (window) O(void, (id), window, "orderOut:", (nil));
    (void)mem; (void)restart; (void)startOffset;
    return 0;
}
