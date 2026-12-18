// Vektur Vocal - creative effects: ensemble chorus, spectral, granular, glitch, Haas widener
// Dream Music Temple
// Every buffer is allocated in prepare(); process() never allocates, locks or does I/O.
#pragma once
#include "VVCommon.hpp"

namespace vv {

// ---------------------------------------------------------------- ensemble chorus (classic two-mode BBD style)

struct EnsembleChorus {
    DelayLine dl;
    OnePoleLP pre1, pre2, postL, postR;
    float phase = 0, sr = 48000;

    void prepare(float sampleRate) {
        sr = sampleRate;
        dl.resize((uint32_t)(sr * 0.02f));
        pre1.setCutoff(8000, sr); pre2.setCutoff(8000, sr);
        postL.setCutoff(9000, sr); postR.setCutoff(9000, sr);
        reset();
    }
    void reset() { dl.clear(); pre1.reset(); pre2.reset(); postL.reset(); postR.reset(); phase = 0; }

    // mode 0: I (slow, wide), 1: II (faster), 2: I + II (fast shimmer, narrow)
    void process(float* L, float* R, int n, int mode, float mix) {
        static const float rate[3] = {0.513f, 0.863f, 9.75f};
        static const float lo[3] = {1.66f, 1.66f, 3.30f}, hi[3] = {5.35f, 5.35f, 3.70f};
        const int m = mode < 0 ? 0 : (mode > 2 ? 2 : mode);
        const float inc = rate[m] / sr;
        const float centre = 0.5f * (lo[m] + hi[m]) * 0.001f * sr, half = 0.5f * (hi[m] - lo[m]) * 0.001f * sr;
        const float norm = 1.f / (1.f + 0.35f * mix);
        for (int i = 0; i < n; ++i) {
            phase += inc; if (phase >= 1.f) phase -= 1.f;
            const float tri = phase < 0.5f ? 4.f * phase - 1.f : 3.f - 4.f * phase;
            dl.write(pre2.tick(pre1.tick(0.5f * (L[i] + R[i]))));
            const float wl = postL.tick(dl.read(centre + half * tri));
            const float wr = postR.tick(dl.read(centre - half * tri));
            L[i] = (L[i] + wl * mix) * norm;
            R[i] = (R[i] + wr * mix) * norm;
        }
    }
};

// ---------------------------------------------------------------- spectral processor (phase vocoder, 1024 point, hop 256)

struct SpectralFx {
    enum { N = 1024, H = 256, B = N / 2 + 1 };
    float win[N];
    float inRing[2][N], outAcc[2][N], dryRing[2][N];
    float lastPh[2][B], sumPh[2][B], smag[2][B], frzMag[2][B], frzFrq[2][B];
    float re[N], im[N], mag[B], frq[B], oMag[B], oFrq[B];
    bool captured[2] = {false, false};
    int pos = 0, hop = 0;
    Rng rng;
    // controls, latched once per frame
    int mode = 0; float amount = 0.5f, sr = 48000; bool freeze = false;

    void prepare(float sampleRate) {
        sr = sampleRate;
        for (int k = 0; k < N; ++k) win[k] = 0.5f - 0.5f * std::cos(kTwoPi * (float)k / (float)N);
        reset();
    }
    void reset() {
        std::memset(inRing, 0, sizeof(inRing)); std::memset(outAcc, 0, sizeof(outAcc)); std::memset(dryRing, 0, sizeof(dryRing));
        std::memset(lastPh, 0, sizeof(lastPh)); std::memset(sumPh, 0, sizeof(sumPh)); std::memset(smag, 0, sizeof(smag));
        std::memset(frzMag, 0, sizeof(frzMag)); std::memset(frzFrq, 0, sizeof(frzFrq));
        captured[0] = captured[1] = false;
        pos = hop = 0;
        rng.seed(0x5EC7A1u);
    }
    static float wrap(float p) { return p - kTwoPi * std::floor((p + kPi) / kTwoPi); }

    void frame(int c) {
        for (int k = 0; k < N; ++k) { re[k] = inRing[c][(pos + k) & (N - 1)] * win[k]; im[k] = 0; }
        fft(re, im, N);
        const float expect = kTwoPi * (float)H / (float)N;
        float peak = 0;
        for (int k = 0; k < B; ++k) {
            const float m = std::sqrt(re[k] * re[k] + im[k] * im[k]);
            const float ph = std::atan2(im[k], re[k]);
            const float d = wrap(ph - lastPh[c][k] - expect * (float)k);
            lastPh[c][k] = ph;
            mag[k] = m; frq[k] = (float)k + d / expect;
            if (m > peak) peak = m;
        }
        if (freeze) {
            if (!captured[c]) { std::memcpy(frzMag[c], mag, sizeof(mag)); std::memcpy(frzFrq[c], frq, sizeof(frq)); captured[c] = true; }
            std::memcpy(mag, frzMag[c], sizeof(mag)); std::memcpy(frq, frzFrq[c], sizeof(frq));
        } else {
            captured[c] = false;
        }
        float blend = 0;
        switch (mode) {
            case 1: {   // shift: 50% = none, 0% = two octaves down, 100% = two octaves up
                const float ratio = std::exp2((amount - 0.5f) * 4.f);
                std::memset(oMag, 0, sizeof(oMag));
                for (int k = 0; k < B; ++k) oFrq[k] = (float)k;
                for (int k = 0; k < B; ++k) {
                    const int nk = (int)((float)k * ratio + 0.5f);
                    if (nk > 0 && nk < B) { oMag[nk] += mag[k]; oFrq[nk] = frq[k] * ratio; }
                }
                break;
            }
            case 2: case 3:   // robot / whisper: blend toward fixed or random phases
                std::memcpy(oMag, mag, sizeof(mag)); std::memcpy(oFrq, frq, sizeof(frq));
                blend = amount;
                break;
            case 4: {   // gate: keep only the strongest partials
                const float thr = amount * amount * peak * 0.5f;
                for (int k = 0; k < B; ++k) { oMag[k] = mag[k] > thr ? mag[k] : 0.f; oFrq[k] = frq[k]; }
                break;
            }
            default: {  // blur: smear magnitudes over time, 20 ms ... 2 s
                const float t = 0.02f + amount * amount * 2.f;
                const float a = 1.f - std::exp(-(float)H / (t * sr));
                for (int k = 0; k < B; ++k) { smag[c][k] += a * (mag[k] - smag[c][k]); oMag[k] = smag[c][k]; oFrq[k] = frq[k]; }
                break;
            }
        }
        for (int k = 0; k < B; ++k) {
            sumPh[c][k] = wrap(sumPh[c][k] + expect * oFrq[k]);
            float cr = std::cos(sumPh[c][k]), ci = std::sin(sumPh[c][k]);
            if (blend > 0.f) {
                float tr = 1.f, ti = 0.f;
                if (mode == 3) { const float rp = rng.uni() * kTwoPi; tr = std::cos(rp); ti = std::sin(rp); }
                cr = cr * (1.f - blend) + tr * blend; ci = ci * (1.f - blend) + ti * blend;
            }
            re[k] = oMag[k] * cr; im[k] = oMag[k] * ci;
        }
        im[0] = 0; im[N / 2] = 0;
        for (int k = 1; k < N / 2; ++k) { re[N - k] = re[k]; im[N - k] = -im[k]; }
        for (int k = 0; k < N; ++k) im[k] = -im[k];   // inverse via conjugate
        fft(re, im, N);
        const float scale = 1.f / ((float)N * 1.5f);    // 1.5 = sum of Hann^2 at 75% overlap
        for (int k = 0; k < N; ++k) outAcc[c][(pos + k) & (N - 1)] += re[k] * win[k] * scale;
    }

    // Adds 1024 samples (about 21 ms at 48 kHz) of delay to both wet and dry while switched on.
    void process(float* L, float* R, int n, int m, float amt, bool frz, float mix) {
        mode = m; amount = amt; freeze = frz;
        for (int i = 0; i < n; ++i) {
            float* io[2] = {L + i, R + i};
            for (int c = 0; c < 2; ++c) {
                const float x = *io[c];
                inRing[c][pos] = x;
                const float wet = outAcc[c][pos]; outAcc[c][pos] = 0;
                const float dry = dryRing[c][pos]; dryRing[c][pos] = x;
                *io[c] = dry * (1.f - mix) + wet * mix;
            }
            pos = (pos + 1) & (N - 1);
            if (++hop == H) { hop = 0; frame(0); frame(1); }
        }
        for (int c = 0; c < 2; ++c) for (int k = 0; k < B; ++k) smag[c][k] = undenorm(smag[c][k]);
    }
};

// ---------------------------------------------------------------- granular cloud

struct Granular {
    enum { kMaxGrains = 32 };
    struct Grain { bool on; float d, inc, gl, gr; int age, len; };
    DelayLine buf[2];
    Grain g[kMaxGrains];
    float spawnAcc = 0, sr = 48000, maxDelay = 0;
    Rng rng;

    void prepare(float sampleRate) {
        sr = sampleRate;
        buf[0].resize((uint32_t)(sr * 3.f)); buf[1].resize((uint32_t)(sr * 3.f));
        maxDelay = (float)buf[0].mask - 8.f;
        reset();
    }
    void reset() {
        buf[0].clear(); buf[1].clear();
        for (auto& x : g) x.on = false;
        spawnAcc = 0; rng.seed(0x6A7A11u);
    }
    void process(float* L, float* R, int n, float sizeMs, float density, float pitch, float spray, float reverse, float mix) {
        const float baseLen = sizeMs * 0.001f * sr;
        const float ratio = std::exp2(pitch / 12.f);
        const float overlap = std::max(1.f, density * sizeMs * 0.001f);
        const float norm = 1.f / std::sqrt(overlap);
        for (int i = 0; i < n; ++i) {
            buf[0].write(L[i]); buf[1].write(R[i]);
            spawnAcc += density / sr;
            while (spawnAcc >= 1.f) {
                spawnAcc -= 1.f;
                for (auto& x : g) {
                    if (x.on) continue;
                    const int len = std::max(16, (int)(baseLen * (1.f + 0.4f * spray * rng.bi())));
                    const bool rev = rng.uni() < reverse;
                    const float inc = rev ? -ratio : ratio;
                    float d0 = 2.f + std::max(0.f, (float)len * (inc - 1.f)) + spray * rng.uni() * sr;
                    const float span = (float)len * std::fabs(1.f - inc);
                    if (d0 + span > maxDelay) d0 = std::max(2.f, maxDelay - span);
                    const float pan = rng.bi() * spray;
                    const float a = (pan + 1.f) * 0.25f * kPi;
                    x = Grain{true, d0, inc, std::cos(a) * 1.41421356f, std::sin(a) * 1.41421356f, 0, len};
                    break;
                }
            }
            float wl = 0, wr = 0;
            for (auto& x : g) {
                if (!x.on) continue;
                const float t = (float)x.age / (float)x.len;
                const float w = 0.5f - 0.5f * std::cos(kTwoPi * t);
                const float d = clampf(x.d, 1.f, maxDelay);
                wl += buf[0].read(d) * w * x.gl;
                wr += buf[1].read(d) * w * x.gr;
                x.d += 1.f - x.inc;
                if (++x.age >= x.len) x.on = false;
            }
            L[i] = L[i] * (1.f - mix) + wl * norm * mix;
            R[i] = R[i] * (1.f - mix) + wr * norm * mix;
        }
    }
};

// ---------------------------------------------------------------- tempo-synced glitch

struct Glitch {
    std::vector<float> ring[2];
    uint32_t mask = 0, wc = 0;
    int divLeft = 0, event = 0, evLen = 1, evPos = 0, sliceLen = 1;
    uint32_t evStart = 0;
    float fade = 0, holdL = 0, holdR = 0, holdCount = 0, sr = 48000;
    Rng rng;

    void prepare(float sampleRate) {
        sr = sampleRate;
        uint32_t n = 16; while (n < (uint32_t)(sr * 4.f)) n <<= 1;
        ring[0].assign(n, 0.f); ring[1].assign(n, 0.f); mask = n - 1;
        reset();
    }
    void reset() {
        std::fill(ring[0].begin(), ring[0].end(), 0.f); std::fill(ring[1].begin(), ring[1].end(), 0.f);
        wc = 0; divLeft = 0; event = 0; fade = 0; holdL = holdR = 0; holdCount = 0;
        rng.seed(0x611C4u);
    }
    inline float at(int c, uint32_t abs) const { return ring[c][abs & mask]; }

    // division: 0 = 1/4, 1 = 1/8, 2 = 1/16, 3 = 1/32 note
    void process(float* L, float* R, int n, float bpm, int division, float chance, float crush, float mix) {
        const float beats = 1.f / (float)(1 << (division < 0 ? 0 : (division > 3 ? 3 : division)));
        const int divLen = std::max(64, (int)(beats * 60.f / clampf(bpm, 20.f, 400.f) * sr));
        const float fC = onePoleCoef(0.003f, sr);
        const float bits = 16.f - crush * 13.f, q = std::exp2(bits - 1.f);
        const float holdN = 1.f + crush * crush * 23.f;
        for (int i = 0; i < n; ++i) {
            ring[0][wc & mask] = L[i]; ring[1][wc & mask] = R[i];
            ++wc;
            if (--divLeft <= 0) {
                divLeft = divLen;
                event = 0;
                if (rng.uni() < chance) {
                    event = 1 + (int)(rng.next() % 4u);
                    evPos = 0; evLen = divLen; evStart = wc;
                    if (event == 1) { sliceLen = std::max(32, divLen >> (int)(rng.next() % 3u)); evStart = wc - (uint32_t)sliceLen; }
                    if (event == 2) evStart = wc - (uint32_t)divLen;
                }
            }
            float gl = L[i], gr = R[i];
            if (event != 0) {
                float a = 1.f;
                if (event == 1) {           // repeat the last slice
                    const int p = evPos % sliceLen;
                    gl = at(0, evStart + (uint32_t)p); gr = at(1, evStart + (uint32_t)p);
                    a = std::min(1.f, std::min((float)p, (float)(sliceLen - p)) / 48.f);
                } else if (event == 2) {    // play the last division backwards
                    const uint32_t idx = evStart + (uint32_t)(divLen - 1 - evPos);
                    gl = at(0, idx); gr = at(1, idx);
                } else if (event == 3) {    // tape stop
                    const float t = (float)evPos / (float)evLen;
                    const float posf = (float)evLen * (t - 0.5f * t * t);
                    const uint32_t i0 = evStart + (uint32_t)posf; const float fr = posf - std::floor(posf);
                    gl = at(0, i0) + (at(0, i0 + 1) - at(0, i0)) * fr;
                    gr = at(1, i0) + (at(1, i0 + 1) - at(1, i0)) * fr;
                    a = 1.f - t * t;
                } else {                    // gate: chopped on and off in 32nds of the division
                    const int step = std::max(8, evLen / 8);
                    a = ((evPos / step) & 1) ? 0.f : 1.f;
                }
                gl *= a; gr *= a;
                if (++evPos >= evLen) event = 0;
            }
            fade += fC * ((event != 0 ? 1.f : 0.f) - fade);
            float ol = L[i] + (gl - L[i]) * fade, orr = R[i] + (gr - R[i]) * fade;
            if (crush > 0.f) {
                if ((holdCount += 1.f) >= holdN) { holdCount -= holdN; holdL = std::round(ol * q) / q; holdR = std::round(orr * q) / q; }
                ol = holdL; orr = holdR;
            }
            L[i] = L[i] * (1.f - mix) + ol * mix;
            R[i] = R[i] * (1.f - mix) + orr * mix;
        }
    }
};

// ---------------------------------------------------------------- Haas widener: delays the right channel by up to 40 ms

struct Haas {
    DelayLine dl;
    float cur = 0, sr = 48000;
    void prepare(float sampleRate) { sr = sampleRate; dl.resize((uint32_t)(sr * 0.05f)); reset(); }
    void reset() { dl.clear(); cur = 0; }
    void process(float* L, float* R, int n, float ms) {
        (void)L;
        const float target = clampf(ms * 0.001f * sr, 1.f, sr * 0.045f);
        const float c = onePoleCoef(0.05f, sr);
        for (int i = 0; i < n; ++i) {
            cur += c * (target - cur);
            dl.write(R[i]);
            R[i] = dl.read(std::max(1.f, cur));
        }
    }
};

// ---------------------------------------------------------------- input analysis for the vocoder (24 fixed bands)

struct InputAnalyser {
    enum { kBands = 24 };
    BiquadCoef c[kBands]; BiquadState s[kBands];
    float env[kBands] = {0}, freq[kBands] = {0}, sr = 0;
    void prepare(float sampleRate) {
        sr = sampleRate;
        const float lo = 110.f, hi = std::min(9000.f, sr * 0.42f);
        const float bwOct = std::log2(hi / lo) / (float)(kBands - 1);
        const float p2 = std::exp2(bwOct * 0.85f), q = std::sqrt(p2) / (p2 - 1.f);
        for (int b = 0; b < kBands; ++b) { freq[b] = lo * std::pow(hi / lo, (float)b / (float)(kBands - 1)); c[b].bandpass(freq[b], q, sr); }
        reset();
    }
    void reset() { for (int b = 0; b < kBands; ++b) { s[b].reset(); env[b] = 0; } }
    void process(const float* inL, const float* inR, int n) {
        const float aC = onePoleCoef(0.004f, sr), rC = onePoleCoef(0.04f, sr);
        for (int i = 0; i < n; ++i) {
            const float x = 0.5f * (inL[i] + inR[i]);
            for (int b = 0; b < kBands; ++b) {
                const float y = std::fabs(s[b].tick(c[b], x));
                env[b] += (y > env[b] ? aC : rC) * (y - env[b]);
            }
        }
        for (int b = 0; b < kBands; ++b) env[b] = undenorm(env[b]);
    }
    // Envelope at any frequency, interpolated on a log scale.
    float at(float f) const {
        if (f <= freq[0]) return env[0];
        if (f >= freq[kBands - 1]) return env[kBands - 1];
        const float pos = std::log(f / freq[0]) / std::log(freq[kBands - 1] / freq[0]) * (float)(kBands - 1);
        const int i = (int)pos; const float t = pos - (float)i;
        return env[i] + (env[i + 1] - env[i]) * t;
    }
};

} // namespace vv
