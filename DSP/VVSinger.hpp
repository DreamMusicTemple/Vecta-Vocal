// Vektur Vocal - the Singer: a formant speech and singing synthesiser that sings typed lyrics, and the clip player
// Dream Music Temple
// Audio-thread code uses fixed storage only. compileClip() runs on the main thread.
#pragma once
#include "VVCommon.hpp"
#include "VVLyrics.hpp"
#include <algorithm>

namespace vv {

// ---------------------------------------------------------------- sound units

// A unit is one steady sound: a vowel, a consonant, or part of one (a plosive is a closure, a burst and aspiration).
enum SingUnit {
    // units 0...PH_COUNT-1 are the phonemes themselves (plosives and affricates are expanded below)
    SU_CloseVL = PH_COUNT, SU_CloseV, SU_BurstLab, SU_BurstAlv, SU_BurstVel, SU_Asp, SU_GlideIY, SU_GlideUW,
    SU_Count
};

struct UnitInfo {
    float f1, f2, f3;      // formants for an adult male voice (Hz)
    float voice, asp, fric, fricF, fricBW;
    float dur;             // seconds (vowels: only used in speech)
    bool useNext;          // take formants from the next vowel (H, closures, bursts)
    bool nasal;
};

inline const UnitInfo& unitInfo(int u) {
    static const UnitInfo t[SU_Count] = {
        /* SIL */ {500, 1500, 2500, 0, 0, 0, 0, 1, 0.05f, true, false},
        /* AA */ {730, 1090, 2440, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* AE */ {660, 1720, 2410, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* AH */ {640, 1190, 2390, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* AO */ {570, 840, 2410, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* AW */ {730, 1090, 2440, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* AY */ {730, 1090, 2440, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* EH */ {530, 1840, 2480, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* ER */ {490, 1350, 1690, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* EY */ {480, 1900, 2500, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* IH */ {390, 1990, 2550, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* IY */ {270, 2290, 3010, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* OW */ {520, 880, 2400, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* OY */ {570, 840, 2410, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* UH */ {440, 1020, 2240, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* UW */ {300, 870, 2240, 1, 0, 0, 0, 1, 0.12f, false, false},
        /* AX */ {500, 1500, 2500, 1, 0, 0, 0, 1, 0.07f, false, false},
        /* B (closure in use) */ {200, 900, 2100, 0.1f, 0, 0, 0, 1, 0.045f, false, false},
        /* CH */ {270, 2000, 2500, 0, 0, 0.8f, 3200, 1600, 0.07f, true, false},
        /* D */ {200, 1700, 2600, 0.1f, 0, 0, 0, 1, 0.045f, false, false},
        /* DH */ {300, 1400, 2600, 0.55f, 0, 0.12f, 5500, 4000, 0.06f, false, false},
        /* F */ {300, 1100, 2100, 0, 0.05f, 0.35f, 5000, 4000, 0.09f, true, false},
        /* G */ {200, 1990, 2850, 0.1f, 0, 0, 0, 1, 0.045f, false, false},
        /* HH */ {500, 1500, 2500, 0, 0.7f, 0, 0, 1, 0.06f, true, false},
        /* JH */ {270, 2000, 2500, 0.45f, 0, 0.4f, 3200, 1600, 0.06f, false, false},
        /* K */ {200, 1990, 2850, 0, 0, 0, 0, 1, 0.055f, true, false},
        /* L */ {360, 1100, 2700, 0.7f, 0, 0, 0, 1, 0.06f, false, false},
        /* M */ {250, 1000, 2300, 0.55f, 0, 0, 0, 1, 0.065f, false, true},
        /* N */ {250, 1500, 2500, 0.55f, 0, 0, 0, 1, 0.065f, false, true},
        /* NG */ {250, 2000, 2600, 0.5f, 0, 0, 0, 1, 0.065f, false, true},
        /* P */ {200, 900, 2100, 0, 0, 0, 0, 1, 0.055f, true, false},
        /* R */ {400, 1100, 1500, 0.75f, 0, 0, 0, 1, 0.06f, false, false},
        /* S */ {250, 1700, 2600, 0, 0, 0.9f, 6500, 1800, 0.1f, true, false},
        /* SH */ {270, 2000, 2500, 0, 0, 0.8f, 3200, 1600, 0.1f, true, false},
        /* T */ {200, 1700, 2600, 0, 0, 0, 0, 1, 0.055f, true, false},
        /* TH */ {300, 1400, 2600, 0, 0.05f, 0.25f, 5500, 4000, 0.08f, true, false},
        /* V */ {300, 1100, 2100, 0.5f, 0, 0.2f, 5000, 4000, 0.06f, false, false},
        /* W */ {300, 700, 2200, 0.75f, 0, 0, 0, 1, 0.055f, false, false},
        /* Y */ {280, 2200, 3000, 0.75f, 0, 0, 0, 1, 0.055f, false, false},
        /* Z */ {250, 1700, 2600, 0.45f, 0, 0.45f, 6500, 1800, 0.07f, false, false},
        /* ZH */ {270, 2000, 2500, 0.45f, 0, 0.4f, 3200, 1600, 0.07f, false, false},
        /* CloseVL */ {200, 1500, 2500, 0, 0, 0, 0, 1, 0.05f, true, false},
        /* CloseV */ {200, 1500, 2500, 0.12f, 0, 0, 0, 1, 0.04f, true, false},
        /* BurstLab */ {200, 900, 2100, 0, 0, 1.1f, 1200, 1800, 0.012f, true, false},
        /* BurstAlv */ {200, 1700, 2600, 0, 0, 1.0f, 4200, 2500, 0.012f, true, false},
        /* BurstVel */ {200, 1990, 2850, 0, 0, 1.0f, 2200, 1200, 0.014f, true, false},
        /* Asp */ {500, 1500, 2500, 0, 0.6f, 0, 0, 1, 0.035f, true, false},
        /* GlideIY */ {300, 2200, 2900, 1, 0, 0, 0, 1, 0.09f, false, false},
        /* GlideUW */ {330, 900, 2250, 1, 0, 0, 0, 1, 0.09f, false, false},
    };
    return t[u >= 0 && u < SU_Count ? u : 0];
}

inline bool unitIsVowel(int u) { return isVowelPh(u) || u == SU_GlideIY || u == SU_GlideUW; }

// Phonemes to units: plosives and affricates become closure + burst (+ aspiration).
inline void expandPhoneme(int p, uint8_t* out, int& n, int max) {
    auto put = [&](int u) { if (n < max) out[n++] = (uint8_t)u; };
    switch (p) {
        case PH_P: put(SU_CloseVL); put(SU_BurstLab); put(SU_Asp); break;
        case PH_B: put(SU_CloseV); put(SU_BurstLab); break;
        case PH_T: put(SU_CloseVL); put(SU_BurstAlv); put(SU_Asp); break;
        case PH_D: put(SU_CloseV); put(SU_BurstAlv); break;
        case PH_K: put(SU_CloseVL); put(SU_BurstVel); put(SU_Asp); break;
        case PH_G: put(SU_CloseV); put(SU_BurstVel); break;
        case PH_CH: put(SU_CloseVL); put(SU_BurstAlv); put(PH_SH); break;
        case PH_JH: put(SU_CloseV); put(SU_BurstAlv); put(PH_ZH); break;
        default: put(p); break;
    }
}
inline int diphthongGlide(int v) {
    switch (v) {
        case PH_AY: case PH_EY: case PH_OY: return SU_GlideIY;
        case PH_AW: case PH_OW: return SU_GlideUW;
        default: return -1;
    }
}

// ---------------------------------------------------------------- compiled clips (audio thread reads these)

enum { kMaxClips = 8, kMaxClipNotes = 256, kMaxUnits = 14 };

struct SungSyllable {
    uint8_t on[kMaxUnits]; uint8_t nOn = 0;
    uint8_t vowel = PH_AX;
    uint8_t coda[kMaxUnits]; uint8_t nCoda = 0;
    float codaSec = 0;
};

struct CompiledNote {
    float start = 0, len = 1, vel = 0.8f, vib = 0;
    int pitch = 60;
    bool glide = false, cont = false, endsGroup = true;
    SungSyllable syl;
};

struct CompiledClip {
    float lengthBeats = 16;
    bool loop = true;
    int count = 0;
    CompiledNote notes[kMaxClipNotes];
    int nSyl = 0;
    SungSyllable syl[kMaxClipNotes];   // in lyric order, for playing the lyrics from the keyboard
};

inline SungSyllable makeSungSyllable(const Syllable& s, bool withCoda) {
    SungSyllable o;
    int n = 0;
    for (int p : s.onset) expandPhoneme(p, o.on, n, kMaxUnits);
    o.nOn = (uint8_t)n;
    o.vowel = (uint8_t)s.vowel;
    n = 0;
    if (withCoda) {
        const int g = diphthongGlide(s.vowel);
        if (g >= 0) o.coda[n++] = (uint8_t)g;
        for (int p : s.coda) expandPhoneme(p, o.coda, n, kMaxUnits);
    }
    o.nCoda = (uint8_t)n;
    float sec = 0;
    for (int i = 0; i < n; ++i) sec += unitInfo(o.coda[i]).dur;
    o.codaSec = sec;
    return o;
}

// Main thread: lyrics + notes to the form the audio thread plays. One syllable per note, in time order.
// A "-" syllable holds the previous vowel at the new pitch (melisma). When the notes outnumber the syllables,
// the lyrics start again from the top; with no lyrics every note sings "ah".
inline void compileClip(const ClipSource& src, CompiledClip& out) {
    std::vector<ClipNote> notes = src.notes;
    std::stable_sort(notes.begin(), notes.end(), [](const ClipNote& a, const ClipNote& b) { return a.start < b.start; });
    if (notes.size() > (size_t)kMaxClipNotes) notes.resize(kMaxClipNotes);
    auto syl = lyricsToSyllables(src.lyrics);
    if (syl.empty()) { Syllable a; a.vowel = PH_AA; a.text = "ah"; syl.push_back(a); }
    out.lengthBeats = (float)(std::max(1, src.bars) * 4);
    out.loop = src.loop;
    out.count = (int)notes.size();
    out.nSyl = 0;
    for (const auto& s : syl) if (!s.cont && out.nSyl < kMaxClipNotes) out.syl[out.nSyl++] = makeSungSyllable(s, true);
    const size_t S = syl.size();
    auto sylAt = [&](size_t i) -> const Syllable& { return syl[i % S]; };
    for (size_t i = 0; i < notes.size(); ++i) {
        CompiledNote& c = out.notes[i];
        const ClipNote& n = notes[i];
        c.start = n.start; c.len = n.length; c.vel = n.velocity; c.vib = n.vibrato; c.pitch = n.pitch; c.glide = n.glide;
        c.cont = i > 0 && sylAt(i).cont;
        const bool nextHolds = i + 1 < notes.size() && sylAt(i + 1).cont;
        c.endsGroup = !nextHolds;
        // the syllable this note sings (a hold sings the vowel of the syllable it continues)
        size_t k = i;
        while (k > 0 && sylAt(k).cont) --k;
        Syllable s = sylAt(k);
        if (s.cont) { s = Syllable(); s.vowel = PH_AA; }
        if (c.cont) s.onset.clear();
        c.syl = makeSungSyllable(s, c.endsGroup);
    }
}

// ---------------------------------------------------------------- voices

struct SingVoice {
    float fscale;     // formant scale (female about 1.17, child 1.3)
    float oq;         // glottal open quotient
    float tilt;       // 0 bright ... 1 dark
    float breath;     // aspiration
    float jitter;     // pitch wobble
    float buzz;       // 0 natural glottal pulse ... 1 sawtooth buzz (robotic)
    float ringHz, ringMix, combMs, combFb;
    int decim;        // sample-and-hold decimation (vocoder grit)
    bool robot;       // no scoop, no drift
    bool subOctave;   // an extra voice an octave down
    float gain;
};

inline const SingVoice& singVoice(int i) {
    static const SingVoice v[] = {
        /* Aria   female soft   */ {1.17f, 0.65f, 0.55f, 0.12f, 0.004f, 0.0f, 0, 0, 0, 0, 1, false, false, 1.0f},
        /* Nova   female bright */ {1.20f, 0.55f, 0.20f, 0.06f, 0.003f, 0.1f, 0, 0, 0, 0, 1, false, false, 0.85f},
        /* Mira   female breathy*/ {1.15f, 0.72f, 0.60f, 0.45f, 0.005f, 0.0f, 0, 0, 0, 0, 1, false, false, 1.05f},
        /* Theo   male warm     */ {1.00f, 0.60f, 0.45f, 0.08f, 0.004f, 0.0f, 0, 0, 0, 0, 1, false, false, 1.0f},
        /* Orin   male deep     */ {0.90f, 0.58f, 0.60f, 0.10f, 0.005f, 0.0f, 0, 0, 0, 0, 1, false, false, 1.05f},
        /* Kai    male tenor    */ {1.05f, 0.52f, 0.25f, 0.05f, 0.003f, 0.08f, 0, 0, 0, 0, 1, false, false, 0.9f},
        /* Pip    child         */ {1.32f, 0.62f, 0.30f, 0.10f, 0.004f, 0.0f, 0, 0, 0, 0, 1, false, false, 0.95f},
        /* Unit-7 robot male    */ {1.00f, 0.50f, 0.15f, 0.00f, 0.0f, 1.0f, 0, 0, 0, 0, 1, true, false, 0.85f},
        /* Unit-9 robot female  */ {1.18f, 0.50f, 0.20f, 0.02f, 0.0f, 0.8f, 0, 0, 0, 0, 1, true, false, 0.9f},
        /* Centurion metallic   */ {0.95f, 0.50f, 0.10f, 0.00f, 0.0f, 1.0f, 55, 0.55f, 6.5f, 0.55f, 1, true, true, 0.8f},
        /* Vox Box vocoder      */ {1.00f, 0.50f, 0.05f, 0.03f, 0.0f, 1.0f, 0, 0, 3.0f, 0.35f, 3, true, false, 0.75f},
        /* Whisper              */ {1.10f, 0.60f, 0.30f, 1.00f, 0.0f, 0.0f, 0, 0, 0, 0, 1, false, false, 1.6f},
    };
    return v[i < 0 ? 0 : (i > 11 ? 11 : i)];
}

struct SingSettings {
    int voice = 0;
    float level = 0.8f, glideMs = 120, vibRate = 5.5f, vibCents = 40, vibDelayMs = 200, choir = 0, formant = 0,
          breath = 0, robot = 0, artic = 1, pan = 0, human = 0.5f;
    float tuneRatio = 1, vibExtra = 0;
};

// One singer's throat: glottal source, cascade formants, frication noise.
class SingThroat {
public:
    void prepare(float sr) { sr_ = sr; reset(); }
    void reset() {
        n_ = 0; idx_ = 0; tIn_ = 0; active_ = false; env_ = 0; pend_ = 0; delay_ = 0;
        for (auto& r : res_) r.y1 = r.y2 = 0;
        fr_.y1 = fr_.y2 = 0; fr_.x1 = fr_.x2 = 0;
        phase_ = 0; gPrev_ = 0; tiltY_ = 0; radPrev_ = 0;
        voice_ = asp_ = fric_ = 0;
        for (int k = 0; k < 4; ++k) F_[k] = kRest[k];
        pitch_ = 60; havePitch_ = false; vibPh_ = 0; noteTime_ = 0;
    }
    void setVariation(float cents, float fmul, float delaySec, uint32_t seed) { detune_ = cents; fmul_ = fmul; delaySec_ = delaySec; rng_.seed(seed); }

    // Events arrive here (after this throat's small choir delay).
    void noteOn(int pitch, float vel, bool glide, float vib, const SungSyllable& s, bool legatoHold) {
        pendType_ = legatoHold ? 2 : 1; pendPitch_ = pitch; pendVel_ = vel; pendGlide_ = glide; pendVib_ = vib; pendSyl_ = s;
        pend_ = 1; delay_ = (int)(delaySec_ * sr_);
    }
    void noteOff() { if (pend_ && pendType_ != 3) { pendOff_ = true; return; } pendType_ = 3; pend_ = 1; delay_ = (int)(delaySec_ * sr_); }
    void allOff() { n_ = 0; idx_ = 0; active_ = false; pend_ = 0; pendOff_ = false; }
    bool busy() const { return active_ || env_ > 1e-4f || pend_; }

    // Adds this throat's output (mono) into out[0..n).
    void render(float* out, int n, const SingSettings& s, const SingVoice& v, float amp) {
        int pos = 0;
        while (pos < n) {
            if (pend_ && delay_ <= 0) applyPending(s);
            int c = std::min(16, n - pos);
            if (pend_ && delay_ > 0) c = std::min(c, delay_);
            if (pend_) delay_ -= c;
            chunk(out + pos, c, s, v, amp);
            pos += c;
        }
    }

private:
    static constexpr float kRest[4] = {500, 1500, 2500, 3300};
    struct Res { float a = 1, b = 0, c = 0, y1 = 0, y2 = 0; };
    struct Bp { BiquadCoef k; float x1 = 0, x2 = 0, y1 = 0, y2 = 0; };
    float sr_ = 48000;
    uint8_t units_[2 * kMaxUnits + 4]; float durs_[2 * kMaxUnits + 4]; int n_ = 0, idx_ = 0; float tIn_ = 0;
    SungSyllable coda_;
    bool active_ = false, sustain_ = false;
    float env_ = 0, voice_ = 0, asp_ = 0, fric_ = 0, fricF_ = 3000, fricBW_ = 2000, F_[4] = {500, 1500, 2500, 3300};
    Res res_[5]; Bp fr_;
    float phase_ = 0, gPrev_ = 0, tiltY_ = 0, radPrev_ = 0;
    float pitch_ = 60, glideFrom_ = 60, glideTarget_ = 60, glideT_ = 1, glideDur_ = 0; bool havePitch_ = false;
    float vibPh_ = 0, vibAmt_ = 0, noteTime_ = 0, vel_ = 0.8f, scoop_ = 0, drift_ = 0, driftT_ = 0;
    float detune_ = 0, fmul_ = 1, delaySec_ = 0;
    int pend_ = 0, delay_ = 0, pendType_ = 0, pendPitch_ = 60; float pendVel_ = 0.8f, pendVib_ = 0; bool pendGlide_ = false, pendOff_ = false;
    SungSyllable pendSyl_;
    Rng rng_;

    void applyPending(const SingSettings& s) {
        pend_ = 0;
        if (pendType_ == 3) { release(s); return; }
        const bool hold = pendType_ == 2 && active_;
        const float p = (float)pendPitch_;
        // pitch: glide from the last note, or a small scoop up for a human voice starting from silence
        if (pendGlide_ && havePitch_) { glideFrom_ = pitch_; glideTarget_ = p; glideT_ = 0; glideDur_ = std::max(0.005f, s.glideMs * 0.001f); }
        else { pitch_ = glideFrom_ = glideTarget_ = p; glideT_ = 1; }
        havePitch_ = true;
        vibAmt_ = pendVib_;
        vel_ = pendVel_;
        if (!hold) {
            noteTime_ = 0;
            scoop_ = active_ ? 0.f : -0.35f * s.human;
            n_ = 0; idx_ = 0; tIn_ = 0;
            for (int i = 0; i < pendSyl_.nOn; ++i) push(pendSyl_.on[i], unitInfo(pendSyl_.on[i]).dur * s.artic);
            push(pendSyl_.vowel, 1e9f);   // the vowel sustains until note off
            sustain_ = true;
            coda_ = pendSyl_;
            active_ = true;
        } else {
            coda_ = pendSyl_;   // a held note: same vowel, new pitch; keep the coda of the syllable being held
        }
        if (pendOff_) { pendOff_ = false; release(s); }
    }
    void push(int u, float d) { if (n_ < 2 * kMaxUnits + 4) { units_[n_] = (uint8_t)u; durs_[n_] = d; ++n_; } }
    void release(const SingSettings& s) {
        if (!active_ || !sustain_) return;
        // finish the vowel (at least 40 ms of it), then the coda, then silence
        int keep = -1;
        for (int k = idx_; k < n_; ++k) if (durs_[k] > 1e8f) { keep = k; break; }
        if (keep < 0) return;
        durs_[keep] = keep == idx_ ? std::max(0.04f, tIn_ + 0.001f) : 0.06f;
        n_ = keep + 1;
        for (int i = 0; i < coda_.nCoda; ++i) push(coda_.coda[i], unitInfo(coda_.coda[i]).dur * s.artic);
        push(PH_SIL, 0.08f);
        sustain_ = false;
    }

    void chunk(float* out, int c, const SingSettings& s, const SingVoice& v, float amp) {
        const float dt = (float)c / sr_;
        // unit timeline
        int u = PH_SIL;
        if (active_) {
            tIn_ += dt;
            while (idx_ < n_ && tIn_ >= durs_[idx_]) { tIn_ -= durs_[idx_]; ++idx_; }
            if (idx_ >= n_) { active_ = false; u = PH_SIL; }
            else u = units_[idx_];
        }
        const UnitInfo& ui = unitInfo(u);
        const UnitInfo* fi = &ui;
        if (ui.useNext && active_) {
            for (int k = idx_ + 1; k < n_; ++k) if (unitIsVowel(units_[k]) || units_[k] == PH_L || units_[k] == PH_R || units_[k] == PH_W ||
                                                    units_[k] == PH_Y || units_[k] == PH_M || units_[k] == PH_N) { fi = &unitInfo(units_[k]); break; }
        }
        const float fs = v.fscale * fmul_ * semisToRatio(s.formant);
        const float tgtF[4] = {fi->f1 * fs, fi->f2 * fs, fi->f3 * fs, 3300.f * fs};
        const bool isBurst = u == SU_BurstLab || u == SU_BurstAlv || u == SU_BurstVel;
        const float fc = onePoleCoef(0.014f, (float)sr_ / (float)c);
        const float ac = onePoleCoef(isBurst ? 0.001f : 0.006f, (float)sr_ / (float)c);
        for (int k = 0; k < 4; ++k) F_[k] += (tgtF[k] - F_[k]) * fc;
        const float breath = clampf(v.breath + s.breath, 0.f, 1.f);
        const float whisper = v.breath >= 0.99f ? 1.f : 0.f;
        const float tv = ui.voice * (1.f - whisper), ta = ui.asp + breath * ui.voice * 0.6f + whisper * ui.voice * 0.9f;
        voice_ += (tv - voice_) * ac; asp_ += (ta - asp_) * ac; fric_ += (ui.fric - fric_) * ac;
        if (ui.fric > 0) { fricF_ = ui.fricF; fricBW_ = ui.fricBW; }
        const float envT = active_ ? 1.f : 0.f;
        env_ += (envT - env_) * onePoleCoef(active_ ? 0.008f : 0.05f, (float)sr_ / (float)c);
        // resonators (bandwidths widen for nasals and breathiness)
        const float bw[5] = {ui.nasal ? 100.f : 60.f + breath * 40.f, ui.nasal ? 250.f : 90.f, ui.nasal ? 300.f : 140.f, 220.f, 350.f};
        for (int k = 0; k < 5; ++k) {
            const float f = clampf(k == 4 ? 4500.f * fs : F_[k], 80.f, sr_ * 0.45f);
            const float C = -std::exp(-kTwoPi * bw[k] / sr_);
            const float B = 2.f * std::exp(-kPi * bw[k] / sr_) * std::cos(kTwoPi * f / sr_);
            res_[k].c = C; res_[k].b = B; res_[k].a = 1.f - B - C;
        }
        fr_.k.bandpass(clampf(fricF_, 300.f, sr_ * 0.45f), clampf(fricF_ / std::max(100.f, fricBW_), 0.4f, 8.f), sr_);
        // pitch
        noteTime_ += dt;
        if (glideT_ < 1.f) {
            glideT_ = std::min(1.f, glideT_ + dt / glideDur_);
            const float e = glideT_ * glideT_ * (3.f - 2.f * glideT_);
            pitch_ = glideFrom_ + (glideTarget_ - glideFrom_) * e;
        } else pitch_ = glideTarget_;
        scoop_ *= std::exp(-dt / 0.06f);
        driftT_ += dt;
        if (driftT_ > 0.25f) { driftT_ = 0; drift_ = rng_.bi(); }
        const float vibRamp = clampf(noteTime_ / std::max(0.02f, s.vibDelayMs * 0.001f), 0.f, 1.f);
        vibPh_ += s.vibRate * dt; if (vibPh_ >= 1.f) vibPh_ -= 1.f;
        const bool robot = v.robot || s.robot > 0.6f;
        float semis = pitch_ + detune_ * 0.01f + (robot ? 0.f : scoop_ + drift_ * 0.05f * s.human)
                      + (vibAmt_ + s.vibExtra) * s.vibCents * 0.01f * vibRamp * std::sin(kTwoPi * vibPh_);
        const float f0 = clampf(midiToHz(semis) * s.tuneRatio, 30.f, 2000.f);
        const float buzz = clampf(v.buzz + s.robot, 0.f, 1.f);
        const float tiltA = 1.f - clampf(v.tilt, 0.f, 0.95f) * 0.85f;
        const float oq = v.oq, tp = oq * 0.6f, tn = oq * 0.4f;
        const float level = amp * env_ * (0.45f + 0.55f * vel_);
        const float jit = robot ? 0.f : v.jitter;
        for (int i = 0; i < c; ++i) {
            const float f = f0 * (1.f + jit * rng_.bi());
            const float inc = f / sr_;
            phase_ += inc;
            if (phase_ >= 1.f) phase_ -= 1.f;
            // Rosenberg glottal pulse and its derivative
            float g;
            if (phase_ < tp) g = 0.5f * (1.f - std::cos(kPi * phase_ / tp));
            else if (phase_ < tp + tn) g = std::cos(0.5f * kPi * (phase_ - tp) / tn);
            else g = 0.f;
            const float dg = (g - gPrev_) / std::max(inc, 1e-5f) * 0.12f;
            gPrev_ = g;
            // band-limited sawtooth for the robotic buzz
            float saw = 2.f * phase_ - 1.f;
            if (phase_ < inc) { const float t = phase_ / inc; saw -= t + t - t * t - 1.f; }
            else if (phase_ > 1.f - inc) { const float t = (phase_ - 1.f) / inc; saw -= t * t + t + t + 1.f; }
            float src = dg * (1.f - buzz) + saw * 0.55f * buzz;
            tiltY_ += tiltA * (src - tiltY_);
            src = tiltY_;
            const float noise = rng_.bi();
            float x = src * voice_ + noise * asp_ * (0.35f + 0.65f * g) * 0.5f;
            for (int k = 0; k < 5; ++k) {
                Res& r = res_[k];
                const float y = r.a * x + r.b * r.y1 + r.c * r.y2;
                r.y2 = r.y1; r.y1 = undenorm(y); x = y;
            }
            // frication: noise through a band-pass
            const BiquadCoef& q = fr_.k;
            const float fn = noise;
            const float fy = q.b0 * fn + q.b1 * fr_.x1 + q.b2 * fr_.x2 - q.a1 * fr_.y1 - q.a2 * fr_.y2;
            fr_.x2 = fr_.x1; fr_.x1 = fn; fr_.y2 = fr_.y1; fr_.y1 = undenorm(fy);
            // lip radiation: a gentle rise towards the upper formants, so the voice is clear rather than muffled
            const float rad = x - 0.97f * radPrev_; radPrev_ = x;
            out[i] += (rad * 4.0f + fy * fric_ * 0.35f) * level;
        }
    }
};

// The Singer: up to four throats (the lead plus choir voices) and the robotic finish.
class Singer {
public:
    void prepare(float sr) {
        sr_ = sr;
        for (int t = 0; t < 4; ++t) th_[t].prepare(sr);
        th_[0].setVariation(0, 1.f, 0, 0x5150u);
        th_[1].setVariation(-11, 1.025f, 0.009f, 0x7A11u);
        th_[2].setVariation(9, 0.975f, 0.016f, 0x3C3Cu);
        th_[3].setVariation(-1200, 1.0f, 0.004f, 0x9911u);   // octave down (Centurion) / a fourth choir voice
        comb_.assign((size_t)(sr * 0.05f) + 8, 0.f);
        reset();
    }
    void reset() { for (auto& t : th_) t.reset(); std::fill(comb_.begin(), comb_.end(), 0.f); cw_ = 0; ringPh_ = 0; holdN_ = 0; holdL_ = holdR_ = 0; }

    void noteOn(int pitch, float vel, bool glide, float vib, const SungSyllable& s, bool hold) {
        for (auto& t : th_) t.noteOn(pitch, vel, glide, vib, s, hold);
    }
    void noteOff() { for (auto& t : th_) t.noteOff(); }
    void allOff() { for (auto& t : th_) t.allOff(); }
    bool busy() const { for (const auto& t : th_) if (t.busy()) return true; return false; }

    // Adds the singer into L/R. scratch must hold n floats (4 buffers).
    void render(float* L, float* R, int n, const SingSettings& s, float* scratch) {
        const SingVoice& v = singVoice(s.voice);
        float* m = scratch;          // lead
        float* c1 = scratch + n;     // choir left
        float* c2 = scratch + 2 * n; // choir right
        std::fill(m, m + 3 * n, 0.f);
        const float lead = v.gain;
        th_[0].render(m, n, s, v, lead);
        const float ch = clampf(s.choir, 0.f, 1.f);
        if (ch > 0.001f || th_[1].busy()) th_[1].render(c1, n, s, v, lead * ch * 0.8f);
        if (ch > 0.001f || th_[2].busy()) th_[2].render(c2, n, s, v, lead * ch * 0.8f);
        const bool sub = v.subOctave;
        if (sub || ch > 0.5f || th_[3].busy()) th_[3].render(c1, n, s, v, lead * (sub ? 0.6f : (ch - 0.5f) * 0.9f));
        // robotic finish: ring modulation, metallic comb, sample-and-hold grit
        const float ringMix = clampf(v.ringMix + s.robot * 0.4f, 0.f, 1.f);
        const float ringHz = v.ringHz > 0 ? v.ringHz : 48.f;
        const float combMs = v.combMs > 0 ? v.combMs : (s.robot > 0 ? 5.f : 0.f);
        const float combFb = clampf(v.combFb + s.robot * 0.3f, 0.f, 0.85f);
        const int decim = std::max(1, v.decim + (s.robot > 0.7f ? 1 : 0));
        const int combLen = std::max(1, std::min((int)comb_.size() - 1, (int)(combMs * 0.001f * sr_)));
        float gl, gr;
        const float pan = clampf(s.pan, -1.f, 1.f);
        gl = std::cos((pan + 1.f) * 0.25f * kPi); gr = std::sin((pan + 1.f) * 0.25f * kPi);
        const float outGain = s.level * s.level * 1.41f / (1.f + 0.9f * ch);   // a fuller choir, not a louder one
        for (int i = 0; i < n; ++i) {
            float l = m[i] * gl + c1[i] * 0.85f + c2[i] * 0.35f;
            float r = m[i] * gr + c2[i] * 0.85f + c1[i] * 0.35f;
            if (ringMix > 0.001f) {
                ringPh_ += ringHz / sr_; if (ringPh_ >= 1.f) ringPh_ -= 1.f;
                const float rm = (1.f - ringMix) + ringMix * std::sin(kTwoPi * ringPh_) * 1.4f;
                l *= rm; r *= rm;
            }
            if (combMs > 0.f) {
                int rd = cw_ - combLen; if (rd < 0) rd += (int)comb_.size();
                const float d = comb_[(size_t)rd];
                const float mono = 0.5f * (l + r) + d * combFb;
                comb_[(size_t)cw_] = undenorm(mono);
                if (++cw_ >= (int)comb_.size()) cw_ = 0;
                l += d * 0.7f; r += d * 0.7f;
            }
            if (decim > 1) {
                if (holdN_ <= 0) { holdL_ = l; holdR_ = r; holdN_ = decim; }
                --holdN_; l = holdL_; r = holdR_;
            }
            L[i] += l * outGain; R[i] += r * outGain;
        }
    }

private:
    float sr_ = 48000;
    SingThroat th_[4];
    std::vector<float> comb_; int cw_ = 0;
    float ringPh_ = 0, holdL_ = 0, holdR_ = 0; int holdN_ = 0;
};

// ---------------------------------------------------------------- clip player

enum ClipQuant { CQ_Immediate = 0, CQ_Beat, CQ_Bar };

// Plays one clip at a time into the Singer, in step with the beat. Launches wait for the next beat or bar.
class ClipPlayer {
public:
    int playing = -1, queued = -1;
    double startBeat = 0, queuedBeat = 0, position = 0;
    bool followMode = false;

    void stop(Singer& s) { pause(s); playing = -1; queued = -1; next_ = 0; position = 0; }
    // Transport stopped (follow host): the singing stops, the clip stays armed.
    void pause(Singer& s) { if (gate_) s.noteOff(); gate_ = false; offAt_ = -1; prevPos_ = -1; }
    void queue(int slot, double atBeat) { queued = slot; queuedBeat = atBeat; }

    // Plays [b0, b1). bps: beats per second. In follow mode a clip's bar 1 lines up with the host's bar 1.
    void process(double b0, double b1, float bps, const CompiledClip* const* clips, Singer& singer) {
        if (queued >= 0 && queuedBeat < b1) {
            const double at = std::max(b0, queuedBeat);
            if (gate_) { singer.noteOff(); gate_ = false; }
            playing = queued; startBeat = followMode ? 0.0 : at; queued = -1; next_ = 0; offAt_ = -1; prevPos_ = -1;
            run(at, b1, bps, *clips[playing], singer);
            return;
        }
        if (playing >= 0) run(b0, b1, bps, *clips[playing], singer);
    }

private:
    bool gate_ = false;
    int next_ = 0, cur_ = -1;
    double offAt_ = -1, prevPos_ = -1;

    void run(double b0, double b1, float bps, const CompiledClip& c, Singer& singer) {
        const double len = std::max(0.25, (double)c.lengthBeats);
        double p0 = b0 - startBeat, p1 = b1 - startBeat;
        if (c.loop) {
            const double base = std::floor(p0 / len) * len;
            p0 -= base; p1 -= base;
            if (p0 < prevPos_ - 1e-6) { next_ = 0; }   // looped round (or the transport jumped back)
            if (p1 > len) {                           // wrap inside this block
                window(p0, len, bps, c, singer, len);
                next_ = 0; offAt_ = offAt_ >= 0 ? offAt_ - len : -1;
                window(0, p1 - len, bps, c, singer, len);
                prevPos_ = p1 - len; position = prevPos_;
                return;
            }
        } else if (p0 >= len) {
            if (gate_) { singer.noteOff(); gate_ = false; }
            playing = -1; position = 0; return;
        }
        if (p0 < prevPos_ - 1e-6) { next_ = 0; offAt_ = -1; }
        window(p0, p1, bps, c, singer, len);
        prevPos_ = p1; position = p1;
    }

    void window(double p0, double p1, float bps, const CompiledClip& c, Singer& singer, double len) {
        (void)len;
        for (;;) {
            const double tOff = (gate_ && offAt_ >= 0) ? offAt_ : 1e18;
            const double tOn = next_ < c.count ? (double)c.notes[next_].start : 1e18;
            const double t = std::min(tOff, tOn);
            if (t >= p1) break;
            if (tOn <= tOff) {
                if (tOn < p0 - 1e-6) { ++next_; continue; }
                const auto& nt = c.notes[next_];
                const bool hold = nt.cont && gate_;
                singer.noteOn(nt.pitch, nt.vel, nt.glide, nt.vib, nt.syl, hold);
                gate_ = true; cur_ = next_;
                // the note ends early enough for its consonants to fit inside it
                const double codaBeats = std::min((double)nt.syl.codaSec * bps, nt.len * 0.45);
                offAt_ = nt.endsGroup ? nt.start + nt.len - codaBeats : -1;
                // a following note that starts before this one ends takes over (legato)
                ++next_;
            } else {
                singer.noteOff(); gate_ = false; offAt_ = -1;
            }
        }
    }
};

} // namespace vv
