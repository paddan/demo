# AEON

An open-ended audiovisual demo for Apple silicon Macs. All music and images
are synthesized during playback. Only the executable is needed to run it.

## Play

```sh
~/projects/demo/AEON/AEON
```

**Esc** ends the show. Add `-w` to play in a window. In full screen, AEON
asks macOS to keep the display awake during playback. The demo contains
flashing lights and rapid movement. Start at a comfortable listening level.

## The journey

The title plays once. The program then generates scenes lasting 16, 24 or
32 beats, blending them over two beats. Each launch draws a new seed.
The music and graphics use the same timeline at 128 BPM.

The generator pairs twelve environments with twelve families of animated
forms, and keeps each out of the three following scenes. For each pairing,
it walks through 384 combinations of lighting palette, camera arrangement
and transition. That gives 55,296 distinct combinations in the first
7.2 days after the title. Individual effects and instruments recur. There
is no scheduled ending, replay or reset. After those combinations have
been used, the unique shot counter continues to vary the geometry, motion,
lighting and score. Like any finite program, AEON cannot promise literally
infinite uniqueness.

## Source

* `main.c` drives AppKit, Metal and Audio Queue Services from C11. The
  release loads its compressed shader source directly from the executable.
* `journey.h` generates the arrangement using a 64-bit shot identity. Both
  the renderer and synthesizer can seek to an arbitrary point independently.
* `light.metal` contains the procedural landscapes, point clouds, ray-marched
  forms, title lettering, transitions and HDR bloom. The particle pass
  computes up to 245,760 positions per frame on the GPU.
* `music.h` generates a 48 kHz stereo score. The current scene controls
  voicings, bass, percussion, arpeggios, sliding leads, synthesized vowels
  and spatial effects. Oscillators keep local phase across scene boundaries.

## Rebuild and test

Run `make` from this directory with Apple's command line tools installed.
The build uses system Perl and zlib, verifies the ad hoc code signature
and enforces the 100,000-byte limit. Only the release has that size limit.

* `make verify` checks the scheduler, cooldowns and long-range audio seeks.
* `make live && ./live -w` runs a muted background test for 135 seconds,
  then sends an Esc event to its own window and checks the exit path.
* `make proof` builds an offline renderer. Run `SEED=173 ./proof 1280 6 94 118`
  to generate PPM frames from those beats. Run `./proof > mix.f32` to
  capture a two-minute audio sample as interleaved stereo float32.
