// SUPERNOVA — an endless demo.
// 12 procedural scene generators, generative chiptune, beat-synced visuals,
// CRT-style post pass. Every scene re-seeds itself: new palette, geometry,
// motion and music. Runs forever. Esc quits.

#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <ImageIO/ImageIO.h>
#import "supernova.h"
#include <math.h>
#include <string.h>
#include <time.h>

// Shader library accessor (shaders.mm)
NSString *SNShaderLibrarySource(void);

// ---------------------------------------------------------------------------
// Curated neon palettes — 4 RGB colors each
// ---------------------------------------------------------------------------
const float kPalettes[][12] = {
    // Miami nights
    {1.00,0.16,0.55, 0.10,0.90,1.00, 0.65,0.20,1.00, 1.00,0.55,0.15},
    // Cyber sweep
    {0.00,1.00,0.95, 1.00,0.10,0.85, 1.00,0.95,0.20, 0.25,0.35,1.00},
    // Vaporwave
    {1.00,0.45,0.75, 0.35,0.90,0.85, 0.75,0.60,1.00, 1.00,0.75,0.55},
    // Inferno
    {1.00,0.10,0.05, 1.00,0.45,0.05, 1.00,0.85,0.20, 1.00,0.95,0.80},
    // Toxic
    {0.20,1.00,0.35, 0.70,1.00,0.10, 0.10,1.00,0.80, 0.05,0.60,0.55},
    // Ultraviolet
    {0.55,0.10,1.00, 0.30,0.20,1.00, 0.15,0.55,1.00, 1.00,0.20,0.90},
    // Sunset strip
    {1.00,0.50,0.10, 1.00,0.25,0.45, 0.60,0.20,0.85, 0.20,0.25,0.90},
    // Ice
    {0.90,0.98,1.00, 0.45,0.85,1.00, 0.20,0.50,1.00, 0.15,0.85,0.85},
    // Gold ratio
    {1.00,0.70,0.20, 1.00,0.45,0.10, 1.00,0.90,0.60, 0.85,0.15,0.10},
    // Neon noir
    {1.00,0.10,0.70, 0.10,0.90,1.00, 0.95,0.95,1.00, 0.20,0.30,1.00},
    // Aurora borealis
    {0.20,1.00,0.55, 0.15,0.80,0.75, 0.55,0.30,1.00, 0.15,0.40,0.95},
    // Laser RGBY
    {1.00,0.15,0.15, 0.20,1.00,0.25, 0.25,0.45,1.00, 1.00,0.90,0.15},
};
const int kPaletteCount = (int)(sizeof(kPalettes) / sizeof(kPalettes[0]));

// ---------------------------------------------------------------------------
// Scene table
// ---------------------------------------------------------------------------
const SNScene kScenes[] = {
    {"STARFIELD",    "SN_Starfield",    24, 40},
    {"TUNNEL",       "SN_Tunnel",       20, 36},
    {"PLASMA",       "SN_Plasma",       16, 32},
    {"SYNTHWAVE",    "SN_Synthwave",    28, 44},
    {"METABALLS",    "SN_Metaballs",    16, 32},
    {"FRACTAL",      "SN_Fractal",      24, 40},
    {"KALEIDOSCOPE", "SN_Kaleidoscope", 16, 32},
    {"WIREFRAME",    "SN_Terrain",      24, 40},
    {"BURNING SHIP", "SN_BurningShip",  24, 40},
    {"CHROME BLOB",  "SN_Blob",         16, 32},
    {"AURORA",       "SN_Aurora",       28, 44},
    {"VORTEX",       "SN_Vortex",       20, 36},
};
const int kSceneCount = (int)(sizeof(kScenes) / sizeof(kScenes[0]));

// ---------------------------------------------------------------------------
// Per-scene seeding: parameters + palette from one integer seed
// ---------------------------------------------------------------------------
static uint32_t lcg(uint32_t *s) { *s = *s * 1664525u + 1013904223u; return *s; }

void SNSeedScene(int sceneIndex, uint32_t seed, float par[8], float pal[12]) {
    uint32_t s = seed | 1;
    for (int i = 0; i < 8; i++)
        par[i] = (lcg(&s) >> 8) * (1.0f / 16777216.0f);
    // a couple of scenes want integer-ish params; keep raw — shaders cope
    int pi = (int)((seed * 7u + (unsigned)sceneIndex * 3u) % (unsigned)kPaletteCount);
    memcpy(pal, kPalettes[pi], sizeof(float) * 12);
    // gentle per-instance hue drift so even the same palette feels new
    float drift = ((seed >> 4) & 255) / 255.0f * 0.14f - 0.07f;
    for (int i = 0; i < 12; i += 3) {
        float r = pal[i], g = pal[i + 1], b = pal[i + 2];
        pal[i]     = fminf(1.0f, fmaxf(0.0f, r + drift));
        pal[i + 1] = fminf(1.0f, fmaxf(0.0f, g - drift * 0.6f));
        pal[i + 2] = fminf(1.0f, fmaxf(0.0f, b + drift * 0.8f));
    }
}

// ---------------------------------------------------------------------------
// Shared state written by the render loop, read by the ribbon
// ---------------------------------------------------------------------------
static double g_now = 0.0;
static float  g_pal[12];

// ---------------------------------------------------------------------------
// SNRibbonView — the classic 80s sine-wave text scroller, gradient colored
// ---------------------------------------------------------------------------
@interface SNRibbonView : NSView
@end

@implementation SNRibbonView

- (BOOL)isFlipped { return NO; }

- (void)drawRect:(NSRect)dirty {
    NSString *msg = @" SUPERNOVA  ///  AN ENDLESS DEMO  ///  EVERY RUN IS UNIQUE  ///  "
                    @"PROCEDURAL VISUALS + GENERATIVE CHIPTUNE  ///  12 SCENES, NO REPEATS  ///  "
                    @"ESC QUITS  ///  F = FULLSCREEN  ///  → SKIPS SCENE  ///  ";
    NSFont *font = [NSFont fontWithName:@"Menlo-Bold" size:30.0f]
                   ?: [NSFont boldSystemFontOfSize:30.0f];
    NSDictionary *attrs = @{NSFontAttributeName: font};
    CGFloat charW = [@"M" sizeWithAttributes:attrs].width;
    CGFloat total = charW * msg.length;
    CGFloat w = self.bounds.size.width;
    CGFloat midY = self.bounds.size.height * 0.5f;
    CGFloat scroll = (CGFloat)(g_now * 160.0);   // px per second
    CGFloat amp = self.bounds.size.height * 0.22;

    for (NSUInteger i = 0; i < msg.length; i++) {
        CGFloat x = (CGFloat)i * charW - fmod(scroll, total);
        if (x < -charW) x += total;
        if (x > w + charW) continue;
        CGFloat y = midY + sin(x * 0.012 + g_now * 2.2) * amp
                         + sin(x * 0.004 - g_now * 1.1) * amp * 0.5;
        // color cycles through the current scene palette
        int ci = (int)((i + floor(g_now * 8.0))) % 4;
        NSColor *col = [NSColor colorWithSRGBRed:g_pal[ci * 3]
                                           green:g_pal[ci * 3 + 1]
                                            blue:g_pal[ci * 3 + 2]
                                           alpha:0.92];
        NSAttributedString *s = [[NSAttributedString alloc]
            initWithString:[msg substringWithRange:NSMakeRange(i, 1)]
                attributes:@{NSFontAttributeName: font,
                             NSForegroundColorAttributeName: col}];
        [s drawAtPoint:NSMakePoint(x, y)];
    }
}
@end
// ---------------------------------------------------------------------------
// SNView — Metal renderer + scene scheduler
// ---------------------------------------------------------------------------
@interface SNView : MTKView <MTKViewDelegate>
@end

@implementation SNView {
    id<MTLDevice>        _device;
    id<MTLCommandQueue>  _queue;
    id<MTLRenderPipelineState> _ps[kSceneCount];
    id<MTLRenderPipelineState> _postPS;
    id<MTLBuffer>        _uni;
    id<MTLTexture>       _sceneTex;
    id<MTLSamplerState>  _sampler;

    int      _sceneIdx;
    double   _sceneStartBeat;
    int      _lenBeats;
    uint32_t _seed;
    double   _sceneStartSec;
    double   _lastFrame;
    float    _flash;
    BOOL     _skipRequested;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect device:MTLCreateSystemDefaultDevice()];
    if (!self) return nil;
    _device = self.device;
    self.delegate = self;
    self.paused = NO;
    self.enableSetNeedsDisplay = NO;
    self.preferredFramesPerSecond = 60;
    self.colorPixelFormat = MTLPixelFormatBGRA8Unorm;
    _queue = [_device newCommandQueue];

    NSError *err = nil;
    NSString *src = SNShaderLibrarySource();
    id<MTLLibrary> lib = [_device newLibraryWithSource:src options:nil error:&err];
    if (!lib) {
        fprintf(stderr, "shader compile failed:\n%s\n", err.localizedDescription.UTF8String);
        exit(1);
    }
    MTLRenderPipelineDescriptor *d = [[MTLRenderPipelineDescriptor alloc] init];
    d.vertexFunction = [lib newFunctionWithName:@"sn_vertex"];
    d.colorAttachments[0].pixelFormat = self.colorPixelFormat;
    for (int i = 0; i < kSceneCount; i++) {
        d.fragmentFunction = [lib newFunctionWithName:
            [NSString stringWithUTF8String:kScenes[i].fn]];
        _ps[i] = [_device newRenderPipelineStateWithDescriptor:d error:&err];
        if (!_ps[i]) {
            fprintf(stderr, "pipeline %s failed: %s\n", kScenes[i].fn,
                    err.localizedDescription.UTF8String);
            exit(1);
        }
    }
    d.fragmentFunction = [lib newFunctionWithName:@"SN_Post"];
    _postPS = [_device newRenderPipelineStateWithDescriptor:d error:&err];
    if (!_postPS) { fprintf(stderr, "post pipeline: %s\n", err.localizedDescription.UTF8String); exit(1); }

    _uni = [_device newBufferWithLength:sizeof(SNUniforms) options:MTLResourceStorageModeShared];
    MTLSamplerDescriptor *sd = [[MTLSamplerDescriptor alloc] init];
    sd.minFilter = sd.magFilter = MTLSamplerMinMagFilterLinear;
    sd.sAddressMode = sd.tAddressMode = MTLSamplerAddressModeClampToEdge;
    _sampler = [_device newSamplerStateWithDescriptor:sd];

    // first scene, seeded from the clock — never the same twice
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    _seed = (uint32_t)(ts.tv_nsec ^ (ts.tv_sec << 11)) | 1;
    [self seedScene];
    _lastFrame = CACurrentMediaTime();
#ifdef SN_DEVTOOLS
    if (const char *dump = getenv("SN_DUMP")) {
        [self dumpScenes:[NSString stringWithUTF8String:dump]];
        exit(0);
    }
#endif
    return self;
}

- (BOOL)acceptsFirstResponder { return YES; }

// ---------------------------------------------------------------------------
// Headless verification: SN_DUMP=<prefix> renders every scene offscreen to
// <prefix>_NN.png and exits. No screen permission needed. Dev-only build.
// ---------------------------------------------------------------------------
#ifdef SN_DEVTOOLS
static void savePNG(const char *path, int W, int H, const uint8_t *rgba) {
    CGDataProviderRef prov = CGDataProviderCreateWithData(
        NULL, (void *)rgba, (size_t)W * H * 4, NULL);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGImageRef img = CGImageCreate(W, H, 8, 32, W * 4, cs,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault,
        prov, NULL, false, kCGRenderingIntentDefault);
    CFStringRef csPath = CFStringCreateWithCString(kCFAllocatorDefault, path,
                                                   kCFStringEncodingUTF8);
    CFURLRef url = CFURLCreateWithFileSystemPath(kCFAllocatorDefault, csPath,
                                                 kCFURLPOSIXPathStyle, false);
    CGImageDestinationRef dst =
        CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
    CGImageDestinationAddImage(dst, img, NULL);
    CGImageDestinationFinalize(dst);
    CFRelease(dst); CFRelease(url); CFRelease(csPath);
    CGImageRelease(img); CGColorSpaceRelease(cs); CGDataProviderRelease(prov);
}

- (void)dumpScenes:(NSString *)prefix {
    int W = 640, H = 360;
    MTLTextureDescriptor *td = [MTLTextureDescriptor
        texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                    width:W height:H mipmapped:NO];
    td.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    id<MTLTexture> sceneT = [_device newTextureWithDescriptor:td];
    id<MTLTexture> postT = [_device newTextureWithDescriptor:td];
    MTLTextureDescriptor *sd = [MTLTextureDescriptor
        texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                    width:W height:H mipmapped:NO];
    sd.usage = MTLTextureUsageShaderRead;
    sd.storageMode = MTLStorageModeManaged;
    id<MTLTexture> staging = [_device newTextureWithDescriptor:sd];

    for (int i = 0; i < kSceneCount; i++) {
        uint32_t seed = 0x1234567u + (uint32_t)i * 777u;
        float par[8], pal[12];
        SNSeedScene(i, seed, par, pal);
        SNUniforms u;
        memset(&u, 0, sizeof(u));
        u.res[0] = W; u.res[1] = H;
        u.time = 5.0f + i; u.sceneTime = 2.0f; u.beat = 4.5f;
        u.bass = 0.55f; u.flash = 0.0f; u.seed = 0.42f; u.energy = 0.8f;
        memcpy(u.par, par, sizeof(par));
        memcpy(u.pal, pal, sizeof(pal));
        memcpy(_uni.contents, &u, sizeof(u));

        id<MTLCommandBuffer> cmd = [_queue commandBuffer];
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
        rp.colorAttachments[0].texture = sceneT;
        rp.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
        rp.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:rp];
        [enc setRenderPipelineState:_ps[i]];
        [enc setFragmentBuffer:_uni offset:0 atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];

        rp.colorAttachments[0].texture = postT;
        enc = [cmd renderCommandEncoderWithDescriptor:rp];
        [enc setRenderPipelineState:_postPS];
        [enc setFragmentBuffer:_uni offset:0 atIndex:0];
        [enc setFragmentTexture:sceneT atIndex:0];
        [enc setFragmentSamplerState:_sampler atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];

        id<MTLBlitCommandEncoder> bl = [cmd blitCommandEncoder];
        id<MTLTexture> src = getenv("SN_BLIT") ? sceneT : postT;
        [bl copyFromTexture:src sourceSlice:0 sourceLevel:0
                sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(W, H, 1)
                 toTexture:staging destinationSlice:0 destinationLevel:0
            destinationOrigin:MTLOriginMake(0, 0, 0)];
        [bl endEncoding];
        [cmd commit];
        [cmd waitUntilCompleted];

        size_t len = (size_t)W * H * 4;
        uint8_t *buf = (uint8_t *)malloc(len);
        [staging getBytes:buf bytesPerRow:W * 4 fromRegion:MTLRegionMake2D(0, 0, W, H)
               mipmapLevel:0];
        for (int p = 0; p < W * H; p++) {           // BGRA → RGBA
            uint8_t b = buf[p * 4], r = buf[p * 4 + 2];
            buf[p * 4] = r; buf[p * 4 + 2] = b;
        }
        char path[512];
        snprintf(path, sizeof(path), "%s_%02d.png", prefix.UTF8String, i);
        savePNG(path, W, H, buf);
        free(buf);
        fprintf(stderr, "dumped %s (%s)\n", path, kScenes[i].name);
    }
}
#endif // SN_DEVTOOLS

- (void)seedScene {
    _sceneIdx = (int)((_seed >> 3) % (unsigned)kSceneCount);
    float dummy[8];
    SNSeedScene(_sceneIdx, _seed, dummy, g_pal);   // par not needed on CPU
    int lo = kScenes[_sceneIdx].minBeats, hi = kScenes[_sceneIdx].maxBeats;
    _lenBeats = lo + (int)((_seed >> 16) % (unsigned)(hi - lo + 1));
    _sceneStartBeat = 0;
    _sceneStartSec = g_now;
}

- (void)nextScene {
    _seed = _seed * 1664525u + 1013904223u;
    uint32_t r = (_seed >> 8) ^ (uint32_t)(CACurrentMediaTime() * 1000.0);
    _seed |= 1;
    int avoid = _sceneIdx;
    int pick = (int)(r % (unsigned)(kSceneCount - 1));
    _sceneIdx = pick >= avoid ? pick + 1 : pick;
    float dummy[8];
    SNSeedScene(_sceneIdx, _seed, dummy, g_pal);
    int lo = kScenes[_sceneIdx].minBeats, hi = kScenes[_sceneIdx].maxBeats;
    _lenBeats = lo + (int)((_seed >> 19) % (unsigned)(hi - lo + 1));
    _flash = 1.0f;
    SNAudioCue();
    _sceneStartSec = g_now;
}

- (void)mtkView:(MTKView *)v drawableSizeWillChange:(CGSize)size {
    (void)v; (void)size;   // texture is lazily (re)created in draw
}

- (void)keyDown:(NSEvent *)e {
    unsigned short kc = e.keyCode;
    if (kc == 53) {                       // Esc — quit
        SNAudioStop();
        [NSApp terminate:nil];
        return;
    }
    if (kc == 3) {                        // F — fullscreen
        [self.window toggleFullScreen:nil];
        return;
    }
    if (kc == 124) _skipRequested = YES;  // → — skip scene
}

- (void)drawInMTKView:(MTKView *)view {
    double now = CACurrentMediaTime();
    double dt = now - _lastFrame;
    _lastFrame = now;
    g_now = now;

    float beat, bass, energy;
    SNAudioPoll(&beat, &bass, &energy);

    if (_skipRequested || (beat - _sceneStartBeat) >= _lenBeats) {
        _skipRequested = NO;
        [self nextScene];
        _sceneStartBeat = beat;
    }
    _flash = fmaxf(0.0f, _flash - (float)dt * 2.6f);

    id<MTLCommandBuffer> cmd = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> enc = nil;
    @autoreleasepool {
        id<MTLDrawable> drawable = view.currentDrawable;
        CGSize sz = view.drawableSize;

        if (!_sceneTex || _sceneTex.width != sz.width || _sceneTex.height != sz.height) {
            MTLTextureDescriptor *td = [MTLTextureDescriptor
                texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                            width:sz.width height:sz.height
                                         mipmapped:NO];
            td.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
            _sceneTex = [_device newTextureWithDescriptor:td];
        }

        SNUniforms u;
        memset(&u, 0, sizeof(u));
        u.res[0] = sz.width; u.res[1] = sz.height;
        u.time = (float)g_now;
        u.sceneTime = (float)(g_now - _sceneStartSec);
        u.beat = beat;
        u.bass = bass;
        u.flash = _flash;
        u.seed = (float)((_seed & 0xFFFFFF) / 16777216.0f);
        float par[8]; float pal[12];
        SNSeedScene(_sceneIdx, _seed, par, pal);
        memcpy(u.par, par, sizeof(par));
        memcpy(u.pal, pal, sizeof(pal));
        u.energy = energy;
        memcpy(_uni.contents, &u, sizeof(u));

        // pass 1: scene → texture
        MTLRenderPassDescriptor *rp = view.currentRenderPassDescriptor;
        rp.colorAttachments[0].texture = _sceneTex;
        rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
        enc = [cmd renderCommandEncoderWithDescriptor:rp];
        [enc setRenderPipelineState:_ps[_sceneIdx]];
        [enc setFragmentBuffer:_uni offset:0 atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];

        // pass 2: CRT post → drawable (fresh descriptor, pre-set to drawable)
        MTLRenderPassDescriptor *rp2 = view.currentRenderPassDescriptor;
        rp2.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
        enc = [cmd renderCommandEncoderWithDescriptor:rp2];
        [enc setRenderPipelineState:_postPS];
        [enc setFragmentBuffer:_uni offset:0 atIndex:0];
        [enc setFragmentTexture:_sceneTex atIndex:0];
        [enc setFragmentSamplerState:_sampler atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];

        [cmd presentDrawable:drawable];
    }
    [cmd commit];

    static int frames = 0;
    if (getenv("SN_DEBUG") && (++frames % 120) == 0)
        fprintf(stderr, "frames: %d\n", frames);
}
@end

// ---------------------------------------------------------------------------
// App delegate — window, ribbon overlay, lifecycle
// ---------------------------------------------------------------------------
@interface SNAppDelegate : NSObject <NSApplicationDelegate>
@property(nonatomic, strong) NSWindow *window;
@end

@implementation SNAppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    NSRect frame = NSMakeRect(0, 0, 1280, 720);
    self.window = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                            NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    self.window.title = @"SUPERNOVA";
    [self.window center];

    SNView *view = [[SNView alloc] initWithFrame:frame];
    self.window.contentView = view;

    SNRibbonView *ribbon = [[SNRibbonView alloc] initWithFrame:view.bounds];
    ribbon.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [view addSubview:ribbon];
    [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0
                                     target:ribbon
                                   selector:@selector(setNeedsDisplay)
                                   userInfo:nil
                                    repeats:YES];

    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:view];
    [NSApp activateIgnoringOtherApps:YES];
    SNAudioStart();
}

- (void)applicationWillTerminate:(NSNotification *)note {
    SNAudioStop();
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {
    return YES;
}
@end

// ---------------------------------------------------------------------------
int main(int argc, char **argv) {
    (void)argc; (void)argv;
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        SNAppDelegate *del = [[SNAppDelegate alloc] init];
        app.delegate = del;
        [app run];
    }
    return 0;
}
