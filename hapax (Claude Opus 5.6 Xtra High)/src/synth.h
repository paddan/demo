// audio engine: owns the clock everything else follows
#pragma once
#include <stdint.h>
typedef struct{float beat,pan,pitch,vel;int type;}Ev;          // type 0 note, 1 kick, 2 snare
typedef struct{uint32_t seed;float energy,bright,wet;int root,scale;float bpm;}Song;
extern volatile double S_beat;extern double S_bps;               // beat clock
extern volatile double S_cross,S_next;extern volatile int S_quit; // beat of the next world entry
extern Song S_song[2];                                            // [0] playing, [1] coming
extern float S_echo[32],S_echop[32];                              // wall distances and pans from the picture
void S_init(uint32_t seed);void S_render(float*o,int n);int S_event(Ev*e);
