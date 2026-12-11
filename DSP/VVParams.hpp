// Vektur Vocal - parameter table
// Dream Music Temple
#pragma once
#include <cstdint>
#include <string>
#include <vector>

namespace vv {

enum { kNumLayers = 4, kLayerStride = 100, kGlobalBase = 1000, kNumHarm = 4 };

// Per-layer parameters. Address = layer * 100 + index.
enum LayerParam {
    L_On = 0, L_Engine, L_Level, L_Pan, L_VowelX, L_VowelY, L_FormantShift, L_Breath, L_Tense,
    L_ShapeA, L_ShapeB, L_Throat, L_Nasal, L_Attack, L_Decay, L_Sustain, L_Release,
    L_TuneOn, L_TuneSpeed, L_Human, L_Octave, L_Semi, L_Fine,
    L_H1On, L_H1Semi, L_H1Fine, L_H1Level,   // up voice 1
    L_H2On, L_H2Semi, L_H2Fine, L_H2Level,   // up voice 2
    L_H3On, L_H3Semi, L_H3Fine, L_H3Level,   // down voice 1
    L_H4On, L_H4Semi, L_H4Fine, L_H4Level,   // down voice 2
    L_Spread, L_LowCut, L_HighCut, L_Drive, L_FaceFollow,
    L_BendOn, L_VocSource,
    L_ZoneLo, L_ZoneHi,                                   // key zone (keyboard split)
    L_VocBands, L_VocAttack, L_VocRelease, L_VocWidth, L_VocSib, L_VocShift, L_VocCarrier, L_VocFreeze, L_VocEmph,
    L_Count
};

enum EngineType { E_Formant = 0, E_Articulatory, E_FOF, E_Vocoder, E_Count };

// Global parameters. Address = 1000 + index.
enum GlobalParam {
    G_Master = 0, G_Key, G_Scale, G_Glide, G_VibRate, G_VibDepth, G_VibDelay, G_BendRange, G_Mono, G_VowelSeqOn,
    G_MicModel = 10, G_MicProx, G_MicDrive,
    G_EqOn = 20,
    G_Eq1Freq, G_Eq1Gain, G_Eq1Q, G_Eq2Freq, G_Eq2Gain, G_Eq2Q, G_Eq3Freq, G_Eq3Gain, G_Eq3Q,
    G_Eq4Freq, G_Eq4Gain, G_Eq4Q, G_Eq5Freq, G_Eq5Gain, G_Eq5Q, G_Eq6Freq, G_Eq6Gain, G_Eq6Q,
    G_DeEssOn = 40, G_DeEssFreq, G_DeEssThresh, G_DeEssRange,
    G_PopOn = 45, G_PopCutoff, G_PopSens,
    G_DlyOn = 50, G_DlyType, G_DlyTime, G_DlySync, G_DlyFeedback, G_DlyTone, G_DlyMix,
    G_RevOn = 60, G_RevType, G_RevPreDelay, G_RevDecay, G_RevSize, G_RevDamp, G_RevMix,
    G_LimiterOn = 70, G_Latch, G_InputLevel, G_ScaleLock,
    G_ChorusOn = 75, G_ChorusMode, G_ChorusMix,
    G_SpecOn = 80, G_SpecMode, G_SpecAmount, G_SpecFreeze, G_SpecMix,
    G_GranOn = 90, G_GranSize, G_GranDensity, G_GranPitch, G_GranSpray, G_GranReverse, G_GranMix,
    G_GlitchOn = 100, G_GlitchDiv, G_GlitchChance, G_GlitchCrush, G_GlitchMix,
    G_HaasOn = 110, G_HaasTime, G_Tempo,
    G_VecOn = 115, G_VecX, G_VecY, G_VecLen,
    G_SpkModel = 120, G_SpkDrive, G_SpkMix,
    G_ArpOn = 130, G_ArpMode, G_ArpRate, G_ArpOctaves, G_ArpOctMode, G_ArpGate, G_ArpSwing, G_ArpSteps,
    G_ArpProb, G_ArpRatchet, G_ArpRatchetProb, G_ArpAccent, G_ArpHumanize, G_ArpRepeat,
    G_ArpStep1 = 150,
    // six LFOs, 8 slots each: G_Lfo1Shape + lfo * kLfoStride + LfoParam
    G_Lfo1Shape = 170,
    // the Singer (typed lyrics, sung or spoken) and its clip player
    G_SingOn = 220, G_SingLevel, G_SingVoice, G_SingGlide, G_SingVibRate, G_SingVibDepth, G_SingVibDelay, G_SingChoir,
    G_SingFormant, G_SingBreath, G_SingRobot, G_SingArtic, G_SingPan, G_SingHuman, G_SingKeys, G_ClipQuant, G_ClipFollow,
    // chord generator, key zones, and settings that are saved with presets
    G_ChordHuman = 240, G_ChordDensity, G_ChordNatural, G_ChordLegato, G_ChordOctave, G_ChordBass, G_ChordBars, G_ChordRhythm,
    G_ZonesOn = 250, G_Tuning, G_Polyphony,
    G_Count = 260
};

// Processors in the reorderable studio chain (the limiter is always last).
// Ids are stable (saved in presets); the default order is kDefaultChain.
enum ChainModule { M_Mic = 0, M_Pop, M_DeEss, M_Eq, M_Chorus, M_Spectral, M_Granular, M_Glitch, M_Delay, M_Reverb, M_Haas, M_Speaker, M_Count };
static const int kDefaultChain[M_Count] = {M_Mic, M_Pop, M_DeEss, M_Eq, M_Speaker, M_Chorus, M_Spectral, M_Granular, M_Glitch, M_Delay, M_Reverb, M_Haas};

enum { kNumLfos = 6, kLfoStride = 8 };
enum LfoParam { LF_Shape = 0, LF_Rate, LF_Sync, LF_SyncRate, LF_Phase, LF_Hold, LF_Retrig, LF_Count };
enum LfoShape { LS_Sine = 0, LS_Triangle, LS_SawUp, LS_SawDown, LS_Square, LS_Pulse, LS_Noise, LS_SampleHold, LS_Custom, LS_Count };
inline int lfoParam(int lfo, int p) { return G_Lfo1Shape + lfo * kLfoStride + p; }

enum Unit { U_Generic = 0, U_Bool, U_Indexed, U_Hz, U_dB, U_Ms, U_Sec, U_Percent, U_Semis, U_Cents, U_Note };

struct ParamInfo {
    uint32_t address;
    std::string identifier;
    std::string name;
    float min, max, def;
    int unit;
    std::vector<std::string> labels;   // for U_Indexed
};

enum { kNumParams = kNumLayers * L_Count + G_Count };

inline int layerIndex(int layer, int p) { return layer * L_Count + p; }
inline int globalIndex(int g) { return kNumLayers * L_Count + g; }
inline uint32_t layerAddress(int layer, int p) { return (uint32_t)(layer * kLayerStride + p); }
inline uint32_t globalAddress(int g) { return (uint32_t)(kGlobalBase + g); }

// Returns storage index for an address, or -1 when the address is not a parameter.
inline int addressToIndex(uint32_t a) {
    if (a >= (uint32_t)kGlobalBase) {
        int g = (int)a - kGlobalBase;
        return (g >= 0 && g < G_Count) ? globalIndex(g) : -1;
    }
    int l = (int)a / kLayerStride, p = (int)a % kLayerStride;
    return (l < kNumLayers && p < L_Count) ? layerIndex(l, p) : -1;
}

const std::vector<ParamInfo>& paramTable();
// Default value per storage index (0 for unused slots).
const std::vector<float>& paramDefaults();

} // namespace vv
