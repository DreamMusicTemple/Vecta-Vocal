// Vektur Vocal - synthesiser engine
// Dream Music Temple
#include "VVEngine.hpp"
#include <thread>

#if defined(__SSE__) || defined(_M_X64) || defined(__x86_64__)
#include <xmmintrin.h>
#define VV_X86 1
#endif

namespace vv {

namespace {
// Treats denormal floats as zero while rendering, so decaying filters and reverb tails never slow the CPU.
struct ScopedFlushDenormals {
#if defined(VV_X86)
    unsigned int old;
    ScopedFlushDenormals() : old(_mm_getcsr()) { _mm_setcsr(old | 0x8040u); }
    ~ScopedFlushDenormals() { _mm_setcsr(old); }
#elif defined(__aarch64__)
    uint64_t old;
    ScopedFlushDenormals() {
        __asm__ __volatile__("mrs %0, fpcr" : "=r"(old));
        const uint64_t v = old | (1ull << 24);
        __asm__ __volatile__("msr fpcr, %0" : : "r"(v));
    }
    ~ScopedFlushDenormals() { __asm__ __volatile__("msr fpcr, %0" : : "r"(old)); }
#else
    ScopedFlushDenormals() {}
#endif
};

struct Range { float mn, mx; bool log, discrete; };
const std::vector<Range>& ranges() {
    static const std::vector<Range> r = [] {
        std::vector<Range> v((size_t)kNumParams, Range{0.f, 1.f, false, false});
        for (const auto& pi : paramTable()) {
            const int i = addressToIndex(pi.address);
            if (i >= 0) v[(size_t)i] = Range{pi.min, pi.max, (pi.unit == U_Hz || pi.unit == U_Ms || pi.unit == U_Sec) && pi.min > 0,
                                             pi.unit == U_Bool || pi.unit == U_Indexed || pi.unit == U_Note ||
                                             pi.address == globalAddress(G_Polyphony) || pi.address == globalAddress(G_ChordOctave)};
        }
        return v;
    }();
    return r;
}
// Value <-> 0...1 position on the control, logarithmic for frequencies and times (as the knobs are).
inline float toNorm(const Range& r, float v) {
    if (r.log) return std::log(v / r.mn) / std::log(r.mx / r.mn);
    return (v - r.mn) / (r.mx - r.mn);
}
inline float fromNorm(const Range& r, float n) {
    n = clampf(n, 0.f, 1.f);
    if (r.log) return r.mn * std::pow(r.mx / r.mn, n);
    return r.mn + n * (r.mx - r.mn);
}
const float kVowelPos[5][2] = {{0.50f, 0.95f}, {0.12f, 0.55f}, {0.05f, 0.08f}, {0.88f, 0.55f}, {0.95f, 0.08f}};
inline void panGains(float pan, float& l, float& r) {
    const float a = (clampf(pan, -1.f, 1.f) + 1.f) * 0.25f * kPi;
    l = std::cos(a) * 1.41421356f; r = std::sin(a) * 1.41421356f;
}
} // namespace

Engine::Engine() {
    const auto& d = paramDefaults();
    for (int i = 0; i < kNumParams; ++i) { params_[i].store(d[(size_t)i], std::memory_order_relaxed); eff_[i] = d[(size_t)i]; discrete_[i] = ranges()[(size_t)i].discrete; }
    for (int i = 0; i < kMaxWires; ++i) { wireSrc_[i].store(0); wireDst_[i].store(-1); wireAmt_[i].store(0); }
    for (auto& m : ccMap_) m.store(-1);
    for (int l = 0; l < kNumLfos; ++l) { lfoOut_[l].store(0); pendTableFlag_[l].store(0); lfo_[l].seed(0x51F0u + 977u * (uint32_t)l); }
    for (int i = 0; i < 16; ++i) { bend_[i] = 0; pressure_[i] = 0; timbre_[i] = 0.5f; monoStack_[i] = 0; }
    for (auto& s : seq_) s.store(0, std::memory_order_relaxed);
    for (auto& v : specRing_) v.store(0.f, std::memory_order_relaxed);
    std::memset(queue_, 0, sizeof(queue_));
    (void)ranges();
    for (int c = 0; c < kMaxClips; ++c) {
        clips_[c].reset(new CompiledClip()); stage_[c].reset(new CompiledClip()); stageFlag_[c].store(0);
        clips_[c]->count = 0; clips_[c]->nSyl = 0;
    }
    chords_.reset(new CompiledChords()); chordStage_.reset(new CompiledChords());
    setChainOrder(nullptr, 0);
    prepare(48000);
}

void Engine::setChainOrder(const int* order, int count) {
    bool used[M_Count] = {};
    int out[M_Count], k = 0;
    for (int i = 0; i < count && k < M_Count; ++i) {
        const int id = order[i];
        if (id >= 0 && id < M_Count && !used[id]) { used[id] = true; out[k++] = id; }
    }
    for (int i = 0; i < M_Count; ++i) if (!used[kDefaultChain[i]]) out[k++] = kDefaultChain[i];
    uint64_t packed = 0;
    for (int i = 0; i < M_Count; ++i) packed |= (uint64_t)out[i] << (4 * i);
    chain_.store(packed, std::memory_order_release);
}

void Engine::chainOrder(int* out) const {
    const uint64_t packed = chain_.load(std::memory_order_acquire);
    for (int i = 0; i < M_Count; ++i) out[i] = (int)((packed >> (4 * i)) & 15u);
}

void Engine::prepare(double sampleRate) {
    sr_ = sampleRate > 8000 ? sampleRate : 48000;
    const float sr = (float)sr_;
    delay_.prepare(sr); reverb_.prepare(sr);
    speaker_.prepare(sr);
    chorus_.prepare(sr); spectral_.prepare(sr); granular_.prepare(sr); glitch_.prepare(sr); haas_.prepare(sr);
    inputBank_.prepare(sr);
    singer_.prepare(sr);
    reset();
}

void Engine::reset() {
    for (auto& n : notes_) { n.active = false; for (auto& v : n.lv) { v.kill(); v.resetFilters(); } }
    for (auto& b : bus_) { b.reset(); b.gainL = b.gainR = 0; }
    mic_.reset(); pop_.reset(); deEss_.reset(); eq_.reset(); delay_.reset(); reverb_.reset(); limiter_.reset();
    chorus_.reset(); spectral_.reset(); granular_.reset(); glitch_.reset(); haas_.reset(); inputBank_.reset();
    speaker_.reset(); arp_.reset(); vec_.reset(); arpWas_ = gp(G_ArpOn) > 0.5f;
    singer_.reset(); clipPlayer_.stop(singer_); singCount_ = 0; sylIndex_ = 0;
    chordPlayer_.stop([](int) {});
    for (int l = 0; l < kNumLfos; ++l) { lfo_[l].reset(); lfoOut_[l].store(0); }
    for (int i = 0; i < 16; ++i) { bend_[i] = 0; pressure_[i] = 0; timbre_[i] = 0.5f; }
    modWheel_ = 0; sustain_ = false; monoCount_ = 0; lastPitch_ = -1; master_ = 0;
    keysDown_ = 0; latchWas_ = gp(G_Latch) > 0.5f;
    std::memset(keyMap_, -1, sizeof(keyMap_));
    peakL_.store(0); peakR_.store(0); activeVoices_.store(0);
}

void Engine::setParam(uint32_t address, float value) {
    const int i = addressToIndex(address);
    if (i < 0) return;
    const Range& r = ranges()[(size_t)i];
    if (!(value == value)) return;
    params_[i].store(clampf(value, r.mn, r.mx), std::memory_order_relaxed);
}

float Engine::getParam(uint32_t address) const {
    const int i = addressToIndex(address);
    return i < 0 ? 0.f : p(i);
}

void Engine::setFace(float jaw, float pucker, float smile, float brow, float tilt, bool active) {
    faceJaw_.store(clampf(jaw, 0, 1)); facePucker_.store(clampf(pucker, 0, 1)); faceSmile_.store(clampf(smile, 0, 1));
    faceBrow_.store(clampf(brow, 0, 1)); faceTilt_.store(clampf(tilt, -1, 1)); faceActive_.store(active);
}

void Engine::setVowelSequence(const int* vowels, int count) {
    if (count > kMaxSeq) count = kMaxSeq;
    if (count < 0) count = 0;
    for (int i = 0; i < count; ++i) seq_[i].store(vowels[i] < 0 ? 0 : (vowels[i] > 4 ? 4 : vowels[i]), std::memory_order_relaxed);
    seqCount_.store(count, std::memory_order_relaxed);
}

// ---------------------------------------------------------------- MIDI

void Engine::pushMidi(uint8_t status, uint8_t d1, uint8_t d2) {
    while (qLock_.test_and_set(std::memory_order_acquire)) {}
    const uint32_t h = qHead_.load(std::memory_order_relaxed);
    if (h - qTail_.load(std::memory_order_acquire) < (uint32_t)kMidiQueue) {
        queue_[h % kMidiQueue] = (uint32_t)status | ((uint32_t)d1 << 8) | ((uint32_t)d2 << 16);
        qHead_.store(h + 1, std::memory_order_release);
    }
    qLock_.clear(std::memory_order_release);
}

void Engine::drainQueue() {
    uint32_t t = qTail_.load(std::memory_order_relaxed);
    const uint32_t h = qHead_.load(std::memory_order_acquire);
    while (t != h) {
        const uint32_t m = queue_[t % kMidiQueue];
        midi((uint8_t)(m & 0xFF), (uint8_t)((m >> 8) & 0xFF), (uint8_t)((m >> 16) & 0xFF));
        ++t;
    }
    qTail_.store(t, std::memory_order_release);
}

void Engine::midi(uint8_t status, uint8_t d1, uint8_t d2) {
    const int ch = status & 0x0F;
    switch (status & 0xF0) {
        case 0x90:
            if (d2 > 0) keyOn(ch, d1 & 0x7F, (float)d2 / 127.f); else keyOff(ch, d1 & 0x7F);
            break;
        case 0x80: keyOff(ch, d1 & 0x7F); break;
        case 0xA0:
        case 0xD0: pressure_[ch] = (float)((status & 0xF0) == 0xD0 ? d1 : d2) / 127.f; break;
        case 0xE0: bend_[ch] = ((float)(((int)d2 << 7) | (int)d1) - 8192.f) / 8192.f; lastBendCh_ = ch; break;
        case 0xB0:
            if (d1 < 120) {
                // remembered for MIDI Learn; a learned controller drives its parameter instead of its usual job
                ccEvent_.store((++ccCount_ << 16) | ((uint32_t)d1 << 8) | (uint32_t)(d2 & 0x7F), std::memory_order_release);
                if (ccMap_[d1].load(std::memory_order_relaxed) >= 0) { applyCC(d1, d2); break; }
            }
            if (d1 == 1) modWheel_ = (float)d2 / 127.f;
            else if (d1 == 74) timbre_[ch] = (float)d2 / 127.f;
            else if (d1 == 64) {
                sustain_ = d2 >= 64;
                if (!sustain_)
                    for (auto& n : notes_)
                        if (n.active && n.sustained && !n.held) { n.sustained = false; for (auto& v : n.lv) v.releaseNote(); }
            } else if (d1 == 120 || d1 == 123) allNotesOff();
            break;
        default: break;
    }
}

void Engine::startNote(Note& n, int ch, int note, float vel, bool glideFromLast) {
    n.active = true; n.held = true; n.sustained = false;
    n.note = note; n.channel = ch; n.age = ++ageCounter_;
    n.target = (float)note;
    n.glide = (glideFromLast && lastPitch_ >= 0 && gp(G_Glide) > 0.5f) ? lastPitch_ : (float)note;
    n.seconds = 0;
    n.pan = (float)((panCounter_++ % 5) - 2) * 0.5f;
    n.ctx.velocity = vel;
    lastVel_ = vel; lastNote_ = (float)note; noteRandom_ = rng_.bi();
    for (int l = 0; l < kNumLfos; ++l) if (gp(lfoParam(l, LF_Retrig)) > 0.5f) lfo_[l].retrigger();
    const int count = seqCount_.load(std::memory_order_relaxed);
    if (gp(G_VowelSeqOn) > 0.5f && count > 0) {
        if (sinceNoteOn_ > 2.f) seqPos_ = 0;
        const int v = seq_[seqPos_ % count].load(std::memory_order_relaxed);
        seqPos_ = (seqPos_ + 1) % count;
        n.ctx.hasVowel = true; n.ctx.vowelX = kVowelPos[v][0]; n.ctx.vowelY = kVowelPos[v][1];
    } else {
        n.ctx.hasVowel = false;
    }
    sinceNoteOn_ = 0;
    const bool zones = gp(G_ZonesOn) > 0.5f;
    for (int l = 0; l < kNumLayers; ++l) {
        if (lp_(l, L_On) <= 0.5f) continue;
        // key zones: a layer only sounds for keys inside its range (an upside-down range is never played)
        if (zones && (note < (int)(lp_(l, L_ZoneLo) + 0.5f) || note > (int)(lp_(l, L_ZoneHi) + 0.5f))) continue;
        n.lv[l].trigger(rng_.next());
    }
    lastPitch_ = (float)note;
}

void Engine::releaseNote(Note& n) {
    n.held = false;
    if (sustain_) { n.sustained = true; return; }
    for (auto& v : n.lv) v.releaseNote();
}

// Keys (from MIDI or the interface) pass Scale Lock and Latch here, then go to the arpeggiator or straight to the voices.
void Engine::keyOn(int ch, int note, float vel) {
    const int lock = (int)(gp(G_ScaleLock) + 0.5f);
    int played = note;
    if (lock != 0 && ch != kChordChannel) {   // generated chords are already in the scale (and may borrow on purpose)
        const int key = (int)(gp(G_Key) + 0.5f);
        const uint16_t mask = scaleMask((int)(gp(G_Scale) + 0.5f));
        if (!inScale(note, key, mask)) {
            if (lock == 1) { keyMap_[ch][note] = -2; return; }   // Block
            played = (int)snapToScale((float)note, key, mask);  // Snap
            if (played < 0 || played > 127) played = note;
        }
    }
    const bool arp = gp(G_ArpOn) > 0.5f;
    // Latch: notes keep sounding after release; the first key of a new chord replaces the latched ones.
    if (gp(G_Latch) > 0.5f && keysDown_ == 0) {
        if (arp) arp_.clearHeld();
        monoCount_ = 0;
        for (auto& n : notes_) if (n.active && n.held) releaseNote(n);
    }
    if (keyMap_[ch][note] >= 0) {   // same key pressed twice without a release
        if (arp) arp_.keyUp(keyMap_[ch][note]); else voiceOff(ch, keyMap_[ch][note]);
    } else {
        ++keysDown_;
    }
    keyMap_[ch][note] = (int8_t)played;
    if (arp) arp_.keyDown(played, vel);
    else voiceOn(ch, played, vel);
}

void Engine::keyOff(int ch, int note) {
    // The note to release is the one the key started, even if the scale or lock changed meanwhile.
    const int played = keyMap_[ch][note];
    keyMap_[ch][note] = -1;
    if (played == -2) return;
    if (played >= 0 && keysDown_ > 0) --keysDown_;
    const int target = played >= 0 ? played : note;
    if (gp(G_Latch) > 0.5f) {
        for (auto& n : notes_) if (n.active && n.note == target && n.channel == ch) n.keyDown = false;
        if (keysDown_ == 0) for (auto& n : notes_) n.keyDown = false;
        return;
    }
    if (gp(G_ArpOn) > 0.5f) arp_.keyUp(target);
    else voiceOff(ch, target);
}

void Engine::voiceOn(int ch, int note, float vel) {
    const int singKeys = (int)(gp(G_SingKeys) + 0.5f);
    if (singKeys > 0) { singKeyOn(note, vel); if (singKeys == 1) return; }
    if (gp(G_Mono) > 0.5f) {
        if (monoCount_ < 16) monoStack_[monoCount_++] = note;
        Note& n = notes_[0];
        if (n.active && n.held) { n.note = note; n.channel = ch; n.target = (float)note; lastPitch_ = (float)note; return; }
        for (int i = 1; i < kMaxNotes; ++i) if (notes_[i].active) releaseNote(notes_[i]);
        startNote(n, ch, note, vel, true);
        n.keyDown = true;
        return;
    }
    const int poly = polyphony();
    Note* slot = nullptr;
    int activeCount = 0;
    for (auto& n : notes_) {
        if (n.active) { ++activeCount; if (n.note == note && n.channel == ch) slot = &n; }
    }
    if (!slot && activeCount < poly)
        for (auto& n : notes_) if (!n.active) { slot = &n; break; }
    if (!slot) {
        Note* oldest = nullptr; Note* oldestFree = nullptr;
        for (auto& n : notes_) {
            if (!n.active) continue;
            if (!oldest || n.age < oldest->age) oldest = &n;
            if (!n.held && (!oldestFree || n.age < oldestFree->age)) oldestFree = &n;
        }
        slot = oldestFree ? oldestFree : oldest;
    }
    if (slot) { startNote(*slot, ch, note, vel, true); slot->keyDown = true; }
}

void Engine::voiceOff(int ch, int note) {
    const int singKeys = (int)(gp(G_SingKeys) + 0.5f);
    if (singKeys > 0 || singCount_ > 0) { singKeyOff(note); if (singKeys == 1) return; }
    if (gp(G_Mono) > 0.5f) {
        int w = 0;
        for (int i = 0; i < monoCount_; ++i) if (monoStack_[i] != note) monoStack_[w++] = monoStack_[i];
        monoCount_ = w;
        Note& n = notes_[0];
        if (n.active && n.held && n.note == note) {
            if (monoCount_ > 0) { n.note = monoStack_[monoCount_ - 1]; n.target = (float)n.note; lastPitch_ = n.target; }
            else releaseNote(n);
        }
        return;
    }
    for (auto& n : notes_)
        if (n.active && n.held && n.note == note && n.channel == ch) { n.keyDown = false; releaseNote(n); }
}

// Re-reads which keys are physically down (from the key map) into the arpeggiator.
void Engine::refillArp() {
    arp_.clearHeld();
    for (int ch = 0; ch < 16; ++ch)
        for (int k = 0; k < 128; ++k)
            if (keyMap_[ch][k] >= 0) arp_.keyDown(keyMap_[ch][k], 0.8f);
}

void Engine::applyLatchChange(bool latch) {
    if (latch == latchWas_) return;
    latchWas_ = latch;
    if (!latch) {   // switching latch off releases everything that is no longer physically held
        if (gp(G_ArpOn) > 0.5f) refillArp();
        for (auto& n : notes_) if (n.active && n.held && !n.keyDown) releaseNote(n);
        if (keysDown_ == 0) monoCount_ = 0;
    }
}

// Keys sing the selected clip's lyrics, one syllable per key; overlapping keys glide (legato).
void Engine::singKeyOn(int note, float vel) {
    if (sylReset_.exchange(false)) sylIndex_ = 0;
    const CompiledClip& c = *clips_[selClip_.load(std::memory_order_relaxed) & 7];
    SungSyllable s;
    if (c.nSyl > 0) { s = c.syl[sylIndex_ % c.nSyl]; sylIndex_ = (sylIndex_ + 1) % c.nSyl; }
    else { s.vowel = PH_AA; s.nOn = 0; s.nCoda = 0; }
    const bool legato = singCount_ > 0;
    int w = 0;
    for (int i = 0; i < singCount_; ++i) if (singStack_[i] != note) singStack_[w++] = singStack_[i];
    singCount_ = w;
    if (singCount_ < 16) singStack_[singCount_++] = note;
    lastKeySyl_ = s;
    singer_.noteOn(note, vel, legato, 1.f, s, false);
}

void Engine::singKeyOff(int note) {
    int w = 0; bool found = false;
    for (int i = 0; i < singCount_; ++i) { if (singStack_[i] != note) singStack_[w++] = singStack_[i]; else found = true; }
    singCount_ = w;
    if (!found) return;
    if (singCount_ == 0) singer_.noteOff();
    else singer_.noteOn(singStack_[singCount_ - 1], lastVel_, true, 1.f, lastKeySyl_, true);
}

void Engine::setClipText(int slot, const std::string& text) {
    if (slot < 0 || slot >= kMaxClips) return;
    clipText_[slot] = text;
    const ClipSource src = clipFromText(text);
    // claim the staging buffer (free, or ready but not yet taken by the audio thread)
    for (;;) {
        int e = 0;
        if (stageFlag_[slot].compare_exchange_weak(e, 2, std::memory_order_acquire)) break;
        e = 1;
        if (stageFlag_[slot].compare_exchange_weak(e, 2, std::memory_order_acquire)) break;
    }
    compileClip(src, *stage_[slot]);
    stageFlag_[slot].store(1, std::memory_order_release);
}

void Engine::setChordText(const std::string& text) {
    chordText_ = text;
    const Progression p = progressionFromText(text);
    for (;;) {
        int e = 0;
        if (chordStageFlag_.compare_exchange_weak(e, 2, std::memory_order_acquire)) break;
        e = 1;
        if (chordStageFlag_.compare_exchange_weak(e, 2, std::memory_order_acquire)) break;
    }
    compileProgression(p, *chordStage_);
    chordStageFlag_.store(1, std::memory_order_release);
}

void Engine::allNotesOff() {
    if (singCount_ > 0) singer_.noteOff();
    singCount_ = 0;
    monoCount_ = 0; sustain_ = false; keysDown_ = 0;
    std::memset(keyMap_, -1, sizeof(keyMap_));
    arp_.clearHeld();
    arp_.flushOffs(beatPos_, [this](const ArpEvent& e) { voiceOff(0, e.note); });
    for (auto& n : notes_) if (n.active) { n.held = false; n.sustained = false; for (auto& v : n.lv) v.releaseNote(); }
}

void Engine::setHostTiming(double bpm, double beat, bool beatValid) {
    if (bpm > 0) { tempo_.store((float)bpm, std::memory_order_relaxed); hostTempo_.store(true, std::memory_order_relaxed); }
    if (beatValid) { hostBeat_.store(beat, std::memory_order_relaxed); hostBeatValid_.store(true, std::memory_order_relaxed); }
}

float Engine::currentTempo() const {
    return hostTempo_.load(std::memory_order_relaxed) ? tempo_.load(std::memory_order_relaxed) : gp(G_Tempo);
}

// Main thread: the same without modulation (eff_ belongs to the audio thread).
float Engine::interfaceTempo() const {
    return hostTempo_.load(std::memory_order_relaxed) ? tempo_.load(std::memory_order_relaxed) : p(globalIndex(G_Tempo));
}

// ---------------------------------------------------------------- rendering

void Engine::render(float* L, float* R, int n, const float* inL, const float* inR) {
    ScopedFlushDenormals noDenormals;
    // Transport: follow the host's beat position while it moves, otherwise run freely at the tempo.
    hostPlaying_ = false;
    if (hostBeatValid_.load(std::memory_order_relaxed)) {
        const double hb = hostBeat_.load(std::memory_order_relaxed);
        if (lastHostBeat_ != lastHostBeat_) beatPos_ = hb;   // first report: where the host is, not yet moving
        else if (hb != lastHostBeat_) { beatPos_ = hb; hostPlaying_ = true; }
        lastHostBeat_ = hb;
    }
    drainQueue();
    // Quality sets how often pitch, vowel shape and filters are updated: every 64, 32, 16 or 8 samples.
    static const int kBlockForQuality[4] = {64, 32, 16, 8};
    const int block = kBlockForQuality[quality_.load(std::memory_order_relaxed) & 3];
    int pos = 0;
    while (pos < n) {
        const int c = std::min(block, n - pos);
        renderBlock(L + pos, R + pos, c, inL ? inL + pos : nullptr, inR ? inR + pos : (inL ? inL + pos : nullptr));
        pos += c;
    }
}

void Engine::renderBlock(float* L, float* R, int n, const float* inL, const float* inR) {
    const float sr = (float)sr_;
    applyModulation();
    applyLatchChange(gp(G_Latch) > 0.5f);

    // beats covered by this block
    const float bps = currentTempo() / 60.f;
    const double b0 = beatPos_, b1 = beatPos_ + (double)n / sr * bps;
    beatPos_ = b1;
    beatOut_.store(b1, std::memory_order_relaxed);
    runLfos((float)n / sr, b1, bps);

    // vectors: recorder, then the four layer weights
    const int vcmd = vecCommand_.exchange(0, std::memory_order_acq_rel);
    if (vcmd == 1) vec_.arm(vecCommandBars_.load(std::memory_order_relaxed));
    else if (vcmd == 2) vec_.stop();
    else if (vcmd == 3) vec_.play();
    else if (vcmd == 4) vec_.clear();
    int ready = 1;
    if (pendPath_.compare_exchange_strong(ready, 2, std::memory_order_acquire)) {
        const int np = pendPoints_;
        for (int i = 0; i < np; ++i) { vec_.px[i].store(pendXY_[2 * i], std::memory_order_relaxed); vec_.py[i].store(pendXY_[2 * i + 1], std::memory_order_relaxed); }
        vec_.points = np;
        vec_.lengthBeats = np > 1 ? pendLen_ : 0;
        vec_.startBeat = 0;   // a restored loop lines up with bar 1 of the host
        vec_.state = (pendPlay_ && np > 1) ? VectorRecorder::Playing : VectorRecorder::Idle;
        pendPath_.store(0, std::memory_order_release);
    }
    float vx, vy;
    vec_.process(b0, b1, hostPlaying_, gp(G_VecX), gp(G_VecY), vx, vy);
    vecXOut_.store(vx, std::memory_order_relaxed); vecYOut_.store(vy, std::memory_order_relaxed);
    vecSrcX_ = vx; vecSrcY_ = vy;
    vecStateOut_.store(vec_.state, std::memory_order_relaxed);
    vecProgressOut_.store(vec_.state == VectorRecorder::Recording && vec_.lengthBeats > 0
                          ? (float)((b1 - vec_.startBeat) / vec_.lengthBeats)
                          : (vec_.state == VectorRecorder::Playing && vec_.lengthBeats > 0
                             ? (float)(std::fmod(b1 - vec_.startBeat + 1e6 * vec_.lengthBeats, vec_.lengthBeats) / vec_.lengthBeats) : 0.f),
                          std::memory_order_relaxed);
    float vecW[kNumLayers] = {1, 1, 1, 1};
    if (gp(G_VecOn) > 0.5f) vectorWeights(vx, vy, vecW);

    // arpeggiator
    const bool arpOn = gp(G_ArpOn) > 0.5f;
    if (arpOn != arpWas_) {
        arpWas_ = arpOn;
        if (arpOn) { for (auto& nt : notes_) if (nt.active && nt.held) releaseNote(nt); monoCount_ = 0; refillArp(); }
        else { arp_.clearHeld(); arp_.flushOffs(b0, [this](const ArpEvent& e) { voiceOff(0, e.note); }); }
    }
    if (arpOn) {
        ArpSettings& a = arpSettings_;
        a.mode = (int)(gp(G_ArpMode) + 0.5f); a.rate = (int)(gp(G_ArpRate) + 0.5f);
        a.octaves = (int)(gp(G_ArpOctaves) + 0.5f); a.octMode = (int)(gp(G_ArpOctMode) + 0.5f);
        a.gate = gp(G_ArpGate); a.swing = gp(G_ArpSwing); a.steps = (int)(gp(G_ArpSteps) + 0.5f);
        a.prob = gp(G_ArpProb); a.ratchet = (int)(gp(G_ArpRatchet) + 0.5f); a.ratchetProb = gp(G_ArpRatchetProb);
        a.accent = gp(G_ArpAccent); a.humanize = gp(G_ArpHumanize); a.repeat = (int)(gp(G_ArpRepeat) + 0.5f);
        for (int s = 0; s < 16; ++s) a.pattern[s] = (uint8_t)(gp(G_ArpStep1 + s) + 0.5f);
        arp_.process(b0, b1, a, hostPlaying_, bps, [this](const ArpEvent& e) {
            if (e.on) voiceOn(0, e.note, e.vel); else voiceOff(0, e.note);
        });
    }
    if (inL) inputBank_.process(inL, inR, n);
    const float dt = (float)n / sr;
    const float blockRate = 1.f / dt;
    const int quality = quality_.load(std::memory_order_relaxed);
    const int key = (int)(gp(G_Key) + 0.5f);
    const uint16_t mask = scaleMask((int)(gp(G_Scale) + 0.5f));
    const bool face = faceActive_.load(std::memory_order_relaxed);
    const float faceY = clampf(0.08f + faceJaw_.load(std::memory_order_relaxed) * 1.2f, 0.f, 1.f);
    const float faceX = clampf(0.5f + 0.6f * facePucker_.load(std::memory_order_relaxed)
                                    - 0.6f * faceSmile_.load(std::memory_order_relaxed), 0.f, 1.f);

    for (int l = 0; l < kNumLayers; ++l) {
        LayerCtl& c = ctl_[l];
        c.on = lp_(l, L_On) > 0.5f;
        c.engine = (int)(lp_(l, L_Engine) + 0.5f);
        const bool follow = face && lp_(l, L_FaceFollow) > 0.5f;
        c.vowelX = follow ? faceX : lp_(l, L_VowelX);
        c.vowelY = follow ? faceY : lp_(l, L_VowelY);
        c.shiftRatio = semisToRatio(lp_(l, L_FormantShift));
        c.breath = lp_(l, L_Breath); c.tense = lp_(l, L_Tense);
        c.shapeA = lp_(l, L_ShapeA); c.shapeB = lp_(l, L_ShapeB);
        c.throat = lp_(l, L_Throat);
        c.attack = lp_(l, L_Attack) * 0.001f; c.decay = lp_(l, L_Decay) * 0.001f;
        c.sustain = lp_(l, L_Sustain); c.release = lp_(l, L_Release) * 0.001f;
        c.tuneOn = lp_(l, L_TuneOn) > 0.5f;
        c.bendOn = lp_(l, L_BendOn) > 0.5f;
        c.vocSource = (int)(lp_(l, L_VocSource) + 0.5f);
        c.vocBands = (int)(lp_(l, L_VocBands) + 0.5f);
        c.vocAttack = lp_(l, L_VocAttack) * 0.001f; c.vocRelease = lp_(l, L_VocRelease) * 0.001f;
        c.vocWidth = lp_(l, L_VocWidth); c.vocSib = lp_(l, L_VocSib); c.vocShift = lp_(l, L_VocShift);
        c.vocCarrier = (int)(lp_(l, L_VocCarrier) + 0.5f); c.vocFreeze = lp_(l, L_VocFreeze) > 0.5f; c.vocEmph = lp_(l, L_VocEmph);
        c.tuneSpeed = lp_(l, L_TuneSpeed) * 0.001f;
        c.human = lp_(l, L_Human);
        c.transpose = std::floor(lp_(l, L_Octave) + 0.5f) * 12.f + std::floor(lp_(l, L_Semi) + 0.5f) + lp_(l, L_Fine) * 0.01f;
        for (int h = 0; h < kNumHarm; ++h) {
            c.harm[h].on = lp_(l, L_H1On + h * 4) > 0.5f;
            const float s = std::floor(lp_(l, L_H1Semi + h * 4) + 0.5f);
            c.harm[h].semis = h < 2 ? s : -s;
            c.harm[h].fine = lp_(l, L_H1Fine + h * 4);
            c.harm[h].level = lp_(l, L_H1Level + h * 4);
        }
        c.key = key; c.mask = mask;
        c.tuneRatio = tuneRatio();
    }

    // vibrato
    vibPhase_ += kTwoPi * gp(G_VibRate) * dt;
    if (vibPhase_ > kTwoPi) vibPhase_ -= kTwoPi;
    const float vib = std::sin(vibPhase_);
    const float vibDepth = gp(G_VibDepth) + modWheel_ * 50.f + (face ? faceBrow_.load(std::memory_order_relaxed) * 40.f : 0.f);
    const float vibDelay = gp(G_VibDelay) * 0.001f;
    const float bendRange = gp(G_BendRange);
    const float faceBend = face ? faceTilt_.load(std::memory_order_relaxed) * 2.f : 0.f;
    const float glide = gp(G_Glide) * 0.001f;
    sinceNoteOn_ += dt;

    float busL[kNumLayers][kCtlBlock], busR[kNumLayers][kCtlBlock], tmp[kCtlBlock];
    bool busUsed[kNumLayers] = {false, false, false, false};
    for (int l = 0; l < kNumLayers; ++l) { std::memset(busL[l], 0, sizeof(float) * (size_t)n); std::memset(busR[l], 0, sizeof(float) * (size_t)n); }

    int activeCount = 0;
    for (auto& nt : notes_) {
        if (!nt.active) continue;
        nt.seconds += dt;
        if (glide <= 0.f) nt.glide = nt.target;
        else nt.glide += (nt.target - nt.glide) * onePoleCoef(glide * 0.3f, blockRate);
        const float fade = clampf((nt.seconds - vibDelay) / 0.25f, 0.f, 1.f);
        nt.ctx.pitch = nt.glide + vib * vibDepth * fade * 0.01f;
        nt.ctx.bend = bend_[nt.channel] * bendRange + faceBend;
        nt.ctx.input = inL ? &inputBank_ : nullptr;
        nt.ctx.pressure = clampf(pressure_[nt.channel] + std::max(0.f, timbre_[nt.channel] - 0.5f) * 2.f, 0.f, 1.f);
        bool alive = false;
        for (int l = 0; l < kNumLayers; ++l) {
            LayerVoice& v = nt.lv[l];
            if (!v.active()) continue;
            if (!ctl_[l].on) { v.kill(); continue; }
            std::memset(tmp, 0, sizeof(float) * (size_t)n);
            if (v.render(ctl_[l], nt.ctx, sr, quality, tmp, n)) alive = true;
            float gl, gr;
            panGains(nt.pan * lp_(l, L_Spread) * 0.8f, gl, gr);
            for (int i = 0; i < n; ++i) { busL[l][i] += tmp[i] * gl; busR[l][i] += tmp[i] * gr; }
            busUsed[l] = true;
        }
        if (!alive) nt.active = false; else ++activeCount;
    }
    activeVoices_.store(activeCount, std::memory_order_relaxed);

    // layer shaping and mix
    std::memset(L, 0, sizeof(float) * (size_t)n);
    std::memset(R, 0, sizeof(float) * (size_t)n);
    const float gC = onePoleCoef(0.01f, sr);
    for (int l = 0; l < kNumLayers; ++l) {
        LayerBus& b = bus_[l];
        if (!busUsed[l]) { b.gainL = b.gainR = 0; continue; }
        const float lowCut = lp_(l, L_LowCut), highCut = lp_(l, L_HighCut), nasal = lp_(l, L_Nasal);
        if (lowCut != b.cHp) { b.cHp = lowCut; if (lowCut > 21.f) b.hp.c.highpass(lowCut, 0.707f, sr); else b.hp.c.identity(); }
        if (highCut != b.cLp) { b.cLp = highCut; if (highCut < 19900.f) b.lp.c.lowpass(highCut, 0.707f, sr); else b.lp.c.identity(); }
        if (nasal != b.cNasal) {
            b.cNasal = nasal;
            b.nasal1.c.peak(270.f, nasal * 10.f, 1.4f, sr);
            b.nasal2.c.peak(1050.f, -nasal * 12.f, 1.6f, sr);
        }
        const float drive = lp_(l, L_Drive);
        const float dg = 1.f + drive * 8.f, dn = 1.f / (0.6f + 0.4f * dg);
        float tl, tr;
        panGains(lp_(l, L_Pan), tl, tr);
        const float level = lp_(l, L_Level);
        tl *= level * level * 0.5f * vecW[l]; tr *= level * level * 0.5f * vecW[l];
        for (int i = 0; i < n; ++i) {
            float x = busL[l][i], y = busR[l][i];
            if (nasal > 0.f) { b.nasal1.tick(x, y); b.nasal2.tick(x, y); }
            b.hp.tick(x, y); b.lp.tick(x, y);
            if (drive > 0.f) { x = std::tanh(x * dg) * dn * (1.f + drive); y = std::tanh(y * dg) * dn * (1.f + drive); }
            b.gainL += gC * (tl - b.gainL); b.gainR += gC * (tr - b.gainR);
            L[i] += x * b.gainL; R[i] += y * b.gainR;
        }
    }

    // the Singer: clips from the clip player, then keys; joins the layers before the studio chain
    for (int c = 0; c < kMaxClips; ++c) {
        int r = 1;
        if (stageFlag_[c].compare_exchange_strong(r, 2, std::memory_order_acquire)) {
            clips_[c].swap(stage_[c]);
            stageFlag_[c].store(0, std::memory_order_release);
        }
    }
    {
        const bool follow = gp(G_ClipFollow) > 0.5f && hostBeatValid_.load(std::memory_order_relaxed);
        clipPlayer_.followMode = follow;
        const int cmd = clipCmd_.exchange(-1, std::memory_order_acq_rel);
        if (cmd == -2) clipPlayer_.stop(singer_);
        else if (cmd >= 0) {
            const int q = (int)(gp(G_ClipQuant) + 0.5f);
            double at = b0;
            if (follow && !hostPlaying_) at = -1e12;   // starts the moment the host plays
            else if (q == CQ_Beat) at = std::ceil(b0 - 1e-9);
            else if (q == CQ_Bar) at = std::ceil(b0 / 4.0 - 1e-9) * 4.0;
            clipPlayer_.queue(cmd, at);
        }
        if (follow && !hostPlaying_) {
            if (!followPaused_) { clipPlayer_.pause(singer_); followPaused_ = true; }
        } else {
            followPaused_ = false;
            const CompiledClip* cl[kMaxClips];
            for (int c = 0; c < kMaxClips; ++c) cl[c] = clips_[c].get();
            clipPlayer_.process(b0, b1, bps, cl, singer_);
        }
        clipPlayingOut_.store(clipPlayer_.playing, std::memory_order_relaxed);
        clipQueuedOut_.store(clipPlayer_.queued, std::memory_order_relaxed);
        clipPosOut_.store((float)clipPlayer_.position, std::memory_order_relaxed);
        if (gp(G_SingOn) > 0.5f && singer_.busy()) {
            SingSettings ss;
            ss.voice = (int)(gp(G_SingVoice) + 0.5f);
            ss.level = gp(G_SingLevel); ss.glideMs = gp(G_SingGlide); ss.vibRate = gp(G_SingVibRate);
            ss.vibCents = gp(G_SingVibDepth); ss.vibDelayMs = gp(G_SingVibDelay); ss.choir = gp(G_SingChoir);
            ss.formant = gp(G_SingFormant); ss.breath = gp(G_SingBreath); ss.robot = gp(G_SingRobot);
            ss.artic = gp(G_SingArtic); ss.pan = gp(G_SingPan); ss.human = gp(G_SingHuman);
            ss.tuneRatio = tuneRatio(); ss.vibExtra = modWheel_;
            float scratch[3 * kCtlBlock];
            singer_.render(L, R, n, ss, scratch);
            singerBusyOut_.store(true, std::memory_order_relaxed);
        } else {
            if (gp(G_SingOn) <= 0.5f && singer_.busy()) singer_.allOff();
            singerBusyOut_.store(false, std::memory_order_relaxed);
        }
    }

    // the chord generator plays its progression into the keys (so Latch, the arpeggiator and Keys Sing Lyrics apply)
    {
        int r = 1;
        if (chordStageFlag_.compare_exchange_strong(r, 2, std::memory_order_acquire)) {
            chords_.swap(chordStage_);
            chordStageFlag_.store(0, std::memory_order_release);
        }
        const bool follow = gp(G_ClipFollow) > 0.5f && hostBeatValid_.load(std::memory_order_relaxed);
        chordPlayer_.followMode = follow;
        auto on = [this](int note, float vel) { keyOn(kChordChannel, note, vel); };
        auto off = [this](int note) { keyOff(kChordChannel, note); };
        const int cmd = chordCmd_.exchange(0, std::memory_order_acq_rel);
        if (cmd == 2) chordPlayer_.stop(off);
        else if (cmd == 1) {
            const int q = (int)(gp(G_ClipQuant) + 0.5f);
            double at = b0;
            if (follow && !hostPlaying_) at = -1e12;
            else if (q == CQ_Beat) at = std::ceil(b0 - 1e-9);
            else if (q == CQ_Bar) at = std::ceil(b0 / 4.0 - 1e-9) * 4.0;
            chordPlayer_.launch(at);
        }
        ChordFeel& f = chordFeel_;
        f.key = (int)(gp(G_Key) + 0.5f); f.mask = scaleMask((int)(gp(G_Scale) + 0.5f));
        f.density = gp(G_ChordDensity); f.humanise = gp(G_ChordHuman); f.naturalise = gp(G_ChordNatural);
        f.legato = gp(G_ChordLegato); f.octave = (int)std::lround(gp(G_ChordOctave)); f.bass = gp(G_ChordBass) > 0.5f;
        if (follow && !hostPlaying_) { if (!chordPaused_) { chordPlayer_.pause(off); chordPaused_ = true; } }
        else { chordPaused_ = false; chordPlayer_.process(b0, b1, bps, *chords_, f, on, off); }
        chordPlayingOut_.store(chordPlayer_.playing || chordPlayer_.armed, std::memory_order_relaxed);
        chordIndexOut_.store(chordPlayer_.playing ? chordPlayer_.current : -1, std::memory_order_relaxed);
        chordPosOut_.store((float)chordPlayer_.position, std::memory_order_relaxed);
    }

    // audio input joins the layers before the studio chain
    if (inL) {
        const float g = gp(G_InputLevel);
        for (int i = 0; i < n; ++i) { L[i] += inL[i] * g; R[i] += inR[i] * g; }
    }

    // studio chain in the user's order, then the limiter
    const uint64_t chain = chain_.load(std::memory_order_acquire);
    for (int slot = 0; slot < M_Count; ++slot) {
        switch ((int)((chain >> (4 * slot)) & 15u)) {
            case M_Mic:
                mic_.update((int)(gp(G_MicModel) + 0.5f), gp(G_MicProx), gp(G_MicDrive), sr);
                mic_.process(L, R, n);
                break;
            case M_Pop:
                if (gp(G_PopOn) > 0.5f) pop_.process(L, R, n, gp(G_PopCutoff), gp(G_PopSens), sr);
                break;
            case M_DeEss:
                if (gp(G_DeEssOn) > 0.5f) deEss_.process(L, R, n, gp(G_DeEssFreq), gp(G_DeEssThresh), gp(G_DeEssRange), sr);
                else deEss_.reductionDb.store(0, std::memory_order_relaxed);
                break;
            case M_Eq:
                if (gp(G_EqOn) > 0.5f) {
                    float f[6], g[6], q[6];
                    for (int b = 0; b < 6; ++b) { f[b] = gp(G_Eq1Freq + b * 3); g[b] = gp(G_Eq1Gain + b * 3); q[b] = gp(G_Eq1Q + b * 3); }
                    eq_.update(f, g, q, sr);
                    eq_.process(L, R, n);
                }
                break;
            case M_Chorus:
                if (gp(G_ChorusOn) > 0.5f) chorus_.process(L, R, n, (int)(gp(G_ChorusMode) + 0.5f), gp(G_ChorusMix));
                break;
            case M_Spectral:
                if (gp(G_SpecOn) > 0.5f)
                    spectral_.process(L, R, n, (int)(gp(G_SpecMode) + 0.5f), gp(G_SpecAmount), gp(G_SpecFreeze) > 0.5f, gp(G_SpecMix));
                break;
            case M_Granular:
                if (gp(G_GranOn) > 0.5f)
                    granular_.process(L, R, n, gp(G_GranSize), gp(G_GranDensity), gp(G_GranPitch), gp(G_GranSpray), gp(G_GranReverse), gp(G_GranMix));
                break;
            case M_Glitch:
                if (gp(G_GlitchOn) > 0.5f)
                    glitch_.process(L, R, n, currentTempo(), (int)(gp(G_GlitchDiv) + 0.5f),
                                    gp(G_GlitchChance), gp(G_GlitchCrush), gp(G_GlitchMix));
                break;
            case M_Delay:
                if (gp(G_DlyOn) > 0.5f) {
                    float timeMs = gp(G_DlyTime);
                    const int sync = (int)(gp(G_DlySync) + 0.5f);
                    if (sync > 0) {
                        static const float beats[7] = {0, 2.f, 1.f, 0.75f, 0.5f, 1.f / 3.f, 0.25f};
                        const float bpm = clampf(currentTempo(), 20.f, 400.f);
                        timeMs = beats[sync > 6 ? 6 : sync] * 60000.f / bpm;
                    }
                    delay_.process(L, R, n, (int)(gp(G_DlyType) + 0.5f), timeMs, gp(G_DlyFeedback), gp(G_DlyTone), gp(G_DlyMix));
                }
                break;
            case M_Reverb:
                if (gp(G_RevOn) > 0.5f) {
                    reverb_.configure((int)(gp(G_RevType) + 0.5f), gp(G_RevSize), gp(G_RevDecay), gp(G_RevDamp));
                    reverb_.process(L, R, n, gp(G_RevPreDelay), gp(G_RevMix));
                }
                break;
            case M_Speaker:
                speaker_.process(L, R, n, (int)(gp(G_SpkModel) + 0.5f), gp(G_SpkDrive), gp(G_SpkMix));
                break;
            case M_Haas:
                if (gp(G_HaasOn) > 0.5f) haas_.process(L, R, n, gp(G_HaasTime));
                break;
            default: break;
        }
    }

    const float mTarget = gp(G_Master);
    float pl = 0, pr = 0;
    for (int i = 0; i < n; ++i) {
        master_ += gC * (mTarget - master_);
        const float g = master_ * master_ * 1.6f;
        L[i] *= g; R[i] *= g;
    }
    if (gp(G_LimiterOn) > 0.5f) limiter_.process(L, R, n, sr);

    bool bad = false;
    uint32_t w = specW_.load(std::memory_order_relaxed);
    for (int i = 0; i < n; ++i) {
        if (!(L[i] == L[i]) || !(R[i] == R[i]) || std::fabs(L[i]) > 64.f || std::fabs(R[i]) > 64.f) { bad = true; L[i] = R[i] = 0; }
        L[i] = clampf(L[i], -4.f, 4.f); R[i] = clampf(R[i], -4.f, 4.f);
        pl = std::max(pl, std::fabs(L[i])); pr = std::max(pr, std::fabs(R[i]));
        specRing_[w & (kSpecRing - 1)].store(0.5f * (L[i] + R[i]), std::memory_order_relaxed);
        ++w;
    }
    specW_.store(w, std::memory_order_release);
    if (bad) {   // should never happen; recover silently rather than pass garbage to the host
        mic_.reset(); pop_.reset(); deEss_.reset(); eq_.reset(); delay_.reset(); reverb_.reset(); limiter_.reset();
        chorus_.reset(); spectral_.reset(); granular_.reset(); glitch_.reset(); haas_.reset(); speaker_.reset();
        for (auto& b : bus_) b.reset();
        for (auto& nt : notes_) for (auto& v : nt.lv) v.resetFilters();
    }
    const float decay = std::exp(-dt / 0.3f);
    peakL_.store(std::max(pl, peakL_.load(std::memory_order_relaxed) * decay), std::memory_order_relaxed);
    peakR_.store(std::max(pr, peakR_.load(std::memory_order_relaxed) * decay), std::memory_order_relaxed);
}

// ---------------------------------------------------------------- metering

void Engine::getSpectrum(float* outDb, int bins) {
    static thread_local float re[kFftSize], im[kFftSize];
    const uint32_t w = specW_.load(std::memory_order_acquire);
    for (int i = 0; i < kFftSize; ++i) {
        const float win = 0.5f - 0.5f * std::cos(kTwoPi * (float)i / (float)(kFftSize - 1));
        re[i] = specRing_[(w - (uint32_t)kFftSize + (uint32_t)i) & (kSpecRing - 1)].load(std::memory_order_relaxed) * win;
        im[i] = 0;
    }
    fft(re, im, kFftSize);
    const float sr = (float)sr_;
    const float lo = 30.f, hi = std::min(20000.f, sr * 0.49f);
    const float binHz = sr / (float)kFftSize;
    for (int b = 0; b < bins; ++b) {
        const float f0 = lo * std::pow(hi / lo, (float)b / (float)bins);
        const float f1 = lo * std::pow(hi / lo, (float)(b + 1) / (float)bins);
        int k0 = (int)(f0 / binHz), k1 = (int)(f1 / binHz);
        if (k0 < 1) k0 = 1;
        if (k1 < k0) k1 = k0;
        if (k1 > kFftSize / 2 - 1) k1 = kFftSize / 2 - 1;
        if (k0 > k1) k0 = k1;
        float m = 0;
        for (int k = k0; k <= k1; ++k) m = std::max(m, re[k] * re[k] + im[k] * im[k]);
        const float mag = std::sqrt(m) / ((float)kFftSize * 0.25f);
        outDb[b] = clampf(linToDb(mag), -96.f, 6.f);
    }
}

// Main thread: the curve of the stored settings (what the dials show). eff_ belongs to the audio thread.
void Engine::eqResponse(const float* freqs, float* outDb, int n) const {
    const float sr = (float)sr_;
    BiquadCoef c[6];
    auto sp = [this](int g) { return p(globalIndex(g)); };
    const bool on = sp(G_EqOn) > 0.5f;
    for (int b = 0; b < 6; ++b)
        Equaliser::design(c[b], b, sp(G_Eq1Freq + b * 3), sp(G_Eq1Gain + b * 3), sp(G_Eq1Q + b * 3), sr);
    for (int i = 0; i < n; ++i) {
        float m = 1;
        if (on) for (int b = 0; b < 6; ++b) m *= c[b].magnitude(std::min(freqs[i], sr * 0.49f), sr);
        outDb[i] = linToDb(m);
    }
}

} // namespace vv

namespace vv {

int Engine::vectorPath(float* xy, int maxPoints, double* lengthBeats) const {
    if (pendPath_.load(std::memory_order_acquire) == 1) {   // staged but not yet taken up: report the staged path
        const int n = std::min(maxPoints, pendPoints_);
        for (int i = 0; i < 2 * n; ++i) xy[i] = pendXY_[i];
        if (lengthBeats) *lengthBeats = pendLen_;
        return n;
    }
    const int n = std::min(maxPoints, vec_.points.load());
    for (int i = 0; i < n; ++i) { xy[2 * i] = vec_.px[i].load(std::memory_order_relaxed); xy[2 * i + 1] = vec_.py[i].load(std::memory_order_relaxed); }
    if (lengthBeats) *lengthBeats = vec_.lengthBeats;
    return n;
}

void Engine::setVectorPath(const float* xy, int points, double lengthBeats, bool play) {
    // take the staging buffer back from the render thread (it holds it only for a short copy)
    for (;;) {
        int expected = 1;
        if (pendPath_.compare_exchange_strong(expected, 0, std::memory_order_acquire)) break;
        if (expected == 0) break;
        std::this_thread::yield();
    }
    const int n = std::max(0, std::min((int)VectorRecorder::kMaxPoints, points));
    for (int i = 0; i < n; ++i) { pendXY_[2 * i] = clampf(xy[2 * i], 0, 1); pendXY_[2 * i + 1] = clampf(xy[2 * i + 1], 0, 1); }
    pendPoints_ = n; pendLen_ = lengthBeats; pendPlay_ = play;
    pendPath_.store(1, std::memory_order_release);
}

} // namespace vv

namespace vv {

// ---------------------------------------------------------------- modulation, LFOs, MIDI Learn, tuning

// Master frequency and polyphony are parameters, so they are saved with presets and host sessions.
void Engine::setTuning(int t) { setParam(globalAddress(G_Tuning), (float)(t < 0 ? 0 : (t > 2 ? 2 : t))); }
float Engine::tuneRatio() const {
    static const float ratio[3] = {1.f, 432.f / 440.f, 444.f / 440.f};   // 528 Hz is C5 when A4 = 444 Hz
    const int t = (int)(params_[globalIndex(G_Tuning)].load(std::memory_order_relaxed) + 0.5f);
    return ratio[t < 0 ? 0 : (t > 2 ? 2 : t)];
}

bool Engine::isModulatable(uint32_t address) {
    const int i = addressToIndex(address);
    return i >= 0 && !ranges()[(size_t)i].discrete;
}

void Engine::setWire(int slot, int source, int address, float amount) {
    if (slot < 0 || slot >= kMaxWires) return;
    if (address >= 0 && !isModulatable((uint32_t)address)) address = -1;
    wireDst_[slot].store(-1, std::memory_order_relaxed);   // never leave a half-written wire visible
    wireSrc_[slot].store(source < 0 ? 0 : (source >= MS_Count ? MS_Count - 1 : source), std::memory_order_relaxed);
    wireAmt_[slot].store(clampf(amount, -1.f, 1.f), std::memory_order_relaxed);
    wireDst_[slot].store(address, std::memory_order_release);
}

bool Engine::wire(int slot, int& source, int& address, float& amount) const {
    if (slot < 0 || slot >= kMaxWires) return false;
    address = wireDst_[slot].load(std::memory_order_acquire);
    source = wireSrc_[slot].load(std::memory_order_relaxed);
    amount = wireAmt_[slot].load(std::memory_order_relaxed);
    return address >= 0;
}

void Engine::setLfoNodes(int lfo, const float* xyc, int count) {
    if (lfo < 0 || lfo >= kNumLfos) return;
    for (;;) {   // take the staging table back from the render thread (held only for a short copy)
        int expected = 1;
        if (pendTableFlag_[lfo].compare_exchange_strong(expected, 0, std::memory_order_acquire)) break;
        if (expected == 0) break;
        std::this_thread::yield();
    }
    buildLfoTable(xyc, count, pendTable_[lfo]);
    pendTableFlag_[lfo].store(1, std::memory_order_release);
}

void Engine::applyCC(int cc, int value) {
    const int address = ccMap_[cc].load(std::memory_order_relaxed);
    const int i = addressToIndex((uint32_t)address);
    if (i < 0) return;
    const Range& r = ranges()[(size_t)i];
    float v = fromNorm(r, (float)value / 127.f);
    if (r.discrete) v = std::floor(v + 0.5f);
    params_[i].store(clampf(v, r.mn, r.mx), std::memory_order_relaxed);
}

// eff_ = stored values plus every wire's source x amount, in control (0...1) space. LFO outputs come from the
// previous block, so an LFO can modulate another LFO's rate.
void Engine::applyModulation() {
    for (int i = 0; i < kNumParams; ++i) eff_[i] = params_[i].load(std::memory_order_relaxed);
    float pressure = 0;
    for (int c = 0; c < 16; ++c) pressure = std::max(pressure, pressure_[c]);
    float src[MS_Count];
    for (int l = 0; l < kNumLfos; ++l) src[MS_Lfo1 + l] = lfo_[l].value;
    src[MS_ModWheel] = modWheel_;
    src[MS_Pressure] = pressure;
    src[MS_Bend] = bend_[lastBendCh_];
    src[MS_Velocity] = lastVel_;
    src[MS_Note] = clampf((lastNote_ - 60.f) / 48.f, -1.f, 1.f);
    src[MS_VecX] = vecSrcX_;
    src[MS_VecY] = vecSrcY_;
    src[MS_Random] = noteRandom_;
    float offset[kNumParams];
    int touched[kMaxWires], nt = 0;
    for (int w = 0; w < kMaxWires; ++w) {
        const int a = wireDst_[w].load(std::memory_order_acquire);
        if (a < 0) continue;
        const int i = addressToIndex((uint32_t)a);
        if (i < 0) continue;
        bool seen = false;
        for (int k = 0; k < nt; ++k) if (touched[k] == i) { seen = true; break; }
        if (!seen) { touched[nt++] = i; offset[i] = 0; }
        offset[i] += wireAmt_[w].load(std::memory_order_relaxed) * src[wireSrc_[w].load(std::memory_order_relaxed)];
    }
    for (int k = 0; k < nt; ++k) {
        const int i = touched[k];
        const Range& r = ranges()[(size_t)i];
        if (r.discrete) continue;
        eff_[i] = fromNorm(r, toNorm(r, eff_[i]) + offset[i]);
    }
}

void Engine::runLfos(float dt, double b1, float bps) {
    for (int l = 0; l < kNumLfos; ++l) {
        int ready = 1;
        if (pendTableFlag_[l].compare_exchange_strong(ready, 2, std::memory_order_acquire)) {
            std::memcpy(lfo_[l].table, pendTable_[l], sizeof(lfo_[l].table));
            pendTableFlag_[l].store(0, std::memory_order_release);
        }
        LfoSettings& s = lfoSet_[l];
        s.shape = (int)(gp(lfoParam(l, LF_Shape)) + 0.5f);
        s.rate = gp(lfoParam(l, LF_Rate));
        s.sync = gp(lfoParam(l, LF_Sync)) > 0.5f;
        s.syncRate = (int)(gp(lfoParam(l, LF_SyncRate)) + 0.5f);
        s.phase = gp(lfoParam(l, LF_Phase));
        s.hold = gp(lfoParam(l, LF_Hold)) > 0.5f;
        s.retrig = gp(lfoParam(l, LF_Retrig)) > 0.5f;
        lfoOut_[l].store(lfo_[l].process(s, dt, b1, bps, hostPlaying_), std::memory_order_relaxed);
    }
}

} // namespace vv
