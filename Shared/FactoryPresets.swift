// Vektur Vocal - DMT CYMATICS factory bank
// Dream Music Temple
import Foundation

/// The factory bank. Each preset lists only the values that differ from the defaults.
public enum FactoryPresets {
    public static let all: [VVPreset] = build()

    private static func make(_ number: Int, _ name: String, _ notes: String, sequence: String = "A E I O U",
                             chain: String? = nil, vector: VectorPath? = nil, wires: String? = nil, shapes: String? = nil,
                             clips: String? = nil, chords: String? = nil, _ values: [String: Float]) -> VVPreset {
        VVPreset(id: String(format: "dmt-cymatics-%02d", number), name: name, notes: notes,
                 bank: PresetBank.factory, artist: PresetBank.factory, values: values,
                 vowelSequence: sequence, chainOrder: chain, vectorPath: vector,
                 modWires: wires, lfoShapes: shapes, clips: clips, chords: chords, modified: Date(timeIntervalSince1970: 1_760_000_000))
    }

    private static func build() -> [VVPreset] {
        [
            make(1, "Init Voice", "A single formant voice on Ah. Start here.", [:]),

            make(2, "Glass Choir", "Formant layer with an octave and a fifth above, doubled by FOF grains. Slow attack, long hall.", [
                "l1_attack": 320, "l1_release": 900, "l1_h1_on": 1, "l1_h2_on": 1, "l1_h1_level": 0.5, "l1_h2_level": 0.4,
                "l1_breath": 0.25, "l1_spread": 0.8, "l1_vowel_x": 0.45, "l1_vowel_y": 0.85,
                "l3_on": 1, "l3_level": 0.45, "l3_octave": 1, "l3_attack": 500, "l3_release": 1200, "l3_shape_a": 0.6,
                "l3_spread": 1, "l3_vowel_x": 0.1, "l3_vowel_y": 0.3,
                "reverb_type": 2, "reverb_decay": 5.5, "reverb_mix": 0.38, "reverb_size": 0.8, "vib_depth": 8,
            ]),

            make(3, "Silent Soprano", "Articulatory voice an octave up, made for face control: open your mouth to open the vowel.", [
                "l1_engine": 1, "l1_octave": 1, "l1_throat": 0.85, "l1_tense": 0.6, "l1_breath": 0.12,
                "l1_attack": 90, "l1_release": 400, "l1_face": 1, "vib_depth": 22, "vib_rate": 5.8, "vib_delay": 350,
                "mic_model": 1, "reverb_type": 1, "reverb_mix": 0.26, "glide": 60, "mono": 1,
            ]),

            make(4, "Deep Monk", "Low chant with a large throat and an octave below. Cathedral reverb.", [
                "l1_octave": -1, "l1_throat": 1.6, "l1_vowel_x": 0.88, "l1_vowel_y": 0.55, "l1_tense": 0.4,
                "l1_h3_on": 1, "l1_h3_level": 0.7, "l1_attack": 180, "l1_release": 1400, "l1_shape_a": 0.65,
                "reverb_type": 5, "reverb_decay": 7, "reverb_mix": 0.4, "reverb_damp": 0.55, "vib_depth": 6,
                "mic_model": 2, "mic_prox": 0.6,
            ]),

            make(5, "Robot Hymn", "Sixteen band vocoder with instant autotune and ping-pong echoes.", [
                "l1_on": 0, "l4_on": 1, "l4_level": 0.8, "l4_shape_a": 0.55, "l4_shape_b": 0.4, "l4_tune_on": 1, "l4_tune_speed": 0,
                "l4_human": 0, "l4_h1_on": 1, "l4_h1_semi": 7, "l4_h1_level": 0.5, "l4_attack": 8, "l4_release": 160,
                "vib_depth": 0, "delay_on": 1, "delay_type": 1, "delay_time": 330, "delay_mix": 0.28,
                "reverb_type": 0, "reverb_mix": 0.16, "scale": 2, "key": 2,
            ]),

            make(6, "Hard Tune Lead", "Mono legato lead. Glides are snapped to the scale in steps by instant autotune.", [
                "l1_tune_on": 1, "l1_tune_speed": 0, "l1_human": 0.5, "l1_tense": 0.75, "l1_shape_b": 0.6,
                "l1_attack": 12, "l1_release": 180, "mono": 1, "glide": 140, "scale": 4, "key": 9,
                "mic_model": 1, "mic_drive": 0.35, "delay_on": 1, "delay_type": 0, "delay_time": 375, "delay_mix": 0.22,
                "reverb_type": 0, "reverb_mix": 0.18, "vib_depth": 18,
            ]),

            make(7, "Giant's Throat", "Two octaves down through a tract more than twice human length.", [
                "l1_engine": 1, "l1_octave": -2, "l1_throat": 2.3, "l1_tense": 0.35, "l1_breath": 0.3, "l1_drive": 0.3,
                "l1_attack": 140, "l1_release": 900, "l1_vowel_x": 0.9, "l1_vowel_y": 0.4,
                "reverb_type": 5, "reverb_mix": 0.3, "reverb_decay": 5, "vib_depth": 4, "mic_model": 2, "mic_prox": 0.8,
            ]),

            make(8, "Child Choir", "Small throats and raised formants, with an octave doubling spread wide.", [
                "l1_throat": 0.7, "l1_formant_shift": 2, "l1_octave": 1, "l1_h1_on": 1, "l1_h1_level": 0.35, "l1_h3_on": 1,
                "l1_h3_semi": 12, "l1_h3_level": 0.5, "l1_h3_fine": 8, "l1_spread": 1, "l1_attack": 120, "l1_release": 700,
                "l1_vowel_x": 0.12, "l1_vowel_y": 0.55, "l1_human": 0.6, "reverb_type": 2, "reverb_mix": 0.34, "reverb_decay": 4,
            ]),

            make(9, "Whisper Pad", "Mostly breath. A slow pad that sits behind a lead.", [
                "l1_breath": 0.95, "l1_tense": 0.2, "l1_attack": 900, "l1_release": 2400, "l1_level": 0.85,
                "l1_h1_on": 1, "l1_h1_level": 0.4, "l1_spread": 1, "l1_high_cut": 9000,
                "reverb_type": 4, "reverb_mix": 0.45, "reverb_decay": 8, "deess_range": 14, "vib_depth": 5,
            ]),

            make(10, "Cymatic Shimmer", "FOF grains with twelfth and octave voices into the shimmer reverb.", [
                "l1_on": 0, "l3_on": 1, "l3_level": 0.75, "l3_h1_on": 1, "l3_h1_semi": 12, "l3_h1_level": 0.5,
                "l3_h2_on": 1, "l3_h2_semi": 19, "l3_h2_level": 0.3, "l3_shape_a": 0.35, "l3_shape_b": 0.55,
                "l3_attack": 60, "l3_release": 1600, "l3_spread": 0.9, "l3_vowel_x": 0.3, "l3_vowel_y": 0.7,
                "reverb_type": 4, "reverb_mix": 0.5, "reverb_decay": 9, "reverb_size": 0.9, "delay_on": 1, "delay_type": 3,
                "delay_time": 520, "delay_mix": 0.18,
            ]),

            make(11, "Vowel Stepper", "Each new note sings the next vowel in the sequence. Edit the sequence on the Voice page.",
                 sequence: "A E I O U I E", [
                "vowel_seq_on": 1, "l1_attack": 6, "l1_decay": 260, "l1_sustain": 0.5, "l1_release": 220, "l1_tense": 0.7,
                "l2_on": 1, "l2_level": 0.45, "l2_octave": -1, "l2_attack": 6, "l2_release": 220,
                "delay_on": 1, "delay_sync": 3, "delay_mix": 0.2, "reverb_mix": 0.15, "vib_depth": 4,
            ]),

            make(12, "Telephone Ghost", "Carbon microphone, narrow band, with echoes that pass through a moving vowel.", [
                "mic_model": 5, "mic_drive": 0.5, "l1_breath": 0.4, "l1_vowel_x": 0.12, "l1_vowel_y": 0.55, "l1_human": 0.8,
                "l1_attack": 30, "l1_release": 500, "delay_on": 1, "delay_type": 3, "delay_time": 440, "delay_feedback": 0.55,
                "delay_mix": 0.35, "reverb_type": 3, "reverb_mix": 0.3,
            ]),

            make(13, "Ribbon Baritone", "A close, dark male voice. Ribbon microphone with heavy proximity.", [
                "l1_engine": 1, "l1_octave": -1, "l1_throat": 1.15, "l1_tense": 0.5, "l1_breath": 0.1, "l1_attack": 50,
                "l1_release": 350, "l1_vowel_x": 0.5, "l1_vowel_y": 0.95, "mic_model": 2, "mic_prox": 0.75, "mic_drive": 0.25,
                "reverb_type": 1, "reverb_mix": 0.2, "vib_depth": 16, "vib_delay": 400,
            ]),

            make(14, "Alien Larynx", "A very short tract with exaggerated tongue shapes, nasal and driven.", [
                "l1_engine": 1, "l1_throat": 0.55, "l1_shape_a": 1, "l1_shape_b": 0.7, "l1_nasal": 0.6, "l1_drive": 0.45,
                "l1_tense": 0.85, "l1_attack": 10, "l1_release": 240, "l1_h2_on": 1, "l1_h2_semi": 6, "l1_h2_level": 0.4,
                "vib_rate": 9, "vib_depth": 30, "vib_delay": 0, "delay_on": 1, "delay_type": 2, "delay_time": 180,
                "delay_feedback": 0.5, "delay_mix": 0.25, "reverb_type": 3, "reverb_mix": 0.2,
            ]),

            make(15, "Four Engine Fifths", "All four engines stacked: unison, fifth, octave and an octave below.", [
                "l1_level": 0.6, "l2_on": 1, "l2_level": 0.5, "l2_semi": 7, "l2_pan": -0.5,
                "l3_on": 1, "l3_level": 0.45, "l3_octave": 1, "l3_pan": 0.5, "l4_on": 1, "l4_level": 0.5, "l4_octave": -1,
                "l1_attack": 80, "l2_attack": 120, "l3_attack": 160, "l4_attack": 60, "l1_release": 600, "l2_release": 600,
                "l3_release": 800, "l4_release": 500, "reverb_type": 2, "reverb_mix": 0.3, "reverb_decay": 4.5,
            ]),

            make(16, "Bucket Vox Bass", "Mono vocoder bass with a dark bucket-brigade echo.", [
                "l1_on": 0, "l4_on": 1, "l4_octave": -2, "l4_level": 0.9, "l4_shape_a": 0.3, "l4_shape_b": 0.25, "l4_tense": 0.8,
                "l4_attack": 4, "l4_decay": 300, "l4_sustain": 0.6, "l4_release": 120, "l4_vowel_x": 0.88, "l4_vowel_y": 0.55,
                "l4_drive": 0.3, "mono": 1, "glide": 50, "vib_depth": 0, "delay_on": 1, "delay_type": 2, "delay_sync": 4,
                "delay_mix": 0.18, "reverb_mix": 0.08, "mic_model": 3,
            ]),

            make(17, "Ensemble Choir", "Formant and FOF layers through the ensemble chorus in mode I + II, then a long hall.", [
                "l1_attack": 260, "l1_release": 1100, "l1_h1_on": 1, "l1_h1_level": 0.45, "l1_spread": 0.9,
                "l3_on": 1, "l3_level": 0.5, "l3_attack": 380, "l3_release": 1300, "l3_vowel_x": 0.88, "l3_vowel_y": 0.55,
                "chorus_on": 1, "chorus_mode": 2, "chorus_mix": 0.8, "reverb_decay": 5, "reverb_mix": 0.32, "vib_depth": 6,
            ]),

            make(18, "Grain Halo", "Granular cloud an octave up with spectral blur, placed before the reverb so the grains are smeared together.",
                 chain: "0,1,2,3,6,5,4,7,8,9,10", [
                "l1_engine": 2, "l1_attack": 120, "l1_release": 1500, "l1_vowel_x": 0.3, "l1_vowel_y": 0.7,
                "granular_on": 1, "granular_size": 180, "granular_density": 35, "granular_pitch": 12, "granular_spray": 0.6,
                "granular_reverse": 0.3, "granular_mix": 0.55, "spectral_on": 1, "spectral_mode": 0, "spectral_amount": 0.7,
                "spectral_mix": 0.45, "reverb_type": 4, "reverb_mix": 0.4, "reverb_decay": 7,
            ]),

            make(19, "Glitch Oracle", "Robot spectral voice into tempo-synced glitches. The glitch sits after the delay so the echoes get cut up too.",
                 chain: "0,1,2,3,4,5,6,8,7,9,10", [
                "l1_tense": 0.8, "l1_attack": 5, "l1_release": 200, "spectral_on": 1, "spectral_mode": 2, "spectral_amount": 0.8,
                "spectral_mix": 0.7, "delay_on": 1, "delay_sync": 4, "delay_feedback": 0.45, "delay_mix": 0.3,
                "glitch_on": 1, "glitch_div": 2, "glitch_chance": 0.45, "glitch_crush": 0.35, "glitch_mix": 1,
                "reverb_type": 0, "reverb_mix": 0.15,
            ]),

            make(20, "Live Vocoder", "For the Vektur Vocal FX plug-in or Live input: layer 1 vocodes whatever you send in. Play chords to set the notes.", [
                "l1_engine": 3, "l1_voc_source": 1, "l1_shape_a": 1, "l1_shape_b": 0.55, "l1_attack": 5, "l1_release": 150,
                "l1_level": 0.9, "input_level": 0.15, "chorus_on": 1, "chorus_mode": 0, "chorus_mix": 0.6,
                "reverb_mix": 0.18, "vib_depth": 0, "haas_on": 1, "haas_time": 9,
            ]),

            make(21, "Pentatonic Lock", "Scale Lock blocks every key outside A minor pentatonic, so any key you hit fits. Haas widening on the output.", [
                "key": 9, "scale": 4, "scale_lock": 1, "l1_tune_on": 1, "l1_tune_speed": 30, "l1_h2_on": 1, "l1_h2_level": 0.45,
                "l1_attack": 30, "l1_release": 400, "haas_on": 1, "haas_time": 14, "delay_on": 1, "delay_sync": 3, "delay_mix": 0.2,
            ]),

            make(22, "Arp Cathedral", "Hold a chord: the arpeggiator climbs up and down two octaves in sixteenths, with accents on the off-beats and a little swing. Latch is on.", [
                "arp_on": 1, "arp_mode": 2, "arp_rate": 7, "arp_octaves": 2, "arp_gate": 0.45, "arp_swing": 0.15, "arp_accent": 0.7,
                "arp_step3": 2, "arp_step7": 2, "arp_step11": 2, "arp_step15": 2, "latch": 1,
                "l1_attack": 4, "l1_decay": 260, "l1_sustain": 0.5, "l1_release": 220, "l1_vowel_x": 0.2, "l1_vowel_y": 0.6,
                "l3_on": 1, "l3_level": 0.4, "l3_octave": 1, "l3_attack": 4, "l3_release": 300,
                "delay_on": 1, "delay_type": 1, "delay_sync": 3, "delay_feedback": 0.4, "delay_mix": 0.25,
                "reverb_type": 5, "reverb_mix": 0.32, "reverb_decay": 6,
            ]),

            make(23, "Vector Quartet", "Four different voices in the four corners of the Vectors pad, with a recorded 4-bar loop that circles between them. Hold a note and listen to it turn.",
                 vector: VectorPath.through([(0.1, 0.1), (0.9, 0.1), (0.9, 0.9), (0.1, 0.9)], bars: 4), [
                "vec_on": 1, "l1_attack": 200, "l1_release": 800, "l1_vowel_x": 0.5, "l1_vowel_y": 0.95,
                "l2_on": 1, "l2_engine": 1, "l2_attack": 200, "l2_release": 800, "l2_vowel_x": 0.95, "l2_vowel_y": 0.08,
                "l3_on": 1, "l3_engine": 2, "l3_octave": 1, "l3_attack": 200, "l3_release": 800, "l3_vowel_x": 0.05, "l3_vowel_y": 0.08,
                "l4_on": 1, "l4_engine": 3, "l4_octave": -1, "l4_attack": 200, "l4_release": 800,
                "chorus_on": 1, "chorus_mode": 1, "chorus_mix": 0.4, "reverb_type": 2, "reverb_mix": 0.3, "reverb_decay": 4,
            ]),

            make(24, "Pocket Radio Diva", "A crystal microphone into a pocket radio speaker: thin, crackly and nostalgic. Turn Speaker Mix down to bring back some body.", [
                "mic_model": 8, "mic_drive": 0.35, "spk_model": 6, "spk_drive": 0.45, "spk_mix": 0.9,
                "l1_octave": 1, "l1_breath": 0.3, "l1_attack": 60, "l1_release": 300, "vib_depth": 18,
                "reverb_type": 3, "reverb_mix": 0.2,
            ]),

            make(25, "Ratchet Robot", "Random-walk arpeggio with ratchet bursts and 80 percent probability through a driven guitar cabinet. No two bars are alike.", [
                "arp_on": 1, "arp_mode": 7, "arp_rate": 7, "arp_octaves": 2, "arp_oct_mode": 3, "arp_gate": 0.35,
                "arp_prob": 0.8, "arp_ratchet": 3, "arp_ratchet_prob": 0.25, "arp_humanize": 0.2, "arp_step5": 0, "arp_step13": 0,
                "l1_engine": 1, "l1_tense": 0.85, "l1_attack": 2, "l1_decay": 150, "l1_sustain": 0.4, "l1_release": 90,
                "spk_model": 2, "spk_drive": 0.55, "spectral_on": 1, "spectral_mode": 2, "spectral_amount": 0.6, "spectral_mix": 0.4,
                "reverb_type": 0, "reverb_mix": 0.12,
            ]),

            make(26, "Rotary Gospel", "Choir through a spinning rotary speaker, with an 8-bar vector loop that leans from the FOF layer to the formant layer and back.",
                 vector: VectorPath.through([(0.0, 0.2), (1.0, 0.2), (0.5, 0.8)], bars: 8), [
                "vec_on": 1, "spk_model": 14, "spk_drive": 0.3, "spk_mix": 0.85,
                "l1_attack": 80, "l1_release": 600, "l1_h1_on": 1, "l1_h1_level": 0.4, "l1_h4_on": 1, "l1_h4_level": 0.35,
                "l2_on": 1, "l2_engine": 2, "l2_attack": 80, "l2_release": 600, "l2_vowel_x": 0.1, "l2_vowel_y": 0.4,
                "l3_on": 1, "l3_engine": 0, "l3_octave": -1, "l3_level": 0.5, "l3_vowel_x": 0.9, "l3_vowel_y": 0.5,
                "reverb_type": 1, "reverb_mix": 0.25,
            ]),

            make(27, "Breathing Choir", "Slow LFOs move the vowel and the breath, so a held chord drifts and breathes on its own. The mod wheel opens the mouth.",
                 wires: "lfo1>l1_vowel_x>0.350;lfo2>l1_breath>0.250;lfo5>l3_vowel_y>-0.300;modwheel>l1_vowel_y>0.400", [
                "lfo2_shape": 1, "l1_attack": 400, "l1_release": 1400, "l1_h1_on": 1, "l1_h1_level": 0.4, "l1_spread": 0.8,
                "l3_on": 1, "l3_level": 0.45, "l3_octave": 1, "l3_attack": 600, "l3_release": 1600,
                "chorus_on": 1, "chorus_mode": 0, "chorus_mix": 0.4, "reverb_type": 2, "reverb_mix": 0.36, "reverb_decay": 6,
            ]),

            make(28, "Robot Talk", "Two sample-and-hold LFOs, locked to the tempo, jump the vowel to a new place every sixteenth and eighth note. Hold a note.",
                 wires: "lfo3>l1_vowel_x>0.800;lfo4>l1_vowel_y>0.600;lfo6>l1_formant_shift>0.150", [
                "lfo3_shape": 7, "lfo3_sync": 1, "lfo3_sync_rate": 16, "lfo4_shape": 7, "lfo4_sync": 1, "lfo4_sync_rate": 13,
                "lfo6_shape": 6, "l1_engine": 1, "l1_tense": 0.85, "l1_attack": 5, "l1_release": 200, "vib_depth": 0,
                "delay_on": 1, "delay_type": 1, "delay_sync": 4, "delay_feedback": 0.35, "delay_mix": 0.2, "reverb_mix": 0.12,
            ]),

            make(29, "Drawn Pulse", "LFO 2 uses a hand-drawn shape, synced to quarter notes, to pump the level and bend the formant. Open the MOD page to redraw it.",
                 wires: "lfo2>master>-0.450;lfo2>l1_formant_shift>0.120;lfo1>l1_vowel_x>0.300",
                 shapes: "|0.000,1.000,1.000 0.150,1.000,-1.000 0.500,-0.600,0.600 0.650,0.800,0.800 1.000,1.000,1.000||||", [
                "lfo2_shape": 8, "lfo2_sync": 1, "lfo2_sync_rate": 10, "l1_engine": 2, "l1_attack": 20, "l1_release": 500,
                "l2_on": 1, "l2_level": 0.5, "l2_octave": -1, "l2_engine": 0, "haas_on": 1, "haas_time": 12,
                "reverb_type": 0, "reverb_mix": 0.2,
            ]),

            make(30, "Monastery Dawn", "Low male chant in a cathedral: two layers a fifth apart with slow breath and long tails.", [
                "l1_engine": 1, "l1_octave": -1, "l1_vowel_x": 0.85, "l1_vowel_y": 0.35, "l1_throat": 1.5, "l1_breath": 0.25, "l1_attack": 700,
                "l1_release": 2500, "l2_on": 1, "l2_engine": 2, "l2_octave": -1, "l2_semi": 7, "l2_level": 0.45, "l2_vowel_x": 0.8,
                "l2_vowel_y": 0.3, "l2_attack": 900, "l2_release": 2800, "vib_depth": 6, "reverb_type": 5, "reverb_decay": 9, "reverb_mix": 0.42,
                "reverb_predelay": 40,
            ]),

            make(31, "Glass Soprano", "Pure, bright head voice with a shimmer reverb. Play high.", [
                "l1_engine": 2, "l1_octave": 1, "l1_vowel_x": 0.2, "l1_vowel_y": 0.8, "l1_tense": 0.4, "l1_breath": 0.1, "l1_attack": 120,
                "l1_release": 900, "vib_rate": 5.2, "vib_depth": 22, "vib_delay": 500, "eq6_gain": 3, "reverb_type": 4, "reverb_mix": 0.35,
                "reverb_decay": 6,
            ]),

            make(32, "Gospel Stack", "Four-part harmony from one key: third, fifth and octave voices snapped to the scale.", [
                "l1_tune_on": 1, "l1_tune_speed": 30, "l1_h1_on": 1, "l1_h1_semi": 4, "l1_h1_level": 0.55, "l1_h2_on": 1, "l1_h2_semi": 7,
                "l1_h2_level": 0.5, "l1_h3_on": 1, "l1_h3_semi": 12, "l1_h3_level": 0.4, "l1_spread": 0.7, "l1_attack": 60, "l1_release": 600,
                "scale": 1, "key": 0, "mic_model": 1, "mic_drive": 0.2, "reverb_type": 1, "reverb_mix": 0.28,
            ]),

            make(33, "Breathy Whisper Pad", "Mostly breath and very little tone, opened up by the Whisper spectral mode.", [
                "l1_breath": 0.85, "l1_tense": 0.2, "l1_vowel_x": 0.5, "l1_vowel_y": 0.6, "l1_attack": 800, "l1_release": 2000, "l1_spread": 0.9,
                "spectral_on": 1, "spectral_mode": 3, "spectral_amount": 0.7, "spectral_mix": 0.6, "chorus_on": 1, "chorus_mode": 2,
                "chorus_mix": 0.5, "reverb_type": 2, "reverb_mix": 0.4, "reverb_decay": 5,
            ]),

            make(34, "Talkbox Funk", "Mono vocoder lead with glide, a guitar cabinet and a quick vowel sequence. Play riffs.",
                 sequence: "A O U O", [
                "l1_on": 0, "l4_on": 1, "l4_level": 0.85, "l4_shape_a": 0.7, "l4_shape_b": 0.55, "l4_attack": 4, "l4_release": 120,
                "mono": 1, "glide": 60, "vowel_seq_on": 1, "spk_model": 2, "spk_drive": 0.4, "spk_mix": 0.8, "vib_depth": 0, "delay_on": 1,
                "delay_sync": 6, "delay_mix": 0.12, "reverb_mix": 0.1,
            ]),

            make(35, "Throat Singer", "Deep drone with a strong whistled overtone above it, from a long tract and a tight vowel.", [
                "l1_engine": 1, "l1_octave": -1, "l1_throat": 2.2, "l1_tense": 0.85, "l1_vowel_x": 0.15, "l1_vowel_y": 0.25, "l1_nasal": 0.4,
                "l1_attack": 300, "l1_release": 1500, "eq4_freq": 1800, "eq4_gain": 9, "eq4_q": 6, "vib_depth": 0, "reverb_type": 1,
                "reverb_mix": 0.3,
            ]),

            make(36, "Cyber Choir", "Robot spectral mode over a wide choir, with a slow LFO turning the vowel.",
                 wires: "lfo1>l1_vowel_x>0.400;lfo1>l3_vowel_x>-0.300", [
                "l1_vowel_y": 0.7, "l1_h1_on": 1, "l1_h1_semi": 12, "l1_h1_level": 0.45, "l1_spread": 0.85, "l1_attack": 250, "l1_release": 1200,
                "l3_on": 1, "l3_level": 0.5, "l3_octave": -1, "l3_attack": 300, "l3_release": 1400, "spectral_on": 1, "spectral_mode": 2,
                "spectral_amount": 0.55, "spectral_mix": 0.45, "reverb_type": 2, "reverb_mix": 0.35, "reverb_decay": 4.5,
            ]),

            make(37, "Granular Angels", "A shimmering cloud: long grains an octave up, sprayed wide, into a shimmer reverb.", [
                "l1_engine": 2, "l1_vowel_x": 0.3, "l1_vowel_y": 0.75, "l1_attack": 600, "l1_release": 2000, "granular_on": 1, "granular_size": 220,
                "granular_density": 45, "granular_pitch": 12, "granular_spray": 0.7, "granular_mix": 0.55, "reverb_type": 4, "reverb_mix": 0.45,
                "reverb_decay": 8,
            ]),

            make(38, "Stutter Diva", "Lead voice chopped by the glitch effect in sixteenths, with a crushed edge.", [
                "l1_tune_on": 1, "l1_tune_speed": 10, "l1_tense": 0.7, "l1_attack": 10, "l1_release": 250, "glitch_on": 1, "glitch_div": 2,
                "glitch_chance": 0.45, "glitch_crush": 0.3, "glitch_mix": 1, "delay_on": 1, "delay_type": 1, "delay_sync": 4, "delay_mix": 0.18,
                "reverb_mix": 0.15,
            ]),

            make(39, "Old Radio Crooner", "Warm low voice, a ribbon microphone and a tube radio speaker. Smooth and nostalgic.", [
                "l1_engine": 1, "l1_octave": -1, "l1_vowel_x": 0.7, "l1_vowel_y": 0.55, "l1_tense": 0.45, "l1_attack": 80, "l1_release": 600,
                "vib_rate": 5, "vib_depth": 16, "mic_model": 2, "mic_prox": 0.7, "spk_model": 4, "spk_drive": 0.3, "spk_mix": 0.85,
                "reverb_type": 3, "reverb_mix": 0.22,
            ]),

            make(40, "Megaphone Protest", "A shouted vowel through a megaphone, with a touch of slap delay.", [
                "l1_tense": 0.9, "l1_drive": 0.5, "l1_vowel_x": 0.6, "l1_vowel_y": 0.95, "l1_attack": 15, "l1_release": 200, "spk_model": 8,
                "spk_drive": 0.6, "delay_on": 1, "delay_time": 110, "delay_feedback": 0.15, "delay_mix": 0.2, "reverb_mix": 0.1,
            ]),

            make(41, "Phone Call Ghost", "Thin, distant voice through an old telephone and an intercom speaker.", [
                "l1_breath": 0.35, "l1_vowel_x": 0.4, "l1_vowel_y": 0.7, "l1_attack": 150, "l1_release": 700, "mic_model": 5, "mic_drive": 0.3,
                "spk_model": 13, "spk_mix": 0.9, "delay_on": 1, "delay_type": 0, "delay_time": 520, "delay_feedback": 0.45, "delay_mix": 0.25,
                "reverb_type": 2, "reverb_mix": 0.3,
            ]),

            make(42, "Pentatonic Pluck Arp", "Short plucked syllables arpeggiated up and down over two octaves, locked to A minor pentatonic.", [
                "arp_on": 1, "arp_mode": 2, "arp_rate": 7, "arp_octaves": 2, "arp_gate": 0.3, "arp_accent": 0.6, "arp_step1": 2,
                "arp_step9": 2, "l1_attack": 2, "l1_decay": 140, "l1_sustain": 0.2, "l1_release": 150, "l1_vowel_x": 0.25, "l1_vowel_y": 0.85,
                "scale": 4, "key": 9, "scale_lock": 2, "delay_on": 1, "delay_type": 1, "delay_sync": 5, "delay_mix": 0.22, "reverb_mix": 0.2,
            ]),

            make(43, "Trance Gate Choir", "A held choir chopped into a gated rhythm by a square LFO on the volume, synced to sixteenths.",
                 wires: "lfo1>master>0.500", [
                "l1_h1_on": 1, "l1_h1_semi": 7, "l1_h1_level": 0.45, "l1_spread": 0.8, "l1_attack": 40, "l1_release": 600, "lfo1_shape": 4,
                "lfo1_sync": 1, "lfo1_sync_rate": 16, "lfo1_retrig": 1, "reverb_type": 2, "reverb_mix": 0.32,
            ]),

            make(44, "Wobble Mouth", "A dubstep-style wobble: an eighth-note LFO sweeps the vowel and the formants of a low voice.",
                 wires: "lfo1>l1_vowel_x>0.700;lfo1>l1_formant_shift>0.200", [
                "l1_engine": 1, "l1_octave": -1, "l1_tense": 0.8, "l1_drive": 0.4, "l1_attack": 5, "l1_release": 150, "mono": 1,
                "glide": 40, "lfo1_shape": 1, "lfo1_sync": 1, "lfo1_sync_rate": 13, "lfo1_retrig": 1, "spk_model": 11, "spk_drive": 0.35,
                "reverb_mix": 0.08,
            ]),

            make(45, "Ratchet Syllables", "A random arpeggio with ratchet bursts and accents, each step a different vowel from a Sample & Hold LFO.",
                 wires: "lfo3>l1_vowel_x>0.800;lfo3>l1_vowel_y>-0.500", [
                "arp_on": 1, "arp_mode": 6, "arp_rate": 7, "arp_octaves": 2, "arp_gate": 0.4, "arp_ratchet": 3, "arp_ratchet_prob": 0.3,
                "arp_step4": 2, "arp_step8": 0, "arp_step12": 2, "arp_step16": 0, "l1_attack": 2, "l1_release": 100, "lfo3_shape": 7,
                "lfo3_sync": 1, "lfo3_sync_rate": 16, "delay_on": 1, "delay_sync": 4, "delay_mix": 0.15, "reverb_mix": 0.15,
            ]),

            make(46, "Vector Seasons", "Four contrasting voices in the corners of the Vectors pad and a slow 16-bar journey between them.",
                 vector: VectorPath.through([(0.05, 0.05), (0.95, 0.1), (0.9, 0.95), (0.1, 0.9), (0.5, 0.5)], bars: 16), [
                "vec_on": 1, "l1_attack": 500, "l1_release": 1500, "l1_vowel_x": 0.5, "l1_vowel_y": 0.9, "l2_on": 1, "l2_engine": 1,
                "l2_octave": -1, "l2_attack": 500, "l2_release": 1500, "l2_vowel_x": 0.9, "l2_vowel_y": 0.3, "l3_on": 1, "l3_engine": 2,
                "l3_octave": 1, "l3_attack": 500, "l3_release": 1500, "l3_vowel_x": 0.1, "l3_vowel_y": 0.7, "l4_on": 1, "l4_engine": 3,
                "l4_attack": 500, "l4_release": 1500, "reverb_type": 2, "reverb_mix": 0.38, "reverb_decay": 6,
            ]),

            make(47, "Pulse Vector", "A one-bar vector loop that pulses between two bright layers and two dark ones.",
                 vector: VectorPath.through([(0.1, 0.1), (0.9, 0.9), (0.9, 0.1), (0.1, 0.9)], bars: 1), [
                "vec_on": 1, "l1_attack": 20, "l1_release": 400, "l1_vowel_x": 0.2, "l1_vowel_y": 0.8, "l2_on": 1, "l2_engine": 2,
                "l2_attack": 20, "l2_release": 400, "l2_octave": 1, "l3_on": 1, "l3_engine": 1, "l3_octave": -1, "l3_attack": 20,
                "l3_release": 400, "l3_vowel_x": 0.9, "l3_vowel_y": 0.3, "l4_on": 1, "l4_engine": 3, "l4_octave": -1, "l4_attack": 20,
                "l4_release": 400, "reverb_mix": 0.2,
            ]),

            make(48, "Lydian Dream", "Soft voices with fifth and ninth harmonies, snapped to F Lydian, drifting on a slow LFO.",
                 wires: "lfo5>l1_vowel_y>0.250;lfo1>l1_tense>0.150", [
                "l1_tune_on": 1, "l1_tune_speed": 80, "l1_h1_on": 1, "l1_h1_semi": 7, "l1_h1_level": 0.45, "l1_h2_on": 1, "l1_h2_semi": 14,
                "l1_h2_level": 0.3, "l1_attack": 400, "l1_release": 1600, "l1_breath": 0.3, "scale": 9, "key": 5, "chorus_on": 1,
                "chorus_mix": 0.45, "reverb_type": 4, "reverb_mix": 0.4, "reverb_decay": 7,
            ]),

            make(49, "Phrygian Desert", "A nasal, ornamented voice in E Phrygian with fast vibrato and a spring reverb.", [
                "l1_nasal": 0.55, "l1_tense": 0.75, "l1_vowel_x": 0.35, "l1_vowel_y": 0.9, "l1_tune_on": 1, "l1_tune_speed": 40,
                "l1_attack": 30, "l1_release": 500, "vib_rate": 6.8, "vib_depth": 28, "vib_delay": 150, "glide": 90, "mono": 1, "scale": 8,
                "key": 4, "scale_lock": 2, "reverb_type": 3, "reverb_mix": 0.3,
            ]),

            make(50, "Blues Moan", "A low, bending blues voice with a bullet microphone. Use the bend wheel.", [
                "l1_engine": 1, "l1_octave": -1, "l1_drive": 0.35, "l1_vowel_x": 0.75, "l1_vowel_y": 0.5, "l1_attack": 50, "l1_release": 700,
                "bend_range": 3, "vib_rate": 5, "vib_depth": 20, "vib_delay": 400, "mono": 1, "glide": 120, "scale": 12, "key": 4,
                "mic_model": 13, "mic_drive": 0.45, "spk_model": 2, "spk_drive": 0.25, "spk_mix": 0.5, "reverb_type": 3, "reverb_mix": 0.25,
            ]),

            make(51, "Spectral Freeze Drone", "Hold a note and press Freeze on the FX page to sustain a frozen spectrum forever.", [
                "l1_engine": 2, "l1_vowel_x": 0.6, "l1_vowel_y": 0.6, "l1_attack": 600, "l1_release": 3000, "spectral_on": 1, "spectral_mode": 0,
                "spectral_amount": 0.6, "spectral_mix": 0.7, "reverb_type": 5, "reverb_mix": 0.45, "reverb_decay": 12,
            ]),

            make(52, "Shifted Formant Bass", "A bass voice with formants pushed down a long way: big, dark and buzzy.", [
                "l1_engine": 0, "l1_octave": -2, "l1_formant_shift": -9, "l1_tense": 0.85, "l1_drive": 0.45, "l1_attack": 5, "l1_release": 200,
                "mono": 1, "glide": 30, "vib_depth": 0, "eq1_gain": 4, "spk_model": 11, "spk_drive": 0.3, "spk_mix": 0.6, "reverb_on": 0,
            ]),

            make(53, "Chipmunk Chorus", "Formants pushed up for a tiny, bright voice, doubled with an octave and ensemble chorus.", [
                "l1_formant_shift": 8, "l1_octave": 1, "l1_tense": 0.6, "l1_h1_on": 1, "l1_h1_semi": 12, "l1_h1_level": 0.4, "l1_attack": 10,
                "l1_release": 250, "chorus_on": 1, "chorus_mode": 2, "chorus_mix": 0.6, "reverb_mix": 0.15,
            ]),

            make(54, "Haunted Hallway", "A slow, breathy moan with formant delay echoes and a long hall. Play low and slow.",
                 wires: "lfo1>l1_formant_shift>0.150;random>l1_vowel_x>0.200", [
                "l1_breath": 0.55, "l1_vowel_x": 0.85, "l1_vowel_y": 0.25, "l1_attack": 900, "l1_release": 3000, "l1_octave": -1,
                "vib_rate": 3, "vib_depth": 30, "delay_on": 1, "delay_type": 3, "delay_time": 700, "delay_feedback": 0.55, "delay_mix": 0.35,
                "reverb_type": 2, "reverb_mix": 0.5, "reverb_decay": 10,
            ]),

            make(55, "Rotary Organ Choir", "A wide closed-mouth choir spinning in a rotary speaker, like an organ that sings.", [
                "l1_vowel_x": 0.5, "l1_vowel_y": 0.15, "l1_nasal": 0.3, "l1_h1_on": 1, "l1_h1_semi": 12, "l1_h1_level": 0.5, "l1_h2_on": 1,
                "l1_h2_semi": 19, "l1_h2_level": 0.3, "l1_attack": 30, "l1_release": 300, "spk_model": 14, "spk_drive": 0.35, "spk_mix": 0.9,
                "reverb_type": 1, "reverb_mix": 0.2,
            ]),

            make(56, "Lo-Fi Bedroom", "A soft voice through a laptop speaker, a crystal microphone and a crushed glitch edge.", [
                "l1_breath": 0.4, "l1_tense": 0.4, "l1_attack": 60, "l1_release": 500, "mic_model": 8, "mic_drive": 0.25, "spk_model": 7,
                "spk_mix": 0.7, "glitch_on": 1, "glitch_chance": 0.1, "glitch_crush": 0.5, "glitch_mix": 0.4, "reverb_type": 0, "reverb_mix": 0.2,
            ]),

            make(57, "Breath Velocity", "Play softly for a breathy voice and hard for a bright, tense one: velocity drives breath and tension.",
                 wires: "velocity>l1_breath>-0.500;velocity>l1_tense>0.600;note>l1_formant_shift>0.150", [
                "l1_vowel_x": 0.4, "l1_vowel_y": 0.8, "l1_breath": 0.6, "l1_tense": 0.3, "l1_attack": 30, "l1_release": 500, "reverb_type": 0,
                "reverb_mix": 0.22,
            ]),

            make(58, "Mod Wheel Morph", "The mod wheel morphs the mouth from a closed hum to a wide open shout. Aftertouch adds drive.",
                 wires: "modwheel>l1_vowel_y>0.850;modwheel>l1_tense>0.400;pressure>l1_drive>0.600", [
                "l1_vowel_x": 0.5, "l1_vowel_y": 0.1, "l1_tense": 0.4, "l1_attack": 40, "l1_release": 500, "vib_depth": 0, "reverb_mix": 0.2,
            ]),

            make(59, "Drawn Swell", "A hand-drawn LFO swells every note in once, then holds: Retrig and Hold make it an extra envelope.",
                 wires: "lfo2>l1_vowel_y>0.500;lfo2>l1_high_cut>0.300", shapes: "|0.000,-1.000,-1.000 0.300,0.200,-0.800 0.700,1.000,1.000 1.000,1.000,1.000||||", [
                "l1_attack": 10, "l1_release": 800, "l1_vowel_x": 0.3, "l1_vowel_y": 0.5, "l1_h1_on": 1, "l1_h1_semi": 7, "l1_h1_level": 0.4,
                "lfo2_shape": 8, "lfo2_rate": 0.4, "lfo2_hold": 1, "lfo2_retrig": 1, "reverb_type": 2, "reverb_mix": 0.3,
            ]),

            make(60, "Haas Double", "A tight double-tracked lead: Haas widening, a pitched second voice and plate reverb.", [
                "l1_tune_on": 1, "l1_tune_speed": 25, "l1_tense": 0.65, "l1_attack": 20, "l1_release": 300, "l1_h1_on": 1, "l1_h1_semi": 0,
                "l1_h1_fine": 9, "l1_h1_level": 0.6, "l1_spread": 1, "haas_on": 1, "haas_time": 18, "mic_model": 4, "reverb_type": 0,
                "reverb_mix": 0.2,
            ]),

            make(61, "Cathedral Arp", "A slow, swung arpeggio of choir notes with dotted delays and a cathedral reverb. Latch is on.", [
                "arp_on": 1, "arp_mode": 8, "arp_rate": 4, "arp_octaves": 3, "arp_oct_mode": 2, "arp_gate": 0.9, "arp_swing": 0.25,
                "latch": 1, "l1_attack": 60, "l1_release": 900, "l1_vowel_x": 0.55, "l1_vowel_y": 0.65, "l3_on": 1, "l3_level": 0.4,
                "l3_octave": 1, "l3_attack": 80, "l3_release": 1000, "delay_on": 1, "delay_sync": 3, "delay_feedback": 0.45, "delay_mix": 0.28,
                "reverb_type": 5, "reverb_mix": 0.4, "reverb_decay": 8,
            ]),

            make(62, "Neuro Choir Rise", "Drum and bass choir at 174: four singers on Ah and Oh that glide up into the drop. Sing page: launch Rise. Keys also sing (singer and layers).",
                 clips: "Rise|4|1|ah - oh - ah - eh -|0:3.5:65:0.8:0:0.3,3.5:0.5:67:0.8:1:0,4:3.5:68:0.8:1:0.4,7.5:0.5:70:0.8:1:0,8:3.5:72:0.8:1:0.5,11.5:0.5:70:0.8:1:0,12:2:68:0.8:1:0.4,14:2:67:0.8:1:0.6~Hits|1|1|ah ah oh|0:0.5:72:0.8:0:0,1.5:0.5:72:0.8:0:0,2.5:1.2:75:0.8:1:0.3", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 0, "sing_choir": 1, "sing_level": 0.75,
                "sing_glide": 180, "sing_vib_depth": 30, "sing_keys": 2, "sing_breath": 0.15, "l1_vowel_x": 0.5, "l1_vowel_y": 0.9,
                "l1_attack": 200, "l1_release": 900, "l1_level": 0.45, "l1_spread": 1, "l1_h1_on": 1, "l1_h1_semi": 12,
                "l1_h1_level": 0.35, "reverb_type": 4, "reverb_mix": 0.35, "reverb_decay": 6, "delay_on": 1, "delay_sync": 3,
                "delay_feedback": 0.35, "delay_mix": 0.2, "chorus_on": 1, "chorus_mode": 2, "chorus_mix": 0.4,
            ]),

            make(63, "Liquid Halo", "Liquid drum and bass: a bright female choir sings a soulful hook over a soft pad. Sing page: launch Halo.",
                 clips: "Halo|4|1|we are the light - we are the sound - -|0:0.5:60:0.8:0:0,0.5:0.5:63:0.8:0:0,1:0.5:65:0.8:0:0,1.5:1.5:67:0.8:0:0.5,3:0.75:65:0.8:1:0,4:0.5:60:0.8:0:0,4.5:0.5:63:0.8:0:0,5:0.5:65:0.8:0:0,5.5:1.5:68:0.8:0:0.5,7:0.5:67:0.8:1:0,7.5:2:65:0.8:1:0.6~Answer|2|1|hold me now|0:1:68:0.8:0:0.3,1:1:67:0.8:1:0,2:3:65:0.8:1:0.6", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 1, "sing_choir": 0.8, "sing_level": 0.72,
                "sing_glide": 140, "sing_vib_depth": 35, "sing_human": 0.7, "l1_vowel_x": 0.3, "l1_vowel_y": 0.6, "l1_breath": 0.35,
                "l1_attack": 400, "l1_release": 1500, "l1_level": 0.4, "l1_spread": 1, "reverb_type": 2, "reverb_mix": 0.32,
                "reverb_decay": 4.5, "chorus_on": 1, "chorus_mode": 1, "chorus_mix": 0.35, "haas_on": 1, "haas_time": 14,
            ]),

            make(64, "Amen Angels", "The arpeggiator chops a breathy choir into rolling sixteenths at 174, singing the lyrics syllable by syllable. Hold a chord.",
                 clips: "Chops|4|0|ah oh ay ee oh ah ee ay|", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 2, "sing_choir": 0.7, "sing_keys": 1,
                "sing_artic": 0.6, "sing_glide": 30, "sing_vib_depth": 0, "arp_on": 1, "arp_mode": 7, "arp_rate": 7,
                "arp_octaves": 2, "arp_gate": 0.55, "arp_swing": 0.12, "arp_accent": 0.7, "latch": 1, "glitch_on": 1,
                "glitch_div": 2, "glitch_chance": 0.2, "glitch_mix": 0.5, "reverb_type": 0, "reverb_mix": 0.22, "delay_on": 1,
                "delay_sync": 6, "delay_feedback": 0.25, "delay_mix": 0.15,
            ]),

            make(65, "Dark Matter Monks", "A deep male choir hums and chants an octave below, through a frozen spectral haze. Sing page: launch Chant.",
                 clips: "Chant|8|1|[OW - M] - [AA] - [OW - M]|0:3.8:41:0.8:0:0.2,4:3.8:41:0.8:1:0,8:3.8:44:0.8:1:0.2,12:3.8:43:0.8:1:0,16:3.8:41:0.8:1:0.2,20:3.8:39:0.8:1:0,24:7.5:41:0.8:1:0.3", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 4, "sing_choir": 1, "sing_formant": -2,
                "sing_level": 0.8, "sing_glide": 400, "sing_vib_depth": 15, "sing_breath": 0.2, "spectral_on": 1, "spectral_mode": 0,
                "spectral_amount": 0.5, "spectral_mix": 0.35, "reverb_type": 5, "reverb_mix": 0.45, "reverb_decay": 10, "l1_on": 0,
                "sing_keys": 1,
            ]),

            make(66, "Halftime Seraphs", "Halftime drum and bass: slow, wide gliding angels with shimmer. Sing page: launch Seraph.",
                 clips: "Seraph|8|1|fly - - a-way - in-to the night - -|0:2:72:0.8:0:0.4,2:1:70:0.8:1:0,3:1:68:0.8:1:0,4:1:67:0.8:0:0,5:3:65:0.8:1:0.5,8:1:63:0.8:0:0,9:1:65:0.8:0:0,10:1:67:0.8:0:0,11:1:68:0.8:0:0,12:2:72:0.8:1:0.5,14:2:70:0.8:1:0,16:8:65:0.8:1:0.7", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 0, "sing_choir": 1, "sing_glide": 450,
                "sing_vib_depth": 45, "sing_vib_delay": 500, "sing_level": 0.75, "reverb_type": 4, "reverb_mix": 0.45, "reverb_decay": 9,
                "delay_on": 1, "delay_sync": 2, "delay_feedback": 0.4, "delay_mix": 0.22, "l1_on": 0, "sing_keys": 1,
            ]),

            make(67, "Rollers Choir", "A tenor choir rolls a short phrase under dotted-eighth delays: made for rolling basslines. Sing page: launch Roll.",
                 clips: "Roll|2|1|on and on - and on -|0:0.5:65:0.8:0:0,0.75:0.5:65:0.8:0:0,1.5:1:68:0.8:1:0.2,2.5:0.5:67:0.8:1:0,3:0.5:65:0.8:0:0,3.5:0.5:63:0.8:1:0,4:2:65:0.8:1:0.4", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 5, "sing_choir": 0.7, "sing_glide": 90,
                "sing_level": 0.75, "delay_on": 1, "delay_sync": 3, "delay_feedback": 0.5, "delay_mix": 0.3, "delay_type": 1,
                "reverb_type": 0, "reverb_mix": 0.2, "l1_on": 0, "sing_keys": 1,
            ]),

            make(68, "Sub Sonic Chant", "A low warm voice chants with a sub-octave double and a bass cabinet edge. Keys sing the chant.",
                 clips: "Chant|4|0|bass - in your bo-dy now -|", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 3, "sing_choir": 0.6, "sing_keys": 1,
                "sing_formant": -1.5, "sing_glide": 60, "spk_model": 11, "spk_drive": 0.4, "spk_mix": 0.5, "reverb_type": 1,
                "reverb_mix": 0.2,
            ]),

            make(69, "Jungle Cathedral", "Fast jungle choir in a cathedral: a call that rises and falls over two bars. Sing page: launch Call.",
                 clips: "Call|2|1|rise up - rise up - -|0:0.5:72:0.8:0:0,0.5:1:75:0.8:1:0.3,1.5:0.5:72:0.8:1:0,2:0.5:70:0.8:0:0,2.5:1:72:0.8:1:0.3,3.5:0.5:68:0.8:1:0,4:3.5:65:0.8:1:0.6", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 1, "sing_choir": 1, "sing_glide": 120,
                "reverb_type": 5, "reverb_mix": 0.42, "reverb_decay": 7, "l1_on": 0, "sing_keys": 1,
            ]),

            make(70, "Ghost Garage", "A breathy, whispered hook chopped by grains: future garage and deep drum and bass. Sing page: launch Ghost.",
                 clips: "Ghost|2|1|stay with me - stay -|0:0.5:68:0.8:0:0,0.5:0.5:67:0.8:0:0,1:0.5:65:0.8:0:0,1.5:1:63:0.8:1:0.3,3:0.5:68:0.8:0:0,3.5:2:67:0.8:1:0.4", [
                "tempo": 172, "clip_quant": 2, "clip_follow": 1, "sing_voice": 2, "sing_level": 1, "sing_breath": 0.5,
                "sing_choir": 0.4, "granular_on": 1, "granular_size": 120, "granular_density": 30, "granular_spray": 0.4, "granular_mix": 0.35,
                "reverb_type": 2, "reverb_mix": 0.35, "delay_on": 1, "delay_sync": 5, "delay_feedback": 0.3, "delay_mix": 0.2,
                "l1_on": 0, "sing_keys": 1,
            ]),

            make(71, "Atmos Intro", "A slow female \"oo\" pad whose throat breathes with LFO 1: an intro or breakdown bed. Keys sing.",
                 wires: "lfo1>sing_formant>0.150;lfo2>sing_breath>0.200",
                 clips: "Oo|4|0|oo|", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 1, "sing_choir": 1, "sing_keys": 2,
                "sing_vib_depth": 20, "lfo1_rate": 0.15, "l1_vowel_x": 0.9, "l1_vowel_y": 0.2, "l1_attack": 900, "l1_release": 2000,
                "l1_level": 0.35, "reverb_type": 4, "reverb_mix": 0.45, "reverb_decay": 8,
            ]),

            make(72, "Reese Choir", "A male choir driven through a guitar cab, with a slow detuned drone layer: for dark rollers. Keys sing.",
                 clips: "Ah|4|0|ah|", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 3, "sing_choir": 1, "sing_keys": 2,
                "sing_robot": 0.15, "spk_model": 2, "spk_drive": 0.55, "spk_mix": 0.6, "l1_engine": 3, "l1_level": 0.4,
                "l1_fine": -12, "l1_h1_on": 1, "l1_h1_fine": 15, "l1_h1_level": 0.7, "l1_drive": 0.4, "reverb_type": 1,
                "reverb_mix": 0.2,
            ]),

            make(73, "Drop Stab Choir", "Short shouted choir stabs for the drop: each key sings the next word. Singer only.",
                 clips: "Stabs|4|0|hey! ha! hey! go!|", [
                "tempo": 174, "clip_quant": 2, "clip_follow": 1, "sing_voice": 5, "sing_choir": 1, "sing_keys": 1,
                "sing_artic": 0.7, "sing_vib_depth": 0, "sing_glide": 20, "mic_model": 3, "mic_drive": 0.5, "reverb_type": 0,
                "reverb_mix": 0.25, "reverb_decay": 1.2, "delay_on": 1, "delay_sync": 4, "delay_feedback": 0.2, "delay_mix": 0.15,
            ]),

            make(74, "Centurion Command", "A heavy metal robot with an octave-down double speaks in a flat, cold monotone. Sing page: launch Accepted or Online.",
                 clips: "Accepted|2|0|Command accepted. Proceed.|0:0.376:45:0.85:0:0,0.4:0.752:45:0.7:0:0,1.2:0.4935:45:0.85:0:0,1.725:0.7285:45:0.7:0:0,2.5:0.658:45:0.7:0:0,4.15:0.6462:45:0.85:0:0,4.838:0.6815:45:0.7:0:0~Online|2|0|Systems online. Awaiting orders.|0:0.517:45:0.85:0:0,0.55:0.9283:45:0.7:0:0,1.538:0.4347:45:0.85:0:0,2:0.705:45:0.7:0:0,3.7:0.282:45:0.85:0:0,4:0.5523:45:0.7:0:0,4.588:0.6462:45:0.7:0:0,5.275:0.4347:45:0.85:0:0,5.738:0.611:45:0.7:0:0", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 9, "sing_level": 1, "sing_choir": 0.3, "spectral_on": 1,
                "spectral_mode": 2, "spectral_amount": 0.4, "spectral_mix": 0.25, "reverb_type": 1, "reverb_mix": 0.18, "reverb_decay": 1.5,
                "l1_on": 0, "sing_keys": 1,
            ]),

            make(75, "Chrome Sentinel", "A metallic voice with a chorus of identical machines a hair apart: many speaking as one. Sing page: launch Sentinel.",
                 clips: "Sentinel|2|0|We are many. We speak as one.|0:0.4637:43:0.85:0:0,0.4933:0.4637:43:0.85:0:0,0.9867:0.4637:43:0.85:0:0,1.48:0.4637:43:0.7:0:0,2.987:0.4637:43:0.85:0:0,3.48:1.003:43:0.85:0:0,4.547:0.4763:43:0.85:0:0,5.053:0.6267:43:0.85:0:0", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 9, "sing_level": 1, "sing_choir": 1, "sing_robot": 0.3,
                "haas_on": 1, "haas_time": 9, "reverb_type": 2, "reverb_mix": 0.25, "l1_on": 0, "sing_keys": 1,
            ]),

            make(76, "Red Eye Scanner", "A sweeping robot scanner: LFO 1 slides the throat back and forth while it speaks. Sing page: launch Scan.",
                 wires: "lfo1>sing_formant>0.300",
                 clips: "Scan|2|0|Scanning. Scanning. Target acquired.|0:0.6476:48:0.85:0:0,0.6889:0.5222:48:0.7:0:0,2.089:0.6476:48:0.85:0:0,2.778:0.5222:48:0.7:0:0,4.178:0.5744:48:0.85:0:0,4.789:0.5849:48:0.7:0:0,5.411:0.2507:48:0.85:0:0,5.678:0.6789:48:0.7:0:0,6.4:0.3969:48:0.7:0:0", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 7, "sing_robot": 0.4, "lfo1_rate": 1.5, "spk_model": 13,
                "spk_mix": 0.6, "reverb_type": 0, "reverb_mix": 0.15, "l1_on": 0, "sing_keys": 1,
            ]),

            make(77, "Iron Legion", "A choir of metal soldiers: every key sings the next word of the oath. Play chords one note at a time.",
                 clips: "Oath|4|0|we o-bey. we do not sleep. we re-turn.|", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 9, "sing_level": 1, "sing_choir": 1, "sing_keys": 1,
                "sing_glide": 25, "sing_vib_depth": 0, "reverb_type": 5, "reverb_mix": 0.35, "reverb_decay": 5,
            ]),

            make(78, "Vox Box Transmission", "A crunchy vocoder voice through a walkie-talkie. Sing page: launch Incoming.",
                 clips: "Incoming|2|0|Incoming transmission. Stand by.|0:0.3864:50:0.85:0:0,0.4111:0.4387:50:0.7:0:0,0.8778:0.5222:50:0.7:0:0,1.433:0.7102:50:0.85:0:0,2.189:0.5953:50:0.7:0:0,2.822:0.4909:50:0.7:0:0,4.189:0.9296:50:0.85:0:0,5.178:0.5013:50:0.85:0:0", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 10, "mic_model": 9, "mic_drive": 0.4, "spk_model": 6,
                "spk_mix": 0.5, "reverb_type": 3, "reverb_mix": 0.15, "l1_on": 0, "sing_keys": 1,
            ]),

            make(79, "Unit-9 Announcer", "A female robot over a public address horn, with a long hall slap. Sing page: launch Warning.",
                 clips: "Warning|4|0|Warning. Unknown human detected. Please remain still.|0:0.5529:57:0.85:0:0,0.5882:0.5529:57:0.7:0:0,2.071:0.6082:57:0.85:0:0,2.718:0.6635:57:0.7:0:0,3.424:0.5419:57:0.85:0:0,4:0.4424:57:0.7:0:0,4.471:0.4202:57:0.85:0:0,4.918:0.6635:57:0.7:0:0,5.624:0.6193:57:0.7:0:0,7.176:0.7631:57:0.85:0:0,7.988:0.4092:57:0.85:0:0,8.424:0.6635:57:0.7:0:0,9.129:0.8294:57:0.85:0:0", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 8, "sing_robot": 0.2, "spk_model": 10, "spk_drive": 0.3,
                "spk_mix": 0.8, "delay_on": 1, "delay_time": 260, "delay_feedback": 0.3, "delay_mix": 0.2, "reverb_type": 2,
                "reverb_mix": 0.3, "l1_on": 0, "sing_keys": 1,
            ]),

            make(80, "Cold Logic Duet", "A robot counts in binary while the keys play a vocoder pad that answers it. Sing page: launch Count.",
                 clips: "Count|2|0|One. Zero. One. One. Zero.|0:0.47:47:0.85:0:0,1.26:0.3572:47:0.85:0:0,1.64:0.4418:47:0.7:0:0,2.87:0.47:47:0.85:0:0,4.13:0.47:47:0.85:0:0,5.39:0.3572:47:0.85:0:0,5.77:0.4418:47:0.7:0:0", [
                "clip_quant": 1, "clip_follow": 1, "sing_voice": 7, "sing_level": 1, "l1_engine": 3, "l1_level": 0.5,
                "l1_vowel_x": 0.2, "l1_vowel_y": 0.5, "l1_attack": 30, "l1_release": 400, "reverb_type": 1, "reverb_mix": 0.2,
            ]),

            make(81, "Machine Liturgy", "A metal choir chants a slow hymn in a cathedral. Sing page: launch Hymn.",
                 clips: "Hymn|8|1|we are the ma-chine we are the ma-chine -|0:2:45:0.8:0:0,2:2:45:0.8:0:0,4:2:48:0.8:0:0,6:1:47:0.8:0:0,7:3:45:0.8:1:0,12:2:48:0.8:0:0,14:2:48:0.8:0:0,16:2:52:0.8:0:0,18:1:50:0.8:0:0,19:3:48:0.8:1:0,22:6:45:0.8:1:0", [
                "clip_quant": 2, "clip_follow": 1, "sing_voice": 9, "sing_choir": 1, "sing_glide": 200, "reverb_type": 5,
                "reverb_mix": 0.45, "reverb_decay": 11, "l1_on": 0, "sing_keys": 1,
            ]),

            make(82, "Hard Tune Lead", "The stepped hard-tune effect: zero glide, no vibrato, a hint of robot, Scale lock Snap in F minor. Keys sing; launch Hook too.",
                 clips: "Hook|2|1|I can feel it in the dark, yeah|0:0.5:65:0.8:0:0,0.5:0.5:68:0.8:0:0,1:0.5:68:0.8:0:0,1.5:0.5:67:0.8:0:0,2:0.5:65:0.8:0:0,2.5:1:63:0.8:0:0,4:0.5:65:0.8:0:0,4.5:2:60:0.8:0:0", [
                "tempo": 140, "sing_voice": 5, "sing_keys": 2, "sing_glide": 12, "sing_vib_depth": 0, "sing_human": 0,
                "sing_robot": 0.12, "key": 5, "scale": 2, "scale_lock": 2, "l1_tune_on": 1, "l1_tune_speed": 0,
                "l1_level": 0.35, "l1_tense": 0.6, "reverb_type": 0, "reverb_mix": 0.18, "delay_on": 1, "delay_sync": 4,
                "delay_feedback": 0.25, "delay_mix": 0.15,
            ]),

            make(83, "Trap Tune Hook", "Melodic trap: a tuned male hook with quick glides between notes. Sing page: launch Ride.",
                 clips: "Ride|2|1|all night long we ride - - -|0:0.5:63:0.8:0:0,0.5:0.5:65:0.8:1:0,1:0.75:68:0.8:1:0,2:0.5:67:0.8:1:0,2.5:0.5:65:0.8:1:0,3:1:63:0.8:1:0,4:1:60:0.8:1:0,5:2:63:0.8:1:0.2", [
                "tempo": 140, "clip_quant": 2, "sing_voice": 5, "sing_glide": 45, "sing_vib_depth": 10, "sing_human": 0.1,
                "sing_robot": 0.08, "chorus_on": 1, "chorus_mode": 0, "chorus_mix": 0.3, "reverb_type": 0, "reverb_mix": 0.2,
                "l1_on": 0, "sing_keys": 1,
            ]),

            make(84, "Glide Tune Soul", "Soft correction with long slides and wide vibrato: soulful rather than robotic. Keys sing and the layer is tuned gently.",
                 clips: "Soul|4|0|oh ba-by come home to me|", [
                "sing_voice": 0, "sing_keys": 2, "sing_glide": 220, "sing_vib_depth": 60, "sing_vib_delay": 350, "sing_human": 0.8,
                "l1_tune_on": 1, "l1_tune_speed": 80, "l1_level": 0.35, "l1_breath": 0.3, "reverb_type": 2, "reverb_mix": 0.3,
            ]),

            make(85, "Pitch Snap Pop", "Pop vocal locked to C major pentatonic: wrong keys snap to the scale. Keys sing the lyrics.",
                 clips: "Pop|4|0|yeah yeah oh-oh hey|", [
                "sing_voice": 1, "sing_keys": 2, "sing_glide": 25, "sing_vib_depth": 15, "key": 0, "scale": 3,
                "scale_lock": 2, "l1_tune_on": 1, "l1_tune_speed": 10, "l1_level": 0.3, "chorus_on": 1, "chorus_mode": 1,
                "chorus_mix": 0.3, "reverb_type": 0, "reverb_mix": 0.2,
            ]),

            make(86, "Chipmunk Tune", "A small, high, hard-tuned voice: the child voice with the throat raised. Keys sing.",
                 clips: "Chip|4|0|la la la la-la|", [
                "sing_voice": 6, "sing_keys": 1, "sing_formant": 3, "sing_glide": 15, "sing_vib_depth": 0, "sing_human": 0.1,
                "scale_lock": 2, "key": 9, "scale": 1, "reverb_type": 0, "reverb_mix": 0.15,
            ]),

            make(87, "Retune Duet", "A hard-tuned robot female doubled by a tuned layer a fifth up. Sing page: launch Duet.",
                 clips: "Duet|2|1|we be-long to the night -|0:0.5:72:0.8:0:0,0.5:0.5:70:0.8:0:0,1:0.5:68:0.8:0:0,1.5:0.5:67:0.8:0:0,2:0.5:65:0.8:0:0,2.5:1.5:67:0.8:1:0,4:3:65:0.8:1:0", [
                "tempo": 128, "clip_quant": 2, "sing_voice": 8, "sing_glide": 10, "sing_vib_depth": 0, "l1_tune_on": 1,
                "l1_tune_speed": 0, "l1_h1_on": 1, "l1_h1_semi": 7, "l1_h1_level": 0.5, "l1_level": 0.3, "reverb_type": 0,
                "reverb_mix": 0.2, "haas_on": 1, "haas_time": 12,
            ]),

            make(88, "Euphoria", "A trance anthem choir: a bright female lead with a full choir, shimmer and wide delays. Sing page: launch Euphoria.",
                 clips: "Euphoria|4|1|eu-pho-ri-a - take me high-er - - -|0:1:72:0.8:0:0,1:1:70:0.8:0:0,2:1:72:0.8:0:0,3:1:75:0.8:1:0.3,4:2:77:0.8:1:0.5,6:0.5:75:0.8:0:0,6.5:0.5:72:0.8:0:0,7:1:70:0.8:0:0,8:1:72:0.8:0:0,9:1:68:0.8:0:0,10:4:77:0.8:1:0.6,14:2:75:0.8:1:0.5", [
                "tempo": 138, "clip_quant": 2, "clip_follow": 1, "sing_voice": 1, "sing_choir": 1, "sing_glide": 160,
                "sing_vib_depth": 40, "reverb_type": 4, "reverb_mix": 0.4, "reverb_decay": 7, "delay_on": 1, "delay_sync": 3,
                "delay_feedback": 0.45, "delay_mix": 0.25, "delay_type": 1, "chorus_on": 1, "chorus_mode": 2, "chorus_mix": 0.35,
                "l1_level": 0.35, "l1_vowel_x": 0.45, "l1_vowel_y": 0.85, "l1_attack": 300, "l1_release": 1200, "l1_h1_on": 1,
                "l1_h1_semi": 12, "l1_h1_level": 0.4,
            ]),

            make(89, "Sunrise Anthem", "Uplifting choir chords pumped by a gated arpeggio; keys sing \"oh\" with the layers.",
                 clips: "Oh|4|0|oh|", [
                "tempo": 138, "clip_quant": 2, "clip_follow": 1, "sing_voice": 0, "sing_choir": 1, "sing_keys": 2,
                "arp_on": 1, "arp_mode": 12, "arp_rate": 7, "arp_gate": 0.5, "latch": 1, "arp_accent": 0.6,
                "reverb_type": 2, "reverb_mix": 0.35, "reverb_decay": 5, "delay_on": 1, "delay_sync": 3, "delay_feedback": 0.3,
                "delay_mix": 0.18,
            ]),

            make(90, "Hands Up Choir", "A big unison chant for the peak: a tenor-led choir sings \"oh, oh, oh\". Sing page: launch Peak.",
                 clips: "Peak|2|1|oh - oh - oh - - -|0:0.75:72:0.8:0:0,0.75:0.75:72:0.8:0:0,1.5:1:75:0.8:1:0.2,2.5:0.5:72:0.8:1:0,3:0.5:70:0.8:0:0,3.5:0.5:68:0.8:1:0,4:0.5:70:0.8:1:0,4.5:3:72:0.8:1:0.5", [
                "tempo": 138, "clip_quant": 2, "clip_follow": 1, "sing_voice": 5, "sing_choir": 1, "sing_glide": 100,
                "sing_vib_depth": 30, "reverb_type": 2, "reverb_mix": 0.35, "chorus_on": 1, "chorus_mode": 2, "chorus_mix": 0.3,
                "l1_on": 0, "sing_keys": 1,
            ]),

            make(91, "Heaven Gate", "Slow breathy angels that swell in and hang in the air. Keys sing \"ah\".",
                 clips: "Ah|4|0|ah|", [
                "tempo": 138, "clip_quant": 2, "clip_follow": 1, "sing_voice": 2, "sing_choir": 1, "sing_keys": 2,
                "sing_vib_delay": 800, "sing_vib_depth": 35, "sing_breath": 0.25, "l1_attack": 1500, "l1_release": 3000, "l1_level": 0.35,
                "l1_vowel_x": 0.5, "l1_vowel_y": 0.9, "l1_spread": 1, "reverb_type": 4, "reverb_mix": 0.5, "reverb_decay": 12,
            ]),

            make(92, "Trance Gate Angels", "A sixteenth-note gate chops a sustained choir: LFO 1, synced, drives the Singer level. Keys sing.",
                 wires: "lfo1>sing_level>0.350",
                 clips: "Ah|4|0|ah|", [
                "tempo": 138, "clip_quant": 2, "clip_follow": 1, "sing_voice": 1, "sing_choir": 1, "sing_keys": 1,
                "sing_level": 0.6, "lfo1_shape": 4, "lfo1_sync": 1, "lfo1_sync_rate": 16, "reverb_type": 2, "reverb_mix": 0.3,
                "delay_on": 1, "delay_sync": 3, "delay_feedback": 0.35, "delay_mix": 0.22,
            ]),

            make(93, "Afterglow", "A gentle euphoric lullaby for the comedown: a soft female voice with chorus and long echoes. Sing page: launch Glow.",
                 clips: "Glow|4|1|hold on to the af-ter-glow - -|0:1:68:0.8:0:0,1:0.5:67:0.8:0:0,1.5:0.5:65:0.8:0:0,2:1:67:0.8:0:0,3:0.5:68:0.8:0:0,3.5:0.5:70:0.8:0:0,4:1:72:0.8:1:0.3,5:3:68:0.8:1:0.5,8:6:65:0.8:1:0.6", [
                "tempo": 120, "clip_quant": 2, "clip_follow": 1, "sing_voice": 0, "sing_choir": 0.5, "sing_glide": 200,
                "sing_vib_depth": 35, "chorus_on": 1, "chorus_mode": 1, "chorus_mix": 0.4, "delay_on": 1, "delay_sync": 2,
                "delay_feedback": 0.5, "delay_mix": 0.25, "reverb_type": 2, "reverb_mix": 0.35, "l1_on": 0, "sing_keys": 1,
            ]),
            make(94, "Nebula Chord Choir", "CHORDS page: press Play. A lush 16-bar progression in D minor sung by a soft choir pad, with high density and a long legato blend.",
                 chords: "16|9401|0:4:0:0:0:0:0:0:0,4:4:1:0:0:0:0:0:0,8:4:6:0:0:0:0:0:0,12:4:0:0:0:0:0:0:0,16:4:5:0:0:0:0:0:0,20:4:1:0:0:0:0:0:0,24:4:4:0:0:0:0:0:0,28:4:0:0:0:0:0:0:0,32:4:0:0:0:0:0:0:0,36:4:1:0:0:0:0:0:0,40:4:6:0:0:0:0:0:0,44:4:5:0:0:0:0:0:0,48:4:0:0:0:0:0:0:0,52:4:1:0:0:0:0:0:0,56:4:4:0:0:0:0:0:0,60:4:0:0:0:0:0:0:0", [
                "key": 2, "scale": 2, "tempo": 90, "chord_density": 0.7, "chord_legato": 0.75, "chord_human": 0.3,
                "chord_natural": 0.35, "chord_bars": 2, "l1_vowel_x": 0.5, "l1_vowel_y": 0.85, "l1_attack": 500, "l1_release": 1600,
                "l1_level": 0.5, "l1_spread": 1, "reverb_type": 4, "reverb_mix": 0.4, "reverb_decay": 7,
            ]),

            make(95, "Supersaw Vocoder Anthem", "Pro vocoder with a supersaw carrier, 24 bands and sibilance. CHORDS: press Play for a trance progression in A minor.",
                 chords: "8|9501|0:4:0:0:0:0:0:0:0,4:4:4:0:0:0:0:0:0,8:4:0:0:0:0:0:0:0,12:4:1:0:0:0:0:0:0,16:2:4:0:0:0:0:0:0,18:4:0:0:0:0:0:0:0,22:4:4:0:0:0:0:0:0,26:2:4:0:0:0:0:0:0,28:4:0:0:0:0:0:0:0", [
                "key": 9, "scale": 2, "tempo": 138, "l1_engine": 3, "l1_voc_carrier": 3, "l1_voc_bands": 5,
                "l1_voc_sib": 0.5, "l1_voc_release": 60, "l1_voc_emph": 0.4, "l1_level": 0.6, "chord_density": 0.4, "chord_legato": 0.4,
                "chord_rhythm": 3, "reverb_type": 2, "reverb_mix": 0.3, "delay_on": 1, "delay_sync": 3, "delay_feedback": 0.35,
                "delay_mix": 0.2,
            ]),

            make(96, "Split Bass and Choir", "Key zones: an Orin-style deep layer below C4 and a bright choir above. Play bass with the left hand, chords with the right.", [
                "zones_on": 1, "l1_zone_hi": 59, "l1_engine": 1, "l1_vowel_x": 0.2, "l1_vowel_y": 0.3, "l1_level": 0.7,
                "l1_drive": 0.3, "l2_on": 1, "l2_zone_lo": 60, "l2_vowel_x": 0.6, "l2_vowel_y": 0.9, "l2_spread": 1,
                "l2_attack": 120, "l2_release": 900, "l2_level": 0.55, "reverb_type": 2, "reverb_mix": 0.3,
            ]),

            make(97, "Four Zone Ensemble", "Key zones split the keyboard four ways: bass, tenor, alto and a vocoder sparkle on top, each layer its own engine.", [
                "zones_on": 1, "l1_zone_hi": 47, "l2_on": 1, "l2_zone_lo": 48, "l2_zone_hi": 59, "l3_on": 1,
                "l3_zone_lo": 60, "l3_zone_hi": 71, "l4_on": 1, "l4_zone_lo": 72, "l1_engine": 1, "l2_engine": 0,
                "l3_engine": 2, "l4_engine": 3, "l1_level": 0.65, "l2_level": 0.55, "l3_level": 0.5, "l4_level": 0.45,
                "reverb_type": 2, "reverb_mix": 0.3,
            ]),

            make(98, "Whisper Vocoder", "A noise-carrier vocoder that whispers whatever you sing into Live input (or the vowel model), with slow release.", [
                "l1_engine": 3, "l1_voc_carrier": 4, "l1_voc_bands": 4, "l1_voc_release": 180, "l1_voc_attack": 5, "l1_voc_sib": 0.8,
                "l1_voc_width": 0.8, "l1_level": 0.75, "reverb_type": 1, "reverb_mix": 0.3,
            ]),

            make(99, "Frozen Spectrum Pad", "Vocoder with Freeze on: each note holds the vowel spectrum it started with. Long release, wide bands, shimmer.", [
                "l1_engine": 3, "l1_voc_freeze": 1, "l1_voc_bands": 3, "l1_voc_width": 0.9, "l1_voc_carrier": 3, "l1_attack": 600,
                "l1_release": 2500, "l1_level": 0.6, "reverb_type": 4, "reverb_mix": 0.45, "reverb_decay": 9,
            ]),

            make(100, "Robot Formant Shifter", "A pulse-carrier vocoder pushed up seven semitones in formant: small metal throats. LFO 1 sweeps the shift.",
                 wires: "lfo1>l1_voc_shift>0.300", [
                "l1_engine": 3, "l1_voc_carrier": 2, "l1_voc_shift": 7, "l1_voc_bands": 4, "l1_voc_emph": 0.6, "l1_level": 0.6,
                "lfo1_rate": 0.3, "reverb_type": 0, "reverb_mix": 0.2,
            ]),

            make(101, "Lo-Fi Chord Keys", "CHORDS: press Play. Mellow 7th chords in F major with heavy humanise and naturalise, like a played keyboard.",
                 chords: "8|10101|0:4:0:0:0:0:0:0:0,4:4:5:0:0:0:0:0:0,8:4:1:0:0:0:0:0:0,12:4:4:0:0:0:0:0:0,16:4:0:0:0:0:0:0:0,20:4:3:0:0:0:0:0:0,24:4:4:0:0:0:0:0:0,28:4:0:0:0:0:0:0:0", [
                "key": 5, "scale": 1, "tempo": 80, "chord_density": 0.3, "chord_human": 0.75, "chord_natural": 0.7,
                "chord_legato": 0.35, "l1_vowel_x": 0.3, "l1_vowel_y": 0.5, "l1_attack": 15, "l1_release": 500, "l1_level": 0.6,
                "chorus_on": 1, "chorus_mode": 1, "chorus_mix": 0.35, "reverb_type": 1, "reverb_mix": 0.25,
            ]),

            make(102, "Chord Arp Cascade", "The chord generator feeds the arpeggiator: rolling 16ths that follow the chords in E minor. CHORDS: press Play.",
                 chords: "8|10201|0:4:0:0:0:0:0:0:0,4:4:3:0:0:0:0:0:0,8:4:4:0:0:0:0:0:0,12:4:0:0:0:0:0:0:0,16:4:4:0:0:0:0:0:0,20:4:0:0:0:0:0:0:0,24:4:3:0:0:0:0:0:0,28:4:0:0:0:0:0:0:0", [
                "key": 4, "scale": 2, "tempo": 124, "arp_on": 1, "arp_mode": 1, "arp_rate": 7,
                "arp_octaves": 2, "arp_gate": 0.6, "chord_density": 0.45, "chord_legato": 0, "chord_bass": 0, "delay_on": 1,
                "delay_sync": 3, "delay_feedback": 0.3, "delay_mix": 0.2, "reverb_type": 2, "reverb_mix": 0.25,
            ]),

            make(103, "Sung Chord Progression", "Keys sing lyrics with the chords: each chord change sings the next syllable over the layers. CHORDS: press Play.",
                 clips: "Chant|4|1|ah oh ay ee oh ah ee oo|",
                 chords: "8|10301|0:4:0:0:0:0:0:0:0,4:4:5:0:0:0:0:0:0,8:4:2:0:0:0:0:0:0,12:4:5:0:0:0:0:0:0,16:4:3:0:0:0:0:0:0,20:4:4:0:0:0:0:0:0,24:4:4:0:0:0:0:0:0,28:4:0:0:0:0:0:0:0", [
                "key": 0, "scale": 1, "tempo": 100, "sing_keys": 2, "sing_voice": 1, "sing_choir": 0.8,
                "chord_density": 0.2, "chord_legato": 0.5, "l1_level": 0.4, "l1_attack": 200, "l1_release": 900, "reverb_type": 2,
                "reverb_mix": 0.35,
            ]),

            make(104, "Martian Broadcast", "A ring-modulated robot vocoder transmitting from orbit, through a walkie-talkie. Sing page: launch Broadcast.",
                 clips: "Broadcast|4|0|Attention, planet Earth. We come in peace. Initiate the final phase.|0:0.2654:48:0.85:0:0,0.2824:0.6082:48:0.7:0:0,0.9294:0.5198:48:0.7:0:0,1.906:0.6082:48:0.85:0:0,2.553:0.6082:48:0.7:0:0,3.2:0.4866:48:0.85:0:0,4.612:0.4092:48:0.85:0:0,5.047:0.6082:48:0.85:0:0,5.694:0.4092:48:0.85:0:0,6.129:0.6856:48:0.85:0:0,7.753:0.2654:48:0.85:0:0,8.035:0.4092:48:0.7:0:0,8.471:0.4866:48:0.7:0:0,8.988:0.5751:48:0.7:0:0,9.6:0.3096:48:0.85:0:0,9.929:0.4866:48:0.85:0:0,10.45:0.4424:48:0.7:0:0,10.92:0.8184:48:0.85:0:0", [
                "sing_voice": 10, "sing_level": 1, "sing_robot": 0.5, "sing_keys": 1, "l1_on": 0, "mic_model": 9,
                "spk_model": 6, "spk_mix": 0.5, "reverb_type": 3, "reverb_mix": 0.15,
            ]),

            make(105, "Saucer Choir", "Wobbly flying-saucer choir: a metal Centurion choir with an LFO on the formant. Keys sing \"oo\".",
                 wires: "lfo1>sing_formant>0.200",
                 clips: "Oo|4|1|oo|", [
                "sing_voice": 9, "sing_choir": 1, "sing_keys": 2, "sing_level": 0.9, "lfo1_rate": 4, "l1_engine": 3,
                "l1_voc_carrier": 1, "l1_level": 0.35, "reverb_type": 4, "reverb_mix": 0.4,
            ]),

            make(106, "Savanna Dawn Chords", "Warm open chords in G major pentatonic-rich colours, slow changes every two bars, wide reverb. CHORDS: press Play.",
                 chords: "16|10601|0:8:0:0:0:0:0:0:0,8:8:4:0:0:0:0:0:0,16:8:4:0:0:0:0:0:0,24:8:0:0:0:0:0:0:0,32:8:0:0:0:0:0:0:0,40:8:4:0:0:0:0:0:0,48:8:3:0:0:0:0:0:0,56:8:0:0:0:0:0:0:0", [
                "key": 7, "scale": 1, "tempo": 72, "chord_rhythm": 0, "chord_bars": 2, "chord_density": 0.55,
                "chord_legato": 0.8, "chord_human": 0.25, "l1_vowel_x": 0.7, "l1_vowel_y": 0.6, "l1_breath": 0.3, "l1_attack": 900,
                "l1_release": 2500, "l1_level": 0.55, "reverb_type": 4, "reverb_mix": 0.4, "reverb_decay": 8,
            ]),

            make(107, "Tribal Chant Zones", "Key zones: a low male chant layer on the left hand, a whistle-bright top layer on the right; drums welcome.", [
                "zones_on": 1, "l1_zone_hi": 55, "l2_on": 1, "l2_zone_lo": 56, "l1_vowel_x": 0.1, "l1_vowel_y": 0.2,
                "l1_level": 0.7, "l2_vowel_x": 0.95, "l2_vowel_y": 0.95, "l2_level": 0.45, "l2_attack": 30, "reverb_type": 1,
                "reverb_mix": 0.3,
            ]),

            make(108, "Long Form 128", "A 128-bar progression in C minor with mixed chord rhythm: verses, a bridge and returns, for long arrangements. CHORDS: press Play.",
                 chords: "128|10801|0:4:0:0:0:0:0:0:0,4:4:3:0:0:0:0:0:0,8:2:4:0:0:0:0:0:0,10:8:2:0:0:0:0:0:0,18:4:1:0:0:0:0:0:0,22:4:4:0:0:0:0:0:0,26:4:4:0:0:0:0:0:0,30:2:0:0:0:0:0:0:0,32:4:0:0:0:0:0:0:0,36:4:3:0:0:0:0:0:0,40:2:6:0:0:0:0:0:0,42:8:2:0:0:0:0:0:0,50:4:3:0:0:0:0:0:0,54:4:6:0:0:0:0:0:0,58:4:4:0:0:0:0:0:0,62:2:0:0:0:0:0:0:0,64:4:5:0:0:0:0:0:0,68:4:4:0:0:0:0:0:0,72:2:0:0:0:0:0:0:0,74:2:5:0:0:0:0:0:0,76:2:3:0:0:0:0:0:0,78:4:0:0:0:0:0:0:0,82:4:5:0:0:0:0:0:0,86:4:4:0:0:0:0:0:0,90:4:1:0:0:0:0:0:0,94:2:4:0:0:0:0:0:0,96:4:0:0:0:0:0:0:0,100:4:1:0:0:0:0:0:0,104:2:2:0:0:0:0:0:0,106:8:4:0:0:0:0:0:0,114:4:1:0:0:0:0:0:0,118:4:4:0:0:0:0:0:0,122:4:4:0:0:0:0:0:0,126:2:0:0:0:0:0:0:0,128:4:5:0:0:0:0:0:0,132:8:3:0:0:0:0:0:0,140:4:5:0:0:0:0:0:0,144:2:1:0:0:0:0:0:0,146:8:4:0:0:0:0:0:0,154:4:5:0:0:0:0:0:0,158:2:4:0:0:0:0:0:0,160:4:5:0:0:0:0:0:0,164:4:2:0:0:0:0:0:0,168:2:2:0:0:0:0:0:0,170:2:0:0:0:0:0:0:0,172:2:3:0:0:0:0:0:0,174:4:0:0:0:0:0:0:0,178:4:5:0:0:0:0:0:0,182:4:6:0:0:0:0:0:0,186:4:1:0:0:0:0:0:0,190:2:4:0:0:0:0:0:0,192:4:0:0:0:0:0:0:0,196:4:1:0:0:0:0:0:0,200:2:4:0:0:0:0:0:0,202:8:4:0:0:0:0:0:0,210:4:3:0:0:0:0:0:0,214:4:6:0:0:0:0:0:0,218:4:4:0:0:0:0:0:0,222:2:0:0:0:0:0:0:0,224:4:0:0:0:0:0:0:0,228:4:1:0:0:0:0:0:0,232:2:6:0:0:0:0:0:0,234:8:4:0:0:0:0:0:0,242:4:3:0:0:0:0:0:0,246:4:4:0:0:0:0:0:0,250:4:4:0:0:0:0:0:0,254:2:0:0:0:0:0:0:0,256:4:0:0:0:0:0:0:0,260:4:1:0:0:0:0:0:0,264:2:6:0:0:0:0:0:0,266:8:4:0:0:0:0:0:0,274:4:3:0:0:0:0:0:0,278:4:4:0:0:0:0:0:0,282:4:4:0:0:0:0:0:0,286:2:0:0:0:0:0:0:0,288:4:0:0:0:0:0:0:0,292:4:1:0:0:0:0:0:0,296:2:4:0:0:0:0:0:0,298:8:2:0:0:0:0:0:0,306:4:3:0:0:0:0:0:0,310:4:2:0:0:0:0:0:0,314:4:4:0:0:0:0:0:0,318:2:0:0:0:0:0:0:0,320:4:5:0:0:0:0:0:0,324:4:4:0:0:0:0:0:0,328:2:5:0:0:0:0:0:0,330:2:0:0:0:0:0:0:0,332:2:3:0:0:0:0:0:0,334:4:0:0:0:0:0:0:0,338:4:5:0:0:0:0:0:0,342:4:6:0:0:0:0:0:0,346:4:1:0:0:0:0:0:0,350:2:3:0:0:0:0:0:0,352:4:5:0:0:0:0:0:0,356:4:6:0:0:0:0:0:0,360:2:5:0:0:0:0:0:0,362:2:0:0:0:0:0:0:0,364:2:3:0:0:0:0:0:0,366:4:2:0:0:0:0:0:0,370:4:0:0:0:0:0:0:0,374:4:4:0:0:0:0:0:0,378:4:1:0:0:0:0:0:0,382:2:3:0:0:0:0:0:0,384:4:5:0:0:0:0:0:0,388:8:1:0:0:0:0:0:0,396:4:0:0:0:0:0:0:0,400:2:3:0:0:0:0:0:0,402:8:4:0:0:0:0:0:0,410:4:5:0:0:0:0:0:0,414:2:4:0:0:0:0:0:0,416:4:5:0:0:0:0:0:0,420:8:1:0:0:0:0:0:0,428:4:5:0:0:0:0:0:0,432:2:1:0:0:0:0:0:0,434:8:6:0:0:0:0:0:0,442:4:5:0:0:0:0:0:0,446:2:4:0:0:0:0:0:0,448:4:0:0:0:0:0:0:0,452:4:1:0:0:0:0:0:0,456:2:2:0:0:0:0:0:0,458:8:4:0:0:0:0:0:0,466:4:1:0:0:0:0:0:0,470:4:6:0:0:0:0:0:0,474:4:4:0:0:0:0:0:0,478:2:0:0:0:0:0:0:0,480:4:0:0:0:0:0:0:0,484:4:1:0:0:0:0:0:0,488:2:6:0:0:0:0:0:0,490:8:4:0:0:0:0:0:0,498:4:1:0:0:0:0:0:0,502:4:4:0:0:0:0:0:0,506:4:4:0:0:0:0:0:0,510:2:0:0:0:0:0:0:0", [
                "key": 0, "scale": 2, "tempo": 120, "chord_bars": 5, "chord_rhythm": 3, "chord_density": 0.35,
                "chord_legato": 0.5, "chord_human": 0.2, "l1_attack": 80, "l1_release": 900, "l1_level": 0.55, "reverb_type": 2,
                "reverb_mix": 0.3,
            ]),

            make(109, "Vocoder Strings Split", "Two vocoders split at C4: a slow-release supersaw string section below, a crisp pulse vocoder lead above.", [
                "zones_on": 1, "l1_zone_hi": 59, "l2_on": 1, "l2_zone_lo": 60, "l1_engine": 3, "l2_engine": 3,
                "l1_voc_carrier": 3, "l1_voc_release": 250, "l1_voc_width": 0.85, "l1_level": 0.55, "l1_attack": 300, "l1_release": 1500,
                "l2_voc_carrier": 2, "l2_voc_attack": 1, "l2_voc_release": 20, "l2_voc_sib": 0.6, "l2_voc_bands": 5, "l2_level": 0.5,
                "reverb_type": 2, "reverb_mix": 0.3,
            ]),
        ]
    }
}
