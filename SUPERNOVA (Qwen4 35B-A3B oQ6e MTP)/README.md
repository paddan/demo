# SUPERNOVA

**An endless demoscene production for macOS.** 80s soul, modern sleekness:
twelve procedural visual generators, a generative chiptune engine with
spaced-out stereo echo, and a CRT post-pass finish — all in a single
executable under 100 KB, with zero dependencies beyond the system frameworks.

It runs **forever**. No scene ever repeats in the same form twice: every
scene instance is re-seeded (palette, geometry, motion), every music section
is regenerated (chords, tempo, patterns), and the visuals pulse to the very
kick drum the synth is playing.

```
./supernova
```

## Controls

| Key        | Action              |
|------------|---------------------|
| `Esc`      | quit                |
| `F`        | toggle fullscreen   |
| `→`        | skip to next scene  |

## Build

```
make            # release binary:  ~97 KB
make run        # build + run
make devtools   # debug build with headless scene dump
make clean
```

Requires only Xcode command line tools (clang, macOS SDK). arm64.

## What's inside

- **12 scene generators** (MSL fragment shaders, compiled at runtime from a
  zlib-compressed source blob): starfield warp, neon tunnel, domain-warped
  plasma, synthwave horizon, metaball plasma blobs, Julia fly-through,
  mirrored kaleidoscope mandala, wireframe terrain with fake relief,
  burning-ship fractal, raymarched chrome blob, aurora curtains,
  spiral vortex.
- **Generative chiptune** (CoreAudio, sample-accurate): four-on-the-floor
  kick with sidechain pump, snares, hats, saw bass, pulse arpeggio with
  ping-pong pan, detuned pads, lead motif, crashes and fills. Chord
  progressions, tempo (118–132 BPM) and patterns are re-rolled every section
  from a xorshift PRNG. Stereo dotted-eighth feedback echo with cross-feed
  gives the space; voices auto-pan.
- **Beat sync**: the audio thread publishes beat position and kick energy to
  lock-free atomics; every shader reads them, so flashes, pulses and
  aberration breathe with the music. Scene changes fire a crash + fill cue.
- **CRT post-pass**: barrel distortion, beat-reactive chromatic aberration,
  scanlines, aperture grille, vignette, film grain, scene-change flash.
- **No repetition**: scenes are chosen by a seeded LCG chain that also drives
  per-scene parameters and a 12-palette neon set with per-instance hue drift.
  Music sections mutate the same way. The combination is effectively unique
  per second of runtime.

## Layout

```
src/supernova.h   shared structs, scene table, audio API
src/main.mm       app, Metal renderer, scheduler, CRT pass, ribbon scroller
src/audio.mm      CoreAudio generative chiptune engine
src/shaders.msl   all MSL scene sources (prelude + 13 entries)
src/shaders.mm    zlib blob loader (build/shaderblob.h)
tools/pack.c      build-time compressor: msl -> C header
```

## Dev tools

- `SN_DUMP=<prefix> ./build/supernova-dev` — renders every scene offscreen
  to `<prefix>_NN.png` and exits (verification without a screen).
- `SN_DEBUG=1` — prints audio/render-loop heartbeats to stderr.
- `SN_BLIT=1` with `SN_DUMP` — dump raw scene pass instead of post-processed.