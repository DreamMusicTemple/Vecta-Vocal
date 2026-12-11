// Vektur Vocal - modulation: six LFOs (with hand-drawn custom shapes) and the modulation sources
// Dream Music Temple
// Everything here runs at control rate on the audio thread and uses fixed storage only.
#pragma once
#include "VVCommon.hpp"
#include "VVParams.hpp"

namespace vv {

// Modulation sources. Ids are saved in presets (as names, see modSourceId), so keep the order.
enum ModSource {
    MS_Lfo1 = 0, MS_Lfo2, MS_Lfo3, MS_Lfo4, MS_Lfo5, MS_Lfo6,
    MS_ModWheel, MS_Pressure, MS_Bend, MS_Velocity, MS_Note, MS_VecX, MS_VecY, MS_Random,
    MS_Count
};
inline const char* modSourceId(int s) {
    static const char* ids[MS_Count] = {"lfo1", "lfo2", "lfo3", "lfo4", "lfo5", "lfo6", "modwheel", "pressure", "bend",
                                        "velocity", "note", "vecx", "vecy", "random"};
    return (s >= 0 && s < MS_Count) ? ids[s] : "";
}

enum { kMaxWires = 64, kLfoTable = 256, kMaxLfoNodes = 32 };

// Beats per LFO cycle for each Sync Rate choice (32/1 ... 1/32 T).
inline double lfoSyncBeats(int i) {
    static const double b[20] = {128, 64, 32, 16, 8, 4, 3, 2, 4.0 / 3, 1.5, 1, 2.0 / 3, 0.75, 0.5, 1.0 / 3, 0.375, 0.25, 1.0 / 6, 0.125, 1.0 / 12};
    return b[i < 0 ? 0 : (i > 19 ? 19 : i)];
}

// Builds a custom LFO table from nodes (x, y, c): x 0..1 ascending (first forced to 0, last to 1), y -1..1, and c the
// y of the quadratic bezier control point for the segment that starts at this node (its x sits midway).
// out must hold kLfoTable + 1 values. Safe on any thread (it touches only `out`).
inline void buildLfoTable(const float* xyc, int count, float* out) {
    float x[kMaxLfoNodes], y[kMaxLfoNodes], c[kMaxLfoNodes];
    int n = 0;
    for (int i = 0; i < count && n < kMaxLfoNodes; ++i, ++n) {
        x[n] = clampf(xyc[3 * i], 0, 1); y[n] = clampf(xyc[3 * i + 1], -1, 1); c[n] = clampf(xyc[3 * i + 2], -1.5f, 1.5f);
    }
    if (n < 2) {   // default: a soft triangle
        const float d[12] = {0, 0, 0.5f, 0.25f, 1, 1, 0.75f, -1, -1, 1, 0, -0.5f};
        n = 4; for (int i = 0; i < 4; ++i) { x[i] = d[3 * i]; y[i] = d[3 * i + 1]; c[i] = d[3 * i + 2]; }
    }
    for (int i = 1; i < n; ++i)   // keep nodes in x order
        for (int j = i; j > 0 && x[j] < x[j - 1]; --j) { std::swap(x[j], x[j - 1]); std::swap(y[j], y[j - 1]); std::swap(c[j], c[j - 1]); }
    x[0] = 0; x[n - 1] = 1;
    int k = 0;
    for (int i = 0; i <= kLfoTable; ++i) {
        const float px = (float)i / (float)kLfoTable;
        while (k < n - 2 && px > x[k + 1]) ++k;
        const float span = x[k + 1] - x[k];
        const float t = span > 1e-6f ? clampf((px - x[k]) / span, 0, 1) : 1.f;
        const float u = 1.f - t;
        out[i] = clampf(u * u * y[k] + 2.f * u * t * c[k] + t * t * y[k + 1], -1.f, 1.f);
    }
}

struct LfoSettings {
    int shape = 0, syncRate = 10;
    float rate = 1, phase = 0;
    bool sync = false, hold = false, retrig = false;
};

class Lfo {
public:
    float table[kLfoTable + 1];

    Lfo() { buildLfoTable(nullptr, 0, table); }
    void seed(uint32_t s) { rng.seed(s); next = rng.bi(); prev = 0; sh = rng.bi(); }
    void reset() { phase = 0; done = false; cycles = -1; value = 0; }
    void retrigger() { phase = 0; done = false; newCycle(); }

    // Advances by dt seconds (beat span b0..b1 when synced). Returns the output, -1..1.
    float process(const LfoSettings& s, float dt, double b1, float bps, bool hostPlaying) {
        if (s.sync && hostPlaying && !s.retrig && !s.hold) {
            // locked to the host's bars and beats
            const double pos = b1 / lfoSyncBeats(s.syncRate);
            const long cyc = (long)std::floor(pos);
            if (cyc != cycles) { cycles = cyc; newCycle(); }
            phase = (float)(pos - std::floor(pos));
        } else if (!done) {
            const float freq = s.sync ? bps / (float)lfoSyncBeats(s.syncRate) : s.rate;
            phase += freq * dt;
            if (phase >= 1.f) {
                if (s.hold) { phase = 1.f; done = true; }
                else { phase -= std::floor(phase); newCycle(); }
            }
        }
        float ph = phase + s.phase;
        if (ph >= 1.f && !(done && s.phase == 0.f)) ph -= std::floor(ph);
        if (ph > 1.f) ph = 1.f;
        value = shape(s.shape, ph);
        return value;
    }
    float value = 0;

private:
    float phase = 0, prev = 0, next = 0, sh = 0;
    long cycles = -1;
    bool done = false;
    Rng rng;

    void newCycle() { prev = next; next = rng.bi(); sh = rng.bi(); }

    float shape(int s, float ph) const {
        switch (s) {
            case LS_Sine: return std::sin(kTwoPi * ph);
            case LS_Triangle: return ph < 0.25f ? 4.f * ph : (ph < 0.75f ? 2.f - 4.f * ph : 4.f * ph - 4.f);
            case LS_SawUp: return 2.f * ph - 1.f;
            case LS_SawDown: return 1.f - 2.f * ph;
            case LS_Square: return ph < 0.5f ? 1.f : -1.f;
            case LS_Pulse: return ph < 0.25f ? 1.f : -1.f;
            case LS_Noise: { const float w = 0.5f - 0.5f * std::cos(kPi * ph); return prev + (next - prev) * w; }
            case LS_SampleHold: return sh;
            default: {
                const float f = clampf(ph, 0, 1) * (float)kLfoTable;
                const int i = (int)f;
                if (i >= kLfoTable) return table[kLfoTable];
                return table[i] + (table[i + 1] - table[i]) * (f - (float)i);
            }
        }
    }
};

} // namespace vv
