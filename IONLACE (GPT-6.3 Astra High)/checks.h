// Compiled only by the optional verification targets.
#include <algorithm>
#include <vector>
#include <cassert>
#include <bit>
static bool finiteValue(float x) {
    // Bit test works even with the performance build's fast-math flags.
    return (std::bit_cast<U32>(x) & 0x7f800000u) != 0x7f800000u;
}
static int validate() {
    Score score;
    unsigned tally[Count] = {};
    std::vector<U64> keys;
    for (U64 i = 0; i < 1000000; ++i) {
        auto older = score;
        score.next();
        auto& s = score.s;
        for (int r : older.recent)
            assert(r != s.space);
        assert(s.number == i && s.start == older.s.start + older.s.length);
        assert(s.form >= 0 && s.form < 6 && s.colour < 11 && s.colour >= 0 && s.space >= 0 &&
               s.space < Count);
        ++tally[s.space];
        keys.push_back(s.key);
        const Frame f = direct(s, s.start + s.f(782) * s.length, 7680, 3240);
        for (float4 v : {f.eye, f.X, f.Y, f.Z, f.notes, f.t, f.hit})
            for (int j = 0; j < 4; ++j)
                assert(finiteValue(v[j]));
        assert(f.t.z >= 0 && f.t.z <= 1);
    }
    for (unsigned n : tally)
        assert(n > 0);
    std::sort(keys.begin(), keys.end());
    assert(std::adjacent_find(keys.begin(), keys.end()) == keys.end());
    printf("1M distinct scene keys over %.2f simulated days. Family history and camera checks passed.\n",
           score.s.start * Beat / double(Rate) / 86400.);
    synth.init();
    float block[2 * 500];
    double energy = 0, peak = 0;
    for (int i = 0; i < 60 * 96 * 10; i++) {
        synth.render(block, 500);
        for (float x : block) {
            assert(finiteValue(x));
            energy += x * x;
            peak = fmax(peak, fabs(x));
        }
    }
    assert(peak < 1. && peak > .05);
    printf("10 minutes of stereo sound. Peak %.4f, RMS %.6f\n", peak, sqrt(energy / (60. * 10 * 2 * Rate)));
    [NSApplication sharedApplication];
    auto m = NSScreen.screens.firstObject;
    auto dim = [m convertRectToBacking:m.frame].size;
    allocate(dim.width ?: 7680, dim.height ?: 3240);
    printf("%s at %d x %d pixels, mean offscreen GPU time in ms\n", gpu.name.UTF8String, W, H);
    Score shots;
    for (int i = 0; i < Count; i++) {
        shots.next();
        auto s = shots.s;
        s.space = i;
        double total = 0;
        for (int j = 0; j < 32; j++)
            @autoreleasepool {
                double t = s.start + j * .21;
                CB buffer = draw(ready[0], s, t, &shots.last);
                [buffer commit];
                [buffer waitUntilCompleted];
                if (buffer.error) {
                    NSLog(@"%@", buffer.error);
                    return 1;
                }
                total += buffer.GPUEndTime - buffer.GPUStartTime;
            }
        printf("%2d  %.3f\n", i, 1000. * total / 32);
    }
    return 0;
}
static void measure(id<CAMetalDrawable> drawable, NSWindow* w) {
    static std::atomic<int> shown;
    static std::atomic<double> first, last;
    static int i;
    [drawable addPresentedHandler:^(id<MTLDrawable> d) {
        if (!d.presentedTime) return;
        if (!first.load()) first = d.presentedTime;
        last = d.presentedTime;
        ++shown;
    }];
    if (++i == 1590 || CACurrentMediaTime() - start > 18) {
        double duration = last - first;
        printf("%d x %d  %.2f Hz target  %.2f callbacks/s  %.2f displayed fps  audio clock %s\n", W, H,
               linker.preferredFrameRateRange.maximum, i / (CACurrentMediaTime() - start),
               duration > 0 ? (shown - 1) / duration : 0., origin.load() ? "active" : "inactive");
        fflush(stdout);
        auto esc = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                    location:NSZeroPoint
                               modifierFlags:0
                                   timestamp:0
                                windowNumber:w.windowNumber
                                     context:nil
                                  characters:@"\e"
                 charactersIgnoringModifiers:@"\e"
                                   isARepeat:NO
                                     keyCode:53];
        [NSApp postEvent:esc atStart:YES];
    }
}
