// Vektur Vocal - synthesiser engine (portable C++17, no platform dependencies)
// Dream Music Temple
#pragma once
#include <atomic>
#include "VVCommon.hpp"
#include "VVFx.hpp"
#include "VVParams.hpp"
#include "VVSynth.hpp"
#include "VVPerform.hpp"
#include "VVMod.hpp"
#include "VVSinger.hpp"
#include "VVChords.hpp"
#include <memory>
#include <limits>
#include <string>

namespace vv {

class Engine {
public:
    enum { kMaxNotes = 16, kSpecRing = 8192, kFftSize = 2048, kMidiQueue = 512, kMaxSeq = 32 };

    Engine();

    // Call before rendering and whenever the sample rate changes. Allocates; not real-time safe.
    void prepare(double sampleRate);
    void reset();

    // Parameters: safe from any thread.
    void setParam(uint32_t address, float value);
    float getParam(uint32_t address) const;

    // MIDI on the audio thread (sample position is handled by the caller splitting the block).
    void midi(uint8_t status, uint8_t d1, uint8_t d2);
    // MIDI from any other thread (on-screen keyboard, CoreMIDI callback). Applied at the next block.
    void pushMidi(uint8_t status, uint8_t d1, uint8_t d2);

    // Audio thread. Buffers must hold n samples.
    // Optional inL / inR carry audio input (the FX version, or live input in the app); pass nullptr when there is none.
    void render(float* L, float* R, int n, const float* inL = nullptr, const float* inR = nullptr);

    // Studio chain order: up to M_Count module ids (ChainModule). Missing ids are appended in default order.
    void setChainOrder(const int* order, int count);
    void chainOrder(int* out) const;   // writes M_Count ids

    // Settings and performance control: safe from any thread.
    void setTempo(double bpm) { setHostTiming(bpm, 0, false); }
    // From the host each render cycle: tempo, and the beat position when the host supplies one.
    void setHostTiming(double bpm, double beat, bool beatValid);
    float interfaceTempo() const;        // for the main thread
    float currentTempo() const;          // host tempo when a host supplies one, else the Tempo parameter
    bool hostTempoActive() const { return hostTempo_.load(std::memory_order_relaxed); }
    double beatPosition() const { return beatOut_.load(std::memory_order_relaxed); }

    // Vector recorder commands (any thread). bars: 1, 4, 8 or 16.
    void vectorRecord(int bars) { vecCommandBars_.store(bars, std::memory_order_relaxed); vecCommand_.store(1, std::memory_order_release); }
    void vectorStop() { vecCommand_.store(2, std::memory_order_release); }
    void vectorPlay() { vecCommand_.store(3, std::memory_order_release); }
    void vectorClear() { vecCommand_.store(4, std::memory_order_release); }
    int vectorState() const { return vecStateOut_.load(std::memory_order_relaxed); }    // 0 idle, 1 armed, 2 recording, 3 playing
    float vectorX() const { return vecXOut_.load(std::memory_order_relaxed); }
    float vectorY() const { return vecYOut_.load(std::memory_order_relaxed); }
    float vectorProgress() const { return vecProgressOut_.load(std::memory_order_relaxed); }
    // Saved path (for presets and host sessions), main thread. A new path is staged and taken up by the next render.
    int vectorPath(float* xy, int maxPoints, double* lengthBeats) const;
    void setVectorPath(const float* xy, int points, double lengthBeats, bool play);
    // Master frequency: 0 Standard (A = 440 Hz), 1 A = 432 Hz, 2 Special 528 Hz (C = 528 Hz, so A = 444 Hz).
    void setTuning(int t);
    int tuning() const { return (int)(params_[globalIndex(G_Tuning)].load(std::memory_order_relaxed) + 0.5f); }
    float tuneRatio() const;

    // Modulation wires (any thread). A slot holds source, destination parameter address and amount (-1...1, a share
    // of the destination's full range). address < 0 empties the slot.
    void setWire(int slot, int source, int address, float amount);
    bool wire(int slot, int& source, int& address, float& amount) const;
    void clearWires() { for (int i = 0; i < kMaxWires; ++i) wireDst_[i].store(-1, std::memory_order_relaxed); }
    static bool isModulatable(uint32_t address);
    // Custom LFO shape from nodes (x, y, c) * count; see buildLfoTable. Main thread; taken up by the next render.
    void setLfoNodes(int lfo, const float* xyc, int count);
    float lfoValue(int lfo) const { return (lfo >= 0 && lfo < kNumLfos) ? lfoOut_[lfo].load(std::memory_order_relaxed) : 0.f; }

    // MIDI Learn: a controller number (0...119) maps to a parameter address (-1 removes). Applies to every channel.
    void setMidiMap(int cc, int address) { if (cc >= 0 && cc < 120) ccMap_[cc].store(address, std::memory_order_relaxed); }
    int midiMap(int cc) const { return (cc >= 0 && cc < 120) ? ccMap_[cc].load(std::memory_order_relaxed) : -1; }
    void clearMidiMap() { for (auto& m : ccMap_) m.store(-1, std::memory_order_relaxed); }
    // Last controller received: returns a counter that changes with every CC, and the CC number and value.
    uint32_t lastControlChange(int* cc, int* value) const {
        const uint32_t e = ccEvent_.load(std::memory_order_acquire);
        if (cc) *cc = (int)((e >> 8) & 0x7F);
        if (value) *value = (int)(e & 0x7F);
        return e >> 16;
    }

    // Singer clips (8 slots). Clip text: see clipToText in VVLyrics.hpp. setClipText compiles on the calling (main)
    // thread and hands the result to the audio thread; launch, stop and select are safe from any thread.
    void setClipText(int slot, const std::string& text);
    const std::string& clipText(int slot) const { static const std::string e; return (slot >= 0 && slot < kMaxClips) ? clipText_[slot] : e; }
    void launchClip(int slot) { if (slot >= 0 && slot < kMaxClips) clipCmd_.store(slot, std::memory_order_release); }
    void stopClips() { clipCmd_.store(-2, std::memory_order_release); }
    void selectClip(int slot) { if (slot >= 0 && slot < kMaxClips) { selClip_.store(slot, std::memory_order_relaxed); sylReset_.store(true); } }
    int selectedClip() const { return selClip_.load(std::memory_order_relaxed); }
    int clipPlaying() const { return clipPlayingOut_.load(std::memory_order_relaxed); }
    int clipQueued() const { return clipQueuedOut_.load(std::memory_order_relaxed); }
    float clipPosition() const { return clipPosOut_.load(std::memory_order_relaxed); }   // beats into the playing clip
    bool singerActive() const { return singerBusyOut_.load(std::memory_order_relaxed); }

    // Chord generator. Progression text: see progressionToText in VVChords.hpp. setChordText compiles on the calling
    // (main) thread; play and stop are safe from any thread. Chords start at the Clip Launch quantise.
    void setChordText(const std::string& text);
    const std::string& chordText() const { return chordText_; }
    void playChords() { chordCmd_.store(1, std::memory_order_release); }
    void stopChords() { chordCmd_.store(2, std::memory_order_release); }
    bool chordsPlaying() const { return chordPlayingOut_.load(std::memory_order_relaxed); }
    int currentChord() const { return chordIndexOut_.load(std::memory_order_relaxed); }
    float chordPosition() const { return chordPosOut_.load(std::memory_order_relaxed); }

    void setQuality(int q) { quality_.store(q < 0 ? 0 : (q > 3 ? 3 : q), std::memory_order_relaxed); }
    int quality() const { return quality_.load(std::memory_order_relaxed); }
    void setPolyphony(int v) { setParam(globalAddress(G_Polyphony), (float)v); }
    int polyphony() const {
        const int v = (int)(params_[globalIndex(G_Polyphony)].load(std::memory_order_relaxed) + 0.5f);
        return v < 1 ? 1 : (v > kMaxNotes ? kMaxNotes : v);
    }
    void setFace(float jaw, float pucker, float smile, float brow, float tilt, bool active);
    void setVowelSequence(const int* vowels, int count);   // 0 A, 1 E, 2 I, 3 O, 4 U

    // Metering for the interface: safe from the main thread.
    void getSpectrum(float* outDb, int bins);
    void eqResponse(const float* freqs, float* outDb, int n) const;
    float peakL() const { return peakL_.load(std::memory_order_relaxed); }
    float peakR() const { return peakR_.load(std::memory_order_relaxed); }
    float deEssReduction() const { return deEss_.reductionDb.load(std::memory_order_relaxed); }
    int activeVoices() const { return activeVoices_.load(std::memory_order_relaxed); }
    double sampleRate() const { return sr_; }
    static uint16_t scaleMaskFor(int scale) { return scaleMask(scale); }

private:
    struct Note {
        bool active = false, held = false, sustained = false, keyDown = false;
        int note = 60, channel = 0;
        uint64_t age = 0;
        float glide = 60, target = 60, seconds = 0, pan = 0;
        NoteCtx ctx;
        LayerVoice lv[kNumLayers];
    };
    struct LayerBus {
        StereoBiquad hp, lp, nasal1, nasal2;
        float cHp = -1, cLp = -1, cNasal = -1;
        float gainL = 0, gainR = 0;
        void reset() { hp.reset(); lp.reset(); nasal1.reset(); nasal2.reset(); }
    };

    float p(int index) const { return params_[index].load(std::memory_order_relaxed); }
    // The audio thread reads parameters through eff_: the stored value plus modulation, refreshed every control block.
    // Switches and menus are never modulated, so they read the stored value (always current, even for MIDI that
    // arrives before the next block).
    float pv(int index) const { return discrete_[index] ? p(index) : eff_[index]; }
    float lp_(int layer, int i) const { return pv(layerIndex(layer, i)); }
    float gp(int i) const { return pv(globalIndex(i)); }
    void applyModulation();
    void runLfos(float dt, double b1, float bps);
    void applyCC(int cc, int value);

    void keyOn(int ch, int note, float vel);    // applies Scale Lock and Latch, then arpeggiator or voices
    void keyOff(int ch, int note);
    void voiceOn(int ch, int note, float vel);
    void voiceOff(int ch, int note);
    void refillArp();
    void allNotesOff();
    void startNote(Note& n, int ch, int note, float vel, bool glideFromLast);
    void releaseNote(Note& n);
    void drainQueue();
    void renderBlock(float* L, float* R, int n, const float* inL, const float* inR);
    void applyLatchChange(bool latch);
    void singKeyOn(int note, float vel);
    void singKeyOff(int note);

    std::atomic<float> params_[kNumParams];
    float eff_[kNumParams];
    bool discrete_[kNumParams];
    Lfo lfo_[kNumLfos]; LfoSettings lfoSet_[kNumLfos];
    std::atomic<float> lfoOut_[kNumLfos];
    float pendTable_[kNumLfos][kLfoTable + 1];
    std::atomic<int> pendTableFlag_[kNumLfos];   // 0 free, 1 ready, 2 being copied
    std::atomic<int> wireSrc_[kMaxWires], wireDst_[kMaxWires];
    std::atomic<float> wireAmt_[kMaxWires];
    std::atomic<int> ccMap_[120];
    std::atomic<uint32_t> ccEvent_{0};
    uint32_t ccCount_ = 0;

    float lastVel_ = 0.8f, lastNote_ = 60, noteRandom_ = 0, vecSrcX_ = 0.5f, vecSrcY_ = 0.5f; int lastBendCh_ = 0;
    double sr_ = 48000;
    Note notes_[kMaxNotes];
    LayerBus bus_[kNumLayers];
    LayerCtl ctl_[kNumLayers];
    uint64_t ageCounter_ = 0;
    int panCounter_ = 0;
    float lastPitch_ = -1;
    float bend_[16], pressure_[16], timbre_[16];
    float modWheel_ = 0;
    bool sustain_ = false;
    int monoStack_[16]; int monoCount_ = 0;
    float vibPhase_ = 0;
    float master_ = 0;
    int seqPos_ = 0; float sinceNoteOn_ = 10;
    Rng rng_;

    MicModel mic_; PopTamer pop_; DeEsser deEss_; Equaliser eq_; Delay delay_; Reverb reverb_; Limiter limiter_;
    EnsembleChorus chorus_; SpectralFx spectral_; Granular granular_; Glitch glitch_; Haas haas_; InputAnalyser inputBank_;
    std::atomic<uint64_t> chain_{0};
    SpeakerModel speaker_;
    Arpeggiator arp_; ArpSettings arpSettings_; bool arpWas_ = false;
    VectorRecorder vec_;
    float pendXY_[2 * VectorRecorder::kMaxPoints]; int pendPoints_ = 0; double pendLen_ = 0; bool pendPlay_ = false;
    std::atomic<int> pendPath_{0};   // 0 free, 1 ready for the render thread, 2 being copied
    double beatPos_ = 0, lastHostBeat_ = std::numeric_limits<double>::quiet_NaN(); bool hostPlaying_ = false;
    std::atomic<double> hostBeat_{0}, beatOut_{0};
    std::atomic<bool> hostTempo_{false}, hostBeatValid_{false};
    std::atomic<int> vecCommand_{0}, vecCommandBars_{4}, vecStateOut_{0};
    std::atomic<float> vecXOut_{0.5f}, vecYOut_{0.5f}, vecProgressOut_{0};
    int keysDown_ = 0;
    // the Singer
    Singer singer_; ClipPlayer clipPlayer_;
    std::unique_ptr<CompiledClip> clips_[kMaxClips], stage_[kMaxClips];
    std::atomic<int> stageFlag_[kMaxClips];     // 0 free, 1 ready, 2 being written or swapped
    std::string clipText_[kMaxClips];
    std::atomic<int> clipCmd_{-1}, selClip_{0}, clipPlayingOut_{-1}, clipQueuedOut_{-1};
    std::atomic<float> clipPosOut_{0}; std::atomic<bool> sylReset_{false}, singerBusyOut_{false};
    // the chord generator
    ChordPlayer chordPlayer_; ChordFeel chordFeel_;
    std::unique_ptr<CompiledChords> chords_, chordStage_;
    std::atomic<int> chordStageFlag_{0}, chordCmd_{0}, chordIndexOut_{-1};
    std::atomic<bool> chordPlayingOut_{false}; std::atomic<float> chordPosOut_{0};
    std::string chordText_; bool chordPaused_ = false;
    int singStack_[16]; int singCount_ = 0, sylIndex_ = 0; SungSyllable lastKeySyl_; bool followPaused_ = false;
    int8_t keyMap_[16][128];   // per incoming key: -1 not playing, -2 blocked by Scale Lock, else the note it plays
    bool latchWas_ = false;

    std::atomic<float> tempo_{120};
    std::atomic<int> quality_{2};
    std::atomic<float> faceJaw_{0}, facePucker_{0}, faceSmile_{0}, faceBrow_{0}, faceTilt_{0};
    std::atomic<bool> faceActive_{false};
    std::atomic<int> seq_[kMaxSeq]; std::atomic<int> seqCount_{0};

    std::atomic<float> peakL_{0}, peakR_{0};
    std::atomic<int> activeVoices_{0};
    std::atomic<float> specRing_[kSpecRing];   // written by the audio thread, read by getSpectrum on the main thread
    std::atomic<uint32_t> specW_{0};

    // multi-producer / single-consumer MIDI queue
    std::atomic<uint32_t> qHead_{0}, qTail_{0};
    std::atomic_flag qLock_ = ATOMIC_FLAG_INIT;
    uint32_t queue_[kMidiQueue];
};

} // namespace vv
