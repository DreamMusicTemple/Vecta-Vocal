// Vektur Vocal - parameter table
// Dream Music Temple
#include "VVParams.hpp"

namespace vv {

static std::vector<ParamInfo> build() {
    std::vector<ParamInfo> t;
    auto add = [&](uint32_t a, std::string id, std::string name, float mn, float mx, float df, int unit,
                   std::vector<std::string> labels = {}) {
        t.push_back({a, std::move(id), std::move(name), mn, mx, df, unit, std::move(labels)});
    };
    const std::vector<std::string> engines = {"Formant", "Articulatory", "FOF Grain", "Vocoder"};

    for (int l = 0; l < kNumLayers; ++l) {
        const std::string p = "l" + std::to_string(l + 1) + "_";
        const std::string n = "L" + std::to_string(l + 1) + " ";
        auto A = [&](int i) { return layerAddress(l, i); };
        add(A(L_On), p + "on", n + "On", 0, 1, l == 0 ? 1.f : 0.f, U_Bool);
        add(A(L_Engine), p + "engine", n + "Engine", 0, 3, (float)l, U_Indexed, engines);
        add(A(L_Level), p + "level", n + "Level", 0, 1, 0.7f, U_Percent);
        add(A(L_Pan), p + "pan", n + "Pan", -1, 1, 0, U_Generic);
        add(A(L_VowelX), p + "vowel_x", n + "Vowel X", 0, 1, 0.5f, U_Percent);
        add(A(L_VowelY), p + "vowel_y", n + "Vowel Y", 0, 1, 0.9f, U_Percent);
        add(A(L_FormantShift), p + "formant_shift", n + "Formant Shift", -12, 12, 0, U_Semis);
        add(A(L_Breath), p + "breath", n + "Breath", 0, 1, 0.15f, U_Percent);
        add(A(L_Tense), p + "tense", n + "Tense", 0, 1, 0.55f, U_Percent);
        add(A(L_ShapeA), p + "shape_a", n + "Shape A", 0, 1, 0.5f, U_Percent);
        add(A(L_ShapeB), p + "shape_b", n + "Shape B", 0, 1, 0.3f, U_Percent);
        add(A(L_Throat), p + "throat", n + "Throat Size", 0.5f, 2.5f, 1.0f, U_Generic);
        add(A(L_Nasal), p + "nasal", n + "Nasal", 0, 1, 0, U_Percent);
        add(A(L_Attack), p + "attack", n + "Attack", 1, 4000, 40, U_Ms);
        add(A(L_Decay), p + "decay", n + "Decay", 1, 4000, 200, U_Ms);
        add(A(L_Sustain), p + "sustain", n + "Sustain", 0, 1, 0.85f, U_Percent);
        add(A(L_Release), p + "release", n + "Release", 1, 8000, 250, U_Ms);
        add(A(L_TuneOn), p + "tune_on", n + "Autotune", 0, 1, 0, U_Bool);
        add(A(L_TuneSpeed), p + "tune_speed", n + "Autotune Speed", 0, 400, 20, U_Ms);
        add(A(L_Human), p + "human", n + "Humanise", 0, 1, 0.25f, U_Percent);
        add(A(L_Octave), p + "octave", n + "Octave", -3, 3, 0, U_Generic);
        add(A(L_Semi), p + "semi", n + "Semitone", -12, 12, 0, U_Semis);
        add(A(L_Fine), p + "fine", n + "Fine", -100, 100, 0, U_Cents);
        static const char* hn[kNumHarm] = {"Up 1", "Up 2", "Down 1", "Down 2"};
        static const float hs[kNumHarm] = {12, 7, 12, 5};
        for (int h = 0; h < kNumHarm; ++h) {
            const std::string hp = p + "h" + std::to_string(h + 1) + "_";
            const std::string hname = n + hn[h] + " ";
            add(A(L_H1On + h * 4), hp + "on", hname + "On", 0, 1, 0, U_Bool);
            add(A(L_H1Semi + h * 4), hp + "semi", hname + "Interval", 0, 36, hs[h], U_Semis);
            add(A(L_H1Fine + h * 4), hp + "fine", hname + "Fine", -50, 50, 0, U_Cents);
            add(A(L_H1Level + h * 4), hp + "level", hname + "Level", 0, 1, 0.6f, U_Percent);
        }
        add(A(L_Spread), p + "spread", n + "Spread", 0, 1, 0.3f, U_Percent);
        add(A(L_LowCut), p + "low_cut", n + "Low Cut", 20, 2000, 20, U_Hz);
        add(A(L_HighCut), p + "high_cut", n + "High Cut", 500, 20000, 20000, U_Hz);
        add(A(L_Drive), p + "drive", n + "Drive", 0, 1, 0, U_Percent);
        add(A(L_FaceFollow), p + "face", n + "Follow Face", 0, 1, l < 2 ? 1.f : 0.f, U_Bool);
        add(A(L_BendOn), p + "bend_on", n + "Pitch Bend", 0, 1, 1, U_Bool);
        add(A(L_VocSource), p + "voc_source", n + "Vocoder Source", 0, 1, 0, U_Indexed, {"Vowel model", "Audio input"});
        add(A(L_ZoneLo), p + "zone_lo", n + "Key Zone Low", 0, 127, 0, U_Note);
        add(A(L_ZoneHi), p + "zone_hi", n + "Key Zone High", 0, 127, 127, U_Note);
        add(A(L_VocBands), p + "voc_bands", n + "Vocoder Bands", 0, 5, 0, U_Indexed, {"Shape A", "8", "12", "16", "20", "24"});
        add(A(L_VocAttack), p + "voc_attack", n + "Vocoder Attack", 0.5f, 200, 2, U_Ms);
        add(A(L_VocRelease), p + "voc_release", n + "Vocoder Release", 1, 1000, 2, U_Ms);
        add(A(L_VocWidth), p + "voc_width", n + "Vocoder Band Width", 0, 1, 0.55f, U_Percent);
        add(A(L_VocSib), p + "voc_sib", n + "Vocoder Sibilance", 0, 1, 0, U_Percent);
        add(A(L_VocShift), p + "voc_shift", n + "Vocoder Formant Shift", -12, 12, 0, U_Semis);
        add(A(L_VocCarrier), p + "voc_carrier", n + "Vocoder Carrier", 0, 4, 0, U_Indexed, {"Shape B", "Saw", "Pulse", "Supersaw", "Noise"});
        add(A(L_VocFreeze), p + "voc_freeze", n + "Vocoder Freeze", 0, 1, 0, U_Bool);
        add(A(L_VocEmph), p + "voc_emph", n + "Vocoder Emphasis", 0, 1, 0, U_Percent);
    }

    auto G = [&](int i) { return globalAddress(i); };
    add(G(G_Master), "master", "Master Volume", 0, 1, 0.75f, U_Percent);
    add(G(G_Key), "key", "Key", 0, 11, 2, U_Indexed, {"C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"});
    add(G(G_Scale), "scale", "Scale", 0, 45, 2, U_Indexed,
        {"Chromatic", "Major (Ionian)", "Natural Minor (Aeolian)", "Major Pentatonic", "Minor Pentatonic", "Dorian", "Harmonic Minor", "Melodic Minor", "Phrygian", "Lydian", "Mixolydian", "Locrian", "Blues", "Major Blues", "Harmonic Major", "Lydian Dominant", "Altered (Super Locrian)", "Phrygian Dominant", "Double Harmonic", "Hungarian Minor", "Hungarian Major", "Neapolitan Major", "Neapolitan Minor", "Persian", "Enigmatic", "Romanian Minor", "Whole Tone", "Diminished (Whole-Half)", "Diminished (Half-Whole)", "Augmented", "Prometheus", "Bebop Dominant", "Bebop Major", "Spanish 8-Tone", "Hirajoshi", "In Sen", "Iwato", "Kumoi", "Yo", "Ryukyu", "Pelog", "Egyptian", "Chinese", "Major Triad", "Minor Triad", "Fifths Only"});
    add(G(G_Glide), "glide", "Glide", 0, 2000, 0, U_Ms);
    add(G(G_VibRate), "vib_rate", "Vibrato Rate", 0.1f, 12, 5.5f, U_Hz);
    add(G(G_VibDepth), "vib_depth", "Vibrato Depth", 0, 100, 12, U_Cents);
    add(G(G_VibDelay), "vib_delay", "Vibrato Delay", 0, 2000, 250, U_Ms);
    add(G(G_BendRange), "bend_range", "Bend Range", 0, 48, 2, U_Semis);
    add(G(G_Mono), "mono", "Mono Legato", 0, 1, 0, U_Bool);
    add(G(G_VowelSeqOn), "vowel_seq_on", "Vowel Sequence", 0, 1, 0, U_Bool);

    add(G(G_MicModel), "mic_model", "Microphone", 0, 13, 0, U_Indexed,
        {"Off", "Tube Condenser", "Ribbon", "Broadcast Dynamic", "FET Condenser", "Old Telephone", "Classic Dynamic",
         "Small Condenser", "Vintage Crystal", "Walkie-Talkie", "Contact Piezo", "Tin Can", "Lavalier", "Bullet"});
    add(G(G_MicProx), "mic_prox", "Mic Proximity", 0, 1, 0.3f, U_Percent);
    add(G(G_MicDrive), "mic_drive", "Mic Drive", 0, 1, 0.15f, U_Percent);

    add(G(G_EqOn), "eq_on", "EQ", 0, 1, 1, U_Bool);
    static const float ef[6] = {80, 250, 1200, 2400, 5800, 12000};
    static const char* en[6] = {"Low Cut", "Bell 2", "Bell 3", "Bell 4", "Bell 5", "High Shelf"};
    for (int b = 0; b < 6; ++b) {
        const std::string id = "eq" + std::to_string(b + 1) + "_";
        const std::string nm = std::string("EQ ") + en[b] + " ";
        add(G(G_Eq1Freq + b * 3), id + "freq", nm + "Freq", 20, 20000, ef[b], U_Hz);
        add(G(G_Eq1Gain + b * 3), id + "gain", nm + "Gain", -18, 18, 0, U_dB);
        add(G(G_Eq1Q + b * 3), id + "q", nm + "Q", 0.3f, 8, b == 0 || b == 5 ? 0.7f : 1.0f, U_Generic);
    }

    add(G(G_DeEssOn), "deess_on", "De-esser", 0, 1, 1, U_Bool);
    add(G(G_DeEssFreq), "deess_freq", "De-esser Freq", 2000, 12000, 6500, U_Hz);
    add(G(G_DeEssThresh), "deess_thresh", "De-esser Threshold", -60, 0, -28, U_dB);
    add(G(G_DeEssRange), "deess_range", "De-esser Range", 0, 24, 9, U_dB);

    add(G(G_PopOn), "pop_on", "Pop Tamer", 0, 1, 1, U_Bool);
    add(G(G_PopCutoff), "pop_cutoff", "Pop Tamer Cutoff", 40, 300, 110, U_Hz);
    add(G(G_PopSens), "pop_sens", "Pop Tamer Sensitivity", 0, 1, 0.5f, U_Percent);

    add(G(G_DlyOn), "delay_on", "Delay", 0, 1, 0, U_Bool);
    add(G(G_DlyType), "delay_type", "Delay Type", 0, 3, 0, U_Indexed, {"Tape", "Ping-pong", "Bucket", "Formant"});
    add(G(G_DlyTime), "delay_time", "Delay Time", 10, 2000, 375, U_Ms);
    add(G(G_DlySync), "delay_sync", "Delay Sync", 0, 6, 0, U_Indexed,
        {"Free", "1/2", "1/4", "1/8 dotted", "1/8", "1/8 triplet", "1/16"});
    add(G(G_DlyFeedback), "delay_feedback", "Delay Feedback", 0, 0.95f, 0.35f, U_Percent);
    add(G(G_DlyTone), "delay_tone", "Delay Tone", 400, 16000, 4200, U_Hz);
    add(G(G_DlyMix), "delay_mix", "Delay Mix", 0, 1, 0.2f, U_Percent);

    add(G(G_RevOn), "reverb_on", "Reverb", 0, 1, 1, U_Bool);
    add(G(G_RevType), "reverb_type", "Reverb Type", 0, 5, 2, U_Indexed,
        {"Plate", "Chamber", "Hall", "Spring", "Shimmer", "Cathedral"});
    add(G(G_RevPreDelay), "reverb_predelay", "Reverb Pre-delay", 0, 200, 20, U_Ms);
    add(G(G_RevDecay), "reverb_decay", "Reverb Decay", 0.2f, 20, 2.8f, U_Sec);
    add(G(G_RevSize), "reverb_size", "Reverb Size", 0, 1, 0.6f, U_Percent);
    add(G(G_RevDamp), "reverb_damp", "Reverb Damping", 0, 1, 0.4f, U_Percent);
    add(G(G_RevMix), "reverb_mix", "Reverb Mix", 0, 1, 0.22f, U_Percent);

    add(G(G_LimiterOn), "limiter_on", "Limiter", 0, 1, 1, U_Bool);
    add(G(G_Latch), "latch", "Keyboard Latch", 0, 1, 0, U_Bool);
    add(G(G_ScaleLock), "scale_lock", "Scale Lock", 0, 2, 0, U_Indexed, {"Off", "Block", "Snap"});
    add(G(G_InputLevel), "input_level", "Audio Input Level", 0, 1, 0.8f, U_Percent);

    add(G(G_ChorusOn), "chorus_on", "Chorus", 0, 1, 0, U_Bool);
    add(G(G_ChorusMode), "chorus_mode", "Chorus Mode", 0, 2, 0, U_Indexed, {"I", "II", "I + II"});
    add(G(G_ChorusMix), "chorus_mix", "Chorus Mix", 0, 1, 0.5f, U_Percent);

    add(G(G_SpecOn), "spectral_on", "Spectral", 0, 1, 0, U_Bool);
    add(G(G_SpecMode), "spectral_mode", "Spectral Mode", 0, 4, 0, U_Indexed, {"Blur", "Shift", "Robot", "Whisper", "Gate"});
    add(G(G_SpecAmount), "spectral_amount", "Spectral Amount", 0, 1, 0.5f, U_Percent);
    add(G(G_SpecFreeze), "spectral_freeze", "Spectral Freeze", 0, 1, 0, U_Bool);
    add(G(G_SpecMix), "spectral_mix", "Spectral Mix", 0, 1, 0.5f, U_Percent);

    add(G(G_GranOn), "granular_on", "Granular", 0, 1, 0, U_Bool);
    add(G(G_GranSize), "granular_size", "Grain Size", 10, 500, 90, U_Ms);
    add(G(G_GranDensity), "granular_density", "Grain Density", 1, 100, 20, U_Hz);
    add(G(G_GranPitch), "granular_pitch", "Grain Pitch", -24, 24, 0, U_Semis);
    add(G(G_GranSpray), "granular_spray", "Grain Spray", 0, 1, 0.3f, U_Percent);
    add(G(G_GranReverse), "granular_reverse", "Grain Reverse", 0, 1, 0, U_Percent);
    add(G(G_GranMix), "granular_mix", "Granular Mix", 0, 1, 0.4f, U_Percent);

    add(G(G_GlitchOn), "glitch_on", "Glitch", 0, 1, 0, U_Bool);
    add(G(G_GlitchDiv), "glitch_div", "Glitch Division", 0, 3, 2, U_Indexed, {"1/4", "1/8", "1/16", "1/32"});
    add(G(G_GlitchChance), "glitch_chance", "Glitch Chance", 0, 1, 0.3f, U_Percent);
    add(G(G_GlitchCrush), "glitch_crush", "Glitch Crush", 0, 1, 0, U_Percent);
    add(G(G_GlitchMix), "glitch_mix", "Glitch Mix", 0, 1, 1, U_Percent);

    add(G(G_HaasOn), "haas_on", "Haas", 0, 1, 0, U_Bool);
    add(G(G_HaasTime), "haas_time", "Haas Delay", 0, 40, 12, U_Ms);
    add(G(G_Tempo), "tempo", "Tempo", 40, 300, 120, U_Generic);

    add(G(G_VecOn), "vec_on", "Vectors", 0, 1, 0, U_Bool);
    add(G(G_VecX), "vec_x", "Vector X", 0, 1, 0.5f, U_Percent);
    add(G(G_VecY), "vec_y", "Vector Y", 0, 1, 0.5f, U_Percent);
    add(G(G_VecLen), "vec_len", "Vector Record Length", 0, 3, 1, U_Indexed, {"1 bar", "4 bars", "8 bars", "16 bars"});

    add(G(G_SpkModel), "spk_model", "Speaker", 0, 14, 0, U_Indexed,
        {"Off", "Studio Monitor", "Guitar Cab", "Hi-Fi", "Tube Radio", "Old TV", "Pocket Radio", "Laptop Speaker",
         "Megaphone", "Smartphone", "PA Horn", "Bass Cabinet", "Jukebox", "Intercom", "Rotary"});
    add(G(G_SpkDrive), "spk_drive", "Speaker Drive", 0, 1, 0.2f, U_Percent);
    add(G(G_SpkMix), "spk_mix", "Speaker Mix", 0, 1, 1, U_Percent);

    add(G(G_ArpOn), "arp_on", "Arpeggiator", 0, 1, 0, U_Bool);
    add(G(G_ArpMode), "arp_mode", "Arp Mode", 0, 12, 0, U_Indexed,
        {"Up", "Down", "Up-Down", "Down-Up", "Up-Down Repeat", "As Played", "Random", "Random Walk", "Converge", "Diverge",
         "Thumb", "Pinky", "Chord"});
    add(G(G_ArpRate), "arp_rate", "Arp Rate", 0, 10, 7, U_Indexed,
        {"1/1", "1/2", "1/4", "1/4 T", "1/8", "1/8 D", "1/8 T", "1/16", "1/16 D", "1/16 T", "1/32"});
    add(G(G_ArpOctaves), "arp_octaves", "Arp Octaves", 1, 4, 1, U_Generic);
    add(G(G_ArpOctMode), "arp_oct_mode", "Arp Octave Direction", 0, 3, 0, U_Indexed, {"Up", "Down", "Up-Down", "Random"});
    add(G(G_ArpGate), "arp_gate", "Arp Gate", 0.05f, 2, 0.6f, U_Percent);
    add(G(G_ArpSwing), "arp_swing", "Arp Swing", 0, 0.75f, 0, U_Percent);
    add(G(G_ArpSteps), "arp_steps", "Arp Pattern Length", 1, 16, 16, U_Generic);
    add(G(G_ArpProb), "arp_prob", "Arp Probability", 0, 1, 1, U_Percent);
    add(G(G_ArpRatchet), "arp_ratchet", "Arp Ratchet", 1, 4, 2, U_Generic);
    add(G(G_ArpRatchetProb), "arp_ratchet_prob", "Arp Ratchet Chance", 0, 1, 0, U_Percent);
    add(G(G_ArpAccent), "arp_accent", "Arp Accent", 0, 1, 0.5f, U_Percent);
    add(G(G_ArpHumanize), "arp_humanize", "Arp Humanise", 0, 1, 0, U_Percent);
    add(G(G_ArpRepeat), "arp_repeat", "Arp Note Repeat", 1, 4, 1, U_Generic);
    for (int s = 0; s < 16; ++s)
        add(G(G_ArpStep1 + s), "arp_step" + std::to_string(s + 1), "Arp Step " + std::to_string(s + 1), 0, 2, 1, U_Indexed,
            {"Rest", "On", "Accent"});
    static const float lfoHz[kNumLfos] = {0.25f, 0.5f, 2.0f, 6.0f, 1.0f, 3.0f};
    for (int l = 0; l < kNumLfos; ++l) {
        const std::string id = "lfo" + std::to_string(l + 1) + "_", nm = "LFO " + std::to_string(l + 1) + " ";
        add(G(lfoParam(l, LF_Shape)), id + "shape", nm + "Shape", 0, LS_Count - 1, 0, U_Indexed,
            {"Sine", "Triangle", "Saw Up", "Saw Down", "Square", "Pulse", "Noise", "Sample & Hold", "Custom"});
        add(G(lfoParam(l, LF_Rate)), id + "rate", nm + "Rate", 0.01f, 40.f, lfoHz[l], U_Hz);
        add(G(lfoParam(l, LF_Sync)), id + "sync", nm + "Tempo Sync", 0, 1, 0, U_Bool);
        add(G(lfoParam(l, LF_SyncRate)), id + "sync_rate", nm + "Sync Rate", 0, 19, 10, U_Indexed,
            {"32/1", "16/1", "8/1", "4/1", "2/1", "1/1", "1/2 D", "1/2", "1/2 T", "1/4 D", "1/4", "1/4 T",
             "1/8 D", "1/8", "1/8 T", "1/16 D", "1/16", "1/16 T", "1/32", "1/32 T"});
        add(G(lfoParam(l, LF_Phase)), id + "phase", nm + "Phase", 0, 1, 0, U_Percent);
        add(G(lfoParam(l, LF_Hold)), id + "hold", nm + "Hold (one cycle)", 0, 1, 0, U_Bool);
        add(G(lfoParam(l, LF_Retrig)), id + "retrig", nm + "Retrig", 0, 1, 0, U_Bool);
    }
    add(G(G_SingOn), "sing_on", "Singer", 0, 1, 1, U_Bool);
    add(G(G_SingLevel), "sing_level", "Singer Level", 0, 1, 0.8f, U_Percent);
    add(G(G_SingVoice), "sing_voice", "Singer Voice", 0, 11, 0, U_Indexed,
        {"Aria (female, soft)", "Nova (female, bright)", "Mira (female, breathy)", "Theo (male, warm)", "Orin (male, deep)",
         "Kai (male, tenor)", "Pip (child)", "Unit-7 (robot, male)", "Unit-9 (robot, female)", "Centurion (metal robot)",
         "Vox Box (vocoder)", "Whisper"});
    add(G(G_SingGlide), "sing_glide", "Singer Glide Time", 5, 1000, 120, U_Ms);
    add(G(G_SingVibRate), "sing_vib_rate", "Singer Vibrato Rate", 1, 10, 5.5f, U_Hz);
    add(G(G_SingVibDepth), "sing_vib_depth", "Singer Vibrato Depth", 0, 200, 40, U_Cents);
    add(G(G_SingVibDelay), "sing_vib_delay", "Singer Vibrato Delay", 0, 1500, 250, U_Ms);
    add(G(G_SingChoir), "sing_choir", "Singer Choir", 0, 1, 0, U_Percent);
    add(G(G_SingFormant), "sing_formant", "Singer Formant", -6, 6, 0, U_Semis);
    add(G(G_SingBreath), "sing_breath", "Singer Breath", 0, 1, 0, U_Percent);
    add(G(G_SingRobot), "sing_robot", "Singer Robot", 0, 1, 0, U_Percent);
    add(G(G_SingArtic), "sing_artic", "Singer Consonant Length", 0.5f, 2, 1, U_Generic);
    add(G(G_SingPan), "sing_pan", "Singer Pan", -1, 1, 0, U_Generic);
    add(G(G_SingHuman), "sing_human", "Singer Humanise", 0, 1, 0.5f, U_Percent);
    add(G(G_SingKeys), "sing_keys", "Keys Sing Lyrics", 0, 2, 0, U_Indexed, {"Off", "Singer only", "Singer + layers"});
    add(G(G_ClipQuant), "clip_quant", "Clip Launch", 0, 2, 2, U_Indexed, {"Immediately", "Next beat", "Next bar"});
    add(G(G_ClipFollow), "clip_follow", "Clips Follow Host", 0, 1, 1, U_Bool);
    add(G(G_ChordHuman), "chord_human", "Chord Humanise", 0, 1, 0.2f, U_Percent);
    add(G(G_ChordDensity), "chord_density", "Chord Density", 0, 1, 0.25f, U_Percent);
    add(G(G_ChordNatural), "chord_natural", "Chord Naturalise", 0, 1, 0.3f, U_Percent);
    add(G(G_ChordLegato), "chord_legato", "Chord Legato", 0, 1, 0.3f, U_Percent);
    add(G(G_ChordOctave), "chord_octave", "Chord Octave", -2, 2, 0, U_Generic);
    add(G(G_ChordBass), "chord_bass", "Chord Bass Note", 0, 1, 1, U_Bool);
    add(G(G_ChordBars), "chord_bars", "Chord Length", 0, 5, 1, U_Indexed, {"4 bars", "8 bars", "16 bars", "32 bars", "64 bars", "128 bars"});
    add(G(G_ChordRhythm), "chord_rhythm", "Chord Rhythm", 0, 3, 1, U_Indexed, {"1 per 2 bars", "1 per bar", "2 per bar", "Mixed"});
    add(G(G_ZonesOn), "zones_on", "Key Zones", 0, 1, 0, U_Bool);
    add(G(G_Tuning), "tuning", "Master Frequency", 0, 2, 0, U_Indexed, {"Standard 440 Hz", "432 Hz", "Special 528 Hz"});
    add(G(G_Polyphony), "polyphony", "Polyphony", 1, 16, 8, U_Generic);
    return t;
}

const std::vector<ParamInfo>& paramTable() {
    static const std::vector<ParamInfo> t = build();
    return t;
}

const std::vector<float>& paramDefaults() {
    static const std::vector<float> d = [] {
        std::vector<float> v(kNumParams, 0.f);
        for (const auto& p : paramTable()) {
            int i = addressToIndex(p.address);
            if (i >= 0) v[(size_t)i] = p.def;
        }
        return v;
    }();
    return d;
}

} // namespace vv
