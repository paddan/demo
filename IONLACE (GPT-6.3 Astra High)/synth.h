#pragma once
#include "score.h"
#include <initializer_list>

// The audio unit pulls interleaved floats. All allocation and wavetable
// generation happen before playback. No locks, I/O or timers on this thread.
struct Stereo {
    float l, r;
    Stereo operator+(Stereo b) const { return {l + b.l, r + b.r}; }
    Stereo operator*(float v) const { return {l * v, r * v}; }
    Stereo flip() const { return {r, l}; }
};
constexpr int Table = 16384;
static float sine[Table];
inline float wave(float p) {
    return sine[int(p * Table) & (Table - 1)];
}
inline float phase(float& p, float d) {
    p += d;
    p -= int(p);
    return p;
}
inline float hz(int midi) {
    return 440.f / Rate * exp2f((midi - 69) / 12.f);
}
struct Voice {
    float p, q, r, dp, level, env, drop, attack, pan, bright, detune;
    void play(int note, float gain, float seconds, float side, float timbre, float spread) {
        dp = hz(note);
        level = 0;
        env = gain;
        drop = expf(-1.f / (Rate * seconds));
        pan = side;
        bright = timbre;
        detune = spread;
        attack = seconds > .6f ? .00024f : .009f;
    }
    Stereo sing(float shimmer) {
        level += attack * (env - level);
        env *= drop;
        float a = phase(p, dp * (1 + detune)), b = phase(q, dp * (1 - detune)),
              c = phase(r, dp * (2.001f + bright * .007f));
        float bend = bright * (.08f + 1.9f * level) * wave(c);
        float x = wave(a + bend) + .17f * wave(2 * a + .13f * shimmer) + .12f * wave(3 * b),
              y = wave(b + bend + .012f * shimmer) + .16f * wave(2 * b) + .11f * wave(3 * a);
        return {(x + .34f * y) * level * (1 - pan), (y + .34f * x) * level * (1 + pan)};
    }
};
struct Synth {
    Score score;
    U64 sample;
    U32 noise;
    float bass, sub, bf, bTarget, bGate, cut, filter, band;
    float kp, kick, thud, snap, sBody, hat, sh, prev, lo, mid, high, ride, air;
    float slow, drift, warp, sonar, whoosh, sweep, intro, wet, side, drive;
    float signal, lock, theta, theta2, tide, aura, wake, ping, sweepPhase;
    float motion, focus, edge, current, subtwo, electric;
    int index;
    U32 step, phrase;
    Voice chord[8], bells[12], solo[4];
    Stereo echo[Tick * 6], dc, previous;
    float line[8][8192], tail[8];
    void init() {
        noise = U32(Run) | 1;
        for (int i = 0; i < Table; i++)
            sine[i] = sinf(i * (Tau / Table));
    }
    float hiss() {
        noise ^= noise << 13;
        noise ^= noise >> 17;
        noise ^= noise << 5;
        return int32_t(noise) * 4.65661287e-10f;
    }
    void strike() {
        const Part& s = score.at(sample / Beat);
        int i = int(sample / Tick - s.start * 4), bar = i / 16, k = i % 16, root = s.chord(bar);
        float size = s.attitude * .3333f;
        int degree = root > 3 ? root - 7 : root;
        if (!i) {
            intro = 1;
            sonar = 1;
            drive = size;
            edge = s.f(1201);
            electric = s.f(1202);
        }
        // A glassy portamento crosses the stereo field in the gaps.
        if (i % 8 == 0 || (i % 4 == 3 && s.f(1400 + i) < .21f)) {
            lock = hz(s.pitch(root + (int[]){2, 4, 7, 9, 11}[s.pick(1304 + i, 5)]) + 24);
            if (!signal) signal = lock * .33f;
            aura = .33f + .67f * s.f(1407 + i);
            if (i % 32 == 0 || s.f(1410 + i) > .71) ping = 1;
        }
        focus = s.energy(i);
        if (i >= s.length * 4 - 16)
            sweep = 1.f / (16 * Tick);
        else if (!i) {
            sweep = 0;
            whoosh = 0;
        }
        if (!k) {
            for (int j = 0; j < 4; j++) {
                int n = s.pitch(root + (int[]){0, 2, 4, 8}[j]);
                if (n > 53) n -= 12;
                if (n < 36) n += 12;
                float amount = (j == 3 ? .036f : .054f) * (1.2f - .34f * size);
                chord[(bar % 2) * 4 + j].play(n + 12, amount, 1.52f + .44f * s.f(80),
                                              (j & 1 ? .42f : -.42f), .2f + s.f(81) * .43f,
                                              .0020f + .0035f * s.f(j + 91));
            }
        }
        int note = s.pitch(degree);
        while (note < 28)
            note += 12;
        if (s.kick(i)) {
            kick = 1;
            thud = 1;
            kp = 0;
            side = 1;
        }
        if (s.snare(i)) {
            snap = .88f;
            sBody = 1;
        }
        if (k % 4 == 2 || (s.attitude > 1 && s.f(200 + i) < .42f)) {
            hat = (k % 4 == 2 ? .95f : .42f) * (.23f + .77f * size);
            sh = k % 8 == 6 ? .99955f : .9981f;
        }
        if (k == 0 && bar % 4 == 0) ride = .65f;
        if (!(k & 1) || (k == 11 && size > .45f)) {
            bool accent = k == 0 || k == 6 || k == 12;
            int up = (k && s.f(300 + k) < .24f) ? 12 : 0;
            if (!size) up = 0;
            bTarget = hz(note + up);
            if (!bf) bf = bTarget;
            bGate = accent || k % 4 == 2 || !size ? 1.f : .55f;
            cut = (.8f + .3f * s.f(401 + i)) * (.36f + size);
        }
        if (int n = s.arpeggio(i)) {
            float amt = (k & 1 ? .019f : .048f) * (.74f + s.f(521 + i) * .44f) * (.81f + .38f * focus);
            bells[(step++) % 12].play(n, amt, .16f + .28f * s.f(90), s.f(620 + i) * 1.32f - .66f,
                                      .32f + s.f(87), .0008f);
        }
        // Two-bar calls answered one scale step away.
        int tick = i % 32;
        if (tick == 0 || tick == 6 || tick == 14 || tick == 20 || tick == 26 || (k == 12 && bar % 4 == 3)) {
            int d = (int[]){7, 9, 11, 8, 4, 6}[s.pick(740 + tick, 6)];
            if (bar % 4 >= 2) d += s.pick(98, 3) - 1;
            int n = s.pitch(root + d) + 12;
            if (n > 77) n -= 12;
            if (size > .3f || k == 0 || k == 14)
                solo[(phrase++) % 4].play(n, .05f + .022f * s.f(710 + tick), tick % 16 == 0 ? .86f : .44f,
                                          .24f * sinf(i), .19f + .62f * electric, .005f);
        }
    }
    Stereo room(Stereo in) {
        // Cross-tapped sixteenth-note delay into a damped orthogonal network.
        constexpr int m = Tick * 6;
        int i = index % m;
        Stereo taps = {echo[(i + Tick * 3) % m].r, echo[(i + Tick) % m].l};
        echo[i] = in + taps * .46f;
        Stereo feed = in + taps * .62f;
        float sum = 0;
        static constexpr int lens[] = {2113, 2843, 3319, 3739, 4217, 4993, 5507, 6229};
        for (int j = 0; j < 8; j++) {
            tail[j] += .43f * (line[j][(index - lens[j]) & 8191] - tail[j]);
            sum += tail[j];
        }
        for (int j = 0; j < 8; j++)
            line[j][index & 8191] =
                .923f * (tail[j] - .25f * sum) + .27f * ((j & 1) ? feed.l : feed.r) * (j & 2 ? -1 : 1);
        Stereo reflected = {tail[1] - tail[2] + tail[6], tail[3] - tail[4] + tail[7]};
        if (++index == m * 8192) index = 0;
        return taps * .52f + reflected * .64f;
    }
    void render(float* out, int frames) {
        for (int frame = 0; frame < frames; ++frame, ++sample) {
            if (sample % Tick == 0) strike();
            float a = hiss(), b = hiss();
            float lfo = wave(phase(slow, .138f / Rate));
            float wob = wave(phase(drift, .221f / Rate));
            float drum = .54f * kick * wave(phase(kp, (49 + 132 * thud + 102 * thud * thud) / Rate)) +
                         .13f * a * thud * thud * thud;
            kick *= .999735f;
            thud *= .99738f;
            side *= .99961f;
            float white = a - prev;
            prev = a;
            lo += .21f * (a - lo);
            float zing = white * (hat * .057f + ride * .028f);
            float sn =
                .195f * snap * (a - lo) + .135f * sBody * wave(phase(high, (174 + 71 * sBody) / Rate));
            snap *= .99968f;
            sBody *= .99945f;
            hat *= sh;
            ride *= .999948f;
            bf += (bTarget - bf) * .003f;
            float x = phase(bass, bf), y = phase(sub, bf * .998f);
            motion += .0006f * (focus - motion);
            current += .00033f * (edge - current);
            float saw = (x + y - 1) + .26f * wave(x) + .34f * wave(2 * y + current * .28f * wave(x));
            float subharmonic = wave(phase(subtwo, bf * .5f));
            float f = .024f + .105f * cut * cut;
            filter += f * band;
            band += f * (saw - filter - .61f * band);
            float low = (.205f * wave(x) + .136f * filter + .053f * subharmonic) * bGate *
                        (1 - .8f * side) * (.53f + .64f * motion);
            bGate *= .999934f;
            cut *= .99963f;
            Stereo pad = {}, mel = {};
            for (auto& v : chord)
                pad = pad + v.sing(lfo);
            for (auto& v : bells)
                mel = mel + v.sing(wob);
            for (auto& v : solo)
                mel = mel + v.sing(-lfo);
            signal += (lock - signal) * (.00015f + current * .00053f);
            tide += .0004f * (aura - tide);
            float sweepTone = wave(phase(sweepPhase, .19f / Rate));
            float breath = phase(theta, signal * (1.f + .0095f * sweepTone + .34f * intro));
            float flute = phase(theta2, signal * (1.501f + .004f * lfo));
            float sing = wave(breath + .17f * wave(flute) * tide + .031f * wave(4 * breath));
            wake += .00072f * (ping - wake);
            ping *= .999968f;
            float glass = sing * (.009f + .044f * wake) * (.59f + .6f * tide) * (1.37f - .98f * motion);
            Stereo comet = {glass * (1.f + wob * .81f), glass * (1.f - wob * .81f)};
            mel = mel + comet;
            whoosh += sweep;
            float wind = .008f + .21f * (intro + whoosh * whoosh);
            air += wind * (b - air);
            mid += wind * .25f * (air - mid);
            float whistle =
                wave(phase(warp, (420 + 1230 * sonar + 90 * lfo + 1200 * whoosh * whoosh) / Rate));
            float fx =
                (air - mid) * (.032f + .18f * intro + .28f * whoosh * whoosh) + .039f * sonar * whistle;
            sonar *= .99992f;
            intro *= .999961f;
            Stereo mist = {fx * (1 + wob * .7f) + sn * .37f, fx * (1 - wob * .7f) + sn * .37f + zing};
            Stereo verb = room(pad * .68f + mel + comet * .93f + mist);
            pad = pad * (.72f + .16f * (1.f - motion));
            Stereo music = (pad + mel + verb) * (.85f + .14f * motion - side * (.25f + .19f * drive));
            Stereo total = music + Stereo{drum + low + sn + zing + fx, drum + low + sn + .82f * zing + fx};
            // Remove DC and apply a soft, bounded output curve.
            dc = total + previous * (-1.f) + dc * .9988f;
            previous = total;
            wet += .001f * (.92f - wet);
            for (float signal : {dc.l, dc.r})
                *out++ = wet * signal / sqrtf(.81f + signal * signal);
        }
        for (auto bank : {chord, bells, solo}) {
            int n = bank == chord ? 8 : bank == bells ? 12 : 4;
            for (int j = 0; j < n; j++)
                if (bank[j].env < 1e-8f) bank[j].level = bank[j].env = 0;
        }
    }
};
static Synth synth;
