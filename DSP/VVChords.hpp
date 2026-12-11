// Vektur Vocal - chord generator: progressions in the selected key and scale, chord voicing, and the chord player
// Dream Music Temple
// generateProgression, the text format and chord names run on the main thread (they allocate). ChordPlayer and
// chordTones run on the audio thread with fixed storage.
#pragma once
#include "VVCommon.hpp"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

namespace vv {

enum ChordQuality { CH_Diatonic = 0, CH_Major, CH_Minor, CH_Dim, CH_Aug, CH_Dom7, CH_Power, CH_QualityCount };
enum { kMaxChords = 256, kMaxChordNotes = 8, kChordChannel = 15 };

// One chord of a progression. degree: 0 = the key's first scale note. offset: semitones the chord is moved by
// (a borrowed chord). sus: 0 none, 1 sus2, 2 sus4. ext: 0 auto (the Density dial), 1 triad, 2 7th, 3 9th, 4 11th,
// 5 13th. inv: 0 auto (smoothest move from the last chord), 1 root, 2 first, 3 second, 4 third. oct: -2...2.
struct ChordSlot {
    float start = 0, len = 4;   // beats
    int degree = 0, offset = 0, quality = CH_Diatonic, sus = 0, ext = 0, inv = 0, oct = 0;
};

struct Progression {
    int bars = 8;
    uint32_t seed = 1;
    std::vector<ChordSlot> chords;
};

// ---------------------------------------------------------------- text format: bars|seed|start:len:deg:off:qual:sus:ext:inv:oct,...

inline std::string progressionToText(const Progression& p) {
    std::string s = std::to_string(p.bars) + "|" + std::to_string(p.seed) + "|";
    char b[96];
    for (size_t i = 0; i < p.chords.size(); ++i) {
        const ChordSlot& c = p.chords[i];
        std::snprintf(b, sizeof b, "%s%.4g:%.4g:%d:%d:%d:%d:%d:%d:%d", i ? "," : "", (double)c.start, (double)c.len, c.degree, c.offset,
                      c.quality, c.sus, c.ext, c.inv, c.oct);
        s += b;
    }
    return s;
}

inline Progression progressionFromText(const std::string& text) {
    Progression p;
    p.chords.clear();
    std::vector<std::string> f;
    size_t a = 0;
    for (size_t i = 0; i <= text.size(); ++i)
        if (i == text.size() || text[i] == '|') { f.push_back(text.substr(a, i - a)); a = i + 1; }
    if (f.size() > 0) { const int b = std::atoi(f[0].c_str()); p.bars = (b == 4 || b == 8 || b == 16 || b == 32 || b == 64 || b == 128) ? b : 8; }
    if (f.size() > 1) p.seed = (uint32_t)std::strtoul(f[1].c_str(), nullptr, 10);
    if (f.size() > 2) {
        const std::string& t = f[2];
        size_t s = 0;
        for (size_t i = 0; i <= t.size(); ++i) {
            if (i < t.size() && t[i] != ',') continue;
            const std::string item = t.substr(s, i - s);
            s = i + 1;
            float v[9] = {0, 4, 0, 0, 0, 0, 0, 0, 0};
            int k = 0;
            size_t q = 0;
            for (size_t j = 0; j <= item.size() && k < 9; ++j)
                if (j == item.size() || item[j] == ':') { if (j > q) v[k] = (float)std::atof(item.substr(q, j - q).c_str()); ++k; q = j + 1; }
            if (k < 3 || (int)p.chords.size() >= kMaxChords) continue;
            ChordSlot c;
            c.start = std::max(0.f, v[0]); c.len = std::max(0.25f, v[1]);
            c.degree = std::max(0, std::min(13, (int)std::lround(v[2])));
            c.offset = std::max(-11, std::min(11, (int)std::lround(v[3])));
            c.quality = std::max(0, std::min(CH_QualityCount - 1, (int)std::lround(v[4])));
            c.sus = std::max(0, std::min(2, (int)std::lround(v[5])));
            c.ext = std::max(0, std::min(5, (int)std::lround(v[6])));
            c.inv = std::max(0, std::min(4, (int)std::lround(v[7])));
            c.oct = std::max(-2, std::min(2, (int)std::lround(v[8])));
            p.chords.push_back(c);
        }
    }
    return p;
}

// ---------------------------------------------------------------- chord tones (audio thread safe)

// Scale steps (semitones above the key) from a 12-bit mask relative to the key. Returns the count.
inline int scaleSteps(uint16_t mask, int* steps) {
    int n = 0;
    for (int s = 0; s < 12; ++s) if ((mask >> s) & 1) steps[n++] = s;
    if (n == 0) { steps[0] = 0; n = 1; }
    return n;
}

// The chord's root (semitones above the key, may be negative or above 12) and its intervals above the root.
// Returns the number of tones (at most 7).
inline int chordTones(const ChordSlot& c, uint16_t maskFromKey, float density, int& root, int* iv) {
    static const int majorSteps[7] = {0, 2, 4, 5, 7, 9, 11};
    int steps[12];
    int n = scaleSteps(maskFromKey, steps);
    const int* st = steps;
    bool stacking = n >= 5 && n <= 8;
    if (!stacking) { st = majorSteps; n = 7; }   // chromatic and very small scales: build on the major scale
    const int d = c.degree;
    const auto stepAt = [&](int k) { return st[k % n] + 12 * (k / n); };
    root = stepAt(d) + c.offset;
    int tones = c.ext == 0 ? 3 + (int)std::floor(clampf(density, 0.f, 1.f) * 4.f + 0.5f) : 2 + c.ext;
    tones = std::max(3, std::min(7, tones));
    int count = 0;
    if (c.quality == CH_Diatonic) {
        const int r = stepAt(d);
        for (int k = 0; k < tones; ++k) iv[count++] = stepAt(d + 2 * k) - r;
        // an 11th over a major third clashes: leave it out
        if (tones >= 6 && iv[1] == 4) { for (int k = 5; k < count; ++k) iv[k - 1] = iv[k]; --count; }
    } else {
        static const int base[CH_QualityCount][7] = {
            {0, 4, 7, 11, 14, 17, 21}, {0, 4, 7, 11, 14, 18, 21}, {0, 3, 7, 10, 14, 17, 21}, {0, 3, 6, 9, 14, 17, 20},
            {0, 4, 8, 10, 14, 18, 21}, {0, 4, 7, 10, 14, 17, 21}, {0, 7, 12, 19, 24, 24, 24},
        };
        int t = tones;
        if (c.quality == CH_Dom7) t = std::max(4, t);
        if (c.quality == CH_Power) t = std::min(t - 1, 4);
        for (int k = 0; k < t; ++k) iv[count++] = base[c.quality][k];
        if ((c.quality == CH_Major || c.quality == CH_Dom7) && t >= 6) { for (int k = 5; k < count; ++k) iv[k - 1] = iv[k]; --count; }
    }
    if (c.sus != 0 && count >= 2 && c.quality != CH_Power) iv[1] = c.sus == 1 ? 2 : 5;
    return count;
}

// Voices a chord: an optional bass root and close upper voices placed for the smoothest move from `prev`
// (or the inversion asked for). Notes are MIDI numbers, lowest first. Returns the count.
inline int voiceChord(const ChordSlot& c, int key, uint16_t maskFromKey, float density, int octave, bool bass,
                      const int* prev, int prevCount, int* out) {
    int root, iv[8];
    const int nt = chordTones(c, maskFromKey, density, root, iv);
    const int rootPc = ((key + root) % 12 + 12) % 12;
    const int center = 60 + 12 * (octave + c.oct);
    int count = 0;
    int upperIv[8], un = 0;
    for (int k = 0; k < nt; ++k) {
        if (bass && k == 0 && nt >= 5) continue;   // a lush chord leaves the root to the bass
        upperIv[un++] = iv[k];
    }
    // candidate inversions: rotate which tone is lowest; stack the others above it
    int best[8], bestN = 0; float bestScore = 1e9f;
    const int invCount = std::min(un, 4);
    for (int k = 0; k < invCount; ++k) {
        if (c.inv > 0 && k != (c.inv - 1) % std::max(1, invCount)) continue;
        int notes[8];
        // lowest note: the rotated tone, placed just below the centre
        int lowPc = ((rootPc + upperIv[k]) % 12 + 12) % 12;
        int low = center - 7 + ((lowPc - (center - 7)) % 12 + 12) % 12;
        notes[0] = low;
        int last = low;
        for (int j = 1; j < un; ++j) {
            const int tone = upperIv[(k + j) % un] + (k + j >= un ? 12 : 0);
            const int pc = ((rootPc + tone) % 12 + 12) % 12;
            int nn = last + 1 + ((pc - (last + 1)) % 12 + 12) % 12;
            if (tone - upperIv[k] >= 12 && nn - low < 12) nn += 12;   // keep 9ths, 11ths and 13ths above the octave
            notes[j] = nn; last = nn;
        }
        float score = 0;
        if (prevCount > 0) {
            for (int j = 0; j < un; ++j) {
                int dmin = 99;
                for (int q = 0; q < prevCount; ++q) dmin = std::min(dmin, std::abs(notes[j] - prev[q]));
                score += (float)dmin;
            }
        }
        float mid = 0;
        for (int j = 0; j < un; ++j) mid += (float)notes[j];
        score += std::fabs(mid / (float)un - (float)center) * 0.6f;
        if (c.inv > 0 || score < bestScore) { bestScore = score; bestN = un; for (int j = 0; j < un; ++j) best[j] = notes[j]; }
    }
    if (bass) {
        int b = 36 + 12 * (octave + c.oct) + rootPc;
        if (b >= best[0] - 4) b -= 12;
        out[count++] = std::max(12, b);
    }
    for (int j = 0; j < bestN && count < kMaxChordNotes; ++j) out[count++] = std::max(0, std::min(127, best[j]));
    std::sort(out, out + count);
    return count;
}

// ---------------------------------------------------------------- names (main thread)

inline std::string chordName(const ChordSlot& c, int key, uint16_t maskFromKey, float density) {
    static const char* names[12] = {"C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"};
    int root, iv[8];
    const int n = chordTones(c, maskFromKey, density, root, iv);
    const int pc = ((key + root) % 12 + 12) % 12;
    std::string s = names[pc];
    if (c.quality == CH_Power) return s + "5";
    bool has[32] = {};
    for (int k = 0; k < n; ++k) if (iv[k] >= 0 && iv[k] < 32) has[iv[k]] = true;
    const bool minor3 = has[3], major3 = has[4];
    const bool dim5 = has[6] && !has[7], aug5 = has[8] && !has[7];
    int top = 0;
    for (int k = 0; k < n; ++k) top = std::max(top, iv[k]);
    const int ext = top >= 20 ? 13 : top >= 17 ? 11 : top >= 13 ? 9 : 0;
    const bool maj7 = has[11], min7 = has[10], dim7 = has[9] && dim5 && minor3;
    std::string q;
    if (minor3 && dim5) q = min7 ? "m7b5" : dim7 ? "dim7" : "dim";
    else if (major3 && aug5) q = min7 ? "+7" : "+";
    else {
        if (minor3 && !major3) q = "m";
        if (maj7) q += ext ? "maj" + std::to_string(ext) : "maj7";
        else if (min7) q += ext ? std::to_string(ext) : "7";
        else if (ext) q += "add" + std::to_string(ext == 13 ? 13 : ext == 11 ? 11 : 9);
    }
    if (c.sus == 1) q += "sus2"; else if (c.sus == 2) q += "sus4";
    return s + q;
}

// Roman numeral of the degree (upper case for a major third, lower for minor), for the chord list.
inline std::string chordNumeral(const ChordSlot& c, uint16_t maskFromKey) {
    static const char* up[14] = {"I", "II", "III", "IV", "V", "VI", "VII", "I", "II", "III", "IV", "V", "VI", "VII"};
    static const char* lo[14] = {"i", "ii", "iii", "iv", "v", "vi", "vii", "i", "ii", "iii", "iv", "v", "vi", "vii"};
    int root, iv[8];
    ChordSlot t = c; t.ext = 1; t.sus = 0;
    chordTones(t, maskFromKey, 0, root, iv);
    std::string s;
    if (c.offset > 0) s = "#"; else if (c.offset < 0) s = "b";
    const bool minor = iv[1] == 3;
    s += minor ? lo[c.degree % 14] : up[c.degree % 14];
    if (iv[1] == 3 && iv[2] == 6) s += "°";
    return s;
}

// ---------------------------------------------------------------- generator (main thread)

namespace chorddetail {
struct XRng {
    uint32_t s;
    uint32_t next() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return s; }
    int pick(int n) { return (int)(next() % (uint32_t)std::max(1, n)); }
    bool chance(int percent) { return pick(100) < percent; }
};
inline int weighted(XRng& r, const int* w, int n) {
    int total = 0;
    for (int i = 0; i < n; ++i) total += w[i];
    int x = r.pick(total);
    for (int i = 0; i < n; ++i) { if (x < w[i]) return i; x -= w[i]; }
    return 0;
}
// how strongly each degree leads to each other degree (functional harmony)
static const int kMove[7][7] = {
    {0, 2, 1, 3, 3, 3, 0},   // I
    {0, 0, 0, 1, 5, 1, 1},   // ii
    {0, 1, 0, 2, 0, 4, 0},   // iii
    {2, 2, 0, 0, 4, 1, 1},   // IV
    {5, 0, 1, 1, 0, 3, 0},   // V
    {0, 3, 1, 4, 2, 0, 0},   // vi
    {4, 0, 2, 0, 0, 1, 0},   // vii
};
// a chord a third away that can stand in for it
inline int substitute(XRng& r, int d) {
    switch (d) {
        case 0: return r.chance(60) ? 5 : 2;
        case 3: return 1;
        case 1: return 3;
        case 4: return r.chance(50) ? 6 : 2;
        case 5: return 0;
        case 2: return 4;
        default: return 4;
    }
}
} // namespace chorddetail

// rhythm: 0 one chord every two bars, 1 one chord a bar, 2 two chords a bar, 3 mixed.
inline Progression generateProgression(int bars, int rhythm, uint32_t seed) {
    using namespace chorddetail;
    Progression p;
    p.bars = (bars == 4 || bars == 8 || bars == 16 || bars == 32 || bars == 64 || bars == 128) ? bars : 8;
    p.seed = seed ? seed : 1;
    XRng r{p.seed * 2654435761u + 12345u};
    for (int i = 0; i < 3; ++i) r.next();
    const int secBars = std::min(p.bars, 8);
    const int sections = p.bars / secBars;
    // durations within one section
    auto durations = [&](XRng& rr) {
        std::vector<float> d;
        const int beats = secBars * 4;
        float t = 0;
        while (t < (float)beats - 0.01f) {
            float len = rhythm == 0 ? 8.f : rhythm == 1 ? 4.f : rhythm == 2 ? 2.f : 4.f;
            if (rhythm == 3) {
                const int bar = (int)(t / 4.f);
                const bool lastBars = bar >= secBars - 2;
                if (rr.chance(lastBars ? 45 : 22)) len = 2.f;
                else if (!lastBars && rr.chance(18) && t + 8.f <= (float)beats - 4.f) len = 8.f;
            }
            if (t + len > (float)beats) len = (float)beats - t;
            d.push_back(len);
            t += len;
        }
        return d;
    };
    // one section's degrees: start on `first`, wander by the move table, end with a cadence
    auto makeSection = [&](int first, bool endHome, const std::vector<float>& durs) {
        std::vector<int> deg(durs.size());
        const int n = (int)durs.size();
        deg[0] = first;
        for (int i = 1; i < n; ++i) {
            int w[7];
            for (int k = 0; k < 7; ++k) w[k] = kMove[deg[i - 1]][k] * 2 + (k == deg[i - 1] ? 0 : 0);
            deg[i] = weighted(r, w, 7);
            if (deg[i] == deg[i - 1]) deg[i] = (deg[i] + 3) % 7;
        }
        if (n >= 3) {
            if (endHome) { deg[n - 1] = r.chance(80) ? 0 : 5; deg[n - 2] = r.chance(70) ? 4 : 3; }
            else { deg[n - 1] = r.chance(75) ? 4 : 3; if (deg[n - 2] == deg[n - 1]) deg[n - 2] = 1; }
        }
        return deg;
    };
    // the form: A A' B A' C B' A' A'' and so on, so long progressions repeat like songs do
    static const char* forms[] = {"A", "AA", "AABA", "AABACBAA", "AABACBAAAABBCCAA"};
    const int fi = sections <= 1 ? 0 : sections == 2 ? 1 : sections == 4 ? 2 : sections == 8 ? 3 : 4;
    const char* form = forms[fi];
    struct Sec { std::vector<float> durs; std::vector<int> deg; };
    Sec base[3];
    const int firsts[3] = {0, r.chance(50) ? 3 : 5, r.chance(50) ? 5 : 1};
    for (int s = 0; s < 3; ++s) { base[s].durs = durations(r); base[s].deg = makeSection(firsts[s], s == 0, base[s].durs); }
    int seen[3] = {0, 0, 0};
    float t = 0;
    for (int s = 0; s < sections; ++s) {
        const int id = form[s] - 'A';
        Sec sec = base[id];
        const int variation = seen[id]++;
        const bool last = s == sections - 1;
        const int n = (int)sec.deg.size();
        if (variation > 0)   // a varied repeat: swap some chords for their stand-ins, keep the first chord and the cadence
            for (int i = 1; i < n - 2; ++i) if (r.chance(20 + 12 * std::min(variation, 3))) sec.deg[i] = substitute(r, sec.deg[i]);
        if (n == 2 && last) sec.deg[1] = r.chance(70) ? 4 : 3;   // two chords: I then V (or IV), which leads back round
        else if (n >= 3) {
            if (last) { sec.deg[n - 1] = 0; sec.deg[n - 2] = r.chance(75) ? 4 : 3; }
            else if (form[s + 1] == 'A' && id != 0) { sec.deg[n - 1] = 4; }
        }
        for (int i = 0; i < n && (int)p.chords.size() < kMaxChords; ++i) {
            ChordSlot c;
            c.start = t; c.len = sec.durs[(size_t)i]; c.degree = sec.deg[(size_t)i];
            p.chords.push_back(c);
            t += c.len;
        }
    }
    return p;
}

// ---------------------------------------------------------------- compiled form and player (audio thread)

struct CompiledChords {
    float lengthBeats = 32;
    int count = 0;
    ChordSlot c[kMaxChords];
};
inline void compileProgression(const Progression& p, CompiledChords& out) {
    out.lengthBeats = (float)(p.bars * 4);
    out.count = 0;
    for (const auto& c : p.chords) if (out.count < kMaxChords && c.start < out.lengthBeats) out.c[out.count++] = c;
    std::sort(out.c, out.c + out.count, [](const ChordSlot& a, const ChordSlot& b) { return a.start < b.start; });
}

struct ChordFeel {
    int key = 0; uint16_t mask = 0x0AB5;   // mask relative to the key
    float density = 0.3f, humanise = 0.2f, naturalise = 0.3f, legato = 0.3f;
    int octave = 0; bool bass = true;
};

class ChordPlayer {
public:
    bool playing = false, armed = false, followMode = false;
    double queuedBeat = 0, startBeat = 0, position = 0;
    int current = -1;

    void launch(double at) { armed = true; queuedBeat = at; }

    template <typename Off> void stop(Off off) { allOff(off); playing = false; armed = false; current = -1; position = 0; }
    template <typename Off> void pause(Off off) { allOff(off); paused_ = true; }

    template <typename On, typename Off>
    void process(double b0, double b1, float bps, const CompiledChords& cc, const ChordFeel& f, On on, Off off) {
        (void)bps;
        if (armed && queuedBeat < b1) {
            armed = false; playing = true; startBeat = followMode ? 0.0 : std::max(b0, queuedBeat);
            allOff(off); discontinuity_ = true;
        }
        if (playing && cc.count > 0) {
            const double len = std::max(1.0, (double)cc.lengthBeats);
            const double s0 = std::max(b0, startBeat);
            if (b1 > startBeat) {
                if (paused_ || std::fabs(b0 - lastB1_) > 1e-6) discontinuity_ = true;
                paused_ = false;
                double p0 = s0 - startBeat, p1 = b1 - startBeat;
                const double cyc = std::floor(p0 / len) * len;
                if (discontinuity_) {   // started or jumped: sound the chord at this position now
                    discontinuity_ = false;
                    const double local = p0 - cyc;
                    int idx = 0;
                    for (int i = 0; i < cc.count; ++i) if (cc.c[i].start <= local + 1e-6) idx = i;
                    startChord(idx, cc, f, s0, on, off);
                    p0 += 1e-6;
                }
                for (int k = 0; k < 2; ++k) {
                    const double base = cyc + (double)k * len;
                    for (int i = 0; i < cc.count; ++i) {
                        const double t = base + (double)cc.c[i].start;
                        if (t >= p0 && t < p1) startChord(i, cc, f, startBeat + t, on, off);
                    }
                }
                position = std::fmod(p1, len);
            }
        } else if (playing && cc.count == 0) {
            allOff(off);
        }
        lastB1_ = b1;
        flush(b1, on, off);
    }

private:
    struct Ev { double beat; uint8_t note; float vel; bool on; };
    Ev q_[96]; int qn_ = 0;
    int sounding_[kMaxChordNotes * 2]; int sn_ = 0;    // notes switched on and not yet off
    int voiced_[kMaxChordNotes]; int vn_ = 0;           // the last chord's voicing, for voice leading
    double lastB1_ = -1; bool discontinuity_ = false, paused_ = false;
    uint32_t salt_ = 0;

    static float hash(uint32_t a) { a ^= a >> 16; a *= 0x7feb352du; a ^= a >> 15; a *= 0x846ca68bu; a ^= a >> 16; return (float)(a & 0xFFFFFF) / 16777216.f; }
    void push(double beat, int note, float vel, bool on) {
        if (qn_ >= 96) return;
        q_[qn_++] = {beat, (uint8_t)note, vel, on};
    }
    template <typename On, typename Off> void flush(double until, On on, Off off) {
        for (;;) {
            int best = -1;
            for (int i = 0; i < qn_; ++i)
                if (q_[i].beat < until && (best < 0 || q_[i].beat < q_[best].beat || (q_[i].beat == q_[best].beat && !q_[i].on && q_[best].on))) best = i;
            if (best < 0) break;
            const Ev e = q_[best];
            q_[best] = q_[--qn_];
            if (e.on) { on(e.note, e.vel); if (sn_ < kMaxChordNotes * 2) sounding_[sn_++] = e.note; }
            else {
                for (int i = 0; i < sn_; ++i) if (sounding_[i] == e.note) { sounding_[i] = sounding_[--sn_]; off(e.note); break; }
            }
        }
    }
    template <typename Off> void allOff(Off off) {
        qn_ = 0;
        for (int i = 0; i < sn_; ++i) off(sounding_[i]);
        sn_ = 0;
    }
    bool pendingOff(int note) const { for (int i = 0; i < qn_; ++i) if (!q_[i].on && q_[i].note == note) return true; return false; }

    template <typename On, typename Off>
    void startChord(int idx, const CompiledChords& cc, const ChordFeel& f, double at, On on, Off off) {
        const ChordSlot& c = cc.c[idx];
        current = idx;
        ++salt_;
        int notes[kMaxChordNotes];
        const int n = voiceChord(c, f.key, f.mask, f.density, f.octave, f.bass, voiced_, vn_, notes);
        // flush everything due before this chord, then decide what carries over
        flush(at, on, off);
        // pending note-ons of the last chord that never started are dropped
        { int w = 0; for (int i = 0; i < qn_; ++i) if (!q_[i].on) q_[w++] = q_[i]; qn_ = w; }
        const float lg = clampf(f.legato, 0.f, 1.f);
        bool keep[kMaxChordNotes] = {};
        for (int i = 0; i < sn_; ++i) {
            const int note = sounding_[i];
            int inNew = -1;
            for (int j = 0; j < n; ++j) if (notes[j] == note) inNew = j;
            if (inNew >= 0 && lg >= 0.35f && !pendingOff(note)) { keep[inNew] = true; continue; }   // a common tone is held over
            if (pendingOff(note)) continue;
            double tail = 0;
            if (inNew < 0 && lg > 0.f) tail = lg * 0.75 * (0.55 + 0.45 * hash(salt_ * 131u + (uint32_t)note));
            push(at + tail - (tail == 0 ? 1e-7 : 0), note, 0, false);
        }
        // a note of the new chord whose release is still pending is held over instead of restarted
        for (int j = 0; j < n; ++j) {
            if (keep[j]) continue;
            for (int i = 0; i < qn_; ++i)
                if (!q_[i].on && q_[i].note == notes[j] && q_[i].beat > at) { q_[i] = q_[--qn_]; keep[j] = true; break; }
        }
        // notes still sounding that are in the new chord and not held must stop just before they restart
        flush(at, on, off);
        const float h = clampf(f.humanise, 0.f, 1.f), nat = clampf(f.naturalise, 0.f, 1.f);
        const bool downbeat = std::fmod((double)c.start, 4.0) < 1e-3;
        for (int j = 0; j < n; ++j) {
            if (keep[j]) continue;
            const float r1 = hash(salt_ * 977u + (uint32_t)j * 31u), r2 = hash(salt_ * 4099u + (uint32_t)j * 7u + 5u);
            // humanise: a small spread from the bottom note up, and a little random timing
            const double delay = h * (0.012 * j + 0.05 * r1);
            float vel = 0.7f + (downbeat ? 0.06f : 0.f) + (j == n - 1 ? 0.05f : 0.f) - (j == 0 && f.bass ? 0.04f : 0.f);
            vel += nat * 0.32f * (r2 * 2.f - 1.f);
            push(at + delay, notes[j], clampf(vel, 0.12f, 1.f), true);
        }
        vn_ = n;
        for (int j = 0; j < n; ++j) voiced_[j] = notes[j];
    }
};

} // namespace vv
