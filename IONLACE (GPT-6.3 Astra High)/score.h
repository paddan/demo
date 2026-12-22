#pragma once
#include <stdint.h>
#include <math.h>

// IONLACE • The synth and the camera each advance a copy of this score.
// Time at 128 BPM is exactly representable in integer samples.
using U64 = uint64_t;
using U32 = uint32_t;
constexpr int Rate = 48000, Beat = 22500, Tick = Beat / 4;
constexpr float Tau = 6.28318530718f;
static U64 Run;

inline U64 scramble(U64 n) {
    n = (n ^ (n >> 30)) * 0xbf58476d1ce4e5b9ull;
    n = (n ^ (n >> 27)) * 0x94d049bb133111ebull;
    return n ^ (n >> 31);
}
inline float unit(U64 seed, int lane) {
    return (scramble(seed + 0x9e3779b97f4a7c15ull * lane) >> 40) * (1.f / 16777216);
}
inline float sat(float x) {
    return fminf(1, fmaxf(0, x));
}
inline float smooth(float x) {
    x = sat(x);
    return x * x * (3 - 2 * x);
}

enum Space {
    Weave,
    Runway,
    Sounding,
    Fracture,
    Tracer,
    Facet,
    Anemone,
    Well,
    Towers,
    Calyx,
    Current,
    Armillary,
    Ray,
    Aeolian,
    Engine,
    Crown,
    Count
};
struct Part {
    U64 key, number, start;
    int length, space, colour, form, attitude, degree, octave;
    float f(int id) const { return unit(key, id); }
    int pick(int id, int n) const { return int(f(id) * n); }
    int pitch(int i) const {
        static constexpr int scales[][7] = {
            {0, 2, 3, 5, 7, 8, 10}, {0, 2, 3, 5, 7, 9, 10}, {0, 2, 3, 5, 7, 8, 11}, {0, 2, 4, 6, 7, 9, 11}};
        int j = i + 70;
        return octave + 12 * (j / 7 - 10) + scales[degree][j % 7];
    }
    int chord(int bar) const {
        static constexpr int seq[][8] = {{0, 5, 2, 6, 0, 3, 5, 6}, {5, 6, 0, 2, 3, 5, 0, 0},
                                         {0, 2, 3, 5, 0, 6, 5, 3}, {3, 5, 0, 6, 3, 2, 5, 6},
                                         {0, 0, 5, 5, 2, 2, 6, 3}, {0, 4, 5, 3, 0, 2, 6, 4},
                                         {0, 1, 5, 0, 3, 6, 0, 4}, {2, 6, 0, 3, 2, 4, 5, 6}};
        return seq[number ? pick(30, 8) : 0][bar % 8];
    }
    bool kick(int i) const {
        int q = i % 16;
        if (i >= length * 4 - 2) return false;
        if (attitude == 0) return q == 0 && (i % 32 == 0 || space == Sounding);
        if (attitude == 1) return q == 0 || q == 10 || (q == 7 && (i & 16));
        return q % 4 == 0 || (q == 14 && (i & 48) == 48);
    }
    bool snare(int i) const { return attitude == 1 ? i % 16 == 8 : attitude > 1 && i % 8 == 4; }
    float energy(int i) const {
        float swell = .5f + .5f * cosf((i / (4.f * length)) * Tau + f(1257) * Tau);
        if (!attitude) return .08f + .16f * swell;
        if (attitude == 1) return .30f + .55f * swell;
        float amount = .52f + .48f * swell;
        return attitude == 3 ? fmaxf(amount, .84f) : amount;
    }
    int arpeggio(int i) const {
        if (i < 0 || i >= length * 4 - 2) return 0;
        if (attitude < 2 && f(1600 + i) >= energy(i)) return 0;
        bool play =
            !(i & 1) ? ((i & 7) == 2 || f(53 + i % 32) < .77f) : (attitude == 3 && f(53 + i % 32) < .5f);
        if (!play) return 0;
        static constexpr int ladder[][8] = {{0, 4, 7, 8, 4, 2, 7, 4},
                                            {7, 4, 2, 0, 2, 6, 7, 8},
                                            {4, 7, 8, 11, 9, 7, 4, 2},
                                            {2, 7, 4, 9, 4, 7, 8, 7}};
        int pos = (i % 16 / 2 + (i / 16 % 2) * pick(94, 4)) % 8;
        int n = pitch(chord(i / 16) + ladder[pick(92, 4)][pos]) + 24;
        if (n > 88) n -= 12;
        return n + (i & 1) * 12;
    }
};
struct Score {
    Part s{}, last{};
    int recent[9] = {-1, -1, -1, -1, -1, -1, -1, -1, -1};
    void next() {
        last = s;
        if (s.length) {
            s.start += s.length;
            ++s.number;
        }
        s.key = scramble(Run + 0xd1342543de82ef95ull * s.number);
        // An overture, then a constrained walk. No playlist to rewind.
        if (!s.number)
            s.space = Weave;
        else if (s.number == 1)
            s.space = Runway;
        else if (s.number == 2)
            s.space = Sounding;
        else
            for (int i = 101;; ++i) {
                int k = s.pick(i, Count);
                bool ok = true;
                for (int r : recent)
                    if (r == k) ok = false;
                if (ok) {
                    s.space = k;
                    break;
                }
            }
        for (int i = 8; i > 0; --i)
            recent[i] = recent[i - 1];
        recent[0] = s.space;
        static constexpr int durations[] = {16, 16, 24, 24, 32, 32, 40};
        s.length = s.number > 2 ? durations[s.pick(1, 7)] : (s.number == 1 ? 16 : 24);
        s.form = s.pick(2, 6);
        s.colour = s.pick(3, 10);
        if (s.colour == last.colour) s.colour = 10;
        s.attitude = s.pick(4, 4);
        if (s.space == Runway || s.space == Towers || s.space == Facet) s.attitude = 3;
        if (s.space == Sounding || s.space == Well || s.space == Ray) s.attitude = s.pick(5, 2);
        if (!s.number) {
            s.form = s.pick(6, 2);
            s.attitude = 2;
            s.colour = s.pick(7, 3);
        }
        if (s.number == 1) s.colour = 3 + s.pick(7, 3);
        if (s.number == 2) s.colour = 6 + s.pick(7, 4);
        if (s.space == Engine) s.attitude = 3;
        U64 phrase = scramble(Run + (s.number / 4) * 457);
        s.degree = (s.number < 3) ? 0 : int(unit(phrase, 43) * 4);
        // Change roots via the circle of fifths, after a group of scenes.
        s.octave = 33 + (int(unit(phrase, 54) * 4) * 7 + int(unit(Run, 23) * 6)) % 12 - 5;
    }
    const Part& at(U64 beat) {
        while (!s.length || beat >= s.start + s.length)
            next();
        return s;
    }
};
