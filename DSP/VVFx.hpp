// Vektur Vocal - studio processors and effects
// Dream Music Temple
#pragma once
#include <atomic>
#include "VVCommon.hpp"

namespace vv {

// ---------------------------------------------------------------- colour models (microphones and speakers)

// One filter of a colour model. Kinds: 1 peak, 2 low shelf, 3 high shelf, 4 low-pass, 5 high-pass.
// A low shelf with prox = 1 takes its gain from the Proximity control instead of `gain`.
struct ColourFilter { int kind; float freq, gain, q; float prox; };
struct ColourSpec { ColourFilter f[5]; int sat; float satGain; };   // sat: 0 none, 1 tube, 2 hard clip, 3 fuzz

// Microphone models. Index 0 is Off. Order matches the "mic_model" parameter labels.
inline const ColourSpec& micSpec(int m) {
    static const ColourSpec specs[14] = {
        {{}, 0, 0},
        {{{2, 140, 0, 0.7f, 1.f}, {1, 5200, 3, 0.8f, 0}, {3, 12000, 2.5f, 0.7f, 0}, {5, 35, 0, 0.7f, 0}}, 1, 1},       // Tube Condenser
        {{{2, 180, 0, 0.7f, 1.3f}, {1, 3000, -1.5f, 0.7f, 0}, {3, 7000, -7, 0.6f, 0}, {4, 14000, 0, 0.6f, 0}}, 1, 1},  // Ribbon
        {{{2, 120, 0, 0.7f, 0.8f}, {1, 320, -3, 1, 0}, {1, 4200, 4, 0.9f, 0}, {4, 13000, 0, 0.7f, 0}}, 0, 1},          // Broadcast Dynamic
        {{{2, 120, 0, 0.7f, 0.6f}, {1, 900, -0.8f, 0.8f, 0}, {3, 10000, 2, 0.7f, 0}, {5, 45, 0, 0.7f, 0}}, 0, 1},      // FET Condenser
        {{{5, 320, 0, 0.9f, 0}, {4, 3300, 0, 0.9f, 0}, {1, 1800, 6, 1.2f, 0}, {5, 200, 0, 0.7f, 0}}, 2, 1},            // Old Telephone
        {{{2, 150, 0, 0.7f, 1.f}, {1, 200, -1.5f, 0.8f, 0}, {1, 5000, 5, 1, 0}, {4, 14000, 0, 0.7f, 0}, {5, 60, 0, 0.7f, 0}}, 0, 1}, // Classic Dynamic
        {{{5, 80, 0, 0.7f, 0}, {1, 8000, 2.5f, 0.7f, 0}, {3, 14000, 2, 0.7f, 0}, {2, 200, 0, 0.7f, 0.4f}}, 0, 1},      // Small Condenser
        {{{5, 150, 0, 0.8f, 0}, {1, 2500, 7, 1.5f, 0}, {4, 5500, 0, 0.9f, 0}, {2, 200, 0, 0.7f, 0.5f}}, 3, 1.5f},      // Vintage Crystal
        {{{5, 450, 0, 1, 0}, {4, 2800, 0, 1.2f, 0}, {1, 1400, 8, 1.6f, 0}, {5, 400, 0, 0.7f, 0}}, 2, 2},               // Walkie-Talkie
        {{{5, 250, 0, 0.7f, 0}, {1, 1200, -6, 0.7f, 0}, {1, 3500, 9, 2, 0}, {3, 8000, 4, 0.7f, 0}}, 0, 1},             // Contact Piezo
        {{{5, 500, 0, 0.9f, 0}, {1, 900, 10, 6, 0}, {1, 2300, 8, 5, 0}, {4, 4500, 0, 0.9f, 0}}, 3, 1.2f},              // Tin Can
        {{{5, 70, 0, 0.7f, 0}, {1, 700, 2, 0.7f, 0}, {3, 5000, -3, 0.7f, 0}, {2, 200, 0, 0.7f, 0.3f}}, 0, 1},          // Lavalier
        {{{5, 200, 0, 0.9f, 0}, {4, 4000, 0, 0.8f, 0}, {1, 1000, 5, 1, 0}, {1, 2200, 3, 2, 0}}, 1, 2.5f},              // Bullet
    };
    return specs[m < 0 ? 0 : (m > 13 ? 13 : m)];
}

// Speaker models. Index 0 is Off. Order matches the "spk_model" parameter labels.
inline const ColourSpec& speakerSpec(int m) {
    static const ColourSpec specs[15] = {
        {{}, 0, 0},
        {{{5, 45, 0, 0.7f, 0}, {1, 3000, 0.8f, 0.8f, 0}, {3, 12000, 1, 0.7f, 0}}, 0, 1},                                // Studio Monitor
        {{{5, 80, 0, 0.8f, 0}, {1, 120, 3, 1.2f, 0}, {1, 2400, 5, 1.5f, 0}, {4, 5000, 0, 1.2f, 0}, {4, 5500, 0, 0.7f, 0}}, 3, 1}, // Guitar Cab
        {{{2, 80, 3, 0.7f, 0}, {3, 12000, 3, 0.7f, 0}, {1, 2500, -1.5f, 0.8f, 0}}, 0, 1},                              // Hi-Fi
        {{{5, 150, 0, 0.8f, 0}, {1, 900, 4, 0.8f, 0}, {4, 4500, 0, 0.9f, 0}, {4, 5000, 0, 0.7f, 0}}, 1, 1.5f},         // Tube Radio
        {{{5, 300, 0, 0.8f, 0}, {1, 2000, 5, 1.2f, 0}, {1, 800, -3, 1, 0}, {4, 6000, 0, 0.9f, 0}}, 2, 1},              // Old TV
        {{{5, 500, 0, 1, 0}, {4, 3500, 0, 1, 0}, {1, 1500, 7, 1.5f, 0}}, 2, 1.5f},                                     // Pocket Radio
        {{{5, 350, 0, 1.2f, 0}, {1, 700, 3, 1, 0}, {1, 5000, 3, 1.5f, 0}, {4, 12000, 0, 0.7f, 0}}, 0, 1},              // Laptop Speaker
        {{{5, 600, 0, 1.2f, 0}, {4, 3200, 0, 1.2f, 0}, {1, 1800, 10, 2, 0}}, 2, 3},                                    // Megaphone
        {{{5, 600, 0, 1.4f, 0}, {1, 1200, 3, 1, 0}, {1, 4000, 4, 1.2f, 0}, {4, 14000, 0, 0.7f, 0}}, 0, 1},             // Smartphone
        {{{5, 250, 0, 0.8f, 0}, {1, 2500, 6, 0.7f, 0}, {4, 8000, 0, 0.8f, 0}}, 3, 1},                                  // PA Horn
        {{{5, 40, 0, 0.7f, 0}, {2, 100, 4, 0.7f, 0}, {1, 800, 2, 1, 0}, {4, 3000, 0, 0.8f, 0}}, 1, 1},                 // Bass Cabinet
        {{{2, 120, 5, 0.7f, 0}, {1, 400, 2, 1, 0}, {4, 7000, 0, 0.8f, 0}, {3, 9000, -3, 0.7f, 0}}, 1, 1},              // Jukebox
        {{{5, 400, 0, 1, 0}, {4, 2500, 0, 1.2f, 0}, {1, 1200, 6, 1.5f, 0}}, 2, 2},                                     // Intercom
        {{{2, 100, 2, 0.7f, 0}, {4, 7000, 0, 0.7f, 0}}, 1, 1},                                                         // Rotary (plus rotation)
    };
    return specs[m < 0 ? 0 : (m > 14 ? 14 : m)];
}

// Filters and saturation from a ColourSpec, rebuilt when the model or proximity changes.
struct ColourModel {
    StereoBiquad f[5];
    int count = 0, model = -1, sat = 0; float prox = -1, sr = 0, satGain = 1, drive = 0;

    template <typename SpecFn>
    void update(SpecFn spec, int m, float proximity, float d, float sampleRate) {
        drive = d;
        if (m == model && proximity == prox && sampleRate == sr) return;
        model = m; prox = proximity; sr = sampleRate;
        const ColourSpec& s = spec(m);
        count = 0; sat = s.sat; satGain = s.satGain;
        for (const auto& cf : s.f) {
            if (cf.kind == 0) continue;
            BiquadCoef& c = f[count].c;
            const float g = cf.prox > 0.f ? proximity * 9.f * cf.prox : cf.gain;
            switch (cf.kind) {
                case 1: c.peak(cf.freq, cf.gain, cf.q, sr); break;
                case 2: c.lowshelf(cf.freq, g, cf.q, sr); break;
                case 3: c.highshelf(cf.freq, cf.gain, cf.q, sr); break;
                case 4: c.lowpass(cf.freq, cf.q, sr); break;
                default: c.highpass(cf.freq, cf.q, sr); break;
            }
            ++count;
        }
    }
    void reset() { for (auto& b : f) b.reset(); }

    inline float shape(float x) const {
        if (sat == 1) {
            const float g = 1.f + drive * 5.f * satGain;
            const float v = x * g + 0.08f * drive;
            return (std::tanh(v) - std::tanh(0.08f * drive)) / (0.6f + 0.4f * g) * (1.f + 0.4f * drive);
        }
        if (sat == 2) {
            const float g = 2.f + drive * 14.f * satGain;
            return clampf(x * g, -0.7f, 0.7f) / (1.f + drive * 3.f * satGain);
        }
        if (sat == 3) {   // asymmetric fuzz
            const float g = 1.5f + drive * 10.f * satGain;
            const float v = x * g;
            const float y = v > 0.f ? std::tanh(v) : std::tanh(v * 0.6f) / 0.6f * 0.8f;
            return y / (0.7f + 0.3f * g) * 1.2f;
        }
        if (drive > 0.f) {
            const float g = 1.f + drive * 3.f;
            return std::tanh(x * g) / (0.7f + 0.3f * g);
        }
        return x;
    }
    void process(float* L, float* R, int n) {
        if (model <= 0) return;
        for (int i = 0; i < n; ++i) {
            float l = L[i], r = R[i];
            for (int k = 0; k < count; ++k) f[k].tick(l, r);
            L[i] = shape(l); R[i] = shape(r);
        }
    }
};

struct MicModel {
    ColourModel colour;
    void update(int m, float proximity, float d, float sampleRate) { colour.update(micSpec, m, proximity, d, sampleRate); }
    void reset() { colour.reset(); }
    void process(float* L, float* R, int n) { colour.process(L, R, n); }
};

// Speaker models, with a wet/dry mix. Rotary adds a spinning horn: moving delay and level between the channels.
struct SpeakerModel {
    ColourModel colour;
    DelayLine rot[2];
    float phase = 0, sr = 48000;
    float wetL[64], wetR[64];
    void prepare(float sampleRate) { sr = sampleRate; rot[0].resize((uint32_t)(sr * 0.01f)); rot[1].resize((uint32_t)(sr * 0.01f)); reset(); }
    void reset() { colour.reset(); rot[0].clear(); rot[1].clear(); phase = 0; }
    void process(float* L, float* R, int n, int model, float drive, float mix) {
        if (model <= 0) return;
        colour.update(speakerSpec, model, 0.f, drive, sr);
        for (int pos = 0; pos < n; pos += 64) {
            const int c = std::min(64, n - pos);
            std::memcpy(wetL, L + pos, sizeof(float) * (size_t)c);
            std::memcpy(wetR, R + pos, sizeof(float) * (size_t)c);
            colour.process(wetL, wetR, c);
            if (model == 14) {
                const float inc = 6.2f / sr;   // horn speed in turns per second
                for (int i = 0; i < c; ++i) {
                    phase += inc; if (phase >= 1.f) phase -= 1.f;
                    const float s = std::sin(kTwoPi * phase), co = std::cos(kTwoPi * phase);
                    rot[0].write(wetL[i]); rot[1].write(wetR[i]);
                    const float dl = sr * (0.0022f + 0.0012f * s), dr = sr * (0.0022f - 0.0012f * s);
                    wetL[i] = rot[0].read(dl) * (0.75f + 0.25f * co);
                    wetR[i] = rot[1].read(dr) * (0.75f - 0.25f * co);
                }
            }
            for (int i = 0; i < c; ++i) {
                L[pos + i] += (wetL[i] - L[pos + i]) * mix;
                R[pos + i] += (wetR[i] - R[pos + i]) * mix;
            }
        }
    }
};

// ---------------------------------------------------------------- pop tamer (plosive control)

struct PopTamer {
    StereoBiquad lp;
    float envFast = 0, envSlow = 0, gain = 1, sr = 48000, cutoff = -1;
    void reset() { lp.reset(); envFast = envSlow = 0; gain = 1; }
    void process(float* L, float* R, int n, float fc, float sens, float sampleRate) {
        if (fc != cutoff || sampleRate != sr) { cutoff = fc; sr = sampleRate; lp.c.lowpass(fc, 0.707f, sr); }
        const float aF = onePoleCoef(0.001f, sr), rF = onePoleCoef(0.05f, sr), aS = onePoleCoef(0.25f, sr);
        const float ratio = lerp(4.0f, 1.15f, sens);   // how far a burst may exceed the running level
        const float gC = onePoleCoef(0.004f, sr);
        for (int i = 0; i < n; ++i) {
            float lo = L[i], ro = R[i];
            lp.tick(lo, ro);
            const float hiL = L[i] - lo, hiR = R[i] - ro;
            const float a = std::max(std::fabs(lo), std::fabs(ro));
            envFast += (a > envFast ? aF : rF) * (a - envFast);
            envSlow += aS * (a - envSlow);
            const float limit = envSlow * ratio + 0.003f;
            const float target = envFast > limit ? limit / envFast : 1.f;
            gain += gC * (target - gain);
            L[i] = hiL + lo * gain; R[i] = hiR + ro * gain;
        }
        envFast = undenorm(envFast); envSlow = undenorm(envSlow);
    }
};

// ---------------------------------------------------------------- de-esser (split band)

struct DeEsser {
    StereoBiquad split;
    BiquadCoef scC; BiquadState scS;
    float env = 0, sr = 48000, freq = -1;
    std::atomic<float> reductionDb{0};
    void reset() { split.reset(); scS.reset(); env = 0; }
    void process(float* L, float* R, int n, float f, float threshDb, float rangeDb, float sampleRate) {
        if (f != freq || sampleRate != sr) {
            freq = f; sr = sampleRate;
            split.c.lowpass(f * 0.7f, 0.707f, sr);
            scC.bandpass(f, 1.2f, sr);
        }
        const float aC = onePoleCoef(0.0005f, sr), rC = onePoleCoef(0.06f, sr);
        float maxRed = 0;
        for (int i = 0; i < n; ++i) {
            float lo = L[i], ro = R[i];
            split.tick(lo, ro);
            const float hiL = L[i] - lo, hiR = R[i] - ro;
            const float sc = std::fabs(scS.tick(scC, 0.5f * (L[i] + R[i])));
            env += (sc > env ? aC : rC) * (sc - env);
            const float over = linToDb(env) - threshDb;
            const float red = over > 0 ? std::min(rangeDb, over * 0.75f) : 0.f;
            if (red > maxRed) maxRed = red;
            const float g = red > 0 ? dbToLin(-red) : 1.f;
            L[i] = lo + hiL * g; R[i] = ro + hiR * g;
        }
        env = undenorm(env);
        reductionDb.store(maxRed, std::memory_order_relaxed);
    }
};

// ---------------------------------------------------------------- six band equaliser

struct Equaliser {
    StereoBiquad band[6];
    float cf[6], cg[6], cq[6], sr = 0;
    Equaliser() { for (int i = 0; i < 6; ++i) { cf[i] = cg[i] = cq[i] = -999; } }
    void reset() { for (auto& b : band) b.reset(); }
    static void design(BiquadCoef& c, int b, float f, float g, float q, float sr) {
        if (b == 0) c.highpass(f, q, sr);
        else if (b == 5) c.highshelf(f, g, q, sr);
        else c.peak(f, g, q, sr);
    }
    void update(const float* f, const float* g, const float* q, float sampleRate) {
        for (int b = 0; b < 6; ++b) {
            if (f[b] != cf[b] || g[b] != cg[b] || q[b] != cq[b] || sampleRate != sr) {
                cf[b] = f[b]; cg[b] = g[b]; cq[b] = q[b];
                design(band[b].c, b, f[b], g[b], q[b], sampleRate);
            }
        }
        sr = sampleRate;
    }
    void process(float* L, float* R, int n) {
        for (int i = 0; i < n; ++i) {
            float l = L[i], r = R[i];
            for (auto& b : band) b.tick(l, r);
            L[i] = l; R[i] = r;
        }
    }
};

// ---------------------------------------------------------------- delay

struct Delay {
    DelayLine dl[2];
    OnePoleLP tone[2], tone2[2];
    BiquadCoef fmC[2]; BiquadState fmS[2][2];
    BiquadCoef hpC; BiquadState hpS[2];
    float sr = 48000, cur = 0, lfo = 0, lfo2 = 0;
    void prepare(float sampleRate) {
        sr = sampleRate;
        dl[0].resize((uint32_t)(sr * 2.6f)); dl[1].resize((uint32_t)(sr * 2.6f));
        hpC.highpass(120, 0.7f, sr);
        reset();
    }
    void reset() {
        dl[0].clear(); dl[1].clear();
        for (int c = 0; c < 2; ++c) { tone[c].reset(); tone2[c].reset(); hpS[c].reset(); fmS[c][0].reset(); fmS[c][1].reset(); }
        cur = 0;
    }
    void process(float* L, float* R, int n, int type, float timeMs, float fb, float toneHz, float mix) {
        const float target = clampf(timeMs * 0.001f * sr, 16.f, sr * 2.5f);
        if (cur <= 0) cur = target;
        const float tC = onePoleCoef(0.08f, sr);
        const float tHz = type == 2 ? std::min(toneHz, 3200.f) : toneHz;
        for (int c = 0; c < 2; ++c) { tone[c].setCutoff(tHz, sr); tone2[c].setCutoff(tHz, sr); }
        if (type == 3) {
            lfo2 += kTwoPi * 0.13f * (float)n / sr; if (lfo2 > kTwoPi) lfo2 -= kTwoPi;
            const float m = 0.5f + 0.5f * std::sin(lfo2);
            fmC[0].bandpass(lerp(350.f, 800.f, m), 3.5f, sr);
            fmC[1].bandpass(lerp(2200.f, 1100.f, m), 4.0f, sr);
        }
        const float wowInc = kTwoPi * 0.7f / sr;
        const float wowDepth = type == 0 ? 0.0006f * sr : 0.f;
        for (int i = 0; i < n; ++i) {
            cur += tC * (target - cur);
            lfo += wowInc; if (lfo > kTwoPi) lfo -= kTwoPi;
            const float d = cur + wowDepth * (1.f + std::sin(lfo));
            float wl = dl[0].read(d), wr = dl[1].read(d);
            float fl = wl, fr = wr;
            if (type == 1) std::swap(fl, fr);                       // ping-pong: cross feedback
            fl = tone[0].tick(fl); fr = tone[1].tick(fr);
            if (type == 2) {                                        // bucket brigade: darker, grittier
                fl = hpS[0].tick(hpC, tone2[0].tick(fl)); fr = hpS[1].tick(hpC, tone2[1].tick(fr));
                fl = std::tanh(fl * 1.4f) * 0.8f; fr = std::tanh(fr * 1.4f) * 0.8f;
            } else if (type == 3) {                                 // formant: echoes pass through a moving vowel
                fl = (fmS[0][0].tick(fmC[0], fl) + fmS[0][1].tick(fmC[1], fl)) * 1.6f;
                fr = (fmS[1][0].tick(fmC[0], fr) + fmS[1][1].tick(fmC[1], fr)) * 1.6f;
            } else if (type == 0) {
                fl = std::tanh(fl); fr = std::tanh(fr);
            }
            const float inL = type == 1 ? 0.5f * (L[i] + R[i]) : L[i];
            const float inR = type == 1 ? 0.f : R[i];
            dl[0].write(undenorm(inL + fl * fb));
            dl[1].write(undenorm(inR + fr * fb));
            L[i] += wl * mix; R[i] += wr * mix;
        }
    }
};

// ---------------------------------------------------------------- reverb (8 line feedback delay network)

struct Reverb {
    enum { kLines = 8, kDiff = 4, kChirp = 10 };
    DelayLine line[kLines], pre[2], shim;
    Allpass diff[2][kDiff];
    float chirpZ[2][kChirp];
    OnePoleLP damp[kLines], lowcut[2];
    float len[kLines], gain[kLines], sr = 48000, lfo = 0;
    float shimPhase = 0;
    int curType = -1; float curSize = -1, curDecay = -1, curDamp = -1;
    float scale = 1, diffG = 0.6f, modDepth = 0, shimmer = 0, chirp = 0, decayMul = 1, bright = 1;

    void prepare(float sampleRate) {
        sr = sampleRate;
        for (auto& l : line) l.resize((uint32_t)(sr * 0.36f));
        pre[0].resize((uint32_t)(sr * 0.25f)); pre[1].resize((uint32_t)(sr * 0.25f));
        shim.resize((uint32_t)(sr * 0.2f));
        static const float dms[kDiff] = {4.7f, 3.6f, 12.7f, 9.3f};
        for (int c = 0; c < 2; ++c)
            for (int k = 0; k < kDiff; ++k) {
                diff[c][k].init((uint32_t)(sr * 0.02f));
                diff[c][k].len = (uint32_t)std::max(2.f, dms[k] * (c ? 1.07f : 1.f) * 0.001f * sr);
            }
        curType = -1;
        reset();
    }
    void reset() {
        for (auto& l : line) l.clear();
        pre[0].clear(); pre[1].clear(); shim.clear();
        for (int c = 0; c < 2; ++c) {
            for (int k = 0; k < kDiff; ++k) diff[c][k].dl.clear();
            for (int k = 0; k < kChirp; ++k) chirpZ[c][k] = 0;
            lowcut[c].reset();
        }
        for (auto& d : damp) d.reset();
    }
    void configure(int type, float size, float decay, float dampAmt) {
        if (type == curType && size == curSize && decay == curDecay && dampAmt == curDamp) return;
        curType = type; curSize = size; curDecay = decay; curDamp = dampAmt;
        modDepth = 0; shimmer = 0; chirp = 0; decayMul = 1; bright = 1;
        switch (type) {
            case 0: scale = 0.55f; diffG = 0.72f; bright = 1.5f; break;                       // plate
            case 1: scale = 0.80f; diffG = 0.62f; break;                                      // chamber
            case 2: scale = 1.30f; diffG = 0.65f; modDepth = 0.0004f; break;                  // hall
            case 3: scale = 0.42f; diffG = 0.50f; chirp = 0.62f; bright = 0.45f; break;       // spring
            case 4: scale = 1.40f; diffG = 0.68f; modDepth = 0.0005f; shimmer = 0.38f; break; // shimmer
            default: scale = 2.00f; diffG = 0.70f; modDepth = 0.0006f; decayMul = 1.6f; bright = 0.8f; break; // cathedral
        }
        static const float base[kLines] = {29.7f, 37.1f, 41.1f, 43.7f, 53.3f, 59.9f, 67.7f, 73.1f};
        const float sz = scale * lerp(0.5f, 1.5f, size);
        const float rt = std::max(0.1f, decay * decayMul);
        const float dampHz = clampf(lerp(16000.f, 1500.f, dampAmt) * bright, 600.f, sr * 0.45f);
        for (int k = 0; k < kLines; ++k) {
            len[k] = clampf(base[k] * sz * 0.001f * sr, 8.f, (float)line[k].mask - 64.f);
            gain[k] = std::pow(10.f, -3.f * (len[k] / sr) / rt);
            damp[k].setCutoff(dampHz, sr);
        }
        for (int c = 0; c < 2; ++c)
            for (int k = 0; k < kDiff; ++k) diff[c][k].g = diffG;
        lowcut[0].setCutoff(120, sr); lowcut[1].setCutoff(120, sr);
    }
    // Octave-up tap for shimmer: two cross-faded read heads sweeping the delay.
    inline float shimmerTap() {
        const float win = 0.045f * sr;
        shimPhase += 1.f / win; if (shimPhase >= 1.f) shimPhase -= 1.f;
        float p2 = shimPhase + 0.5f; if (p2 >= 1.f) p2 -= 1.f;
        const float a = shim.read(2.f + (1.f - shimPhase) * win), b = shim.read(2.f + (1.f - p2) * win);
        const float wa = 0.5f - 0.5f * std::cos(kTwoPi * shimPhase), wb = 0.5f - 0.5f * std::cos(kTwoPi * p2);
        return a * wa + b * wb;
    }
    void process(float* L, float* R, int n, float preMs, float mix) {
        const float preS = clampf(preMs * 0.001f * sr, 1.f, sr * 0.24f);
        const float lfoInc = kTwoPi * 0.31f / sr;
        const float md = modDepth * sr;
        for (int i = 0; i < n; ++i) {
            pre[0].write(L[i]); pre[1].write(R[i]);
            float inL = pre[0].read(preS), inR = pre[1].read(preS);
            inL -= lowcut[0].tick(inL); inR -= lowcut[1].tick(inR);
            if (shimmer > 0.f) { const float s = shimmerTap() * shimmer; inL += s; inR += s; }
            if (chirp > 0.f) {
                for (int k = 0; k < kChirp; ++k) {
                    float y = -chirp * inL + chirpZ[0][k]; chirpZ[0][k] = inL + chirp * y; inL = y;
                    y = -chirp * inR + chirpZ[1][k]; chirpZ[1][k] = inR + chirp * y; inR = y;
                }
            }
            for (int k = 0; k < kDiff; ++k) { inL = diff[0][k].tick(inL); inR = diff[1][k].tick(inR); }
            lfo += lfoInc; if (lfo > kTwoPi) lfo -= kTwoPi;
            float o[kLines], sum = 0;
            for (int k = 0; k < kLines; ++k) {
                float d = len[k];
                if (md > 0.f && k < 2) d += md * (1.f + (k ? std::cos(lfo) : std::sin(lfo)));
                o[k] = damp[k].tick(line[k].read(d)) * gain[k];
                sum += o[k];
            }
            sum *= 2.f / (float)kLines;   // Householder feedback matrix
            float outL = 0, outR = 0;
            for (int k = 0; k < kLines; ++k) {
                const float fbv = o[k] - sum;
                line[k].write(undenorm(fbv + ((k & 1) ? inR : inL)));
                if (k & 1) outR += o[k]; else outL += o[k];
            }
            outL *= 0.5f; outR *= 0.5f;
            if (shimmer > 0.f) shim.write(0.5f * (outL + outR));
            L[i] += outL * mix; R[i] += outR * mix;
        }
    }
};

// ---------------------------------------------------------------- limiter

struct Limiter {
    float env = 0;
    void reset() { env = 0; }
    void process(float* L, float* R, int n, float sr) {
        const float thr = 0.89f;
        const float rC = onePoleCoef(0.08f, sr);
        for (int i = 0; i < n; ++i) {
            const float a = std::max(std::fabs(L[i]), std::fabs(R[i]));
            if (a > env) env = a; else env += rC * (a - env);
            const float g = env > thr ? thr / env : 1.f;
            L[i] *= g; R[i] *= g;
        }
        env = undenorm(env);
    }
};

} // namespace vv
