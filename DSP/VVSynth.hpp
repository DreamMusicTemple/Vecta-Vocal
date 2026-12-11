// Vektur Vocal - voice engines (formant, articulatory, FOF, vocoder)
// Dream Music Temple
#pragma once
#include "VVCommon.hpp"
#include "VVParams.hpp"
#include "VVFx2.hpp"

namespace vv {

// ---------------------------------------------------------------- vowel model

struct Formants { float f[5], bw[5], a[5]; };

// Position on the vowel pad (x: front -> back, y: close -> open) to five formants.
inline void vowelFormants(float x, float y, Formants& out) {
    struct V { float px, py; float f[5], db[5], bw[5]; };
    static const V v[5] = {
        {0.05f, 0.08f, {290, 1870, 2800, 3250, 3540}, {0, -15, -18, -20, -30}, {40, 90, 100, 120, 120}},   // I
        {0.12f, 0.55f, {400, 1700, 2600, 3200, 3580}, {0, -14, -12, -14, -20}, {70, 80, 100, 120, 120}},   // E
        {0.50f, 0.95f, {650, 1080, 2650, 2900, 3250}, {0, -6, -7, -8, -22}, {80, 90, 120, 130, 140}},      // A
        {0.88f, 0.55f, {400, 800, 2600, 2800, 3000}, {0, -10, -12, -12, -26}, {40, 80, 100, 120, 120}},    // O
        {0.95f, 0.08f, {350, 600, 2700, 2900, 3300}, {0, -20, -17, -14, -26}, {40, 60, 100, 120, 120}},    // U
    };
    float w[5], sum = 0;
    for (int i = 0; i < 5; ++i) {
        const float dx = x - v[i].px, dy = y - v[i].py;
        const float d2 = dx * dx + dy * dy + 0.004f;
        w[i] = 1.f / (d2 * std::sqrt(d2));
        sum += w[i];
    }
    for (int k = 0; k < 5; ++k) {
        float lf = 0, db = 0, bw = 0;
        for (int i = 0; i < 5; ++i) {
            const float wi = w[i] / sum;
            lf += wi * std::log(v[i].f[k]);
            db += wi * v[i].db[k];
            bw += wi * v[i].bw[k];
        }
        out.f[k] = std::exp(lf);
        out.a[k] = dbToLin(db);
        out.bw[k] = bw;
    }
}

// ---------------------------------------------------------------- scale snap

// Scale library: bit n set = n semitones above the key is in the scale. Order must match the "scale" parameter labels.
enum { kNumScales = 46 };
inline uint16_t scaleMask(int scale) {
    static const uint16_t m[kNumScales] = {
        0xFFFu /* Chromatic */,
        0xAB5u /* Major (Ionian) */,
        0x5ADu /* Natural Minor (Aeolian) */,
        0x295u /* Major Pentatonic */,
        0x4A9u /* Minor Pentatonic */,
        0x6ADu /* Dorian */,
        0x9ADu /* Harmonic Minor */,
        0xAADu /* Melodic Minor */,
        0x5ABu /* Phrygian */,
        0xAD5u /* Lydian */,
        0x6B5u /* Mixolydian */,
        0x56Bu /* Locrian */,
        0x4E9u /* Blues */,
        0x29Du /* Major Blues */,
        0x9B5u /* Harmonic Major */,
        0x6D5u /* Lydian Dominant */,
        0x55Bu /* Altered (Super Locrian) */,
        0x5B3u /* Phrygian Dominant */,
        0x9B3u /* Double Harmonic */,
        0x9CDu /* Hungarian Minor */,
        0x6D9u /* Hungarian Major */,
        0xAABu /* Neapolitan Major */,
        0x9ABu /* Neapolitan Minor */,
        0x973u /* Persian */,
        0xD53u /* Enigmatic */,
        0x6CDu /* Romanian Minor */,
        0x555u /* Whole Tone */,
        0xB6Du /* Diminished (Whole-Half) */,
        0x6DBu /* Diminished (Half-Whole) */,
        0x999u /* Augmented */,
        0x655u /* Prometheus */,
        0xEB5u /* Bebop Dominant */,
        0xBB5u /* Bebop Major */,
        0x57Bu /* Spanish 8-Tone */,
        0x18Du /* Hirajoshi */,
        0x4A3u /* In Sen */,
        0x463u /* Iwato */,
        0x28Du /* Kumoi */,
        0x2A5u /* Yo */,
        0x8B1u /* Ryukyu */,
        0x18Bu /* Pelog */,
        0x4A5u /* Egyptian */,
        0x8D1u /* Chinese */,
        0x091u /* Major Triad */,
        0x089u /* Minor Triad */,
        0x081u /* Fifths Only */
    };
    return m[scale < 0 ? 0 : (scale >= kNumScales ? kNumScales - 1 : scale)];
}
inline bool inScale(int note, int key, uint16_t mask) { return (mask >> ((((note - key) % 12) + 12) % 12)) & 1; }

inline float snapToScale(float pitch, int key, uint16_t mask) {
    const int n = (int)std::floor(pitch + 0.5f);
    int best = n;
    float bestDist = 1e9f;
    for (int k = n - 6; k <= n + 6; ++k) {
        const int pc = (((k - key) % 12) + 12) % 12;
        if ((mask >> pc) & 1) {
            const float d = std::fabs(pitch - (float)k);
            if (d < bestDist) { bestDist = d; best = k; }
        }
    }
    return (float)best;
}

inline float polyblep(float t, float dt) {
    if (t < dt) { t /= dt; return t + t - t * t - 1.f; }
    if (t > 1.f - dt) { t = (t - 1.f) / dt; return t * t + t + t + 1.f; }
    return 0.f;
}

// ---------------------------------------------------------------- control data

struct HarmCtl { bool on; float semis; float fine; float level; };

// Per-layer control snapshot, refreshed once per control block.
struct LayerCtl {
    bool on = false;
    int engine = 0;
    float vowelX = 0.5f, vowelY = 0.9f;
    float shiftRatio = 1, breath = 0, tense = 0.5f, shapeA = 0.5f, shapeB = 0.3f, throat = 1;
    float attack = 0.04f, decay = 0.2f, sustain = 0.85f, release = 0.25f;   // seconds
    bool tuneOn = false, bendOn = true;
    int vocSource = 0;           // vocoder: 0 vowel model, 1 audio input
    // vocoder: bands (0 = from Shape A, else 8/12/16/20/24), follower attack and release (s), band width 0..1,
    // sibilance 0..1, formant shift (semitones), carrier (0 Shape B, 1 saw, 2 pulse, 3 supersaw, 4 noise), freeze, emphasis
    int vocBands = 0, vocCarrier = 0;
    float vocAttack = 0.002f, vocRelease = 0.002f, vocWidth = 0.55f, vocSib = 0, vocShift = 0, vocEmph = 0;
    bool vocFreeze = false;
    float tuneSpeed = 0.02f, human = 0.25f, transpose = 0;
    HarmCtl harm[kNumHarm];
    int key = 0;
    uint16_t mask = 0x0FFF;
    float tuneRatio = 1;         // master frequency: 1 for A = 440 Hz
};

// Per-note context shared by the four layers of a note.
struct NoteCtx {
    float pitch = 60;        // semitones, including glide and vibrato
    float bend = 0;          // semitones from the pitch wheel and head tilt, applied where the layer allows it
    const struct InputAnalyser* input = nullptr;   // set when audio input is present
    float velocity = 1;
    float pressure = 0;      // 0..1
    bool hasVowel = false;   // vowel sequence override
    float vowelX = 0.5f, vowelY = 0.9f;
};

enum { kMaxTract = 128, kMaxBands = 24, kCtlBlock = 64 };

// ---------------------------------------------------------------- one layer of one note

struct LayerVoice {
    // oscillators: 0 = main, 1..4 = extra up/down voices
    float phase[5] = {0, 0, 0, 0, 0};
    float pulseT[5] = {-1, -1, -1, -1, -1};
    int envStage = 0;            // 0 idle, 1 attack, 2 decay/sustain, 3 release
    float env = 0;
    bool pitchInit = false;
    float corr = 60, drift = 0, driftTarget = 0;
    int driftCount = 0;
    float glot = 0, noiseLP = 0;
    Rng rng;

    BiquadCoef fc[5]; BiquadState fs[5]; float fa[5] = {0, 0, 0, 0, 0};
    float rc1[5] = {0}, rc2[5] = {0}, rg[5] = {0}, ry1[5] = {0}, ry2[5] = {0};
    BiquadCoef vc[kMaxBands]; BiquadState vs[kMaxBands]; float vg[kMaxBands] = {0}, vgs[kMaxBands] = {0};
    float vFreq[kMaxBands] = {0};
    int vBands = 0; float vSr = 0, vWidth = -1; bool vHeld = false;
    float sPh[6] = {0, 0, 0, 0, 0, 0}; float hpX = 0, hpY = 0, sibEnv = 0;
    float tR[kMaxTract] = {0}, tL[kMaxTract] = {0}, jR[kMaxTract + 1] = {0}, jL[kMaxTract + 1] = {0};
    float diam[kMaxTract] = {0}, refl[kMaxTract + 1] = {0};
    int tN = 0; float lipPrev = 0;
    int lastEngine = -1;

    bool active() const { return envStage != 0; }

    void resetFilters() {
        for (int k = 0; k < 5; ++k) { fs[k].reset(); ry1[k] = ry2[k] = 0; fa[k] = 0; pulseT[k] = -1; }
        for (int b = 0; b < kMaxBands; ++b) { vs[b].reset(); vgs[b] = 0; }
        hpX = hpY = sibEnv = 0;
        std::memset(tR, 0, sizeof(tR)); std::memset(tL, 0, sizeof(tL));
        std::memset(jR, 0, sizeof(jR)); std::memset(jL, 0, sizeof(jL));
        for (int i = 0; i < kMaxTract; ++i) diam[i] = 1.5f;
        glot = noiseLP = lipPrev = 0;
        tN = 0;
    }

    void trigger(uint32_t seed) {
        if (envStage == 0) {
            rng.seed(seed);
            resetFilters();
            phase[0] = 0;
            for (int k = 1; k < 5; ++k) phase[k] = rng.uni();
            for (int k = 0; k < 6; ++k) sPh[k] = rng.uni();
            vHeld = false;
            env = 0;
            pitchInit = false;
        }
        envStage = 1;
    }
    void releaseNote() { if (envStage != 0) envStage = 3; }
    void kill() { envStage = 0; env = 0; }

    // Tract diameter at position t (0 = glottis, 1 = lips).
    // The pad position blends five reference area functions (A, E, I, O, U); A scales how strongly the
    // tongue shapes the tube (0 = neutral tube, 1 = exaggerated) and B rounds or spreads the lips.
    static void tractWeights(float X, float Y, float* w) {
        static const float px[5] = {0.50f, 0.12f, 0.05f, 0.88f, 0.95f}, py[5] = {0.95f, 0.55f, 0.08f, 0.55f, 0.08f};
        float sum = 0;
        for (int i = 0; i < 5; ++i) {
            const float dx = X - px[i], dy = Y - py[i];
            const float d2 = dx * dx + dy * dy + 0.004f;
            w[i] = 1.f / (d2 * std::sqrt(d2));
            sum += w[i];
        }
        for (int i = 0; i < 5; ++i) w[i] /= sum;
    }
    static float tractDiameter(float t, const float* w, float A, float B) {
        // log areas (cm^2), ten points from glottis to lips
        static const float la[5][10] = {
            {-0.69f, -0.69f, -0.36f, 0.00f, 0.41f, 0.92f, 1.39f, 1.61f, 1.61f, 1.10f},   // A
            {-0.69f, 0.69f, 1.61f, 1.79f, 1.61f, 1.10f, 0.41f, 0.26f, 0.92f, 1.25f},      // E
            {-0.69f, 1.10f, 2.08f, 2.30f, 2.20f, 1.61f, 0.41f, -0.92f, -0.69f, 0.41f},    // I
            {-0.69f, 0.41f, 0.18f, 0.00f, 0.69f, 1.50f, 1.87f, 1.95f, 1.39f, -0.22f},     // O
            {-0.69f, 0.69f, 1.61f, 1.79f, 1.10f, -0.51f, 0.69f, 1.79f, 1.95f, -1.20f},    // U
        };
        const float u = clampf(t, 0.f, 1.f) * 9.f;
        const int i0 = std::min((int)u, 8);
        const float f = u - (float)i0;
        float v = 0;
        for (int k = 0; k < 5; ++k) v += w[k] * lerp(la[k][i0], la[k][i0 + 1], f);
        const float neutral = 1.0f;                      // log area of a relaxed tube
        const float glot = clampf(t * 9.f, 0.f, 1.f);    // keep the glottal end fixed
        v = lerp(v, neutral + (v - neutral) * (2.f * A), glot);
        if (t > 0.86f) v += (0.3f - B) * 2.4f * clampf((t - 0.86f) / 0.1f, 0.f, 1.f);
        return std::exp(0.5f * clampf(v, -2.6f, 2.6f));
    }

    // Renders `count` (<= kCtlBlock) samples, adding to out. Returns false when the voice has finished.
    bool render(const LayerCtl& c, const NoteCtx& n, float sr, int quality, float* out, int count) {
        if (envStage == 0) return false;
        if (c.engine != lastEngine) { resetFilters(); lastEngine = c.engine; }
        const float blockRate = sr / (float)count;
        const float shapeC = onePoleCoef(0.004f, blockRate);   // vowel shape smoothing, about 4 ms

        // ---- pitch: humanise drift, autotune, extra voices
        driftCount -= count;
        if (driftCount <= 0) {   // new drift target every 40 to 160 ms, whatever the control block size
            driftCount = (int)((0.04f + rng.uni() * 0.12f) * sr);
            driftTarget = rng.bi();
        }
        drift += (driftTarget - drift) * onePoleCoef(0.12f, blockRate);
        const float raw = n.pitch + (c.bendOn ? n.bend : 0.f) + c.transpose + drift * c.human * 0.22f + rng.bi() * c.human * 0.02f;
        if (c.tuneOn) {
            const float target = snapToScale(raw, c.key, c.mask);
            if (!pitchInit) corr = target;
            else corr += (target - corr) * onePoleCoef(c.tuneSpeed, blockRate);
        } else {
            corr = raw;
        }
        pitchInit = true;

        float inc[5], lv[5];
        inc[0] = clampf(midiToHz(corr) * c.tuneRatio / sr, 1e-5f, 0.45f);
        lv[0] = 1;
        float power = 1;
        for (int h = 0; h < kNumHarm; ++h) {
            const HarmCtl& hc = c.harm[h];
            if (hc.on && hc.level > 0.001f) {
                float p = corr + hc.semis;
                if (c.tuneOn) p = snapToScale(p, c.key, c.mask);
                p += hc.fine * 0.01f;
                inc[h + 1] = clampf(midiToHz(p) * c.tuneRatio / sr, 1e-5f, 0.45f);
                lv[h + 1] = hc.level;
                power += hc.level * hc.level;
            } else {
                inc[h + 1] = 0; lv[h + 1] = 0;
            }
        }
        const float norm = 1.f / std::sqrt(power);

        // ---- vowel
        const float vx = n.hasVowel ? n.vowelX : c.vowelX;
        const float vy = n.hasVowel ? n.vowelY : c.vowelY;
        const float tense = clampf(c.tense + 0.35f * n.pressure + 0.2f * (n.velocity - 0.6f), 0.f, 1.f);
        const float f0 = inc[0] * sr;
        const float glotA = 1.f - std::exp(-kTwoPi * clampf(f0 * (1.5f + tense * tense * 36.f), 200.f, sr * 0.45f) / sr);
        const float noiseA = 1.f - std::exp(-kTwoPi * 900.f / sr);
        const float breath = c.breath;
        const float voiced = 1.f - 0.5f * breath;

        Formants F;
        float tractIn = 0;
        int tOS = 1;
        float fofTa = 1, fofNorm = 1;
        float pulseMix = 0, noiseMix = 0;

        if (c.engine == E_Articulatory) {
            tOS = (quality >= 1 && sr < 50000.f) ? 2 : 1;
            const float fsT = sr * (float)tOS;
            const float lenScale = c.throat / c.shiftRatio;
            float tw[5];
            tractWeights(vx, vy, tw);
            const int N = (int)clampf(std::floor(17.5f * lenScale * fsT / 35000.f + 0.5f), 8.f, (float)(kMaxTract - 1));
            if (N != tN) {
                for (int i = 0; i < kMaxTract; ++i) if (i >= N) { tR[i] = tL[i] = 0; }
                if (tN == 0) for (int i = 0; i < N; ++i) diam[i] = tractDiameter(((float)i + 0.5f) / (float)N, tw, c.shapeA, c.shapeB);
                tN = N;
            }
            for (int i = 0; i < N; ++i) {
                const float target = tractDiameter(((float)i + 0.5f) / (float)N, tw, c.shapeA, c.shapeB);
                diam[i] += shapeC * (target - diam[i]);
            }
            for (int i = 1; i < N; ++i) {
                const float a0 = diam[i - 1] * diam[i - 1], a1 = diam[i] * diam[i];
                refl[i] = (a0 - a1) / (a0 + a1);
            }
            tractIn = 0.22f;
        } else {
            vowelFormants(vx, vy, F);
            const float scale = c.shiftRatio / c.throat;
            for (int k = 0; k < 5; ++k) F.f[k] = clampf(F.f[k] * scale, 60.f, sr * 0.45f);
            if (c.engine == E_Formant) {
                const float res = std::exp2(lerp(-1.2f, 1.6f, c.shapeA));      // resonance (Q scale)
                const float pres = dbToLin(c.shapeB * 14.f);                   // presence on F3..F5
                for (int k = 0; k < 5; ++k) {
                    fc[k].bandpass(F.f[k], clampf(F.f[k] / F.bw[k] * res, 0.7f, 60.f), sr);
                    const float a = F.a[k] * (k >= 2 ? pres : 1.f);
                    fa[k] += shapeC * (a - fa[k]);
                }
            } else if (c.engine == E_FOF) {
                const float bwScale = std::exp2(lerp(1.6f, -1.6f, c.shapeB));  // grain decay
                for (int k = 0; k < 5; ++k) {
                    const float r = std::exp(-kPi * F.bw[k] * bwScale / sr);
                    const float w = kTwoPi * F.f[k] / sr;
                    rc1[k] = 2 * r * std::cos(w); rc2[k] = r * r; rg[k] = std::sin(w);
                    fa[k] += shapeC * (F.a[k] - fa[k]);
                }
                fofTa = std::max(2.f, lerp(0.00015f, 0.004f, c.shapeA * c.shapeA) * sr);   // skirt (attack)
                fofTa = std::min(fofTa, 0.9f / inc[0]);
                fofNorm = 2.f / fofTa;
            } else { // vocoder
                static const int bandChoice[6] = {0, 8, 12, 16, 20, 24};
                const int nb = c.vocBands > 0 ? bandChoice[std::min(5, c.vocBands)] : 6 + (int)std::floor(c.shapeA * 18.f + 0.5f);
                if (nb != vBands || sr != vSr || std::fabs(c.vocWidth - vWidth) > 0.01f) {
                    vBands = nb; vSr = sr; vWidth = c.vocWidth;
                    const float lo = 110.f, hi = std::min(9000.f, sr * 0.42f);
                    const float bwOct = std::log2(hi / lo) / (float)(nb - 1);
                    const float p2 = std::exp2(bwOct * (0.3f + c.vocWidth));
                    const float q = std::sqrt(p2) / (p2 - 1.f);
                    for (int b = 0; b < nb; ++b) {
                        vFreq[b] = lo * std::pow(hi / lo, (float)b / (float)(nb - 1));
                        vc[b].bandpass(vFreq[b], q, sr);
                        vs[b].reset();
                    }
                }
                const bool fromInput = c.vocSource == 1 && n.input != nullptr;
                const float shiftDiv = std::exp2(-c.vocShift / 12.f);   // read the modulator lower to move its formants up
                if (!(c.vocFreeze && vHeld)) {
                    for (int b = 0; b < vBands; ++b) {
                        const float fa = vFreq[b] * shiftDiv;
                        const float tilt = 1.f + c.vocEmph * 3.f * (float)b / (float)std::max(1, vBands - 1);
                        if (fromInput) { const float e = n.input->at(fa) * 40.f; vg[b] = e / (1.f + e) * tilt; continue; }
                        float e = 0;
                        for (int k = 0; k < 5; ++k) {
                            const float u = (fa - F.f[k]) / (std::max(F.bw[k], 60.f) * 1.2f + fa * 0.05f);
                            e += F.a[k] / (1.f + u * u);
                        }
                        vg[b] = e * tilt;
                    }
                    vHeld = true;
                    // sibilance follows the modulator's top end (or the breath of the vowel model)
                    if (fromInput) { const float e = n.input->at(7000.f) * 60.f; sibEnv = e / (1.f + e); }
                    else sibEnv = 0.25f + breath;
                }
                if (c.vocCarrier == 0) {
                    pulseMix = clampf(c.shapeB * 2.f, 0.f, 1.f);
                    noiseMix = clampf(c.shapeB * 2.f - 1.f, 0.f, 1.f) * 0.7f;
                } else {
                    pulseMix = c.vocCarrier == 2 ? 1.f : 0.f;
                    noiseMix = 0.f;
                }
            }
        }

        // ---- envelope coefficients
        const float aC = onePoleCoef(c.attack * 0.35f, sr);
        const float dC = onePoleCoef(c.decay * 0.35f, sr);
        const float rC = onePoleCoef(c.release * 0.25f, sr);
        const float velGain = 0.25f + 0.75f * n.velocity;
        const float vAtk = onePoleCoef(c.vocAttack, sr), vRel = onePoleCoef(c.vocRelease, sr);
        const int N = tN;

        for (int i = 0; i < count; ++i) {
            // envelope
            if (envStage == 1) { env += aC * (1.08f - env); if (env >= 1.f) { env = 1.f; envStage = 2; } }
            else if (envStage == 2) env += dC * (c.sustain - env);
            else { env += rC * (0.f - env); if (env < 0.0004f) { env = 0; envStage = 0; } }

            float y = 0;
            if (c.engine == E_FOF) {
                // pulse-excited formant resonators: each pulse rings every formant (a FOF grain)
                float ex = 0;
                for (int k = 0; k < 5; ++k) {
                    if (lv[k] <= 0.f) continue;
                    phase[k] += inc[k];
                    if (phase[k] >= 1.f) { phase[k] -= 1.f; pulseT[k] = 0; }
                    if (pulseT[k] >= 0.f) {
                        ex += lv[k] * 0.5f * (1.f - std::cos(kTwoPi * pulseT[k] / fofTa));
                        pulseT[k] += 1.f;
                        if (pulseT[k] >= fofTa) pulseT[k] = -1;
                    }
                }
                ex *= fofNorm * norm;
                const float nz = rng.bi();
                noiseLP += noiseA * (nz - noiseLP);
                ex = ex * voiced + (nz - noiseLP) * breath * 0.05f;
                for (int k = 0; k < 5; ++k) {
                    const float r = rg[k] * ex + rc1[k] * ry1[k] - rc2[k] * ry2[k];
                    ry2[k] = ry1[k]; ry1[k] = r;
                    y += fa[k] * r;
                }
                y *= 1.0f;
            } else {
                // shared glottal source: band-limited saws through a tenseness low-pass, plus aspiration
                float src = 0, pul = 0;
                for (int k = 0; k < 5; ++k) {
                    if (lv[k] <= 0.f) continue;
                    phase[k] += inc[k];
                    if (phase[k] >= 1.f) phase[k] -= 1.f;
                    const float s = 2.f * phase[k] - 1.f - polyblep(phase[k], inc[k]);
                    src += lv[k] * s;
                    if (pulseMix > 0.f) {
                        float p2 = phase[k] + 0.3f; if (p2 >= 1.f) p2 -= 1.f;
                        pul += lv[k] * (s - (2.f * p2 - 1.f - polyblep(p2, inc[k])));
                    }
                }
                if (pulseMix > 0.f) src = lerp(src, pul, pulseMix);
                src *= norm;
                glot += glotA * (src - glot);
                const float nz = rng.bi();
                noiseLP += noiseA * (nz - noiseLP);
                const float asp = (nz - noiseLP) * (0.35f + 0.65f * (1.f - phase[0])) * breath;
                float x = glot * voiced + asp * 0.6f;

                if (c.engine == E_Formant) {
                    for (int k = 0; k < 5; ++k) y += fa[k] * fs[k].tick(fc[k], x);
                    y *= 3.0f;
                } else if (c.engine == E_Articulatory) {
                    const float xin = x * tractIn;
                    float lip = 0;
                    for (int s = 0; s < tOS; ++s) {
                        jR[0] = tL[0] * 0.75f + xin;
                        jL[N] = tR[N - 1] * -0.85f;
                        for (int j = 1; j < N; ++j) {
                            const float w = refl[j] * (tR[j - 1] + tL[j]);
                            jR[j] = tR[j - 1] - w;
                            jL[j] = tL[j] + w;
                        }
                        for (int j = 0; j < N; ++j) { tR[j] = jR[j] * 0.999f; tL[j] = jL[j + 1] * 0.999f; }
                        lip += tR[N - 1];
                    }
                    lip /= (float)tOS;
                    y = (lip - 0.9f * lipPrev) * 13.f;
                    lipPrev = lip;
                } else {
                    if (c.vocCarrier == 1 || c.vocCarrier == 2) x = src * voiced;           // raw saw or pulse, unfiltered
                    else if (c.vocCarrier == 3) {                                           // supersaw: six more detuned saws
                        static const float det[6] = {-0.11f, -0.07f, -0.03f, 0.03f, 0.07f, 0.11f};
                        float ss = src;
                        for (int k = 0; k < 6; ++k) {
                            const float di = inc[0] * std::exp2(det[k] / 12.f);
                            sPh[k] += di; if (sPh[k] >= 1.f) sPh[k] -= 1.f;
                            ss += 2.f * sPh[k] - 1.f - polyblep(sPh[k], di);
                        }
                        x = ss * 0.4f * voiced;
                    } else if (c.vocCarrier == 4) x = nz * 0.8f;                            // noise: a whispering vocoder
                    x += nz * noiseMix * 0.5f;
                    for (int b = 0; b < vBands; ++b) {
                        vgs[b] += (vg[b] > vgs[b] ? vAtk : vRel) * (vg[b] - vgs[b]);
                        y += vgs[b] * vs[b].tick(vc[b], x);
                    }
                    if (c.vocSib > 0.f) {   // unvoiced detail: high-passed noise riding the modulator's sibilance
                        hpY = 0.86f * (hpY + nz - hpX); hpX = nz;
                        y += hpY * c.vocSib * sibEnv * 0.35f;
                    }
                    y *= 0.9f;
                }
            }
            out[i] += y * env * velGain;
        }
        // keep recursive states healthy
        for (int k = 0; k < 5; ++k) { ry1[k] = undenorm(ry1[k]); ry2[k] = undenorm(ry2[k]); }
        if (!(env == env) || std::fabs(env) > 4.f) { kill(); resetFilters(); }
        return envStage != 0;
    }
};

} // namespace vv
