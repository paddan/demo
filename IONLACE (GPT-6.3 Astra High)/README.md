# IONLACE

An endless, real-time audiovisual demo for Apple silicon. The first notes bend metal into a knot. The camera dives through the knot and comes out over water. From there, the music chooses the route.

## Play

Run `./IONLACE` from this folder. Press **Esc** to exit.

The single executable contains the program, shaders, score and stereo synthesizer. It uses macOS 14 or newer and needs no external files or network connection. The first launch may take a moment while Metal compiles the shaders.

The demo fills the main screen. It uses the current macOS backing resolution and requests 120 Hz, capped at the display's maximum. It does not change your display settings. Motion is fast and some passages contain bright pulses.

## How it works

The generator starts with a fresh seed on each launch. Each passage gets a different 64-bit key from a non-rewinding counter. The key controls geometry, camera motion, pigments, lights, instrumentation and note choices. Sixteen visual families supply the underlying forms. Each choice after the opening excludes the preceding nine families. Motifs return in new arrangements.

At 128 BPM, one sixteenth note lasts exactly 5,625 samples at 48 kHz. The renderer follows the synth's audio clock. An arpeggio note launches a wave along a string at a position determined by its pitch. The wave displaces the surface and carries a highlight. Two worlds animate together during a change.

Metal draws full-size geometry and lighting. Smaller textures carry the glow. Two command queues share three full-resolution frame buffers, allowing presentation and rendering to overlap.

## Build and check

Run `make` with Apple's developer tools installed. The build compresses the Metal source with Python's standard library, links it into the program, signs the executable locally and checks the 100,000-byte limit.

- `make check` verifies the signature and size, simulates a million scene choices, synthesizes ten minutes of audio and times each visual family offscreen.
- `make check-display` runs a separate, muted fullscreen test. It measures presentation timestamps, checks the audio clock and sends an Escape event to its own window after 1,590 frames.

The checks live in a separate build. The regular executable has no timer or playlist endpoint.
