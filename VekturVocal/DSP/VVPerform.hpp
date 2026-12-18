// Vektur Vocal - performance tools: arpeggiator and the vector path recorder
// Dream Music Temple
// Both run on beats from the engine's transport, so they follow the host tempo (or the standalone Tempo).
// Fixed-size storage only; nothing here allocates.
#pragma once
#include <atomic>
#include "VVCommon.hpp"

namespace vv {

// ---------------------------------------------------------------- arpeggiator

struct ArpSettings {
    int mode = 0, rate = 7, octaves = 1, octMode = 0, steps = 16, ratchet = 2, repeat = 1;
    float gate = 0.6f, swing = 0, prob = 1, ratchetProb = 0, accent = 0.5f, humanize = 0;
    uint8_t pattern[16] = {1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1};   // 0 rest, 1 on, 2 accent
};

struct ArpEvent { double beat; int note; float vel; bool on; };

class Arpeggiator {
public:
    enum { kMaxHeld = 16, kMaxSeq = 64, kMaxEvents = 96 };

    static float rateBeats(int rate) {
        static const float b[11] = {4.f, 2.f, 1.f, 2.f / 3.f, 0.5f, 0.75f, 1.f / 3.f, 0.25f, 0.375f, 1.f / 6.f, 0.125f};
        return b[rate < 0 ? 0 : (rate > 10 ? 10 : rate)];
    }

    void reset() {
        heldCount = 0; evCount = 0; stepIndex = 0; seqIndex = 0; repeatLeft = 0; walk = 0; running = false; sounding = 0;
        rng.seed(0xA4B1u);
    }

    int held() const { return heldCount; }

    void keyDown(int note, float vel) {
        for (int i = 0; i < heldCount; ++i) if (heldNote[i] == note) return;
        if (heldCount >= kMaxHeld) return;
        heldNote[heldCount] = note; heldVel[heldCount] = vel; heldOrder[heldCount] = orderCounter++;
        ++heldCount;
        lastVel = vel;
    }
    void keyUp(int note) {
        for (int i = 0; i < heldCount; ++i)
            if (heldNote[i] == note) {
                for (int j = i; j < heldCount - 1; ++j) { heldNote[j] = heldNote[j + 1]; heldVel[j] = heldVel[j + 1]; heldOrder[j] = heldOrder[j + 1]; }
                --heldCount;
                return;
            }
    }
    void clearHeld() { heldCount = 0; }

    // Produces note events for the beat span [b0, b1). `hostPlaying` aligns a fresh start to the step grid.
    // Returned events are sorted by time within the span; the caller turns them into note on/off.
    template <typename Emit>
    void process(double b0, double b1, const ArpSettings& s, bool hostPlaying, float beatsPerSecond, Emit emit) {
        const double stepLen = rateBeats(s.rate);
        if (heldCount == 0) {
            if (running) { running = false; flushOffs(b0, emit); }
        } else if (!running) {
            running = true; stepIndex = 0; seqIndex = 0; repeatLeft = 0; walk = 0;
            nextStep = hostPlaying ? std::ceil(b0 / stepLen - 1e-9) * stepLen : b0;
        }
        if (running) {
            int guard = 0;
            while (nextStep < b1 && guard++ < 64) {
                fireStep(nextStep, stepLen, s, beatsPerSecond);
                nextStep += stepLen;
            }
        }
        // deliver due events in time order
        for (;;) {
            int best = -1;
            for (int i = 0; i < evCount; ++i) if (ev[i].beat < b1 && (best < 0 || ev[i].beat < ev[best].beat)) best = i;
            if (best < 0) break;
            const ArpEvent e = ev[best];
            ev[best] = ev[--evCount];
            emit(e);
        }
    }

    // Releases every note the arpeggiator has started (when it is switched off or the keys are cleared).
    template <typename Emit>
    void flushOffs(double beat, Emit emit) {
        for (int i = 0; i < evCount; ++i) if (!ev[i].on) emit(ArpEvent{beat, ev[i].note, 0, false});
        evCount = 0;
    }

private:
    int heldNote[kMaxHeld], heldOrder[kMaxHeld], heldCount = 0, orderCounter = 0;
    float heldVel[kMaxHeld], lastVel = 0.8f;
    ArpEvent ev[kMaxEvents];
    int evCount = 0;
    double nextStep = 0;
    int stepIndex = 0, seqIndex = 0, repeatLeft = 0, walk = 0, sounding = 0;
    int lastNote = -1;
    bool running = false;
    Rng rng;

    void push(const ArpEvent& e) { if (evCount < kMaxEvents) ev[evCount++] = e; }

    // Builds the note order for the current mode: sorted (or as played) notes spread across octaves.
    int buildSequence(const ArpSettings& s, int* seq) {
        int base[kMaxHeld];
        const int n = heldCount;
        for (int i = 0; i < n; ++i) base[i] = i;
        if (s.mode == 5) {   // as played: order of pressing
            for (int i = 1; i < n; ++i) for (int j = i; j > 0 && heldOrder[base[j]] < heldOrder[base[j - 1]]; --j) std::swap(base[j], base[j - 1]);
        } else {
            for (int i = 1; i < n; ++i) for (int j = i; j > 0 && heldNote[base[j]] < heldNote[base[j - 1]]; --j) std::swap(base[j], base[j - 1]);
        }
        const int oct = s.octMode == 3 ? 1 : std::max(1, std::min(4, s.octaves));
        int order[8], oc = 0;
        if (s.octMode == 1) for (int o = oct - 1; o >= 0; --o) order[oc++] = o;
        else if (s.octMode == 2) { for (int o = 0; o < oct; ++o) order[oc++] = o; for (int o = oct - 2; o >= 1; --o) order[oc++] = o; }
        else for (int o = 0; o < oct; ++o) order[oc++] = o;
        int len = 0;
        for (int k = 0; k < oc; ++k)
            for (int i = 0; i < n && len < kMaxSeq; ++i) seq[len++] = heldNote[base[i]] + 12 * order[k];
        return len;
    }

    // Picks the next note index for the mode (the sequence is already sorted).
    int pick(const ArpSettings& s, int len) {
        const int i = seqIndex++;
        switch (s.mode) {
            case 1: return len - 1 - i % len;                                                  // down
            case 2: { if (len < 2) return 0; const int p = 2 * len - 2, k = i % p; return k < len ? k : p - k; }        // up-down
            case 3: { if (len < 2) return 0; const int p = 2 * len - 2, k = i % p; return k < len ? len - 1 - k : k - len + 1; } // down-up
            case 4: { const int p = 2 * len, k = i % p; return k < len ? k : p - 1 - k; }       // up-down with repeated ends
            case 6: return (int)(rng.next() % (uint32_t)len);                                  // random
            case 7: { walk += (rng.next() & 1u) ? 1 : -1; walk = ((walk % len) + len) % len; return walk; } // random walk
            case 8: { const int k = i % len; return (k & 1) ? len - 1 - k / 2 : k / 2; }       // converge
            case 9: { const int k = i % len, mid = (len - 1) / 2; const int off = (k + 1) / 2; return (k & 1) ? std::min(len - 1, mid + off) : std::max(0, mid - off); } // diverge
            case 10: { if (len < 2) return 0; const int k = i % (2 * (len - 1)); return (k & 1) ? 1 + k / 2 : 0; }   // thumb
            case 11: { if (len < 2) return 0; const int k = i % (2 * (len - 1)); return (k & 1) ? k / 2 : len - 1; } // pinky
            default: return i % len;                                                            // up, as played
        }
    }

    void fireStep(double t, double stepLen, const ArpSettings& s, float beatsPerSecond) {
        const int patternStep = stepIndex % std::max(1, std::min(16, s.steps));
        const int stepNo = stepIndex++;
        const double swingDelay = (stepNo & 1) ? s.swing * stepLen * 0.5 : 0.0;
        const uint8_t pv = s.pattern[patternStep];
        if (pv == 0) return;                                   // rest
        if (rng.uni() > s.prob) return;                        // probability
        int seq[kMaxSeq];
        const int len = buildSequence(s, seq);
        if (len == 0) return;

        int notes[kMaxSeq], count = 0;
        if (s.mode == 12) {                                    // chord: every note at once
            for (int i = 0; i < len && count < 16; ++i) notes[count++] = seq[i];
        } else {
            if (repeatLeft <= 0) { lastNote = seq[pick(s, len) % len]; repeatLeft = std::max(1, s.repeat); }
            --repeatLeft;
            int note = lastNote;
            if (s.octMode == 3) note += 12 * (int)(rng.next() % (uint32_t)std::max(1, std::min(4, s.octaves)));
            notes[count++] = note;
        }

        const bool ratchet = s.ratchetProb > 0.f && rng.uni() < s.ratchetProb;
        const int hits = ratchet ? std::max(1, std::min(4, s.ratchet)) : 1;
        const double hitLen = stepLen / hits;
        float vel = lastVel * (pv == 2 ? 1.f + 0.6f * s.accent : 1.f - 0.25f * s.accent);
        for (int h = 0; h < hits; ++h) {
            double on = t + swingDelay + h * hitLen;
            if (s.humanize > 0.f) on += rng.bi() * s.humanize * 0.015 * beatsPerSecond;   // up to ±15 ms
            const double off = on + std::max(0.02, hitLen * s.gate);
            const float v = clampf(vel * (1.f + (s.humanize > 0.f ? rng.bi() * 0.2f * s.humanize : 0.f)) * (h == 0 ? 1.f : 0.85f), 0.05f, 1.f);
            for (int k = 0; k < count; ++k) {
                const int nn = notes[k];
                if (nn < 0 || nn > 127) continue;
                push(ArpEvent{std::max(on, t), nn, v, true});
                push(ArpEvent{off, nn, 0, false});
            }
        }
    }
};

// ---------------------------------------------------------------- vector path recorder

// Records the X/Y vector position at 16 points per beat for 1, 4, 8 or 16 bars of 4/4, then loops it in time with the tempo.
class VectorRecorder {
public:
    enum { kPerBeat = 16, kMaxPoints = 16 * 4 * 16 };
    enum State { Idle = 0, Armed = 1, Recording = 2, Playing = 3 };

    // The path is atomic because the interface reads it (to draw it and to save it) while the audio thread records.
    std::atomic<float> px[kMaxPoints], py[kMaxPoints];
    std::atomic<int> points{0};           // recorded points (0 = nothing recorded)
    std::atomic<double> lengthBeats{0};   // loop length
    double startBeat = 0;      // transport beat the loop starts on
    int state = Idle;
    int pendingBars = 4;

    void reset() { state = points > 0 ? state : Idle; if (state == Recording || state == Armed) state = points > 0 ? Playing : Idle; }

    void arm(int bars) { pendingBars = bars; state = Armed; }
    void stop() { state = Idle; }
    void play() { if (points > 0) state = Playing; }
    void clear() { points = 0; lengthBeats = 0; state = Idle; }

    // Advances over [b0, b1). x, y are the live pad position; outX, outY receive the position to use.
    void process(double b0, double b1, bool hostPlaying, float x, float y, float& outX, float& outY) {
        outX = x; outY = y;
        if (state == Armed) {
            // with the host running, start on the next bar line; otherwise start at once
            const double start = hostPlaying ? std::ceil(b0 / 4.0 - 1e-9) * 4.0 : b0;
            if (start < b1) { startBeat = start; lengthBeats = pendingBars * 4.0; points = 0; state = Recording; }
        }
        if (state == Recording) {
            const int target = (int)std::min((double)kMaxPoints, lengthBeats * kPerBeat);
            const int upto = (int)std::floor((b1 - startBeat) * kPerBeat);
            int k = points.load(std::memory_order_relaxed);
            while (k < upto && k < target) { px[k].store(x, std::memory_order_relaxed); py[k].store(y, std::memory_order_relaxed); points.store(++k, std::memory_order_release); }
            if (points >= target) { points = target; state = Playing; }
            return;
        }
        if (state == Playing && points > 1 && lengthBeats > 0) {
            double pos = std::fmod(b0 - startBeat, lengthBeats);
            if (pos < 0) pos += lengthBeats;
            const double f = pos * kPerBeat;
            const int np = points.load(std::memory_order_relaxed);
            const int i0 = (int)f % np, i1 = (i0 + 1) % np;
            const float t = (float)(f - std::floor(f));
            const float x0 = px[i0].load(std::memory_order_relaxed), x1 = px[i1].load(std::memory_order_relaxed);
            const float y0 = py[i0].load(std::memory_order_relaxed), y1 = py[i1].load(std::memory_order_relaxed);
            outX = x0 + (x1 - x0) * t;
            outY = y0 + (y1 - y0) * t;
        }
    }
};

// Equal-power weights for the four layers from a vector position (L1 top-left, L2 top-right, L3 bottom-left, L4 bottom-right).
inline void vectorWeights(float x, float y, float* w) {
    x = clampf(x, 0.f, 1.f); y = clampf(y, 0.f, 1.f);
    w[0] = std::sqrt((1.f - x) * (1.f - y)); w[1] = std::sqrt(x * (1.f - y));
    w[2] = std::sqrt((1.f - x) * y);         w[3] = std::sqrt(x * y);
}

} // namespace vv
