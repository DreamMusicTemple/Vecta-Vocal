// Vektur Vocal - shared DSP building blocks
// Dream Music Temple
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>

namespace vv {

constexpr float kPi = 3.14159265358979323846f;
constexpr float kTwoPi = 6.28318530717958647692f;

inline float clampf(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline float lerp(float a, float b, float t) { return a + (b - a) * t; }
inline float dbToLin(float db) { return std::pow(10.f, db * 0.05f); }
inline float linToDb(float l) { return 20.f * std::log10(std::max(l, 1e-9f)); }
inline float semisToRatio(float s) { return std::exp2(s / 12.f); }
inline float midiToHz(float m) { return 440.f * std::exp2((m - 69.f) / 12.f); }
// One-pole coefficient for a time constant in seconds at a given update rate.
inline float onePoleCoef(float seconds, float rate) {
    return seconds <= 0.f ? 1.f : 1.f - std::exp(-1.f / (seconds * rate));
}
inline float undenorm(float v) { return (std::fabs(v) < 1e-20f) ? 0.f : v; }

struct Rng {
    uint32_t s = 0x9E3779B9u;
    void seed(uint32_t v) { s = v ? v : 0x9E3779B9u; }
    uint32_t next() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s; }
    float uni() { return (float)(next() >> 8) * (1.f / 16777216.f); }   // 0..1
    float bi() { return uni() * 2.f - 1.f; }                            // -1..1
};

// RBJ biquad coefficients (normalised, a0 = 1).
struct BiquadCoef {
    float b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0;

    void identity() { b0 = 1; b1 = b2 = a1 = a2 = 0; }
    void set(float B0, float B1, float B2, float A0, float A1, float A2) {
        const float i = 1.f / A0;
        b0 = B0 * i; b1 = B1 * i; b2 = B2 * i; a1 = A1 * i; a2 = A2 * i;
    }
    static float w0(float f, float sr) { return kTwoPi * clampf(f, 10.f, sr * 0.47f) / sr; }
    void lowpass(float f, float q, float sr) {
        const float w = w0(f, sr), c = std::cos(w), al = std::sin(w) / (2 * q);
        set((1 - c) * 0.5f, 1 - c, (1 - c) * 0.5f, 1 + al, -2 * c, 1 - al);
    }
    void highpass(float f, float q, float sr) {
        const float w = w0(f, sr), c = std::cos(w), al = std::sin(w) / (2 * q);
        set((1 + c) * 0.5f, -(1 + c), (1 + c) * 0.5f, 1 + al, -2 * c, 1 - al);
    }
    // Band-pass with 0 dB peak gain.
    void bandpass(float f, float q, float sr) {
        const float w = w0(f, sr), c = std::cos(w), al = std::sin(w) / (2 * q);
        set(al, 0, -al, 1 + al, -2 * c, 1 - al);
    }
    void peak(float f, float gainDb, float q, float sr) {
        const float A = std::pow(10.f, gainDb / 40.f);
        const float w = w0(f, sr), c = std::cos(w), al = std::sin(w) / (2 * q);
        set(1 + al * A, -2 * c, 1 - al * A, 1 + al / A, -2 * c, 1 - al / A);
    }
    void lowshelf(float f, float gainDb, float q, float sr) {
        const float A = std::pow(10.f, gainDb / 40.f);
        const float w = w0(f, sr), c = std::cos(w), al = std::sin(w) / (2 * q), s = 2 * std::sqrt(A) * al;
        set(A * ((A + 1) - (A - 1) * c + s), 2 * A * ((A - 1) - (A + 1) * c), A * ((A + 1) - (A - 1) * c - s),
            (A + 1) + (A - 1) * c + s, -2 * ((A - 1) + (A + 1) * c), (A + 1) + (A - 1) * c - s);
    }
    void highshelf(float f, float gainDb, float q, float sr) {
        const float A = std::pow(10.f, gainDb / 40.f);
        const float w = w0(f, sr), c = std::cos(w), al = std::sin(w) / (2 * q), s = 2 * std::sqrt(A) * al;
        set(A * ((A + 1) + (A - 1) * c + s), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - s),
            (A + 1) - (A - 1) * c + s, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - s);
    }
    // Magnitude response at frequency f.
    float magnitude(float f, float sr) const {
        const float w = kTwoPi * f / sr;
        const float c1 = std::cos(w), s1 = std::sin(w), c2 = std::cos(2 * w), s2 = std::sin(2 * w);
        const float nr = b0 + b1 * c1 + b2 * c2, ni = -(b1 * s1 + b2 * s2);
        const float dr = 1 + a1 * c1 + a2 * c2, di = -(a1 * s1 + a2 * s2);
        return std::sqrt((nr * nr + ni * ni) / std::max(dr * dr + di * di, 1e-12f));
    }
};

struct BiquadState {
    float z1 = 0, z2 = 0;
    void reset() { z1 = z2 = 0; }
    inline float tick(const BiquadCoef& c, float x) {
        const float y = c.b0 * x + z1;
        z1 = c.b1 * x - c.a1 * y + z2;
        z2 = c.b2 * x - c.a2 * y;
        return y;
    }
};

struct StereoBiquad {
    BiquadCoef c;
    BiquadState l, r;
    void reset() { l.reset(); r.reset(); }
    inline void tick(float& L, float& R) { L = l.tick(c, L); R = r.tick(c, R); }
};

struct OnePoleLP {
    float z = 0, a = 1;
    void setCutoff(float f, float sr) { a = 1.f - std::exp(-kTwoPi * clampf(f, 1.f, sr * 0.49f) / sr); }
    inline float tick(float x) { z += a * (x - z); return z; }
    void reset() { z = 0; }
};

// Interpolating delay line (power-of-two length).
struct DelayLine {
    std::vector<float> buf;
    uint32_t mask = 0, w = 0;
    void resize(uint32_t minLen) {
        uint32_t n = 16;
        while (n < minLen) n <<= 1;
        buf.assign(n, 0.f);
        mask = n - 1; w = 0;
    }
    void clear() { std::fill(buf.begin(), buf.end(), 0.f); }
    inline void write(float x) { buf[w] = x; w = (w + 1) & mask; }
    // Delay in samples behind the most recently written sample (>= 1).
    inline float read(float d) const {
        const float p = (float)w - d + (float)(mask + 1);
        const uint32_t i = (uint32_t)p;
        const float f = p - (float)i;
        const float a = buf[i & mask], b = buf[(i + 1) & mask];
        return a + (b - a) * f;
    }
    inline float readInt(uint32_t d) const { return buf[(w - d) & mask]; }
};

struct Allpass {
    DelayLine dl;
    uint32_t len = 1;
    float g = 0.5f;
    void init(uint32_t maxLen) { dl.resize(maxLen + 4); }
    inline float tick(float x) {
        const float d = dl.readInt(len);
        const float v = x - g * d;
        dl.write(v);
        return d + g * v;
    }
};

// In-place radix-2 FFT (n must be a power of two).
inline void fft(float* re, float* im, int n) {
    for (int i = 1, j = 0; i < n; ++i) {
        int bit = n >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) { std::swap(re[i], re[j]); std::swap(im[i], im[j]); }
    }
    for (int len = 2; len <= n; len <<= 1) {
        const float ang = -kTwoPi / (float)len;
        const float wr = std::cos(ang), wi = std::sin(ang);
        for (int i = 0; i < n; i += len) {
            float cr = 1, ci = 0;
            for (int k = 0; k < len / 2; ++k) {
                const int a = i + k, b = i + k + len / 2;
                const float tr = re[b] * cr - im[b] * ci, ti = re[b] * ci + im[b] * cr;
                re[b] = re[a] - tr; im[b] = im[a] - ti;
                re[a] += tr; im[a] += ti;
                const float t = cr * wr - ci * wi;
                ci = cr * wi + ci * wr; cr = t;
            }
        }
    }
}

} // namespace vv
