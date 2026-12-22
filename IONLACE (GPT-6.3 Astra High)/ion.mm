#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/HostTime.h>
#include <atomic>
#include <zlib.h>
#include "synth.h"
#include "director.h"
#include "build/shader.h"

using Tex = id<MTLTexture>;
using PS = id<MTLRenderPipelineState>;
using RE = id<MTLRenderCommandEncoder>;
using CB = id<MTLCommandBuffer>;
constexpr auto HDR = MTLPixelFormatRG11B10Float, SDR = MTLPixelFormatBGRA8Unorm,
               Z32 = MTLPixelFormatDepth32Float;
static id<MTLDevice> gpu;
static id<MTLCommandQueue> queue, presenter;
static id<MTLEvent> produced, retired;
static U64 sequence;
static id<MTLLibrary> library;
static id<MTLDepthStencilState> zwrite, zread;
static id<MTLComputePipelineState> sweep;
static id<MTLBuffer> grid, spines;
static PS sky, prism, rail, earth, block, trace, dust, down, screen, core, halation;
static Tex ready[3], field, tail, halo, depth, fuzz, glow[5];
static Score director;
static CAMetalLayer* layer;
static CAMetalDisplayLink* linker;
static AudioUnit output;
static std::atomic<double> origin(0);
static std::atomic<bool> playing(false);
static double start;
static int W, H;
static void check(id obj, NSError* e) {
    if (!obj) {
        fprintf(stderr, "IONLACE %s\n", e ? e.localizedDescription.UTF8String : "Metal unavailable");
        exit(1);
    }
}
static Tex target(int w, int h, MTLPixelFormat fmt) {
    auto d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:w height:h mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget;
    if (fmt != Z32) d.usage |= MTLTextureUsageShaderRead;
    d.storageMode = fmt == Z32 ? MTLStorageModeMemoryless : MTLStorageModePrivate;
    Tex t = [gpu newTextureWithDescriptor:d];
    if (!t) {
        fprintf(stderr, "Could not allocate %d x %d pixels.\n", w, h);
        exit(1);
    }
    return t;
}
static PS make(NSString* vs, NSString* fs, bool z = true, bool blend = false, MTLPixelFormat fmt = HDR) {
    auto d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [library newFunctionWithName:vs];
    d.fragmentFunction = [library newFunctionWithName:fs];
    if (z) d.depthAttachmentPixelFormat = Z32;
    auto c = d.colorAttachments[0];
    c.pixelFormat = fmt;
    if (blend) {
        c.blendingEnabled = YES;
        c.sourceRGBBlendFactor = MTLBlendFactorOne;
        c.destinationRGBBlendFactor = MTLBlendFactorOne;
    }
    NSError* e = nil;
    auto p = [gpu newRenderPipelineStateWithDescriptor:d error:&e];
    check(p, e);
    [d.vertexFunction release];
    [d.fragmentFunction release];
    [d release];
    return p;
}
static void setup() {
    gpu = MTLCreateSystemDefaultDevice();
    check(gpu, nil);
    queue = [gpu newCommandQueue];
    presenter = [gpu newCommandQueue];
    uLongf len = lengthMSL;
    Bytef* bytes = (Bytef*)malloc(len);
    if (uncompress(bytes, &len, codeMSL, sizeof codeMSL) != Z_OK) exit(1);
    auto src = [[NSString alloc] initWithBytesNoCopy:bytes
                                              length:len
                                            encoding:NSUTF8StringEncoding
                                        freeWhenDone:YES];
    NSError* e = nil;
    library = [gpu newLibraryWithSource:src options:nil error:&e];
    check(library, e);
    [src release];
    auto fun = [library newFunctionWithName:@"guides"];
    sweep = [gpu newComputePipelineStateWithFunction:fun error:&e];
    check(sweep, e);
    [fun release];
    sky = make(@"flat", @"sky");
    prism = make(@"flat", @"prism");
    earth = make(@"terrain", @"sea");
    rail = make(@"rail", @"metallic");
    block = make(@"block", @"metallic");
    trace = make(@"threadV", @"silk", true, true);
    dust = make(@"dust", @"speck", true, true);
    core = make(@"flat", @"core");
    halation = make(@"flat", @"halation", false);
    down = make(@"flat", @"down", false);
    screen = make(@"flat", @"finish", false, false, SDR);
    auto d = [MTLDepthStencilDescriptor new];
    d.depthCompareFunction = MTLCompareFunctionLessEqual;
    zread = [gpu newDepthStencilStateWithDescriptor:d];
    d.depthWriteEnabled = YES;
    zwrite = [gpu newDepthStencilStateWithDescriptor:d];
    [d release];
    grid = [gpu newBufferWithLength:512 * 256 * 6 * sizeof(U32) options:MTLResourceStorageModeShared];
    auto ptr = (U32*)grid.contents;
    for (int y = 0; y < 256; y++)
        for (int x = 0; x < 512; x++) {
            U32 i = 513 * y + x;
            for (auto v : {i, i + 1, i + 513, i + 1, i + 514, i + 513})
                *ptr++ = v;
        }
    spines = [gpu newBufferWithLength:513 * 128 * 48 options:MTLResourceStorageModePrivate];
    auto nt = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                 width:512
                                                                height:512
                                                             mipmapped:NO];
    nt.usage = MTLTextureUsageShaderRead;
    nt.storageMode = MTLStorageModeShared;
    fuzz = [gpu newTextureWithDescriptor:nt];
    U32* n = (U32*)malloc(512 * 512 * 4);
    for (int i = 0; i < 512 * 512; i++)
        n[i] = U32(scramble(19833 + i));
    [fuzz replaceRegion:MTLRegionMake2D(0, 0, 512, 512) mipmapLevel:0 withBytes:n bytesPerRow:2048];
    free(n);
}
static void allocate(int w, int h) {
    if (w == W && h == H) return;
    W = w;
    H = h;
    for (auto& t : ready) {
        [t release];
        t = target(w, h, SDR);
    }
    [produced release];
    [retired release];
    produced = [gpu newEvent];
    retired = [gpu newEvent];
    sequence = 0;
    [tail release];
    [halo release];
    tail = target(W, H, HDR);
    halo = target(W / 4, H / 4, HDR);
    [field release];
    [depth release];
    field = target(W, H, HDR);
    depth = target(W, H, Z32);
    for (int i = 0; i < 5; i++) {
        [glow[i] release];
        glow[i] = target(fmax(1, W >> (2 + i)), fmax(1, H >> (2 + i)), HDR);
    }
}
static RE pass(CB cmd, Tex out, Tex z = nil) {
    auto d = [MTLRenderPassDescriptor renderPassDescriptor];
    auto c = d.colorAttachments[0];
    c.texture = out;
    c.storeAction = MTLStoreActionStore;
    c.loadAction = MTLLoadActionDontCare;
    if (z) {
        d.depthAttachment.texture = z;
        d.depthAttachment.loadAction = MTLLoadActionClear;
        d.depthAttachment.storeAction = MTLStoreActionDontCare;
    }
    return [cmd renderCommandEncoderWithDescriptor:d];
}
static Frame world(CB cmd, Tex colour, const Part& p, double beat) {
    Frame u = direct(p, beat, W, H);
    int k = p.space, coat = u.tag.w;
    int loops = 0, rows = 24, blocks = 0, threads = 0, grains = 7800;
    bool ground = false;
    switch (k) {
    case Weave:
        loops = 7 + 2 * p.pick(19, 5);
        if (coat == 1 || !p.number) threads = 112;
        if (coat == 3) blocks = 850;
        break;
    case Runway:
        loops = 14 + 2 * p.pick(19, 9);
        rows = 12;
        grains = 5400;
        if (coat % 2 == 0) blocks = 2304;
        break;
    case Sounding:
        ground = true;
        loops = 6 + p.pick(19, 12);
        grains = 2600;
        break;
    case Fracture:
        blocks = 9000 + p.pick(19, 12) * 600;
        if (coat < 3) threads = 112;
        break;
    case Tracer:
        threads = 650 + p.pick(19, 5) * 85;
        grains = 33000;
        if (coat == 4) blocks = 1800;
        break;
    case Facet:
        grains = 2100;
        break;
    case Anemone:
        loops = 72 + p.pick(19, 42);
        rows = 8;
        threads = coat < 2 ? 110 : 0;
        break;
    case Well:
        threads = 460;
        grains = 81000;
        break;
    case Towers:
        blocks = 9600;
        ground = true;
        grains = 3900;
        break;
    case Calyx:
        loops = 32 + 4 * p.pick(19, 9);
        rows = 14;
        if (coat == 3) threads = 160;
        break;
    case Current:
        ground = true;
        threads = 300;
        grains = 6000;
        break;
    case Armillary:
        loops = 14 + 2 * p.pick(19, 9);
        blocks = 2150;
        break;
    case Ray:
        loops = 92 + 2 * p.pick(19, 17);
        rows = 8;
        threads = 240;
        grains = 13000;
        break;
    case Aeolian:
        loops = 110;
        rows = 8;
        grains = 13500;
        break;
    case Engine:
        blocks = 18 * 96 * 6;
        grains = 6400;
        loops = 8;
        break;
    case Crown:
        blocks = 2000;
        threads = 525;
        grains = 10200;
        break;
    }
    u.seed.z = loops;
    u.seed.w = rows;
    if (loops) {
        auto ce = [cmd computeCommandEncoder];
        [ce setComputePipelineState:sweep];
        [ce setBytes:&u length:sizeof(u) atIndex:0];
        [ce setBuffer:spines offset:0 atIndex:1];
        [ce dispatchThreads:MTLSizeMake(513, loops, 1) threadsPerThreadgroup:MTLSizeMake(128, 1, 1)];
        [ce endEncoding];
    }
    auto r = pass(cmd, colour, depth);
    [r setVertexBytes:&u length:sizeof(u) atIndex:0];
    [r setFragmentBytes:&u length:sizeof(u) atIndex:0];
    [r setVertexBuffer:spines offset:0 atIndex:1];
    [r setFragmentTexture:fuzz atIndex:0];
    [r setVertexTexture:fuzz atIndex:0];
    [r setRenderPipelineState:(k == Facet ? prism : sky)];
    [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [r setDepthStencilState:zwrite];
    auto mesh = [&](PS pipeline, int height, int count) {
        [r setRenderPipelineState:pipeline];
        [r drawIndexedPrimitives:MTLPrimitiveTypeTriangle
                      indexCount:512 * height * 6
                       indexType:MTLIndexTypeUInt32
                     indexBuffer:grid
               indexBufferOffset:0
                   instanceCount:count];
    };
    auto sprites = [&](PS pipeline, int verts, int count) {
        [r setRenderPipelineState:pipeline];
        [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:verts instanceCount:count];
    };
    if (ground) mesh(earth, 256, 1);
    if (loops) mesh(rail, rows, loops);
    if (blocks) sprites(block, 36, blocks);
    if (k == Well) sprites(core, 3, 1);
    [r setDepthStencilState:zread];
    if (threads) {
        [r setRenderPipelineState:trace];
        [r drawPrimitives:MTLPrimitiveTypeTriangleStrip
              vertexStart:0
              vertexCount:514
            instanceCount:threads];
    }
    sprites(dust, 6, grains);
    [r endEncoding];
    return u;
}
static CB draw(Tex out, const Part& p, double beat, const Part* previous = nullptr, U64 serial = 0) {
    allocate(int(out.width), int(out.height));
    CB cmd = [queue commandBuffer];
    if (serial >= 3) [cmd encodeWaitForEvent:retired value:serial - 2];
    Frame u = world(cmd, field, p, beat);
    bool overlap = previous && previous->length && u.t.y < 1.6f;
    if (overlap)
        world(cmd, tail, *previous, beat);
    else
        u.hit.z = 0;
    RE r;
    Tex last = field;
    for (auto g : glow) {
        r = pass(cmd, g);
        [r setRenderPipelineState:down];
        [r setFragmentTexture:last atIndex:0];
        [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [r endEncoding];
        last = g;
    }
    r = pass(cmd, halo);
    [r setRenderPipelineState:halation];
    [r setFragmentTextures:glow withRange:NSMakeRange(0, 5)];
    [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [r endEncoding];
    r = pass(cmd, out);
    [r setRenderPipelineState:screen];
    [r setFragmentBytes:&u length:sizeof(u) atIndex:0];
    [r setFragmentTexture:field atIndex:0];
    [r setFragmentTexture:halo atIndex:1];
    [r setFragmentTexture:(overlap ? tail : field) atIndex:2];
    [r drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [r endEncoding];
    return cmd;
}

static CB encodeFrame(U64 serial, double beat) {
    beat = fmax(beat, double(director.s.start));
    auto& scene = director.at(U64(beat));
    CB cmd = draw(ready[serial % 3], scene, beat, &director.last, serial);
    [cmd encodeSignalEvent:produced value:serial + 1];
    return cmd;
}
static void prime(double beat, double delta) {
    [encodeFrame(0, beat) commit];
    auto second = encodeFrame(1, beat + delta);
    [second commit];
    [second waitUntilCompleted];
}

static OSStatus play(void*, AudioUnitRenderActionFlags*, const AudioTimeStamp* stamp, UInt32, UInt32 count,
                     AudioBufferList* buffers) {
    // Initialising the output device can block. Arm it before opening the
    // window, then wait for the display clock before advancing the score.
    if (!playing.load(std::memory_order_acquire)) {
        memset(buffers->mBuffers[0].mData, 0, count * 2 * sizeof(float));
        return noErr;
    }
    if (stamp->mFlags & kAudioTimeStampHostTimeValid)
        origin.store(AudioConvertHostTimeToNanos(stamp->mHostTime) * 1.e-9 - double(synth.sample) / Rate,
                     std::memory_order_relaxed);
    synth.render((float*)buffers->mBuffers[0].mData, count);
#ifdef CHECKS
    memset(buffers->mBuffers[0].mData, 0, count * 2 * sizeof(float));
#endif
    return noErr;
}
static void sound() {
    synth.init();
    AudioComponentDescription desc = {kAudioUnitType_Output, kAudioUnitSubType_DefaultOutput,
                                      kAudioUnitManufacturer_Apple, 0, 0};
    AudioStreamBasicDescription fmt = {
        Rate, kAudioFormatLinearPCM, kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, 8, 1, 8, 2, 32, 0};
    AURenderCallbackStruct cb = {play, nullptr};
    auto component = AudioComponentFindNext(NULL, &desc);
    if (!component || AudioComponentInstanceNew(component, &output) ||
        AudioUnitSetProperty(output, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &fmt,
                             sizeof fmt) ||
        AudioUnitSetProperty(output, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb,
                             sizeof cb) ||
        AudioUnitInitialize(output) || AudioOutputUnitStart(output)) {
        if (output) AudioComponentInstanceDispose(output);
        output = nullptr;
        fprintf(stderr, "Audio unavailable.\n");
    }
}
#ifdef CHECKS
#include "checks.h"
#endif
@interface Stage : NSWindow <CAMetalDisplayLinkDelegate>
@end
@implementation Stage
- (BOOL)canBecomeKeyWindow {
    return YES;
}
- (void)layoutDisplay:(NSNotification*)notification {
    NSScreen* m = NSScreen.screens.firstObject;
    if (!m) return;
    [self setFrame:m.frame display:YES];
    layer.contentsScale = m.backingScaleFactor;
    layer.drawableSize = [m convertRectToBacking:m.frame].size;
    float hz = fmin(120, m.maximumFramesPerSecond ?: 120);
    linker.preferredFrameRateRange = CAFrameRateRangeMake(hz, hz, hz);
}
- (void)stopShow {
    linker.paused = YES;
    if (output) AudioOutputUnitStop(output);
    [NSCursor unhide];
    [NSApp terminate:nil];
}
- (void)keyDown:(NSEvent*)e {
    if (e.keyCode == 53 || (e.keyCode == 12 && (e.modifierFlags & NSEventModifierFlagCommand))) {
        [self stopShow];
    }
}
- (void)metalDisplayLink:(CAMetalDisplayLink*)link needsUpdate:(CAMetalDisplayLinkUpdate*)update {
    @autoreleasepool {
        if (!start) {
            start = CACurrentMediaTime();
            playing.store(true, std::memory_order_release);
        }
        double base = origin.load(std::memory_order_relaxed);
        double beat = fmax(0., (update.targetPresentationTimestamp - (base ? base : start)) * Rate / Beat);
        double step = double(Rate) / Beat / linker.preferredFrameRateRange.maximum;
        Tex screen = update.drawable.texture;
        if (screen.width != unsigned(W) || screen.height != unsigned(H)) {
            allocate(int(screen.width), int(screen.height));
            prime(beat, step);
        }
        // Each queue owns a monotonically increasing timeline. The display
        // blits a finished frame while the renderer works two ticks ahead.
        U64 serial = sequence++;
        auto present = [presenter commandBuffer];
        [present encodeWaitForEvent:produced value:serial + 1];
        auto copy = [present blitCommandEncoder];
        [copy copyFromTexture:ready[serial % 3] toTexture:screen];
        [copy endEncoding];
        [present encodeSignalEvent:retired value:serial + 1];
#ifdef CHECKS
        measure(update.drawable, self);
#endif
        [present presentDrawable:update.drawable];
        [present commit];
        auto cmd = encodeFrame(serial + 2, beat + step * 2);
        [cmd commit];
    }
}
@end

int main(int argc, char** argv) {
    @autoreleasepool {
        arc4random_buf(&Run, sizeof Run);
        setup();
#ifdef CHECKS
        Run = 0x65DA001A43;
        if (argc == 1 || strcmp(argv[1], "--display")) return validate();
        alarm(24);
#endif
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp finishLaunching];
        auto mon = NSScreen.screens.firstObject;
        NSRect rect = mon.frame;
        auto w = [[Stage alloc] initWithContentRect:rect
                                          styleMask:NSWindowStyleMaskBorderless
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
        w.level = NSMainMenuWindowLevel + 1;
        w.opaque = YES;
        w.backgroundColor = NSColor.blackColor;
        w.releasedWhenClosed = NO;
        w.hidesOnDeactivate = NO;
        w.hasShadow = NO;
        layer = [CAMetalLayer layer];
        layer.device = gpu;
        layer.pixelFormat = SDR;
        layer.contentsScale = mon.backingScaleFactor;
        w.contentView.wantsLayer = YES;
        w.contentView.layer = layer;
        layer.drawableSize = [mon convertRectToBacking:rect].size;
        layer.displaySyncEnabled = YES;
        layer.framebufferOnly = NO;
        allocate((int)layer.drawableSize.width, (int)layer.drawableSize.height);
        float hz = fmin(120, mon.maximumFramesPerSecond ?: 120);
        sound();
        prime(0., double(Rate) / Beat / hz);
        NSApp.presentationOptions =
            NSApplicationPresentationHideDock | NSApplicationPresentationHideMenuBar;
        [w makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSApp activateIgnoringOtherApps:YES];
            [w orderFrontRegardless];
            [w makeKeyAndOrderFront:nil];
        });
        [NSCursor hide];
        linker = [[CAMetalDisplayLink alloc] initWithMetalLayer:layer];
        linker.delegate = w;
        linker.preferredFrameRateRange = CAFrameRateRangeMake(hz, hz, hz);
        linker.preferredFrameLatency = 2;
        [linker addToRunLoop:NSRunLoop.currentRunLoop forMode:NSRunLoopCommonModes];
        [NSProcessInfo.processInfo
            beginActivityWithOptions:NSActivityUserInitiated | NSActivityIdleDisplaySleepDisabled |
                                     NSActivityLatencyCritical
                              reason:@"IONLACE"];
        [NSNotificationCenter.defaultCenter addObserver:w
                                               selector:@selector(layoutDisplay:)
                                                   name:NSApplicationDidChangeScreenParametersNotification
                                                 object:nil];
        [NSApp run];
    }
    return 0;
}
