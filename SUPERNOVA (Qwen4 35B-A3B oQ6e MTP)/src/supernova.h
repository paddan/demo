// SUPERNOVA — shared definitions
// An endless demo: 12 procedural scene generators, generative chiptune,
// beat-synced visuals. Every scene instance is re-seeded: new palette,
// new parameters, new music. No repetition, ever. Esc quits.

#pragma once
#include <stdint.h>

// ---------------------------------------------------------------------------
// Uniform block uploaded once per frame (128 bytes)
// ---------------------------------------------------------------------------
typedef struct {
    float res[2];        // 0: drawing area size in px
    float time;          // 2: seconds since demo start
    float sceneTime;     // 3: seconds since current scene started
    float beat;          // 4: musical position in beats (fractional)
    float bass;          // 5: kick-drum energy 0..1 (drives visual pulse)
    float flash;         // 6: scene-change flash 0..1
    float seed;          // 7: per-scene random seed 0..1
    float par[8];        // 8..15:  scene-specific random parameters
    float pal[12];       // 16..27: palette, 4 x RGB
    float energy;        // 28: overall music energy 0..1
    float _pad[3];       // 29..31
} SNUniforms;

// ---------------------------------------------------------------------------
// Palettes: 4 RGB colors each, curated for that 80s-neon-on-black feel.
// ---------------------------------------------------------------------------
extern const float kPalettes[][12];
extern const int   kPaletteCount;

// ---------------------------------------------------------------------------
// Scenes
// ---------------------------------------------------------------------------
typedef struct {
    const char *name;        // display name
    const char *fn;          // MSL fragment function
    int         minBeats;    // scene length range, in beats
    int         maxBeats;
} SNScene;

extern const SNScene kScenes[];
extern const int     kSceneCount;

// Fill scene parameters from a seed (par[0..7]) — different per scene type.
void SNSeedScene(int sceneIndex, uint32_t seed, float par[8], float pal[12]);

// ---------------------------------------------------------------------------
// Audio engine (generative chiptune, sample accurate)
// ---------------------------------------------------------------------------
void SNAudioStart(void);
void SNAudioStop(void);
// Called from the render thread; returns beat position, bass energy, overall
// energy and fires true once per scene-change cue (audio wants a flash too).
void SNAudioPoll(float *beat, float *bass, float *energy);
// Ask the music for a transition accent (crash + fill) right now.
void SNAudioCue(void);
// Current bar/section info for the scheduler.
int SNAudioSectionBeats(void); // beats per music section (varies)