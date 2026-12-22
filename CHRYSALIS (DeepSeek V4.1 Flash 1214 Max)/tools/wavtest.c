// Offline WAV renderer for synth development and audio verification.
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <math.h>
#include "../src/synth.h"

static void w16(FILE *f, int v) { fputc(v & 255, f); fputc((v >> 8) & 255, f); }
static void w32(FILE *f, uint32_t v) { w16(f, v & 65535); w16(f, (v >> 16) & 65535); }

int main(int argc, char **argv) {
    const char *path = argc > 1 ? argv[1] : "chrysalis.wav";
    double seconds = argc > 2 ? atof(argv[2]) : 140.0;
    double t0 = argc > 3 ? atof(argv[3]) : 0.0;
    int frames = (int)(seconds * SAMPLE_RATE);
    synth_init(&GS);
    if (t0 > 0.0) synth_seek(&GS, (float)(t0 / BEAT_SEC));
    FILE *f = fopen(path, "wb");
    if (!f) { perror(path); return 1; }
    uint32_t data = (uint32_t)frames * 4;
    fwrite("RIFF", 1, 4, f); w32(f, 36 + data); fwrite("WAVEfmt ", 1, 8, f);
    w32(f, 16); w16(f, 1); w16(f, 2); w32(f, SAMPLE_RATE); w32(f, SAMPLE_RATE * 4); w16(f, 4); w16(f, 16);
    fwrite("data", 1, 4, f); w32(f, data);
    float buf[4096 * 2];
    int left = frames;
    while (left > 0) {
        int n = left > 4096 ? 4096 : left;
        synth_render(&GS, buf, n);
        for (int i = 0; i < n * 2; i++) {
            float x = buf[i];
            if (x > 1.f) x = 1.f; if (x < -1.f) x = -1.f;
            int v = (int)(x * 32767.f + (x >= 0 ? 0.5f : -0.5f));
            w16(f, v);
        }
        left -= n;
    }
    fclose(f);
    fprintf(stderr, "wrote %s (%.1f s, %.3f beats)\n", path, seconds, (double)GS.n / SAMPLES_PER_BEAT);
    return 0;
}
