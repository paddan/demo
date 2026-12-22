# CHRYSALIS

**The demo that evolves.**

A 1984 home computer wakes up, dreams itself through four ages of real-time computer graphics and sound, becomes a cosmic particle butterfly, and folds back into a blinking CRT.

Everything is generated live in one native Apple-silicon executable:

- **86,464 bytes** (limit: 100,000), ad-hoc signed, zero third-party libraries.
- **C11** host driving Cocoa, Metal and Audio Queue Services through the Objective-C runtime; all GPU programs are embedded Metal Shading Language, compiled at launch.
- No textures, no samples, no image files, no data files. Only the executable is needed at runtime.
- 112 BPM, 48 kHz stereo, 64 bars, about 2 min 19 s, then the program exits by itself.

![CHRYSALIS contact sheet](gallery/00-contact-sheet.jpg)

## Run it

```sh
cd ~/projects/demo/CHRYSALIS
./CHRYSALIS          # full screen (the intended way to watch)
./CHRYSALIS -w       # 1280 x 720 window (for testing or a second screen)
```

**Esc** or **Q** quits. The show ends by itself after about 2:19.

| Flag | Meaning |
|---|---|
| `-w` | play in a 1280 x 720 window |
| `-m` | mute (picture still runs) |
| `-l` | loop forever |
| `-t <seconds>` | start at a given time (picture and sound seek together) |
| `-q <seconds>` | quit after that many wall-clock seconds |
| `-v` | print fps, GPU milliseconds, adaptive resolution and beat to stderr |

**Warning:** flashing lights, rapid motion and loud stereo sound. Start at a comfortable volume.

## The idea

Most 80s demos show off one machine. CHRYSALIS is about the *evolution of wonder itself*.

The same butterfly appears first as a 16-colour pixel sprite in a chunky 8-bit screen, then as a wireframe vector object in a neon tunnel, then as a raymarched chrome-and-stained-glass creature rising over a sunset sea, and finally as a 570,000-particle constellation inside a cosmic halo. Each time the rendering changes, the music evolves with it: dry three-voice pulse chiptune grows into gated snares, analogue-style bass, supersaw pads, FM bells, ping-pong delay, a huge stereo hall and sidechain pumping. At the very end the modern image literally de-evolves into pixels and scanlines again, hands over to the 1984 CRT, and switches off with a collapsing scanline.

New ideas in this piece:

- **An evolving renderer as a story device.** One "era" look (virtual pixel grid, palette quantisation, CRT barrel warp, scanlines, chromatic aberration, grain, bloom, feedback trails) morphs continuously from 8-bit to HDR and back. The move from Age II to Age III is a continuous 8-beat dissolve from 540-row quantised pixels into native-resolution raymarching.
- **A shared species in four dimensions.** The pixel sprite, the projected 3D wireframe, the raymarched SDF, and the GPU point cloud all sample the same two rotated ellipse wing lobes, so the audience watches one character change its body while keeping its soul.
- **A particle butterfly with a silhouette.** An additive point-sprite pass alone disappears over a bright sun, so a three-quarter-opacity dark occluder pass is drawn underneath the same particles; the colour glows on top of its own shadow. In Apotheosis, 500,000 particles condense out of a swirling dust cloud into the wings.
- **A flower portal tunnel.** Raymarched repeating rings of ten glass petals (two layers, inner and outer neon torus) with independently animated tilt, glowing filigree, near-hit phase-through, and accelerating camera for the build.
- **Feedback with restraint.** Ping-pong HDR history buffers add temporal trails, but only highlights feed back strongly; mid-tones are attenuated so the image does not turn into a wall of light.
- **One continuous clock.** Picture and every synth voice run on the same 112 BPM timeline. In live playback the visual beat is driven by the audio device's sample clock, not by wall time.

## The journey

At 112 BPM a beat is 0.5357 s and a bar is 2.1429 s. Total show: 64 bars, 259 beats (138.75 s), then exit.

| Time | Beats / bars | Age | Picture | Sound |
|---|---|---|---|---|
| 0:00–0:08.6 | 0–16 / 0–3 | **Boot** | CRT power-on collapse, cobalt border, blue boot text, segmented tape-loading bar, rainbow pixel butterfly and title on the splash screen. 480×270 virtual grid, ordered dithering, barrel warp, scanlines. | Tape hiss, mains hum, data chirps, loader blips, rising pulse arpeggio and pickup lead. |
| 0:08.6–0:25.7 | 16–48 / 4–11 | **Age I · Raster Dream** | Full-bleed 8-bit screen: striped pixel sun, two mountain layers, perspective checker sea with shimmering light path, seven sine-driven copper raster bars, flapping pixel butterfly with sparkle trail, sine-wave marquee scroller. | Dry chiptune: 25% pulse chip arp cycling triad at 44 Hz, pulse bass, pulse lead playing the *Chrysalis* theme, noise drums. |
| 0:25.7–0:42.9 | 48–80 / 12–19 | **Age II · Vector Dream** | 540-row, 6-level quantised, gentler CRT warp. A log-polar neon tunnel of spokes and rings with a 3D wireframe butterfly (26 vertices, 28 segments, mirrored, perspective-flapped and joint-sparkled). | Hybrid: saw/pulse lead, filtered saw arp with dotted-eighth ping-pong echo, gated snare, brighter hats, pads enter. |
| 0:42.9–1:04.3 | 80–120 / 20–29 | **Age III · Awakening** | The pixels dissolve into HD over 8 beats. Raymarched butterfly: SDF body, antennae with glowing tips, cupped stained-glass wings with a 10-fold radial vein network that ignites as it wakes. Reflected in a raymarched, wave-perturbed sea; striped setting sun, sunset stratus, stars, orbit camera, final dolly-in and white-out. | Full widescreen synthwave: 5-note × 7-saw supersaw pads, analogue bass, lush lead, FM bells, punchy drums, sidechain, hall and delay. Short half-time breakdown into the bloom. |
| 1:04.3–1:30.0 | 120–168 / 30–41 | **Age IV · Hyperbloom** | 96-step raymarch down an infinite tunnel of 10-petal glass flower portals, each with an offset inner petal ring and neon tori. Camera rolls, weaves, accelerates through the center hole; close petals phase out; six-level bloom and feedback trails. | Driving 16th-note bass, syncopated lead, dense arps, FM sparkles, toms; big two-bar riser build into Skyway. |
| 1:30.0–1:47.1 | 168–200 / 42–49 | **Age V · Skyway** | HD synthwave sky: striped giant sun, aurora curtains, layered mountain silhouettes with neon rim, fwidth-antialiased perspective neon-grid ocean with sun path. A 190,000-particle butterfly plus 36,000 dust motes flies in front of the sun with a dark occluder underlay and temporal comet trails. | The *Chrysalis Anthem* at full power: full drums, octave-jumping bass, arps, bells, wide lead and delay. |
| 1:47.1–2:04.3 | 200–232 / 50–57 | **Age VI · Apotheosis** | Deep-space nebula, starburst rays, expanding chromatic eclipse halo, dashed astrolabe ring and kick shockwaves. 500,000 particles condense from dust into a giant butterfly (70,000 more as cosmic dust). Chrome CoreText **CHRYSALIS** title with animated glint, bevel and glow; subtitle appears. Last 4.7 beats de-evolve into 8-bit pixels/dither/CRT to hand off to Reboot. | Final chorus ascent (Bb–F–C–Dm): highest lead register, octave jumps, bells, toms, big crashes, fill into the outro. |
| 2:04.3–2:17.1 | 232–256 / 58–63 | **Reboot** | Cobalt CRT returns with credits, pixel butterfly, blinking prompt: `PRESS RESET TO DREAM AGAIN`. Then `END OF TRANSMISSION`, CRT vertical collapse to a glowing horizontal line, black. | Sustained D-minor pad, descending FM bell cascade, soft sub, tape hiss, CRT hum; fades to digital silence by beat 258. |
| 2:17.1–2:18.75 | 256–259 | **Off** | Black. | Silence. Program exits. |

## Controls and timing

- Every scene boundary falls on a bar line. Scenes and synth sections are listed in [`src/score.h`](src/score.h) and [`src/show.h`](src/show.h).
- Live beat clock: the audio queue's `mSampleTime` is divided by samples-per-beat, interpolated with wall time between callbacks, and passed to the renderer. Muting falls back to wall time. Both paths use the same beat numbers.
- Seeking (`-t`) fast-forwards the synth deterministically; verified sample-exact against an uninterrupted render.

## How it is put together

```
src/
  gpu.metal    all Metal shaders: 7 scene programs, particle vertex shader, occluder,
               additive spark, feedback trail, dual-filter bloom down/up, film pass
  host.c       C11 host: AppKit/CAMetalLayer window, CoreText atlas, pipelines,
               timeline -> render uniforms, Metal passes, AudioQueue, DEV tools
  show.h       timeline, scene intervals, 1216-byte GPU uniform layout
  score.h      shared 112 BPM pattern data: kick/snare/hats, chords, energy envelopes
  synth.h      complete software synthesizer and mastering
Makefile       release (<=100 KB enforced) and DEV builds
tools/
  wavtest.c         standalone offline WAV renderer used during audio development
  analyze_audio.py  section RMS/peak/stereo analysis (standard library only)
gallery/       reference frames rendered by the DEV build (1920x1080 PNG + contact sheet)
```

### Graphics pipeline

1. **Scene** → RGBA16F at internal resolution (1280×720-ish scene ≈ 0.6–1.0 of a 5120×2160 output). The fragment shader dispatches to Age-specific code. For particle ages the scene pass continues with a dark translucent occluder (alpha-over) and then additive point sprites in the same encoder.
2. **Temporal feedback** (Ages IV–VI, disabled near the hand-off): two RGBA16F histories, ping-ponged; previous frame is zoomed, rotated and feedback-filtered.
3. **Bloom**: 6-level dual-filter pyramid (4-tap shrink, 9-tap tent grow), RGBA16F.
4. **Film** (BGRA8Unorm, capped at 5120×2160): era-dependent branch.
   - Pixel eras: integer virtual grid (270 or 540 rows, aspect-preserving), 4×4 Bayer dither into 5/7 quantisation levels, per-row scanlines, post-quantisation CRT glow.
   - Smooth eras: chromatic-aberration triple scene fetch, linear HDR bloom, ACES filmic tone map, gamma.
   - Shared: CoreText text layers (solid, gradient, animated chrome, rainbow; halo via coarse mip taps; typewriter reveal + block cursor), vignette, grain, flash, CRT barrel warp, CRT vertical collapse with glowing line, fade.
5. **Display**: `CAMetalLayer` drawable size follows the output cap; adaptive scene level (7 steps from 0.35 to 1.0) is chosen from a 4-deep ring of completed command-buffer GPU times. On an M5 Max, offscreen tests at 5120×2160 output with scene scale 0.72 measure 1.4–4.5 ms GPU per frame across all ages; live runs on the 120 Hz display measured roughly 90–120 fps, typically 110+ outside the busiest particle scenes.

### Text

One CoreText pass at launch renders 28 rows (Avenir Next Heavy/Medium/Demi Bold, Menlo Bold/Regular) into a single R8Unorm atlas, 4096×3584, with 128 px row pitch (16 px guard bands) and mipmaps. No font files or atlases ship with the binary. The film shader positions layers in normalised screen space, preserving aspect ratio on 16:9, 16:10 and 21:9 displays.

### Sound

- **48 kHz stereo** rendered sample-by-sample in C (`src/synth.h`).
- PolyBLEP saw/pulse oscillators, TPT state-variable filters, one-pole damping, xorshift noise.
- Drum synthesis: pitch-swept sine kick with click, gated filtered-noise snare with tone body, high-passed hats, 5-partial metallic crash, sub impact, noise/oscillator riser, three toms.
- Voices: monophonic bass (pulse or saw+sub through envelope filter), stereo 3-saw lead with glide and vibrato, saw/pulse arps into a resonant filter, FM bells, 3-bank 5-note × 7-detuned-saw pad. Voice pool of 48 for arps/bells/blips.
- Effects: 3/16-note ping-pong delay with damping, 8-comb / 4-allpass stereo hall, sidechain ducking, per-era master trim automation, soft-clip output stage.
- Measured offline (`build/chrysalis-dev audio`): **0 clipped samples**, integrated loudness **−14.5 LUFS**, loudness range **6.6 LU**, true peak **−0.3 dBFS**, silent tail after beat 258.5.
- Evolution: Boot/Reboot tape hiss and CRT hum, chip-only Age I, hybrid Age II, full analogue-style ensemble from Age III onward.

### Why the executable is so small

- Release compiled with `-Oz -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables`, dead-stripped and `strip -x`'d, then ad-hoc signed.
- All DEV-only code (PNG writer, offscreen renderer, WAV writer, toggles) is excluded from the release with `#ifdef DEV`.
- Only one initialized 4-byte global existed; moving it to BSS removed a 16 KB zero-padding page from the Mach-O.
- Metal source is stripped of comments/blank lines and zlib-compressed at build time into a ~17 KB blob (from ~67 KB of source) and compiled at launch in about 0.13 s on the test machine. The compiled shader library never touches the executable.
- The 900 KB synth history and reverb buffers are BSS (zero file bytes).

## Build and verify

Requirements: Apple-silicon Mac (macOS 13+), Xcode command line tools (`clang`, Metal runtime, `codesign`), system Perl with `Compress::Zlib`. Python 3 and ffmpeg are optional, only for the analysis scripts.

```sh
make            # build release ./CHRYSALIS, strip, sign, enforce <= 100000 bytes
make check      # verify code signature and size
make dev        # build build/chrysalis-dev with offline tools
make clean
```

Release build output on this machine:

```
release: 86464 bytes
codesign + size limit OK: 86464 bytes
```

### DEV tools

```sh
./build/chrysalis-dev shot  <seconds> <out.png> [w h [sceneScale]]
./build/chrysalis-dev sheet <out.png> <cols> <rows> <w> <h> <t0> <dt> [sceneScale]
./build/chrysalis-dev audio <out.wav> [seconds] [startSeconds]
./build/chrysalis-dev bench <seconds> [w h [sceneScale]]
python3 tools/analyze_audio.py build/final_mix.wav
```

Example verification performed for this release:

- `make check`: ad-hoc signature valid; binary **86,464 bytes**.
- 16-frame 16:9 contact sheet and 8-frame 21:9 contact sheet rendered offscreen with the DEV renderer, covering every age plus both CRT transitions.
- `audio`: 140 s WAV, 48 kHz stereo, 0 clipped samples, −14.5 LUFS, −0.3 dBTP, −∞ dBFS after beat 258.5.
- Seek consistency: 4 s rendered after seeking to 60 s is bit-identical to the same 4 s slice of an uninterrupted render (max sample difference 0).
- Live windowed tests (`-w`, never full screen): audio clock advanced at 1.867 beats/s (112 BPM); start jumps via `-t` landed on the right beat; a run starting at t=128 s exited by itself at the end in 10.93 s; all runs returned exit code 0.
- 5120×2160 output benchmark at scene scale 0.72: boot 1.4 ms, vector 4.5 ms, awakening 1.4 ms, hyperbloom 2.3 ms, skyway 1.6 ms, apotheosis 3.3 ms, reboot 0.9 ms GPU time.

## Notes and limitations

- Built for and tested on Apple-silicon macOS. The binary is arm64 Mach-O; an Intel build was not produced.
- Full-screen mode takes over the display, hides the pointer and keeps the display awake; on a multi-display or notch Mac, behaviour follows the main screen frame. For any automated test, use `-w -m -q N`.
- `-t` seeks the visual timeline instantly; when starting mid-show the feedback trails need about a second to accumulate.
- The synth is sample-deterministic and the show's arrangement is fixed, by design, so the 64-bar arc lands on the same beat every time.
- The DEV build exceeds 100 KB; only the release `CHRYSALIS` is the deliverable and is size-checked by `make`.
