// Vektur Vocal - JavaScript port of the C++ engine (DSP/), for the web test version.
// Dream Music Temple. Keep in step with DSP/*.hpp and DSP/*.cpp.
// Runs inside an AudioWorklet; the page also loads it to read the parameter table and draw the EQ curve.
'use strict';

const kPi = Math.PI, kTwoPi = 2 * Math.PI;
const clampf = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v);
const lerp = (a, b, t) => a + (b - a) * t;
const dbToLin = (db) => Math.pow(10, db * 0.05);
const linToDb = (l) => 20 * Math.log10(Math.max(l, 1e-9));
const semisToRatio = (s) => Math.pow(2, s / 12);
const midiToHz = (m) => 440 * Math.pow(2, (m - 69) / 12);
const onePoleCoef = (seconds, rate) => (seconds <= 0 ? 1 : 1 - Math.exp(-1 / (seconds * rate)));
const undenorm = (v) => (Math.abs(v) < 1e-20 ? 0 : v);

class Rng {
  constructor() { this.s = 0x9e3779b9; }
  seed(v) { this.s = (v >>> 0) || 0x9e3779b9; }
  next() {
    let s = this.s;
    s = (s ^ (s << 13)) >>> 0;
    s = (s ^ (s >>> 17)) >>> 0;
    s = (s ^ (s << 5)) >>> 0;
    this.s = s;
    return s;
  }
  uni() { return (this.next() >>> 8) * (1 / 16777216); }
  bi() { return this.uni() * 2 - 1; }
}

// ---------------------------------------------------------------- parameters

const kNumLayers = 4, kLayerStride = 100, kGlobalBase = 1000, kNumHarm = 4;
const L = {
  On: 0, Engine: 1, Level: 2, Pan: 3, VowelX: 4, VowelY: 5, FormantShift: 6, Breath: 7, Tense: 8,
  ShapeA: 9, ShapeB: 10, Throat: 11, Nasal: 12, Attack: 13, Decay: 14, Sustain: 15, Release: 16,
  TuneOn: 17, TuneSpeed: 18, Human: 19, Octave: 20, Semi: 21, Fine: 22,
  H1On: 23, H1Semi: 24, H1Fine: 25, H1Level: 26,
  Spread: 39, LowCut: 40, HighCut: 41, Drive: 42, FaceFollow: 43, BendOn: 44, VocSource: 45, ZoneLo: 46, ZoneHi: 47,
  VocBands: 48, VocAttack: 49, VocRelease: 50, VocWidth: 51, VocSib: 52, VocShift: 53, VocCarrier: 54, VocFreeze: 55, VocEmph: 56, Count: 57,
};
const G = {
  Master: 0, Key: 1, Scale: 2, Glide: 3, VibRate: 4, VibDepth: 5, VibDelay: 6, BendRange: 7, Mono: 8, VowelSeqOn: 9,
  MicModel: 10, MicProx: 11, MicDrive: 12,
  EqOn: 20, Eq1Freq: 21, Eq1Gain: 22, Eq1Q: 23,
  DeEssOn: 40, DeEssFreq: 41, DeEssThresh: 42, DeEssRange: 43,
  PopOn: 45, PopCutoff: 46, PopSens: 47,
  DlyOn: 50, DlyType: 51, DlyTime: 52, DlySync: 53, DlyFeedback: 54, DlyTone: 55, DlyMix: 56,
  RevOn: 60, RevType: 61, RevPreDelay: 62, RevDecay: 63, RevSize: 64, RevDamp: 65, RevMix: 66,
  LimiterOn: 70, Latch: 71, InputLevel: 72, ScaleLock: 73,
  ChorusOn: 75, ChorusMode: 76, ChorusMix: 77,
  SpecOn: 80, SpecMode: 81, SpecAmount: 82, SpecFreeze: 83, SpecMix: 84,
  GranOn: 90, GranSize: 91, GranDensity: 92, GranPitch: 93, GranSpray: 94, GranReverse: 95, GranMix: 96,
  GlitchOn: 100, GlitchDiv: 101, GlitchChance: 102, GlitchCrush: 103, GlitchMix: 104,
  HaasOn: 110, HaasTime: 111, Tempo: 112,
  VecOn: 115, VecX: 116, VecY: 117, VecLen: 118,
  SpkModel: 120, SpkDrive: 121, SpkMix: 122,
  ArpOn: 130, ArpMode: 131, ArpRate: 132, ArpOctaves: 133, ArpOctMode: 134, ArpGate: 135, ArpSwing: 136, ArpSteps: 137,
  ArpProb: 138, ArpRatchet: 139, ArpRatchetProb: 140, ArpAccent: 141, ArpHumanize: 142, ArpRepeat: 143,
  ArpStep1: 150, Lfo1Shape: 170,
  SingOn: 220, SingLevel: 221, SingVoice: 222, SingGlide: 223, SingVibRate: 224, SingVibDepth: 225, SingVibDelay: 226, SingChoir: 227,
  SingFormant: 228, SingBreath: 229, SingRobot: 230, SingArtic: 231, SingPan: 232, SingHuman: 233, SingKeys: 234, ClipQuant: 235, ClipFollow: 236,
  ChordHuman: 240, ChordDensity: 241, ChordNatural: 242, ChordLegato: 243, ChordOctave: 244, ChordBass: 245, ChordBars: 246, ChordRhythm: 247,
  ZonesOn: 250, Tuning: 251, Polyphony: 252,
  Count: 260,
};
const E = { Formant: 0, Articulatory: 1, FOF: 2, Vocoder: 3 };
const M = { Mic: 0, Pop: 1, DeEss: 2, Eq: 3, Chorus: 4, Spectral: 5, Granular: 6, Glitch: 7, Delay: 8, Reverb: 9, Haas: 10, Speaker: 11, Count: 12 };
const CHAIN_NAMES = ['Microphone', 'Pop tamer', 'De-esser', 'Equaliser', 'Chorus', 'Spectral', 'Granular', 'Glitch', 'Delay', 'Reverb', 'Haas', 'Speaker'];
const DEFAULT_CHAIN = [M.Mic, M.Pop, M.DeEss, M.Eq, M.Speaker, M.Chorus, M.Spectral, M.Granular, M.Glitch, M.Delay, M.Reverb, M.Haas];
const MIC_LABELS = ['Off', 'Tube Condenser', 'Ribbon', 'Broadcast Dynamic', 'FET Condenser', 'Old Telephone', 'Classic Dynamic', 'Small Condenser',
  'Vintage Crystal', 'Walkie-Talkie', 'Contact Piezo', 'Tin Can', 'Lavalier', 'Bullet'];
const SPK_LABELS = ['Off', 'Studio Monitor', 'Guitar Cab', 'Hi-Fi', 'Tube Radio', 'Old TV', 'Pocket Radio', 'Laptop Speaker',
  'Megaphone', 'Smartphone', 'PA Horn', 'Bass Cabinet', 'Jukebox', 'Intercom', 'Rotary'];
const ARP_MODES = ['Up', 'Down', 'Up-Down', 'Down-Up', 'Up-Down Repeat', 'As Played', 'Random', 'Random Walk', 'Converge', 'Diverge', 'Thumb', 'Pinky', 'Chord'];
const kNumLfos = 6, kLfoStride = 8, kLfoTable = 256, kMaxWires = 64, kMaxLfoNodes = 32;
const LF = { Shape: 0, Rate: 1, Sync: 2, SyncRate: 3, Phase: 4, Hold: 5, Retrig: 6 };
const LS = { Sine: 0, Triangle: 1, SawUp: 2, SawDown: 3, Square: 4, Pulse: 5, Noise: 6, SampleHold: 7, Custom: 8 };
const lfoParam = (l, p) => G.Lfo1Shape + l * kLfoStride + p;
const LFO_SHAPES = ['Sine', 'Triangle', 'Saw Up', 'Saw Down', 'Square', 'Pulse', 'Noise', 'Sample & Hold', 'Custom'];
const LFO_SYNC_RATES = ['32/1', '16/1', '8/1', '4/1', '2/1', '1/1', '1/2 D', '1/2', '1/2 T', '1/4 D', '1/4', '1/4 T', '1/8 D', '1/8', '1/8 T', '1/16 D', '1/16', '1/16 T', '1/32', '1/32 T'];
const LFO_SYNC_BEATS = [128, 64, 32, 16, 8, 4, 3, 2, 4 / 3, 1.5, 1, 2 / 3, 0.75, 0.5, 1 / 3, 0.375, 0.25, 1 / 6, 0.125, 1 / 12];
// Modulation sources (ids saved in presets).
const MOD_SOURCES = ['lfo1', 'lfo2', 'lfo3', 'lfo4', 'lfo5', 'lfo6', 'modwheel', 'pressure', 'bend', 'velocity', 'note', 'vecx', 'vecy', 'random'];
const MS = { ModWheel: 6, Pressure: 7, Bend: 8, Velocity: 9, Note: 10, VecX: 11, VecY: 12, Random: 13, Count: 14 };
const TUNING_RATIOS = [1, 432 / 440, 444 / 440];
const ARP_RATES = ['1/1', '1/2', '1/4', '1/4 T', '1/8', '1/8 D', '1/8 T', '1/16', '1/16 D', '1/16 T', '1/32'];
const U = { Generic: 0, Bool: 1, Indexed: 2, Hz: 3, dB: 4, Ms: 5, Sec: 6, Percent: 7, Semis: 8, Cents: 9, Note: 10 };
const SCALES = [{"name": "Chromatic", "mask": 4095}, {"name": "Major (Ionian)", "mask": 2741}, {"name": "Natural Minor (Aeolian)", "mask": 1453}, {"name": "Major Pentatonic", "mask": 661}, {"name": "Minor Pentatonic", "mask": 1193}, {"name": "Dorian", "mask": 1709}, {"name": "Harmonic Minor", "mask": 2477}, {"name": "Melodic Minor", "mask": 2733}, {"name": "Phrygian", "mask": 1451}, {"name": "Lydian", "mask": 2773}, {"name": "Mixolydian", "mask": 1717}, {"name": "Locrian", "mask": 1387}, {"name": "Blues", "mask": 1257}, {"name": "Major Blues", "mask": 669}, {"name": "Harmonic Major", "mask": 2485}, {"name": "Lydian Dominant", "mask": 1749}, {"name": "Altered (Super Locrian)", "mask": 1371}, {"name": "Phrygian Dominant", "mask": 1459}, {"name": "Double Harmonic", "mask": 2483}, {"name": "Hungarian Minor", "mask": 2509}, {"name": "Hungarian Major", "mask": 1753}, {"name": "Neapolitan Major", "mask": 2731}, {"name": "Neapolitan Minor", "mask": 2475}, {"name": "Persian", "mask": 2419}, {"name": "Enigmatic", "mask": 3411}, {"name": "Romanian Minor", "mask": 1741}, {"name": "Whole Tone", "mask": 1365}, {"name": "Diminished (Whole-Half)", "mask": 2925}, {"name": "Diminished (Half-Whole)", "mask": 1755}, {"name": "Augmented", "mask": 2457}, {"name": "Prometheus", "mask": 1621}, {"name": "Bebop Dominant", "mask": 3765}, {"name": "Bebop Major", "mask": 2997}, {"name": "Spanish 8-Tone", "mask": 1403}, {"name": "Hirajoshi", "mask": 397}, {"name": "In Sen", "mask": 1187}, {"name": "Iwato", "mask": 1123}, {"name": "Kumoi", "mask": 653}, {"name": "Yo", "mask": 677}, {"name": "Ryukyu", "mask": 2225}, {"name": "Pelog", "mask": 395}, {"name": "Egyptian", "mask": 1189}, {"name": "Chinese", "mask": 2257}, {"name": "Major Triad", "mask": 145}, {"name": "Minor Triad", "mask": 137}, {"name": "Fifths Only", "mask": 129}];
const kNumParams = kNumLayers * L.Count + G.Count;
const layerIndex = (layer, p) => layer * L.Count + p;
const globalIndex = (g) => kNumLayers * L.Count + g;
const layerAddress = (layer, p) => layer * kLayerStride + p;
const globalAddress = (g) => kGlobalBase + g;
function addressToIndex(a) {
  if (a >= kGlobalBase) { const g = a - kGlobalBase; return g >= 0 && g < G.Count ? globalIndex(g) : -1; }
  const l = Math.floor(a / kLayerStride), p = a % kLayerStride;
  return l < kNumLayers && p < L.Count ? layerIndex(l, p) : -1;
}

function buildParamTable() {
  const t = [];
  const add = (address, identifier, name, min, max, def, unit, labels = []) =>
    t.push({ address, identifier, name, min, max, def, unit, labels });
  const engines = ['Formant', 'Articulatory', 'FOF Grain', 'Vocoder'];
  for (let l = 0; l < kNumLayers; ++l) {
    const p = 'l' + (l + 1) + '_', n = 'L' + (l + 1) + ' ';
    const A = (i) => layerAddress(l, i);
    add(A(L.On), p + 'on', n + 'On', 0, 1, l === 0 ? 1 : 0, U.Bool);
    add(A(L.Engine), p + 'engine', n + 'Engine', 0, 3, l, U.Indexed, engines);
    add(A(L.Level), p + 'level', n + 'Level', 0, 1, 0.7, U.Percent);
    add(A(L.Pan), p + 'pan', n + 'Pan', -1, 1, 0, U.Generic);
    add(A(L.VowelX), p + 'vowel_x', n + 'Vowel X', 0, 1, 0.5, U.Percent);
    add(A(L.VowelY), p + 'vowel_y', n + 'Vowel Y', 0, 1, 0.9, U.Percent);
    add(A(L.FormantShift), p + 'formant_shift', n + 'Formant Shift', -12, 12, 0, U.Semis);
    add(A(L.Breath), p + 'breath', n + 'Breath', 0, 1, 0.15, U.Percent);
    add(A(L.Tense), p + 'tense', n + 'Tense', 0, 1, 0.55, U.Percent);
    add(A(L.ShapeA), p + 'shape_a', n + 'Shape A', 0, 1, 0.5, U.Percent);
    add(A(L.ShapeB), p + 'shape_b', n + 'Shape B', 0, 1, 0.3, U.Percent);
    add(A(L.Throat), p + 'throat', n + 'Throat Size', 0.5, 2.5, 1.0, U.Generic);
    add(A(L.Nasal), p + 'nasal', n + 'Nasal', 0, 1, 0, U.Percent);
    add(A(L.Attack), p + 'attack', n + 'Attack', 1, 4000, 40, U.Ms);
    add(A(L.Decay), p + 'decay', n + 'Decay', 1, 4000, 200, U.Ms);
    add(A(L.Sustain), p + 'sustain', n + 'Sustain', 0, 1, 0.85, U.Percent);
    add(A(L.Release), p + 'release', n + 'Release', 1, 8000, 250, U.Ms);
    add(A(L.TuneOn), p + 'tune_on', n + 'Autotune', 0, 1, 0, U.Bool);
    add(A(L.TuneSpeed), p + 'tune_speed', n + 'Autotune Speed', 0, 400, 20, U.Ms);
    add(A(L.Human), p + 'human', n + 'Humanise', 0, 1, 0.25, U.Percent);
    add(A(L.Octave), p + 'octave', n + 'Octave', -3, 3, 0, U.Generic);
    add(A(L.Semi), p + 'semi', n + 'Semitone', -12, 12, 0, U.Semis);
    add(A(L.Fine), p + 'fine', n + 'Fine', -100, 100, 0, U.Cents);
    const hn = ['Up 1', 'Up 2', 'Down 1', 'Down 2'], hs = [12, 7, 12, 5];
    for (let h = 0; h < kNumHarm; ++h) {
      const hp = p + 'h' + (h + 1) + '_', hname = n + hn[h] + ' ';
      add(A(L.H1On + h * 4), hp + 'on', hname + 'On', 0, 1, 0, U.Bool);
      add(A(L.H1Semi + h * 4), hp + 'semi', hname + 'Interval', 0, 36, hs[h], U.Semis);
      add(A(L.H1Fine + h * 4), hp + 'fine', hname + 'Fine', -50, 50, 0, U.Cents);
      add(A(L.H1Level + h * 4), hp + 'level', hname + 'Level', 0, 1, 0.6, U.Percent);
    }
    add(A(L.Spread), p + 'spread', n + 'Spread', 0, 1, 0.3, U.Percent);
    add(A(L.LowCut), p + 'low_cut', n + 'Low Cut', 20, 2000, 20, U.Hz);
    add(A(L.HighCut), p + 'high_cut', n + 'High Cut', 500, 20000, 20000, U.Hz);
    add(A(L.Drive), p + 'drive', n + 'Drive', 0, 1, 0, U.Percent);
    add(A(L.FaceFollow), p + 'face', n + 'Follow Face', 0, 1, l < 2 ? 1 : 0, U.Bool);
    add(A(L.BendOn), p + 'bend_on', n + 'Pitch Bend', 0, 1, 1, U.Bool);
    add(A(L.VocSource), p + 'voc_source', n + 'Vocoder Source', 0, 1, 0, U.Indexed, ['Vowel model', 'Audio input']);
    add(A(L.ZoneLo), p + 'zone_lo', n + 'Key Zone Low', 0, 127, 0, U.Note);
    add(A(L.ZoneHi), p + 'zone_hi', n + 'Key Zone High', 0, 127, 127, U.Note);
    add(A(L.VocBands), p + 'voc_bands', n + 'Vocoder Bands', 0, 5, 0, U.Indexed, ['Shape A', '8', '12', '16', '20', '24']);
    add(A(L.VocAttack), p + 'voc_attack', n + 'Vocoder Attack', 0.5, 200, 2, U.Ms);
    add(A(L.VocRelease), p + 'voc_release', n + 'Vocoder Release', 1, 1000, 2, U.Ms);
    add(A(L.VocWidth), p + 'voc_width', n + 'Vocoder Band Width', 0, 1, 0.55, U.Percent);
    add(A(L.VocSib), p + 'voc_sib', n + 'Vocoder Sibilance', 0, 1, 0, U.Percent);
    add(A(L.VocShift), p + 'voc_shift', n + 'Vocoder Formant Shift', -12, 12, 0, U.Semis);
    add(A(L.VocCarrier), p + 'voc_carrier', n + 'Vocoder Carrier', 0, 4, 0, U.Indexed, ['Shape B', 'Saw', 'Pulse', 'Supersaw', 'Noise']);
    add(A(L.VocFreeze), p + 'voc_freeze', n + 'Vocoder Freeze', 0, 1, 0, U.Bool);
    add(A(L.VocEmph), p + 'voc_emph', n + 'Vocoder Emphasis', 0, 1, 0, U.Percent);
  }
  const Gd = globalAddress;
  add(Gd(G.Master), 'master', 'Master Volume', 0, 1, 0.75, U.Percent);
  add(Gd(G.Key), 'key', 'Key', 0, 11, 2, U.Indexed, ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']);
  add(Gd(G.Scale), 'scale', 'Scale', 0, SCALES.length - 1, 2, U.Indexed, SCALES.map((x) => x.name));
  add(Gd(G.Glide), 'glide', 'Glide', 0, 2000, 0, U.Ms);
  add(Gd(G.VibRate), 'vib_rate', 'Vibrato Rate', 0.1, 12, 5.5, U.Hz);
  add(Gd(G.VibDepth), 'vib_depth', 'Vibrato Depth', 0, 100, 12, U.Cents);
  add(Gd(G.VibDelay), 'vib_delay', 'Vibrato Delay', 0, 2000, 250, U.Ms);
  add(Gd(G.BendRange), 'bend_range', 'Bend Range', 0, 48, 2, U.Semis);
  add(Gd(G.Mono), 'mono', 'Mono Legato', 0, 1, 0, U.Bool);
  add(Gd(G.VowelSeqOn), 'vowel_seq_on', 'Vowel Sequence', 0, 1, 0, U.Bool);
  add(Gd(G.MicModel), 'mic_model', 'Microphone', 0, 13, 0, U.Indexed, MIC_LABELS);
  add(Gd(G.MicProx), 'mic_prox', 'Mic Proximity', 0, 1, 0.3, U.Percent);
  add(Gd(G.MicDrive), 'mic_drive', 'Mic Drive', 0, 1, 0.15, U.Percent);
  add(Gd(G.EqOn), 'eq_on', 'EQ', 0, 1, 1, U.Bool);
  const ef = [80, 250, 1200, 2400, 5800, 12000], en = ['Low Cut', 'Bell 2', 'Bell 3', 'Bell 4', 'Bell 5', 'High Shelf'];
  for (let b = 0; b < 6; ++b) {
    const id = 'eq' + (b + 1) + '_', nm = 'EQ ' + en[b] + ' ';
    add(Gd(G.Eq1Freq + b * 3), id + 'freq', nm + 'Freq', 20, 20000, ef[b], U.Hz);
    add(Gd(G.Eq1Gain + b * 3), id + 'gain', nm + 'Gain', -18, 18, 0, U.dB);
    add(Gd(G.Eq1Q + b * 3), id + 'q', nm + 'Q', 0.3, 8, b === 0 || b === 5 ? 0.7 : 1.0, U.Generic);
  }
  add(Gd(G.DeEssOn), 'deess_on', 'De-esser', 0, 1, 1, U.Bool);
  add(Gd(G.DeEssFreq), 'deess_freq', 'De-esser Freq', 2000, 12000, 6500, U.Hz);
  add(Gd(G.DeEssThresh), 'deess_thresh', 'De-esser Threshold', -60, 0, -28, U.dB);
  add(Gd(G.DeEssRange), 'deess_range', 'De-esser Range', 0, 24, 9, U.dB);
  add(Gd(G.PopOn), 'pop_on', 'Pop Tamer', 0, 1, 1, U.Bool);
  add(Gd(G.PopCutoff), 'pop_cutoff', 'Pop Tamer Cutoff', 40, 300, 110, U.Hz);
  add(Gd(G.PopSens), 'pop_sens', 'Pop Tamer Sensitivity', 0, 1, 0.5, U.Percent);
  add(Gd(G.DlyOn), 'delay_on', 'Delay', 0, 1, 0, U.Bool);
  add(Gd(G.DlyType), 'delay_type', 'Delay Type', 0, 3, 0, U.Indexed, ['Tape', 'Ping-pong', 'Bucket', 'Formant']);
  add(Gd(G.DlyTime), 'delay_time', 'Delay Time', 10, 2000, 375, U.Ms);
  add(Gd(G.DlySync), 'delay_sync', 'Delay Sync', 0, 6, 0, U.Indexed,
    ['Free', '1/2', '1/4', '1/8 dotted', '1/8', '1/8 triplet', '1/16']);
  add(Gd(G.DlyFeedback), 'delay_feedback', 'Delay Feedback', 0, 0.95, 0.35, U.Percent);
  add(Gd(G.DlyTone), 'delay_tone', 'Delay Tone', 400, 16000, 4200, U.Hz);
  add(Gd(G.DlyMix), 'delay_mix', 'Delay Mix', 0, 1, 0.2, U.Percent);
  add(Gd(G.RevOn), 'reverb_on', 'Reverb', 0, 1, 1, U.Bool);
  add(Gd(G.RevType), 'reverb_type', 'Reverb Type', 0, 5, 2, U.Indexed,
    ['Plate', 'Chamber', 'Hall', 'Spring', 'Shimmer', 'Cathedral']);
  add(Gd(G.RevPreDelay), 'reverb_predelay', 'Reverb Pre-delay', 0, 200, 20, U.Ms);
  add(Gd(G.RevDecay), 'reverb_decay', 'Reverb Decay', 0.2, 20, 2.8, U.Sec);
  add(Gd(G.RevSize), 'reverb_size', 'Reverb Size', 0, 1, 0.6, U.Percent);
  add(Gd(G.RevDamp), 'reverb_damp', 'Reverb Damping', 0, 1, 0.4, U.Percent);
  add(Gd(G.RevMix), 'reverb_mix', 'Reverb Mix', 0, 1, 0.22, U.Percent);
  add(Gd(G.LimiterOn), 'limiter_on', 'Limiter', 0, 1, 1, U.Bool);
  add(Gd(G.Latch), 'latch', 'Keyboard Latch', 0, 1, 0, U.Bool);
  add(Gd(G.ScaleLock), 'scale_lock', 'Scale Lock', 0, 2, 0, U.Indexed, ['Off', 'Block', 'Snap']);
  add(Gd(G.InputLevel), 'input_level', 'Audio Input Level', 0, 1, 0.8, U.Percent);
  add(Gd(G.ChorusOn), 'chorus_on', 'Chorus', 0, 1, 0, U.Bool);
  add(Gd(G.ChorusMode), 'chorus_mode', 'Chorus Mode', 0, 2, 0, U.Indexed, ['I', 'II', 'I + II']);
  add(Gd(G.ChorusMix), 'chorus_mix', 'Chorus Mix', 0, 1, 0.5, U.Percent);
  add(Gd(G.SpecOn), 'spectral_on', 'Spectral', 0, 1, 0, U.Bool);
  add(Gd(G.SpecMode), 'spectral_mode', 'Spectral Mode', 0, 4, 0, U.Indexed, ['Blur', 'Shift', 'Robot', 'Whisper', 'Gate']);
  add(Gd(G.SpecAmount), 'spectral_amount', 'Spectral Amount', 0, 1, 0.5, U.Percent);
  add(Gd(G.SpecFreeze), 'spectral_freeze', 'Spectral Freeze', 0, 1, 0, U.Bool);
  add(Gd(G.SpecMix), 'spectral_mix', 'Spectral Mix', 0, 1, 0.5, U.Percent);
  add(Gd(G.GranOn), 'granular_on', 'Granular', 0, 1, 0, U.Bool);
  add(Gd(G.GranSize), 'granular_size', 'Grain Size', 10, 500, 90, U.Ms);
  add(Gd(G.GranDensity), 'granular_density', 'Grain Density', 1, 100, 20, U.Hz);
  add(Gd(G.GranPitch), 'granular_pitch', 'Grain Pitch', -24, 24, 0, U.Semis);
  add(Gd(G.GranSpray), 'granular_spray', 'Grain Spray', 0, 1, 0.3, U.Percent);
  add(Gd(G.GranReverse), 'granular_reverse', 'Grain Reverse', 0, 1, 0, U.Percent);
  add(Gd(G.GranMix), 'granular_mix', 'Granular Mix', 0, 1, 0.4, U.Percent);
  add(Gd(G.GlitchOn), 'glitch_on', 'Glitch', 0, 1, 0, U.Bool);
  add(Gd(G.GlitchDiv), 'glitch_div', 'Glitch Division', 0, 3, 2, U.Indexed, ['1/4', '1/8', '1/16', '1/32']);
  add(Gd(G.GlitchChance), 'glitch_chance', 'Glitch Chance', 0, 1, 0.3, U.Percent);
  add(Gd(G.GlitchCrush), 'glitch_crush', 'Glitch Crush', 0, 1, 0, U.Percent);
  add(Gd(G.GlitchMix), 'glitch_mix', 'Glitch Mix', 0, 1, 1, U.Percent);
  add(Gd(G.HaasOn), 'haas_on', 'Haas', 0, 1, 0, U.Bool);
  add(Gd(G.HaasTime), 'haas_time', 'Haas Delay', 0, 40, 12, U.Ms);
  add(Gd(G.Tempo), 'tempo', 'Tempo', 40, 300, 120, U.Generic);
  add(Gd(G.VecOn), 'vec_on', 'Vectors', 0, 1, 0, U.Bool);
  add(Gd(G.VecX), 'vec_x', 'Vector X', 0, 1, 0.5, U.Percent);
  add(Gd(G.VecY), 'vec_y', 'Vector Y', 0, 1, 0.5, U.Percent);
  add(Gd(G.VecLen), 'vec_len', 'Vector Record Length', 0, 3, 1, U.Indexed, ['1 bar', '4 bars', '8 bars', '16 bars']);
  add(Gd(G.SpkModel), 'spk_model', 'Speaker', 0, 14, 0, U.Indexed, SPK_LABELS);
  add(Gd(G.SpkDrive), 'spk_drive', 'Speaker Drive', 0, 1, 0.2, U.Percent);
  add(Gd(G.SpkMix), 'spk_mix', 'Speaker Mix', 0, 1, 1, U.Percent);
  add(Gd(G.ArpOn), 'arp_on', 'Arpeggiator', 0, 1, 0, U.Bool);
  add(Gd(G.ArpMode), 'arp_mode', 'Arp Mode', 0, 12, 0, U.Indexed, ARP_MODES);
  add(Gd(G.ArpRate), 'arp_rate', 'Arp Rate', 0, 10, 7, U.Indexed, ARP_RATES);
  add(Gd(G.ArpOctaves), 'arp_octaves', 'Arp Octaves', 1, 4, 1, U.Generic);
  add(Gd(G.ArpOctMode), 'arp_oct_mode', 'Arp Octave Direction', 0, 3, 0, U.Indexed, ['Up', 'Down', 'Up-Down', 'Random']);
  add(Gd(G.ArpGate), 'arp_gate', 'Arp Gate', 0.05, 2, 0.6, U.Percent);
  add(Gd(G.ArpSwing), 'arp_swing', 'Arp Swing', 0, 0.75, 0, U.Percent);
  add(Gd(G.ArpSteps), 'arp_steps', 'Arp Pattern Length', 1, 16, 16, U.Generic);
  add(Gd(G.ArpProb), 'arp_prob', 'Arp Probability', 0, 1, 1, U.Percent);
  add(Gd(G.ArpRatchet), 'arp_ratchet', 'Arp Ratchet', 1, 4, 2, U.Generic);
  add(Gd(G.ArpRatchetProb), 'arp_ratchet_prob', 'Arp Ratchet Chance', 0, 1, 0, U.Percent);
  add(Gd(G.ArpAccent), 'arp_accent', 'Arp Accent', 0, 1, 0.5, U.Percent);
  add(Gd(G.ArpHumanize), 'arp_humanize', 'Arp Humanise', 0, 1, 0, U.Percent);
  add(Gd(G.ArpRepeat), 'arp_repeat', 'Arp Note Repeat', 1, 4, 1, U.Generic);
  for (let k = 0; k < 16; ++k) add(Gd(G.ArpStep1 + k), 'arp_step' + (k + 1), 'Arp Step ' + (k + 1), 0, 2, 1, U.Indexed, ['Rest', 'On', 'Accent']);
  const lfoHz = [0.25, 0.5, 2.0, 6.0, 1.0, 3.0];
  for (let l = 0; l < kNumLfos; ++l) {
    const id = 'lfo' + (l + 1) + '_', nm = 'LFO ' + (l + 1) + ' ', A = (p) => Gd(lfoParam(l, p));
    add(A(LF.Shape), id + 'shape', nm + 'Shape', 0, 8, 0, U.Indexed, LFO_SHAPES);
    add(A(LF.Rate), id + 'rate', nm + 'Rate', 0.01, 40, lfoHz[l], U.Hz);
    add(A(LF.Sync), id + 'sync', nm + 'Tempo Sync', 0, 1, 0, U.Bool);
    add(A(LF.SyncRate), id + 'sync_rate', nm + 'Sync Rate', 0, 19, 10, U.Indexed, LFO_SYNC_RATES);
    add(A(LF.Phase), id + 'phase', nm + 'Phase', 0, 1, 0, U.Percent);
    add(A(LF.Hold), id + 'hold', nm + 'Hold (one cycle)', 0, 1, 0, U.Bool);
    add(A(LF.Retrig), id + 'retrig', nm + 'Retrig', 0, 1, 0, U.Bool);
  }
  add(Gd(G.SingOn), 'sing_on', 'Singer', 0, 1, 1, U.Bool);
  add(Gd(G.SingLevel), 'sing_level', 'Singer Level', 0, 1, 0.8, U.Percent);
  add(Gd(G.SingVoice), 'sing_voice', 'Singer Voice', 0, 11, 0, U.Indexed, ['Aria (female, soft)', 'Nova (female, bright)', 'Mira (female, breathy)',
    'Theo (male, warm)', 'Orin (male, deep)', 'Kai (male, tenor)', 'Pip (child)', 'Unit-7 (robot, male)', 'Unit-9 (robot, female)',
    'Centurion (metal robot)', 'Vox Box (vocoder)', 'Whisper']);
  add(Gd(G.SingGlide), 'sing_glide', 'Singer Glide Time', 5, 1000, 120, U.Ms);
  add(Gd(G.SingVibRate), 'sing_vib_rate', 'Singer Vibrato Rate', 1, 10, 5.5, U.Hz);
  add(Gd(G.SingVibDepth), 'sing_vib_depth', 'Singer Vibrato Depth', 0, 200, 40, U.Cents);
  add(Gd(G.SingVibDelay), 'sing_vib_delay', 'Singer Vibrato Delay', 0, 1500, 250, U.Ms);
  add(Gd(G.SingChoir), 'sing_choir', 'Singer Choir', 0, 1, 0, U.Percent);
  add(Gd(G.SingFormant), 'sing_formant', 'Singer Formant', -6, 6, 0, U.Semis);
  add(Gd(G.SingBreath), 'sing_breath', 'Singer Breath', 0, 1, 0, U.Percent);
  add(Gd(G.SingRobot), 'sing_robot', 'Singer Robot', 0, 1, 0, U.Percent);
  add(Gd(G.SingArtic), 'sing_artic', 'Singer Consonant Length', 0.5, 2, 1, U.Generic);
  add(Gd(G.SingPan), 'sing_pan', 'Singer Pan', -1, 1, 0, U.Generic);
  add(Gd(G.SingHuman), 'sing_human', 'Singer Humanise', 0, 1, 0.5, U.Percent);
  add(Gd(G.SingKeys), 'sing_keys', 'Keys Sing Lyrics', 0, 2, 0, U.Indexed, ['Off', 'Singer only', 'Singer + layers']);
  add(Gd(G.ClipQuant), 'clip_quant', 'Clip Launch', 0, 2, 2, U.Indexed, ['Immediately', 'Next beat', 'Next bar']);
  add(Gd(G.ClipFollow), 'clip_follow', 'Clips Follow Host', 0, 1, 1, U.Bool);
  add(Gd(G.ChordHuman), 'chord_human', 'Chord Humanise', 0, 1, 0.2, U.Percent);
  add(Gd(G.ChordDensity), 'chord_density', 'Chord Density', 0, 1, 0.25, U.Percent);
  add(Gd(G.ChordNatural), 'chord_natural', 'Chord Naturalise', 0, 1, 0.3, U.Percent);
  add(Gd(G.ChordLegato), 'chord_legato', 'Chord Legato', 0, 1, 0.3, U.Percent);
  add(Gd(G.ChordOctave), 'chord_octave', 'Chord Octave', -2, 2, 0, U.Generic);
  add(Gd(G.ChordBass), 'chord_bass', 'Chord Bass Note', 0, 1, 1, U.Bool);
  add(Gd(G.ChordBars), 'chord_bars', 'Chord Length', 0, 5, 1, U.Indexed, ['4 bars', '8 bars', '16 bars', '32 bars', '64 bars', '128 bars']);
  add(Gd(G.ChordRhythm), 'chord_rhythm', 'Chord Rhythm', 0, 3, 1, U.Indexed, ['1 per 2 bars', '1 per bar', '2 per bar', 'Mixed']);
  add(Gd(G.ZonesOn), 'zones_on', 'Key Zones', 0, 1, 0, U.Bool);
  add(Gd(G.Tuning), 'tuning', 'Master Frequency', 0, 2, 0, U.Indexed, ['Standard 440 Hz', '432 Hz', 'Special 528 Hz']);
  add(Gd(G.Polyphony), 'polyphony', 'Polyphony', 1, 16, 8, U.Generic);
  return t;
}
const paramTable = buildParamTable();

// ---------------------------------------------------------------- filters and delays

class BiquadCoef {
  constructor() { this.b0 = 1; this.b1 = 0; this.b2 = 0; this.a1 = 0; this.a2 = 0; }
  identity() { this.b0 = 1; this.b1 = this.b2 = this.a1 = this.a2 = 0; }
  set(B0, B1, B2, A0, A1, A2) { const i = 1 / A0; this.b0 = B0 * i; this.b1 = B1 * i; this.b2 = B2 * i; this.a1 = A1 * i; this.a2 = A2 * i; }
  static w0(f, sr) { return kTwoPi * clampf(f, 10, sr * 0.47) / sr; }
  lowpass(f, q, sr) { const w = BiquadCoef.w0(f, sr), c = Math.cos(w), al = Math.sin(w) / (2 * q); this.set((1 - c) * 0.5, 1 - c, (1 - c) * 0.5, 1 + al, -2 * c, 1 - al); }
  highpass(f, q, sr) { const w = BiquadCoef.w0(f, sr), c = Math.cos(w), al = Math.sin(w) / (2 * q); this.set((1 + c) * 0.5, -(1 + c), (1 + c) * 0.5, 1 + al, -2 * c, 1 - al); }
  bandpass(f, q, sr) { const w = BiquadCoef.w0(f, sr), c = Math.cos(w), al = Math.sin(w) / (2 * q); this.set(al, 0, -al, 1 + al, -2 * c, 1 - al); }
  peak(f, g, q, sr) {
    const A = Math.pow(10, g / 40), w = BiquadCoef.w0(f, sr), c = Math.cos(w), al = Math.sin(w) / (2 * q);
    this.set(1 + al * A, -2 * c, 1 - al * A, 1 + al / A, -2 * c, 1 - al / A);
  }
  lowshelf(f, g, q, sr) {
    const A = Math.pow(10, g / 40), w = BiquadCoef.w0(f, sr), c = Math.cos(w), al = Math.sin(w) / (2 * q), s = 2 * Math.sqrt(A) * al;
    this.set(A * ((A + 1) - (A - 1) * c + s), 2 * A * ((A - 1) - (A + 1) * c), A * ((A + 1) - (A - 1) * c - s),
      (A + 1) + (A - 1) * c + s, -2 * ((A - 1) + (A + 1) * c), (A + 1) + (A - 1) * c - s);
  }
  highshelf(f, g, q, sr) {
    const A = Math.pow(10, g / 40), w = BiquadCoef.w0(f, sr), c = Math.cos(w), al = Math.sin(w) / (2 * q), s = 2 * Math.sqrt(A) * al;
    this.set(A * ((A + 1) + (A - 1) * c + s), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - s),
      (A + 1) - (A - 1) * c + s, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - s);
  }
  magnitude(f, sr) {
    const w = kTwoPi * f / sr, c1 = Math.cos(w), s1 = Math.sin(w), c2 = Math.cos(2 * w), s2 = Math.sin(2 * w);
    const nr = this.b0 + this.b1 * c1 + this.b2 * c2, ni = -(this.b1 * s1 + this.b2 * s2);
    const dr = 1 + this.a1 * c1 + this.a2 * c2, di = -(this.a1 * s1 + this.a2 * s2);
    return Math.sqrt((nr * nr + ni * ni) / Math.max(dr * dr + di * di, 1e-12));
  }
}
class BiquadState {
  constructor() { this.z1 = 0; this.z2 = 0; }
  reset() { this.z1 = this.z2 = 0; }
  tick(c, x) { const y = c.b0 * x + this.z1; this.z1 = c.b1 * x - c.a1 * y + this.z2; this.z2 = c.b2 * x - c.a2 * y; return y; }
}
// Stereo biquad: tick() works on this.l / this.r values to avoid allocations.
class StereoBiquad {
  constructor() { this.c = new BiquadCoef(); this.sl = new BiquadState(); this.sr = new BiquadState(); }
  reset() { this.sl.reset(); this.sr.reset(); }
}
class OnePoleLP {
  constructor() { this.z = 0; this.a = 1; }
  setCutoff(f, sr) { this.a = 1 - Math.exp(-kTwoPi * clampf(f, 1, sr * 0.49) / sr); }
  tick(x) { this.z += this.a * (x - this.z); return this.z; }
  reset() { this.z = 0; }
}
class DelayLine {
  constructor() { this.buf = new Float32Array(16); this.mask = 15; this.w = 0; }
  resize(minLen) { let n = 16; while (n < minLen) n <<= 1; this.buf = new Float32Array(n); this.mask = n - 1; this.w = 0; }
  clear() { this.buf.fill(0); }
  write(x) { this.buf[this.w] = x; this.w = (this.w + 1) & this.mask; }
  read(d) {
    const p = this.w - d + this.mask + 1, i = Math.floor(p), f = p - i;
    const a = this.buf[i & this.mask], b = this.buf[(i + 1) & this.mask];
    return a + (b - a) * f;
  }
  readInt(d) { return this.buf[(this.w - d) & this.mask]; }
}
class Allpass {
  constructor() { this.dl = new DelayLine(); this.len = 1; this.g = 0.5; }
  init(maxLen) { this.dl.resize(maxLen + 4); }
  tick(x) { const d = this.dl.readInt(this.len), v = x - this.g * d; this.dl.write(v); return d + this.g * v; }
}

// ---------------------------------------------------------------- vowel model, scales

const VOWELS = [
  { px: 0.05, py: 0.08, f: [290, 1870, 2800, 3250, 3540], db: [0, -15, -18, -20, -30], bw: [40, 90, 100, 120, 120] },
  { px: 0.12, py: 0.55, f: [400, 1700, 2600, 3200, 3580], db: [0, -14, -12, -14, -20], bw: [70, 80, 100, 120, 120] },
  { px: 0.50, py: 0.95, f: [650, 1080, 2650, 2900, 3250], db: [0, -6, -7, -8, -22], bw: [80, 90, 120, 130, 140] },
  { px: 0.88, py: 0.55, f: [400, 800, 2600, 2800, 3000], db: [0, -10, -12, -12, -26], bw: [40, 80, 100, 120, 120] },
  { px: 0.95, py: 0.08, f: [350, 600, 2700, 2900, 3300], db: [0, -20, -17, -14, -26], bw: [40, 60, 100, 120, 120] },
];
function vowelFormants(x, y, out) {
  const w = [0, 0, 0, 0, 0];
  let sum = 0;
  for (let i = 0; i < 5; ++i) {
    const dx = x - VOWELS[i].px, dy = y - VOWELS[i].py, d2 = dx * dx + dy * dy + 0.004;
    w[i] = 1 / (d2 * Math.sqrt(d2)); sum += w[i];
  }
  for (let k = 0; k < 5; ++k) {
    let lf = 0, db = 0, bw = 0;
    for (let i = 0; i < 5; ++i) { const wi = w[i] / sum; lf += wi * Math.log(VOWELS[i].f[k]); db += wi * VOWELS[i].db[k]; bw += wi * VOWELS[i].bw[k]; }
    out.f[k] = Math.exp(lf); out.a[k] = dbToLin(db); out.bw[k] = bw;
  }
}
const SCALE_MASKS = SCALES.map((x) => x.mask);
const scaleMask = (s) => SCALE_MASKS[s < 0 ? 0 : s >= SCALE_MASKS.length ? SCALE_MASKS.length - 1 : s];
const inScale = (note, key, mask) => ((mask >> ((((note - key) % 12) + 12) % 12)) & 1) === 1;
function snapToScale(pitch, key, mask) {
  const n = Math.floor(pitch + 0.5);
  let best = n, bestDist = 1e9;
  for (let k = n - 6; k <= n + 6; ++k) {
    const pc = (((k - key) % 12) + 12) % 12;
    if ((mask >> pc) & 1) { const d = Math.abs(pitch - k); if (d < bestDist) { bestDist = d; best = k; } }
  }
  return best;
}
const SUPERSAW_RATIO = [-0.11, -0.07, -0.03, 0.03, 0.07, 0.11].map((d) => Math.pow(2, d / 12));
function polyblep(t, dt) {
  if (t < dt) { t /= dt; return t + t - t * t - 1; }
  if (t > 1 - dt) { t = (t - 1) / dt; return t * t + t + t + 1; }
  return 0;
}

// ---------------------------------------------------------------- one layer of one note

const kMaxTract = 128, kMaxBands = 24, kCtlBlock = 64;
const TRACT_PX = [0.50, 0.12, 0.05, 0.88, 0.95], TRACT_PY = [0.95, 0.55, 0.08, 0.55, 0.08];
const TRACT_LA = [
  [-0.69, -0.69, -0.36, 0.00, 0.41, 0.92, 1.39, 1.61, 1.61, 1.10],
  [-0.69, 0.69, 1.61, 1.79, 1.61, 1.10, 0.41, 0.26, 0.92, 1.25],
  [-0.69, 1.10, 2.08, 2.30, 2.20, 1.61, 0.41, -0.92, -0.69, 0.41],
  [-0.69, 0.41, 0.18, 0.00, 0.69, 1.50, 1.87, 1.95, 1.39, -0.22],
  [-0.69, 0.69, 1.61, 1.79, 1.10, -0.51, 0.69, 1.79, 1.95, -1.20],
];
function tractWeights(X, Y, w) {
  let sum = 0;
  for (let i = 0; i < 5; ++i) {
    const dx = X - TRACT_PX[i], dy = Y - TRACT_PY[i], d2 = dx * dx + dy * dy + 0.004;
    w[i] = 1 / (d2 * Math.sqrt(d2)); sum += w[i];
  }
  for (let i = 0; i < 5; ++i) w[i] /= sum;
}
function tractDiameter(t, w, A, B) {
  const u = clampf(t, 0, 1) * 9, i0 = Math.min(Math.floor(u), 8), f = u - i0;
  let v = 0;
  for (let k = 0; k < 5; ++k) v += w[k] * lerp(TRACT_LA[k][i0], TRACT_LA[k][i0 + 1], f);
  const neutral = 1.0, glot = clampf(t * 9, 0, 1);
  v = lerp(v, neutral + (v - neutral) * (2 * A), glot);
  if (t > 0.86) v += (0.3 - B) * 2.4 * clampf((t - 0.86) / 0.1, 0, 1);
  return Math.exp(0.5 * clampf(v, -2.6, 2.6));
}

class LayerVoice {
  constructor() {
    this.phase = new Float64Array(5); this.pulseT = new Float64Array(5).fill(-1);
    this.envStage = 0; this.env = 0; this.pitchInit = false;
    this.corr = 60; this.drift = 0; this.driftTarget = 0; this.driftCount = 0;
    this.glot = 0; this.noiseLP = 0; this.rng = new Rng();
    this.fc = []; this.fs = []; for (let k = 0; k < 5; ++k) { this.fc.push(new BiquadCoef()); this.fs.push(new BiquadState()); }
    this.fa = new Float64Array(5);
    this.rc1 = new Float64Array(5); this.rc2 = new Float64Array(5); this.rg = new Float64Array(5);
    this.ry1 = new Float64Array(5); this.ry2 = new Float64Array(5);
    this.vc = []; this.vs = []; for (let b = 0; b < kMaxBands; ++b) { this.vc.push(new BiquadCoef()); this.vs.push(new BiquadState()); }
    this.vg = new Float64Array(kMaxBands); this.vgs = new Float64Array(kMaxBands); this.vFreq = new Float64Array(kMaxBands);
    this.vBands = 0; this.vSr = 0; this.vWidth = -1; this.vHeld = false;
    this.sPh = new Float64Array(6); this.hpX = 0; this.hpY = 0; this.sibEnv = 0;
    this.tR = new Float64Array(kMaxTract); this.tL = new Float64Array(kMaxTract);
    this.jR = new Float64Array(kMaxTract + 1); this.jL = new Float64Array(kMaxTract + 1);
    this.diam = new Float64Array(kMaxTract); this.refl = new Float64Array(kMaxTract + 1);
    this.tN = 0; this.lipPrev = 0; this.lastEngine = -1;
    this.F = { f: [0, 0, 0, 0, 0], bw: [0, 0, 0, 0, 0], a: [0, 0, 0, 0, 0] };
    this.inc = new Float64Array(5); this.lv = new Float64Array(5); this.tw = new Float64Array(5);
  }
  active() { return this.envStage !== 0; }
  resetFilters() {
    for (let k = 0; k < 5; ++k) { this.fs[k].reset(); this.ry1[k] = this.ry2[k] = 0; this.fa[k] = 0; this.pulseT[k] = -1; }
    for (let b = 0; b < kMaxBands; ++b) { this.vs[b].reset(); this.vgs[b] = 0; }
    this.hpX = this.hpY = this.sibEnv = 0;
    this.tR.fill(0); this.tL.fill(0); this.jR.fill(0); this.jL.fill(0); this.diam.fill(1.5);
    this.glot = this.noiseLP = this.lipPrev = 0; this.tN = 0;
  }
  trigger(seed) {
    if (this.envStage === 0) {
      this.rng.seed(seed); this.resetFilters();
      this.phase[0] = 0; for (let k = 1; k < 5; ++k) this.phase[k] = this.rng.uni();
      for (let k = 0; k < 6; ++k) this.sPh[k] = this.rng.uni();
      this.vHeld = false;
      this.env = 0; this.pitchInit = false;
    }
    this.envStage = 1;
  }
  releaseNote() { if (this.envStage !== 0) this.envStage = 3; }
  kill() { this.envStage = 0; this.env = 0; }

  render(c, n, sr, quality, out, count) {
    if (this.envStage === 0) return false;
    if (c.engine !== this.lastEngine) { this.resetFilters(); this.lastEngine = c.engine; }
    const blockRate = sr / count, shapeC = onePoleCoef(0.004, blockRate);
    const rng = this.rng;

    this.driftCount -= count;
    if (this.driftCount <= 0) { this.driftCount = Math.floor((0.04 + rng.uni() * 0.12) * sr); this.driftTarget = rng.bi(); }
    this.drift += (this.driftTarget - this.drift) * onePoleCoef(0.12, blockRate);
    const raw = n.pitch + (c.bendOn ? n.bend : 0) + c.transpose + this.drift * c.human * 0.22 + rng.bi() * c.human * 0.02;
    if (c.tuneOn) {
      const target = snapToScale(raw, c.key, c.mask);
      if (!this.pitchInit) this.corr = target; else this.corr += (target - this.corr) * onePoleCoef(c.tuneSpeed, blockRate);
    } else this.corr = raw;
    this.pitchInit = true;

    const inc = this.inc, lv = this.lv;
    inc[0] = clampf(midiToHz(this.corr) * c.tuneRatio / sr, 1e-5, 0.45); lv[0] = 1;
    let power = 1;
    for (let h = 0; h < kNumHarm; ++h) {
      const hc = c.harm[h];
      if (hc.on && hc.level > 0.001) {
        let p = this.corr + hc.semis;
        if (c.tuneOn) p = snapToScale(p, c.key, c.mask);
        p += hc.fine * 0.01;
        inc[h + 1] = clampf(midiToHz(p) * c.tuneRatio / sr, 1e-5, 0.45); lv[h + 1] = hc.level; power += hc.level * hc.level;
      } else { inc[h + 1] = 0; lv[h + 1] = 0; }
    }
    const norm = 1 / Math.sqrt(power);

    const vx = n.hasVowel ? n.vowelX : c.vowelX, vy = n.hasVowel ? n.vowelY : c.vowelY;
    const tense = clampf(c.tense + 0.35 * n.pressure + 0.2 * (n.velocity - 0.6), 0, 1);
    const f0 = inc[0] * sr;
    const glotA = 1 - Math.exp(-kTwoPi * clampf(f0 * (1.5 + tense * tense * 36), 200, sr * 0.45) / sr);
    const noiseA = 1 - Math.exp(-kTwoPi * 900 / sr);
    const breath = c.breath, voiced = 1 - 0.5 * breath;
    const F = this.F;
    let tractIn = 0, tOS = 1, fofTa = 1, fofNorm = 1, pulseMix = 0, noiseMix = 0;

    if (c.engine === E.Articulatory) {
      tOS = quality >= 1 && sr < 50000 ? 2 : 1;
      const fsT = sr * tOS, lenScale = c.throat / c.shiftRatio, tw = this.tw;
      tractWeights(vx, vy, tw);
      const N = clampf(Math.floor(17.5 * lenScale * fsT / 35000 + 0.5), 8, kMaxTract - 1);
      if (N !== this.tN) {
        for (let i = N; i < kMaxTract; ++i) { this.tR[i] = this.tL[i] = 0; }
        if (this.tN === 0) for (let i = 0; i < N; ++i) this.diam[i] = tractDiameter((i + 0.5) / N, tw, c.shapeA, c.shapeB);
        this.tN = N;
      }
      for (let i = 0; i < N; ++i) this.diam[i] += shapeC * (tractDiameter((i + 0.5) / N, tw, c.shapeA, c.shapeB) - this.diam[i]);
      for (let i = 1; i < N; ++i) {
        const a0 = this.diam[i - 1] * this.diam[i - 1], a1 = this.diam[i] * this.diam[i];
        this.refl[i] = (a0 - a1) / (a0 + a1);
      }
      tractIn = 0.22;
    } else {
      vowelFormants(vx, vy, F);
      const scale = c.shiftRatio / c.throat;
      for (let k = 0; k < 5; ++k) F.f[k] = clampf(F.f[k] * scale, 60, sr * 0.45);
      if (c.engine === E.Formant) {
        const res = Math.pow(2, lerp(-1.2, 1.6, c.shapeA)), pres = dbToLin(c.shapeB * 14);
        for (let k = 0; k < 5; ++k) {
          this.fc[k].bandpass(F.f[k], clampf(F.f[k] / F.bw[k] * res, 0.7, 60), sr);
          const a = F.a[k] * (k >= 2 ? pres : 1);
          this.fa[k] += shapeC * (a - this.fa[k]);
        }
      } else if (c.engine === E.FOF) {
        const bwScale = Math.pow(2, lerp(1.6, -1.6, c.shapeB));
        for (let k = 0; k < 5; ++k) {
          const r = Math.exp(-kPi * F.bw[k] * bwScale / sr), w = kTwoPi * F.f[k] / sr;
          this.rc1[k] = 2 * r * Math.cos(w); this.rc2[k] = r * r; this.rg[k] = Math.sin(w);
          this.fa[k] += shapeC * (F.a[k] - this.fa[k]);
        }
        fofTa = Math.max(2, lerp(0.00015, 0.004, c.shapeA * c.shapeA) * sr);
        fofTa = Math.min(fofTa, 0.9 / inc[0]);
        fofNorm = 2 / fofTa;
      } else {
        const nb = c.vocBands > 0 ? [0, 8, 12, 16, 20, 24][Math.min(5, c.vocBands)] : 6 + Math.floor(c.shapeA * 18 + 0.5);
        if (nb !== this.vBands || sr !== this.vSr || Math.abs(c.vocWidth - this.vWidth) > 0.01) {
          this.vBands = nb; this.vSr = sr; this.vWidth = c.vocWidth;
          const lo = 110, hi = Math.min(9000, sr * 0.42), bwOct = Math.log2(hi / lo) / (nb - 1);
          const p2 = Math.pow(2, bwOct * (0.3 + c.vocWidth)), q = Math.sqrt(p2) / (p2 - 1);
          for (let b = 0; b < nb; ++b) { this.vFreq[b] = lo * Math.pow(hi / lo, b / (nb - 1)); this.vc[b].bandpass(this.vFreq[b], q, sr); this.vs[b].reset(); }
        }
        const fromInput = c.vocSource === 1 && n.input !== null;
        const shiftDiv = Math.pow(2, -c.vocShift / 12);
        if (!(c.vocFreeze && this.vHeld)) {
          for (let b = 0; b < this.vBands; ++b) {
            const fq = this.vFreq[b] * shiftDiv, tilt = 1 + c.vocEmph * 3 * b / Math.max(1, this.vBands - 1);
            if (fromInput) { const e = n.input.at(fq) * 40; this.vg[b] = e / (1 + e) * tilt; continue; }
            let e = 0;
            for (let k = 0; k < 5; ++k) {
              const u = (fq - F.f[k]) / (Math.max(F.bw[k], 60) * 1.2 + fq * 0.05);
              e += F.a[k] / (1 + u * u);
            }
            this.vg[b] = e * tilt;
          }
          this.vHeld = true;
          if (fromInput) { const e = n.input.at(7000) * 60; this.sibEnv = e / (1 + e); } else this.sibEnv = 0.25 + c.breath;
        }
        if (c.vocCarrier === 0) { pulseMix = clampf(c.shapeB * 2, 0, 1); noiseMix = clampf(c.shapeB * 2 - 1, 0, 1) * 0.7; }
        else { pulseMix = c.vocCarrier === 2 ? 1 : 0; noiseMix = 0; }
      }
    }

    const aC = onePoleCoef(c.attack * 0.35, sr), dC = onePoleCoef(c.decay * 0.35, sr), rC = onePoleCoef(c.release * 0.25, sr);
    const velGain = 0.25 + 0.75 * n.velocity;
    const vAtk = onePoleCoef(c.vocAttack, sr), vRel = onePoleCoef(c.vocRelease, sr);
    const N = this.tN, phase = this.phase, pulseT = this.pulseT;
    const tR = this.tR, tL = this.tL, jR = this.jR, jL = this.jL, refl = this.refl;
    const fa = this.fa, fc = this.fc, fs = this.fs, rg = this.rg, rc1 = this.rc1, rc2 = this.rc2, ry1 = this.ry1, ry2 = this.ry2;
    const vc = this.vc, vs = this.vs, vg = this.vg, vgs = this.vgs, vBands = this.vBands;
    let env = this.env, envStage = this.envStage, glot = this.glot, noiseLP = this.noiseLP, lipPrev = this.lipPrev;

    for (let i = 0; i < count; ++i) {
      if (envStage === 1) { env += aC * (1.08 - env); if (env >= 1) { env = 1; envStage = 2; } }
      else if (envStage === 2) env += dC * (c.sustain - env);
      else { env += rC * (0 - env); if (env < 0.0004) { env = 0; envStage = 0; } }

      let y = 0;
      if (c.engine === E.FOF) {
        let ex = 0;
        for (let k = 0; k < 5; ++k) {
          if (lv[k] <= 0) continue;
          phase[k] += inc[k];
          if (phase[k] >= 1) { phase[k] -= 1; pulseT[k] = 0; }
          if (pulseT[k] >= 0) {
            ex += lv[k] * 0.5 * (1 - Math.cos(kTwoPi * pulseT[k] / fofTa));
            pulseT[k] += 1;
            if (pulseT[k] >= fofTa) pulseT[k] = -1;
          }
        }
        ex *= fofNorm * norm;
        const nz = rng.bi();
        noiseLP += noiseA * (nz - noiseLP);
        ex = ex * voiced + (nz - noiseLP) * breath * 0.05;
        for (let k = 0; k < 5; ++k) {
          const r = rg[k] * ex + rc1[k] * ry1[k] - rc2[k] * ry2[k];
          ry2[k] = ry1[k]; ry1[k] = r; y += fa[k] * r;
        }
      } else {
        let src = 0, pul = 0;
        for (let k = 0; k < 5; ++k) {
          if (lv[k] <= 0) continue;
          phase[k] += inc[k];
          if (phase[k] >= 1) phase[k] -= 1;
          const s = 2 * phase[k] - 1 - polyblep(phase[k], inc[k]);
          src += lv[k] * s;
          if (pulseMix > 0) {
            let p2 = phase[k] + 0.3; if (p2 >= 1) p2 -= 1;
            pul += lv[k] * (s - (2 * p2 - 1 - polyblep(p2, inc[k])));
          }
        }
        if (pulseMix > 0) src = lerp(src, pul, pulseMix);
        src *= norm;
        glot += glotA * (src - glot);
        const nz = rng.bi();
        noiseLP += noiseA * (nz - noiseLP);
        const asp = (nz - noiseLP) * (0.35 + 0.65 * (1 - phase[0])) * breath;
        let x = glot * voiced + asp * 0.6;
        if (c.engine === E.Formant) {
          for (let k = 0; k < 5; ++k) y += fa[k] * fs[k].tick(fc[k], x);
          y *= 3.0;
        } else if (c.engine === E.Articulatory) {
          const xin = x * tractIn;
          let lip = 0;
          for (let s = 0; s < tOS; ++s) {
            jR[0] = tL[0] * 0.75 + xin;
            jL[N] = tR[N - 1] * -0.85;
            for (let j = 1; j < N; ++j) { const w = refl[j] * (tR[j - 1] + tL[j]); jR[j] = tR[j - 1] - w; jL[j] = tL[j] + w; }
            for (let j = 0; j < N; ++j) { tR[j] = jR[j] * 0.999; tL[j] = jL[j + 1] * 0.999; }
            lip += tR[N - 1];
          }
          lip /= tOS;
          y = (lip - 0.9 * lipPrev) * 13;
          lipPrev = lip;
        } else {
          if (c.vocCarrier === 1 || c.vocCarrier === 2) x = src * voiced;
          else if (c.vocCarrier === 3) {
            let ss = src;
            for (let k = 0; k < 6; ++k) {
              const di = inc[0] * SUPERSAW_RATIO[k];
              this.sPh[k] += di; if (this.sPh[k] >= 1) this.sPh[k] -= 1;
              ss += 2 * this.sPh[k] - 1 - polyblep(this.sPh[k], di);
            }
            x = ss * 0.4 * voiced;
          } else if (c.vocCarrier === 4) x = nz * 0.8;
          x += nz * noiseMix * 0.5;
          for (let b = 0; b < vBands; ++b) { vgs[b] += (vg[b] > vgs[b] ? vAtk : vRel) * (vg[b] - vgs[b]); y += vgs[b] * vs[b].tick(vc[b], x); }
          if (c.vocSib > 0) { this.hpY = 0.86 * (this.hpY + nz - this.hpX); this.hpX = nz; y += this.hpY * c.vocSib * this.sibEnv * 0.35; }
          y *= 0.9;
        }
      }
      out[i] += y * env * velGain;
    }
    this.env = env; this.envStage = envStage; this.glot = glot; this.noiseLP = noiseLP; this.lipPrev = lipPrev;
    for (let k = 0; k < 5; ++k) { ry1[k] = undenorm(ry1[k]); ry2[k] = undenorm(ry2[k]); }
    for (let j = 0; j < N; ++j) { tR[j] = undenorm(tR[j]); tL[j] = undenorm(tL[j]); }
    if (!(this.env === this.env) || Math.abs(this.env) > 4) { this.kill(); this.resetFilters(); }
    return this.envStage !== 0;
  }
}

// ---------------------------------------------------------------- studio processors

// Colour models: a short filter chain plus saturation. Kinds: 1 peak, 2 low shelf, 3 high shelf, 4 low pass, 5 high pass.
// Each filter is [kind, freq, gain, q, proximity]; a proximity weight makes the low shelf follow the Proximity control.
const MIC_SPECS = [
  [[], 0, 0],
  [[[2, 140, 0, 0.7, 1], [1, 5200, 3, 0.8, 0], [3, 12000, 2.5, 0.7, 0], [5, 35, 0, 0.7, 0]], 1, 1],
  [[[2, 180, 0, 0.7, 1.3], [1, 3000, -1.5, 0.7, 0], [3, 7000, -7, 0.6, 0], [4, 14000, 0, 0.6, 0]], 1, 1],
  [[[2, 120, 0, 0.7, 0.8], [1, 320, -3, 1, 0], [1, 4200, 4, 0.9, 0], [4, 13000, 0, 0.7, 0]], 0, 1],
  [[[2, 120, 0, 0.7, 0.6], [1, 900, -0.8, 0.8, 0], [3, 10000, 2, 0.7, 0], [5, 45, 0, 0.7, 0]], 0, 1],
  [[[5, 320, 0, 0.9, 0], [4, 3300, 0, 0.9, 0], [1, 1800, 6, 1.2, 0], [5, 200, 0, 0.7, 0]], 2, 1],
  [[[2, 150, 0, 0.7, 1], [1, 200, -1.5, 0.8, 0], [1, 5000, 5, 1, 0], [4, 14000, 0, 0.7, 0], [5, 60, 0, 0.7, 0]], 0, 1],
  [[[5, 80, 0, 0.7, 0], [1, 8000, 2.5, 0.7, 0], [3, 14000, 2, 0.7, 0], [2, 200, 0, 0.7, 0.4]], 0, 1],
  [[[5, 150, 0, 0.8, 0], [1, 2500, 7, 1.5, 0], [4, 5500, 0, 0.9, 0], [2, 200, 0, 0.7, 0.5]], 3, 1.5],
  [[[5, 450, 0, 1, 0], [4, 2800, 0, 1.2, 0], [1, 1400, 8, 1.6, 0], [5, 400, 0, 0.7, 0]], 2, 2],
  [[[5, 250, 0, 0.7, 0], [1, 1200, -6, 0.7, 0], [1, 3500, 9, 2, 0], [3, 8000, 4, 0.7, 0]], 0, 1],
  [[[5, 500, 0, 0.9, 0], [1, 900, 10, 6, 0], [1, 2300, 8, 5, 0], [4, 4500, 0, 0.9, 0]], 3, 1.2],
  [[[5, 70, 0, 0.7, 0], [1, 700, 2, 0.7, 0], [3, 5000, -3, 0.7, 0], [2, 200, 0, 0.7, 0.3]], 0, 1],
  [[[5, 200, 0, 0.9, 0], [4, 4000, 0, 0.8, 0], [1, 1000, 5, 1, 0], [1, 2200, 3, 2, 0]], 1, 2.5],
];
const SPK_SPECS = [
  [[], 0, 0],
  [[[5, 45, 0, 0.7, 0], [1, 3000, 0.8, 0.8, 0], [3, 12000, 1, 0.7, 0]], 0, 1],
  [[[5, 80, 0, 0.8, 0], [1, 120, 3, 1.2, 0], [1, 2400, 5, 1.5, 0], [4, 5000, 0, 1.2, 0], [4, 5500, 0, 0.7, 0]], 3, 1],
  [[[2, 80, 3, 0.7, 0], [3, 12000, 3, 0.7, 0], [1, 2500, -1.5, 0.8, 0]], 0, 1],
  [[[5, 150, 0, 0.8, 0], [1, 900, 4, 0.8, 0], [4, 4500, 0, 0.9, 0], [4, 5000, 0, 0.7, 0]], 1, 1.5],
  [[[5, 300, 0, 0.8, 0], [1, 2000, 5, 1.2, 0], [1, 800, -3, 1, 0], [4, 6000, 0, 0.9, 0]], 2, 1],
  [[[5, 500, 0, 1, 0], [4, 3500, 0, 1, 0], [1, 1500, 7, 1.5, 0]], 2, 1.5],
  [[[5, 350, 0, 1.2, 0], [1, 700, 3, 1, 0], [1, 5000, 3, 1.5, 0], [4, 12000, 0, 0.7, 0]], 0, 1],
  [[[5, 600, 0, 1.2, 0], [4, 3200, 0, 1.2, 0], [1, 1800, 10, 2, 0]], 2, 3],
  [[[5, 600, 0, 1.4, 0], [1, 1200, 3, 1, 0], [1, 4000, 4, 1.2, 0], [4, 14000, 0, 0.7, 0]], 0, 1],
  [[[5, 250, 0, 0.8, 0], [1, 2500, 6, 0.7, 0], [4, 8000, 0, 0.8, 0]], 3, 1],
  [[[5, 40, 0, 0.7, 0], [2, 100, 4, 0.7, 0], [1, 800, 2, 1, 0], [4, 3000, 0, 0.8, 0]], 1, 1],
  [[[2, 120, 5, 0.7, 0], [1, 400, 2, 1, 0], [4, 7000, 0, 0.8, 0], [3, 9000, -3, 0.7, 0]], 1, 1],
  [[[5, 400, 0, 1, 0], [4, 2500, 0, 1.2, 0], [1, 1200, 6, 1.5, 0]], 2, 2],
  [[[2, 100, 2, 0.7, 0], [4, 7000, 0, 0.7, 0]], 1, 1],
];

class ColourModel {
  constructor(specs) { this.specs = specs; this.f = [0, 1, 2, 3, 4].map(() => new StereoBiquad()); this.count = 0; this.model = -1; this.prox = -1; this.sr = 0; this.sat = 0; this.satGain = 1; this.drive = 0; }
  update(m, proximity, d, sr) {
    this.drive = d;
    if (m === this.model && proximity === this.prox && sr === this.sr) return;
    this.model = m; this.prox = proximity; this.sr = sr;
    const spec = this.specs[clampf(m, 0, this.specs.length - 1)];
    this.count = 0; this.sat = spec[1]; this.satGain = spec[2];
    for (const [kind, freq, gain, q, px] of spec[0]) {
      const c = this.f[this.count].c;
      const g = px > 0 ? proximity * 9 * px : gain;
      switch (kind) {
        case 1: c.peak(freq, gain, q, sr); break;
        case 2: c.lowshelf(freq, g, q, sr); break;
        case 3: c.highshelf(freq, gain, q, sr); break;
        case 4: c.lowpass(freq, q, sr); break;
        default: c.highpass(freq, q, sr); break;
      }
      ++this.count;
    }
  }
  reset() { for (const b of this.f) b.reset(); }
  shape(x) {
    const drive = this.drive, sg = this.satGain;
    if (this.sat === 1) {
      const g = 1 + drive * 5 * sg, v = x * g + 0.08 * drive;
      return (Math.tanh(v) - Math.tanh(0.08 * drive)) / (0.6 + 0.4 * g) * (1 + 0.4 * drive);
    }
    if (this.sat === 2) { const g = 2 + drive * 14 * sg; return clampf(x * g, -0.7, 0.7) / (1 + drive * 3 * sg); }
    if (this.sat === 3) {
      const g = 1.5 + drive * 10 * sg, v = x * g;
      const y = v > 0 ? Math.tanh(v) : Math.tanh(v * 0.6) / 0.6 * 0.8;
      return y / (0.7 + 0.3 * g) * 1.2;
    }
    if (drive > 0) { const g = 1 + drive * 3; return Math.tanh(x * g) / (0.7 + 0.3 * g); }
    return x;
  }
  process(Lb, Rb, n) {
    if (this.model <= 0) return;
    const f = this.f, cnt = this.count;
    for (let i = 0; i < n; ++i) {
      let l = Lb[i], r = Rb[i];
      for (let k = 0; k < cnt; ++k) { const b = f[k]; l = b.sl.tick(b.c, l); r = b.sr.tick(b.c, r); }
      Lb[i] = this.shape(l); Rb[i] = this.shape(r);
    }
  }
}

class MicModel {
  constructor() { this.colour = new ColourModel(MIC_SPECS); }
  update(m, proximity, d, sr) { this.colour.update(m, proximity, d, sr); }
  reset() { this.colour.reset(); }
  process(Lb, Rb, n) { this.colour.process(Lb, Rb, n); }
}

// Speaker models with a wet/dry mix. Rotary adds a spinning horn: moving delay and level between the channels.
class SpeakerModel {
  constructor() { this.colour = new ColourModel(SPK_SPECS); this.rot = [new DelayLine(), new DelayLine()]; this.phase = 0; this.sr = 48000; this.wetL = new Float32Array(64); this.wetR = new Float32Array(64); }
  prepare(sr) { this.sr = sr; this.rot[0].resize(Math.floor(sr * 0.01)); this.rot[1].resize(Math.floor(sr * 0.01)); this.reset(); }
  reset() { this.colour.reset(); this.rot[0].clear(); this.rot[1].clear(); this.phase = 0; }
  process(Lb, Rb, n, model, drive, mix) {
    if (model <= 0) return;
    const sr = this.sr, wl = this.wetL, wr = this.wetR;
    this.colour.update(model, 0, drive, sr);
    for (let pos = 0; pos < n; pos += 64) {
      const c = Math.min(64, n - pos);
      for (let i = 0; i < c; ++i) { wl[i] = Lb[pos + i]; wr[i] = Rb[pos + i]; }
      this.colour.process(wl, wr, c);
      if (model === 14) {
        const inc = 6.2 / sr;
        for (let i = 0; i < c; ++i) {
          this.phase += inc; if (this.phase >= 1) this.phase -= 1;
          const sn = Math.sin(kTwoPi * this.phase), co = Math.cos(kTwoPi * this.phase);
          this.rot[0].write(wl[i]); this.rot[1].write(wr[i]);
          wl[i] = this.rot[0].read(sr * (0.0022 + 0.0012 * sn)) * (0.75 + 0.25 * co);
          wr[i] = this.rot[1].read(sr * (0.0022 - 0.0012 * sn)) * (0.75 - 0.25 * co);
        }
      }
      for (let i = 0; i < c; ++i) { Lb[pos + i] += (wl[i] - Lb[pos + i]) * mix; Rb[pos + i] += (wr[i] - Rb[pos + i]) * mix; }
    }
  }
}

class PopTamer {
  constructor() { this.lp = new StereoBiquad(); this.envFast = 0; this.envSlow = 0; this.gain = 1; this.sr = 48000; this.cutoff = -1; }
  reset() { this.lp.reset(); this.envFast = this.envSlow = 0; this.gain = 1; }
  process(Lb, Rb, n, fc, sens, sr) {
    if (fc !== this.cutoff || sr !== this.sr) { this.cutoff = fc; this.sr = sr; this.lp.c.lowpass(fc, 0.707, sr); }
    const aF = onePoleCoef(0.001, sr), rF = onePoleCoef(0.05, sr), aS = onePoleCoef(0.25, sr);
    const ratio = lerp(4.0, 1.15, sens), gC = onePoleCoef(0.004, sr);
    for (let i = 0; i < n; ++i) {
      const lo = this.lp.sl.tick(this.lp.c, Lb[i]), ro = this.lp.sr.tick(this.lp.c, Rb[i]);
      const hiL = Lb[i] - lo, hiR = Rb[i] - ro;
      const a = Math.max(Math.abs(lo), Math.abs(ro));
      this.envFast += (a > this.envFast ? aF : rF) * (a - this.envFast);
      this.envSlow += aS * (a - this.envSlow);
      const limit = this.envSlow * ratio + 0.003;
      const target = this.envFast > limit ? limit / this.envFast : 1;
      this.gain += gC * (target - this.gain);
      Lb[i] = hiL + lo * this.gain; Rb[i] = hiR + ro * this.gain;
    }
    this.envFast = undenorm(this.envFast); this.envSlow = undenorm(this.envSlow);
  }
}

class DeEsser {
  constructor() { this.split = new StereoBiquad(); this.scC = new BiquadCoef(); this.scS = new BiquadState(); this.env = 0; this.sr = 48000; this.freq = -1; this.reductionDb = 0; }
  reset() { this.split.reset(); this.scS.reset(); this.env = 0; }
  process(Lb, Rb, n, f, threshDb, rangeDb, sr) {
    if (f !== this.freq || sr !== this.sr) { this.freq = f; this.sr = sr; this.split.c.lowpass(f * 0.7, 0.707, sr); this.scC.bandpass(f, 1.2, sr); }
    const aC = onePoleCoef(0.0005, sr), rC = onePoleCoef(0.06, sr);
    let maxRed = 0;
    for (let i = 0; i < n; ++i) {
      const lo = this.split.sl.tick(this.split.c, Lb[i]), ro = this.split.sr.tick(this.split.c, Rb[i]);
      const hiL = Lb[i] - lo, hiR = Rb[i] - ro;
      const sc = Math.abs(this.scS.tick(this.scC, 0.5 * (Lb[i] + Rb[i])));
      this.env += (sc > this.env ? aC : rC) * (sc - this.env);
      const over = linToDb(this.env) - threshDb;
      const red = over > 0 ? Math.min(rangeDb, over * 0.75) : 0;
      if (red > maxRed) maxRed = red;
      const g = red > 0 ? dbToLin(-red) : 1;
      Lb[i] = lo + hiL * g; Rb[i] = ro + hiR * g;
    }
    this.env = undenorm(this.env);
    this.reductionDb = maxRed;
  }
}

function designEqBand(c, b, f, g, q, sr) {
  if (b === 0) c.highpass(f, q, sr); else if (b === 5) c.highshelf(f, g, q, sr); else c.peak(f, g, q, sr);
}
class Equaliser {
  constructor() { this.band = []; for (let i = 0; i < 6; ++i) this.band.push(new StereoBiquad()); this.cf = [-999, -999, -999, -999, -999, -999]; this.cg = this.cf.slice(); this.cq = this.cf.slice(); this.sr = 0; }
  reset() { for (const b of this.band) b.reset(); }
  update(f, g, q, sr) {
    for (let b = 0; b < 6; ++b) {
      if (f[b] !== this.cf[b] || g[b] !== this.cg[b] || q[b] !== this.cq[b] || sr !== this.sr) {
        this.cf[b] = f[b]; this.cg[b] = g[b]; this.cq[b] = q[b]; designEqBand(this.band[b].c, b, f[b], g[b], q[b], sr);
      }
    }
    this.sr = sr;
  }
  process(Lb, Rb, n) {
    for (let i = 0; i < n; ++i) {
      let l = Lb[i], r = Rb[i];
      for (const b of this.band) { l = b.sl.tick(b.c, l); r = b.sr.tick(b.c, r); }
      Lb[i] = l; Rb[i] = r;
    }
  }
}

class Delay {
  constructor() {
    this.dl = [new DelayLine(), new DelayLine()];
    this.tone = [new OnePoleLP(), new OnePoleLP()]; this.tone2 = [new OnePoleLP(), new OnePoleLP()];
    this.fmC = [new BiquadCoef(), new BiquadCoef()]; this.fmS = [[new BiquadState(), new BiquadState()], [new BiquadState(), new BiquadState()]];
    this.hpC = new BiquadCoef(); this.hpS = [new BiquadState(), new BiquadState()];
    this.sr = 48000; this.cur = 0; this.lfo = 0; this.lfo2 = 0;
  }
  prepare(sr) { this.sr = sr; this.dl[0].resize(Math.floor(sr * 2.6)); this.dl[1].resize(Math.floor(sr * 2.6)); this.hpC.highpass(120, 0.7, sr); this.reset(); }
  reset() {
    this.dl[0].clear(); this.dl[1].clear();
    for (let c = 0; c < 2; ++c) { this.tone[c].reset(); this.tone2[c].reset(); this.hpS[c].reset(); this.fmS[c][0].reset(); this.fmS[c][1].reset(); }
    this.cur = 0;
  }
  process(Lb, Rb, n, type, timeMs, fb, toneHz, mix) {
    const sr = this.sr;
    const target = clampf(timeMs * 0.001 * sr, 16, sr * 2.5);
    if (this.cur <= 0) this.cur = target;
    const tC = onePoleCoef(0.08, sr);
    const tHz = type === 2 ? Math.min(toneHz, 3200) : toneHz;
    for (let c = 0; c < 2; ++c) { this.tone[c].setCutoff(tHz, sr); this.tone2[c].setCutoff(tHz, sr); }
    if (type === 3) {
      this.lfo2 += kTwoPi * 0.13 * n / sr; if (this.lfo2 > kTwoPi) this.lfo2 -= kTwoPi;
      const m = 0.5 + 0.5 * Math.sin(this.lfo2);
      this.fmC[0].bandpass(lerp(350, 800, m), 3.5, sr); this.fmC[1].bandpass(lerp(2200, 1100, m), 4.0, sr);
    }
    const wowInc = kTwoPi * 0.7 / sr, wowDepth = type === 0 ? 0.0006 * sr : 0;
    for (let i = 0; i < n; ++i) {
      this.cur += tC * (target - this.cur);
      this.lfo += wowInc; if (this.lfo > kTwoPi) this.lfo -= kTwoPi;
      const d = this.cur + wowDepth * (1 + Math.sin(this.lfo));
      const wl = this.dl[0].read(d), wr = this.dl[1].read(d);
      let fl = wl, fr = wr;
      if (type === 1) { const t = fl; fl = fr; fr = t; }
      fl = this.tone[0].tick(fl); fr = this.tone[1].tick(fr);
      if (type === 2) {
        fl = this.hpS[0].tick(this.hpC, this.tone2[0].tick(fl)); fr = this.hpS[1].tick(this.hpC, this.tone2[1].tick(fr));
        fl = Math.tanh(fl * 1.4) * 0.8; fr = Math.tanh(fr * 1.4) * 0.8;
      } else if (type === 3) {
        fl = (this.fmS[0][0].tick(this.fmC[0], fl) + this.fmS[0][1].tick(this.fmC[1], fl)) * 1.6;
        fr = (this.fmS[1][0].tick(this.fmC[0], fr) + this.fmS[1][1].tick(this.fmC[1], fr)) * 1.6;
      } else if (type === 0) { fl = Math.tanh(fl); fr = Math.tanh(fr); }
      const inL = type === 1 ? 0.5 * (Lb[i] + Rb[i]) : Lb[i], inR = type === 1 ? 0 : Rb[i];
      this.dl[0].write(undenorm(inL + fl * fb)); this.dl[1].write(undenorm(inR + fr * fb));
      Lb[i] += wl * mix; Rb[i] += wr * mix;
    }
  }
}

class Reverb {
  constructor() {
    this.line = []; this.damp = []; for (let k = 0; k < 8; ++k) { this.line.push(new DelayLine()); this.damp.push(new OnePoleLP()); }
    this.pre = [new DelayLine(), new DelayLine()]; this.shim = new DelayLine();
    this.diff = [[], []]; for (let c = 0; c < 2; ++c) for (let k = 0; k < 4; ++k) this.diff[c].push(new Allpass());
    this.chirpZ = [new Float64Array(10), new Float64Array(10)];
    this.lowcut = [new OnePoleLP(), new OnePoleLP()];
    this.len = new Float64Array(8); this.gain = new Float64Array(8); this.o = new Float64Array(8);
    this.sr = 48000; this.lfo = 0; this.shimPhase = 0;
    this.curType = -1; this.curSize = -1; this.curDecay = -1; this.curDamp = -1;
    this.scale = 1; this.diffG = 0.6; this.modDepth = 0; this.shimmer = 0; this.chirp = 0; this.decayMul = 1; this.bright = 1;
  }
  prepare(sr) {
    this.sr = sr;
    for (const l of this.line) l.resize(Math.floor(sr * 0.36));
    this.pre[0].resize(Math.floor(sr * 0.25)); this.pre[1].resize(Math.floor(sr * 0.25)); this.shim.resize(Math.floor(sr * 0.2));
    const dms = [4.7, 3.6, 12.7, 9.3];
    for (let c = 0; c < 2; ++c) for (let k = 0; k < 4; ++k) {
      this.diff[c][k].init(Math.floor(sr * 0.02));
      this.diff[c][k].len = Math.floor(Math.max(2, dms[k] * (c ? 1.07 : 1) * 0.001 * sr));
    }
    this.curType = -1; this.reset();
  }
  reset() {
    for (const l of this.line) l.clear();
    this.pre[0].clear(); this.pre[1].clear(); this.shim.clear();
    for (let c = 0; c < 2; ++c) { for (const a of this.diff[c]) a.dl.clear(); this.chirpZ[c].fill(0); this.lowcut[c].reset(); }
    for (const d of this.damp) d.reset();
  }
  configure(type, size, decay, dampAmt) {
    if (type === this.curType && size === this.curSize && decay === this.curDecay && dampAmt === this.curDamp) return;
    this.curType = type; this.curSize = size; this.curDecay = decay; this.curDamp = dampAmt;
    this.modDepth = 0; this.shimmer = 0; this.chirp = 0; this.decayMul = 1; this.bright = 1;
    switch (type) {
      case 0: this.scale = 0.55; this.diffG = 0.72; this.bright = 1.5; break;
      case 1: this.scale = 0.80; this.diffG = 0.62; break;
      case 2: this.scale = 1.30; this.diffG = 0.65; this.modDepth = 0.0004; break;
      case 3: this.scale = 0.42; this.diffG = 0.50; this.chirp = 0.62; this.bright = 0.45; break;
      case 4: this.scale = 1.40; this.diffG = 0.68; this.modDepth = 0.0005; this.shimmer = 0.38; break;
      default: this.scale = 2.00; this.diffG = 0.70; this.modDepth = 0.0006; this.decayMul = 1.6; this.bright = 0.8; break;
    }
    const base = [29.7, 37.1, 41.1, 43.7, 53.3, 59.9, 67.7, 73.1];
    const sr = this.sr, sz = this.scale * lerp(0.5, 1.5, size), rt = Math.max(0.1, decay * this.decayMul);
    const dampHz = clampf(lerp(16000, 1500, dampAmt) * this.bright, 600, sr * 0.45);
    for (let k = 0; k < 8; ++k) {
      this.len[k] = clampf(base[k] * sz * 0.001 * sr, 8, this.line[k].mask - 64);
      this.gain[k] = Math.pow(10, -3 * (this.len[k] / sr) / rt);
      this.damp[k].setCutoff(dampHz, sr);
    }
    for (let c = 0; c < 2; ++c) for (const a of this.diff[c]) a.g = this.diffG;
    this.lowcut[0].setCutoff(120, sr); this.lowcut[1].setCutoff(120, sr);
  }
  shimmerTap() {
    const win = 0.045 * this.sr;
    this.shimPhase += 1 / win; if (this.shimPhase >= 1) this.shimPhase -= 1;
    let p2 = this.shimPhase + 0.5; if (p2 >= 1) p2 -= 1;
    const a = this.shim.read(2 + (1 - this.shimPhase) * win), b = this.shim.read(2 + (1 - p2) * win);
    return a * (0.5 - 0.5 * Math.cos(kTwoPi * this.shimPhase)) + b * (0.5 - 0.5 * Math.cos(kTwoPi * p2));
  }
  process(Lb, Rb, n, preMs, mix) {
    const sr = this.sr, preS = clampf(preMs * 0.001 * sr, 1, sr * 0.24), lfoInc = kTwoPi * 0.31 / sr, md = this.modDepth * sr;
    const o = this.o, chirp = this.chirp;
    for (let i = 0; i < n; ++i) {
      this.pre[0].write(Lb[i]); this.pre[1].write(Rb[i]);
      let inL = this.pre[0].read(preS), inR = this.pre[1].read(preS);
      inL -= this.lowcut[0].tick(inL); inR -= this.lowcut[1].tick(inR);
      if (this.shimmer > 0) { const s = this.shimmerTap() * this.shimmer; inL += s; inR += s; }
      if (chirp > 0) {
        const zL = this.chirpZ[0], zR = this.chirpZ[1];
        for (let k = 0; k < 10; ++k) {
          let y = -chirp * inL + zL[k]; zL[k] = inL + chirp * y; inL = y;
          y = -chirp * inR + zR[k]; zR[k] = inR + chirp * y; inR = y;
        }
      }
      for (let k = 0; k < 4; ++k) { inL = this.diff[0][k].tick(inL); inR = this.diff[1][k].tick(inR); }
      this.lfo += lfoInc; if (this.lfo > kTwoPi) this.lfo -= kTwoPi;
      let sum = 0;
      for (let k = 0; k < 8; ++k) {
        let d = this.len[k];
        if (md > 0 && k < 2) d += md * (1 + (k ? Math.cos(this.lfo) : Math.sin(this.lfo)));
        o[k] = this.damp[k].tick(this.line[k].read(d)) * this.gain[k];
        sum += o[k];
      }
      sum *= 2 / 8;
      let outL = 0, outR = 0;
      for (let k = 0; k < 8; ++k) {
        this.line[k].write(undenorm(o[k] - sum + ((k & 1) ? inR : inL)));
        if (k & 1) outR += o[k]; else outL += o[k];
      }
      outL *= 0.5; outR *= 0.5;
      if (this.shimmer > 0) this.shim.write(0.5 * (outL + outR));
      Lb[i] += outL * mix; Rb[i] += outR * mix;
    }
  }
}

class Limiter {
  constructor() { this.env = 0; }
  reset() { this.env = 0; }
  process(Lb, Rb, n, sr) {
    const thr = 0.89, rC = onePoleCoef(0.08, sr);
    for (let i = 0; i < n; ++i) {
      const a = Math.max(Math.abs(Lb[i]), Math.abs(Rb[i]));
      if (a > this.env) this.env = a; else this.env += rC * (a - this.env);
      const g = this.env > thr ? thr / this.env : 1;
      Lb[i] *= g; Rb[i] *= g;
    }
    this.env = undenorm(this.env);
  }
}

// ---------------------------------------------------------------- creative effects (port of DSP/VVFx2.hpp)

function fftInPlace(re, im, n) {
  for (let i = 1, j = 0; i < n; ++i) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) { let t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = -kTwoPi / len, wr = Math.cos(ang), wi = Math.sin(ang), half = len >> 1;
    for (let i = 0; i < n; i += len) {
      let cr = 1, ci = 0;
      for (let k = 0; k < half; ++k) {
        const a = i + k, b = a + half;
        const tr = re[b] * cr - im[b] * ci, ti = re[b] * ci + im[b] * cr;
        re[b] = re[a] - tr; im[b] = im[a] - ti; re[a] += tr; im[a] += ti;
        const t = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = t;
      }
    }
  }
}

class EnsembleChorus {
  constructor() { this.dl = new DelayLine(); this.pre1 = new OnePoleLP(); this.pre2 = new OnePoleLP(); this.postL = new OnePoleLP(); this.postR = new OnePoleLP(); this.phase = 0; this.sr = 48000; }
  prepare(sr) { this.sr = sr; this.dl.resize(Math.floor(sr * 0.02)); this.pre1.setCutoff(8000, sr); this.pre2.setCutoff(8000, sr); this.postL.setCutoff(9000, sr); this.postR.setCutoff(9000, sr); this.reset(); }
  reset() { this.dl.clear(); this.pre1.reset(); this.pre2.reset(); this.postL.reset(); this.postR.reset(); this.phase = 0; }
  process(Lb, Rb, n, mode, mix) {
    const rate = [0.513, 0.863, 9.75], lo = [1.66, 1.66, 3.30], hi = [5.35, 5.35, 3.70];
    const m = clampf(mode, 0, 2), inc = rate[m] / this.sr;
    const centre = 0.5 * (lo[m] + hi[m]) * 0.001 * this.sr, half = 0.5 * (hi[m] - lo[m]) * 0.001 * this.sr;
    const norm = 1 / (1 + 0.35 * mix);
    for (let i = 0; i < n; ++i) {
      this.phase += inc; if (this.phase >= 1) this.phase -= 1;
      const tri = this.phase < 0.5 ? 4 * this.phase - 1 : 3 - 4 * this.phase;
      this.dl.write(this.pre2.tick(this.pre1.tick(0.5 * (Lb[i] + Rb[i]))));
      const wl = this.postL.tick(this.dl.read(centre + half * tri)), wr = this.postR.tick(this.dl.read(centre - half * tri));
      Lb[i] = (Lb[i] + wl * mix) * norm; Rb[i] = (Rb[i] + wr * mix) * norm;
    }
  }
}

class SpectralFx {
  constructor() {
    const N = 1024, B = N / 2 + 1;
    this.N = N; this.H = 256; this.B = B;
    this.win = new Float64Array(N);
    this.inRing = [new Float64Array(N), new Float64Array(N)]; this.outAcc = [new Float64Array(N), new Float64Array(N)]; this.dryRing = [new Float64Array(N), new Float64Array(N)];
    const two = () => [new Float64Array(B), new Float64Array(B)];
    this.lastPh = two(); this.sumPh = two(); this.smag = two(); this.frzMag = two(); this.frzFrq = two();
    this.re = new Float64Array(N); this.im = new Float64Array(N);
    this.mag = new Float64Array(B); this.frq = new Float64Array(B); this.oMag = new Float64Array(B); this.oFrq = new Float64Array(B);
    this.captured = [false, false]; this.pos = 0; this.hop = 0; this.rng = new Rng();
    this.mode = 0; this.amount = 0.5; this.freeze = false; this.sr = 48000;
  }
  prepare(sr) { this.sr = sr; for (let k = 0; k < this.N; ++k) this.win[k] = 0.5 - 0.5 * Math.cos(kTwoPi * k / this.N); this.reset(); }
  reset() {
    for (const a of [this.inRing, this.outAcc, this.dryRing, this.lastPh, this.sumPh, this.smag, this.frzMag, this.frzFrq]) { a[0].fill(0); a[1].fill(0); }
    this.captured = [false, false]; this.pos = 0; this.hop = 0; this.rng.seed(0x5ec7a1);
  }
  static wrap(p) { return p - kTwoPi * Math.floor((p + kPi) / kTwoPi); }
  frame(c) {
    const N = this.N, B = this.B, H = this.H, re = this.re, im = this.im, mag = this.mag, frq = this.frq, oMag = this.oMag, oFrq = this.oFrq;
    for (let k = 0; k < N; ++k) { re[k] = this.inRing[c][(this.pos + k) & (N - 1)] * this.win[k]; im[k] = 0; }
    fftInPlace(re, im, N);
    const expect = kTwoPi * H / N;
    let peak = 0;
    for (let k = 0; k < B; ++k) {
      const m = Math.sqrt(re[k] * re[k] + im[k] * im[k]), ph = Math.atan2(im[k], re[k]);
      const d = SpectralFx.wrap(ph - this.lastPh[c][k] - expect * k);
      this.lastPh[c][k] = ph; mag[k] = m; frq[k] = k + d / expect; if (m > peak) peak = m;
    }
    if (this.freeze) {
      if (!this.captured[c]) { this.frzMag[c].set(mag); this.frzFrq[c].set(frq); this.captured[c] = true; }
      mag.set(this.frzMag[c]); frq.set(this.frzFrq[c]);
    } else this.captured[c] = false;
    let blend = 0;
    const amount = this.amount, mode = this.mode;
    if (mode === 1) {
      const ratio = Math.pow(2, (amount - 0.5) * 4);
      oMag.fill(0); for (let k = 0; k < B; ++k) oFrq[k] = k;
      for (let k = 0; k < B; ++k) { const nk = Math.floor(k * ratio + 0.5); if (nk > 0 && nk < B) { oMag[nk] += mag[k]; oFrq[nk] = frq[k] * ratio; } }
    } else if (mode === 2 || mode === 3) { oMag.set(mag); oFrq.set(frq); blend = amount; }
    else if (mode === 4) { const thr = amount * amount * peak * 0.5; for (let k = 0; k < B; ++k) { oMag[k] = mag[k] > thr ? mag[k] : 0; oFrq[k] = frq[k]; } }
    else {
      const t = 0.02 + amount * amount * 2, a = 1 - Math.exp(-H / (t * this.sr)), sm = this.smag[c];
      for (let k = 0; k < B; ++k) { sm[k] += a * (mag[k] - sm[k]); oMag[k] = sm[k]; oFrq[k] = frq[k]; }
    }
    const sp = this.sumPh[c];
    for (let k = 0; k < B; ++k) {
      sp[k] = SpectralFx.wrap(sp[k] + expect * oFrq[k]);
      let cr = Math.cos(sp[k]), ci = Math.sin(sp[k]);
      if (blend > 0) {
        let tr = 1, ti = 0;
        if (mode === 3) { const rp = this.rng.uni() * kTwoPi; tr = Math.cos(rp); ti = Math.sin(rp); }
        cr = cr * (1 - blend) + tr * blend; ci = ci * (1 - blend) + ti * blend;
      }
      re[k] = oMag[k] * cr; im[k] = oMag[k] * ci;
    }
    im[0] = 0; im[N / 2] = 0;
    for (let k = 1; k < N / 2; ++k) { re[N - k] = re[k]; im[N - k] = -im[k]; }
    for (let k = 0; k < N; ++k) im[k] = -im[k];
    fftInPlace(re, im, N);
    const scale = 1 / (N * 1.5), acc = this.outAcc[c];
    for (let k = 0; k < N; ++k) acc[(this.pos + k) & (N - 1)] += re[k] * this.win[k] * scale;
  }
  process(Lb, Rb, n, mode, amount, freeze, mix) {
    this.mode = mode; this.amount = amount; this.freeze = freeze;
    const N = this.N;
    for (let i = 0; i < n; ++i) {
      for (let c = 0; c < 2; ++c) {
        const buf = c ? Rb : Lb, x = buf[i], p = this.pos;
        this.inRing[c][p] = x;
        const wet = this.outAcc[c][p]; this.outAcc[c][p] = 0;
        const dry = this.dryRing[c][p]; this.dryRing[c][p] = x;
        buf[i] = dry * (1 - mix) + wet * mix;
      }
      this.pos = (this.pos + 1) & (N - 1);
      if (++this.hop === this.H) { this.hop = 0; this.frame(0); this.frame(1); }
    }
  }
}

class Granular {
  constructor() {
    this.buf = [new DelayLine(), new DelayLine()];
    this.g = []; for (let i = 0; i < 32; ++i) this.g.push({ on: false, d: 0, inc: 1, gl: 1, gr: 1, age: 0, len: 1 });
    this.spawnAcc = 0; this.sr = 48000; this.maxDelay = 0; this.rng = new Rng();
  }
  prepare(sr) { this.sr = sr; this.buf[0].resize(Math.floor(sr * 3)); this.buf[1].resize(Math.floor(sr * 3)); this.maxDelay = this.buf[0].mask - 8; this.reset(); }
  reset() { this.buf[0].clear(); this.buf[1].clear(); for (const x of this.g) x.on = false; this.spawnAcc = 0; this.rng.seed(0x6a7a11); }
  process(Lb, Rb, n, sizeMs, density, pitch, spray, reverse, mix) {
    const sr = this.sr, baseLen = sizeMs * 0.001 * sr, ratio = Math.pow(2, pitch / 12);
    const norm = 1 / Math.sqrt(Math.max(1, density * sizeMs * 0.001)), rng = this.rng;
    for (let i = 0; i < n; ++i) {
      this.buf[0].write(Lb[i]); this.buf[1].write(Rb[i]);
      this.spawnAcc += density / sr;
      while (this.spawnAcc >= 1) {
        this.spawnAcc -= 1;
        for (const x of this.g) {
          if (x.on) continue;
          const len = Math.max(16, Math.trunc(baseLen * (1 + 0.4 * spray * rng.bi())));
          const rev = rng.uni() < reverse, inc = rev ? -ratio : ratio;
          let d0 = 2 + Math.max(0, len * (inc - 1)) + spray * rng.uni() * sr;
          const span = len * Math.abs(1 - inc);
          if (d0 + span > this.maxDelay) d0 = Math.max(2, this.maxDelay - span);
          const a = (rng.bi() * spray + 1) * 0.25 * kPi;
          x.on = true; x.d = d0; x.inc = inc; x.gl = Math.cos(a) * 1.41421356; x.gr = Math.sin(a) * 1.41421356; x.age = 0; x.len = len;
          break;
        }
      }
      let wl = 0, wr = 0;
      for (const x of this.g) {
        if (!x.on) continue;
        const w = 0.5 - 0.5 * Math.cos(kTwoPi * x.age / x.len), d = clampf(x.d, 1, this.maxDelay);
        wl += this.buf[0].read(d) * w * x.gl; wr += this.buf[1].read(d) * w * x.gr;
        x.d += 1 - x.inc;
        if (++x.age >= x.len) x.on = false;
      }
      Lb[i] = Lb[i] * (1 - mix) + wl * norm * mix; Rb[i] = Rb[i] * (1 - mix) + wr * norm * mix;
    }
  }
}

class Glitch {
  constructor() { this.ring = [new Float32Array(16), new Float32Array(16)]; this.mask = 15; this.rng = new Rng(); this.sr = 48000; this.reset(); }
  prepare(sr) { this.sr = sr; let n = 16; while (n < sr * 4) n <<= 1; this.ring = [new Float32Array(n), new Float32Array(n)]; this.mask = n - 1; this.reset(); }
  reset() {
    this.ring[0].fill(0); this.ring[1].fill(0);
    this.wc = 0; this.divLeft = 0; this.event = 0; this.evLen = 1; this.evPos = 0; this.sliceLen = 1; this.evStart = 0;
    this.fade = 0; this.holdL = 0; this.holdR = 0; this.holdCount = 0; this.rng.seed(0x611c4);
  }
  at(c, abs) { return this.ring[c][(abs >>> 0) & this.mask]; }
  process(Lb, Rb, n, bpm, division, chance, crush, mix) {
    const sr = this.sr, beats = 1 / (1 << clampf(division, 0, 3));
    const divLen = Math.max(64, Math.trunc(beats * 60 / clampf(bpm, 20, 400) * sr));
    const fC = onePoleCoef(0.003, sr), q = Math.pow(2, 16 - crush * 13 - 1), holdN = 1 + crush * crush * 23, rng = this.rng;
    for (let i = 0; i < n; ++i) {
      this.ring[0][this.wc & this.mask] = Lb[i]; this.ring[1][this.wc & this.mask] = Rb[i];
      this.wc = (this.wc + 1) >>> 0;
      if (--this.divLeft <= 0) {
        this.divLeft = divLen; this.event = 0;
        if (rng.uni() < chance) {
          this.event = 1 + (rng.next() % 4); this.evPos = 0; this.evLen = divLen; this.evStart = this.wc;
          if (this.event === 1) { this.sliceLen = Math.max(32, divLen >> (rng.next() % 3)); this.evStart = (this.wc - this.sliceLen) >>> 0; }
          if (this.event === 2) this.evStart = (this.wc - divLen) >>> 0;
        }
      }
      let gl = Lb[i], gr = Rb[i];
      if (this.event !== 0) {
        let a = 1;
        const ev = this.event, pos = this.evPos;
        if (ev === 1) {
          const p = pos % this.sliceLen;
          gl = this.at(0, this.evStart + p); gr = this.at(1, this.evStart + p);
          a = Math.min(1, Math.min(p, this.sliceLen - p) / 48);
        } else if (ev === 2) {
          const idx = this.evStart + (divLen - 1 - pos);
          gl = this.at(0, idx); gr = this.at(1, idx);
        } else if (ev === 3) {
          const t = pos / this.evLen, posf = this.evLen * (t - 0.5 * t * t), i0 = this.evStart + Math.floor(posf), fr = posf - Math.floor(posf);
          gl = this.at(0, i0) + (this.at(0, i0 + 1) - this.at(0, i0)) * fr;
          gr = this.at(1, i0) + (this.at(1, i0 + 1) - this.at(1, i0)) * fr;
          a = 1 - t * t;
        } else {
          const step = Math.max(8, Math.trunc(this.evLen / 8));
          a = (Math.trunc(pos / step) & 1) ? 0 : 1;
        }
        gl *= a; gr *= a;
        if (++this.evPos >= this.evLen) this.event = 0;
      }
      this.fade += fC * ((this.event !== 0 ? 1 : 0) - this.fade);
      let ol = Lb[i] + (gl - Lb[i]) * this.fade, orr = Rb[i] + (gr - Rb[i]) * this.fade;
      if (crush > 0) {
        if ((this.holdCount += 1) >= holdN) { this.holdCount -= holdN; this.holdL = Math.round(ol * q) / q; this.holdR = Math.round(orr * q) / q; }
        ol = this.holdL; orr = this.holdR;
      }
      Lb[i] = Lb[i] * (1 - mix) + ol * mix; Rb[i] = Rb[i] * (1 - mix) + orr * mix;
    }
  }
}

class Haas {
  constructor() { this.dl = new DelayLine(); this.cur = 0; this.sr = 48000; }
  prepare(sr) { this.sr = sr; this.dl.resize(Math.floor(sr * 0.05)); this.reset(); }
  reset() { this.dl.clear(); this.cur = 0; }
  process(Lb, Rb, n, ms) {
    const target = clampf(ms * 0.001 * this.sr, 1, this.sr * 0.045), c = onePoleCoef(0.05, this.sr);
    for (let i = 0; i < n; ++i) { this.cur += c * (target - this.cur); this.dl.write(Rb[i]); Rb[i] = this.dl.read(Math.max(1, this.cur)); }
  }
}

class InputAnalyser {
  constructor() { this.n = 24; this.c = []; this.s = []; for (let b = 0; b < 24; ++b) { this.c.push(new BiquadCoef()); this.s.push(new BiquadState()); } this.env = new Float64Array(24); this.freq = new Float64Array(24); this.sr = 0; }
  prepare(sr) {
    this.sr = sr;
    const lo = 110, hi = Math.min(9000, sr * 0.42), bwOct = Math.log2(hi / lo) / 23, p2 = Math.pow(2, bwOct * 0.85), q = Math.sqrt(p2) / (p2 - 1);
    for (let b = 0; b < 24; ++b) { this.freq[b] = lo * Math.pow(hi / lo, b / 23); this.c[b].bandpass(this.freq[b], q, sr); }
    this.reset();
  }
  reset() { for (let b = 0; b < 24; ++b) { this.s[b].reset(); this.env[b] = 0; } }
  process(inL, inR, n) {
    const aC = onePoleCoef(0.004, this.sr), rC = onePoleCoef(0.04, this.sr);
    for (let i = 0; i < n; ++i) {
      const x = 0.5 * (inL[i] + inR[i]);
      for (let b = 0; b < 24; ++b) { const y = Math.abs(this.s[b].tick(this.c[b], x)); this.env[b] += (y > this.env[b] ? aC : rC) * (y - this.env[b]); }
    }
  }
  at(f) {
    const fr = this.freq, env = this.env;
    if (f <= fr[0]) return env[0];
    if (f >= fr[23]) return env[23];
    const pos = Math.log(f / fr[0]) / Math.log(fr[23] / fr[0]) * 23, i = Math.floor(pos), t = pos - i;
    return env[i] + (env[i + 1] - env[i]) * t;
  }
}

// ---------------------------------------------------------------- engine

const VOWEL_POS = [[0.50, 0.95], [0.12, 0.55], [0.05, 0.08], [0.88, 0.55], [0.95, 0.08]];
function panGains(pan, out) {
  const a = (clampf(pan, -1, 1) + 1) * 0.25 * kPi;
  out[0] = Math.cos(a) * 1.41421356; out[1] = Math.sin(a) * 1.41421356;
}
function makeLayerCtl() {
  return {
    on: false, engine: 0, vowelX: 0.5, vowelY: 0.9, shiftRatio: 1, breath: 0, tense: 0.5, shapeA: 0.5, shapeB: 0.3, throat: 1,
    attack: 0.04, decay: 0.2, sustain: 0.85, release: 0.25, tuneOn: false, bendOn: true, vocSource: 0, vocBands: 0, vocCarrier: 0, vocAttack: 0.002, vocRelease: 0.002, vocWidth: 0.55, vocSib: 0, vocShift: 0, vocEmph: 0, vocFreeze: false, tuneSpeed: 0.02, human: 0.25, transpose: 0,
    harm: [0, 1, 2, 3].map(() => ({ on: false, semis: 0, fine: 0, level: 0 })), key: 0, mask: 0x0fff, tuneRatio: 1,
  };
}

// ---------------------------------------------------------------- LFOs and modulation (port of DSP/VVMod.hpp)

// Custom LFO table from nodes [x, y, c] (c = y of the quadratic bezier control point of the segment starting there).
function buildLfoTable(nodes, out) {
  let x = [], y = [], c = [];
  for (const nd of (nodes || []).slice(0, kMaxLfoNodes)) { x.push(clampf(nd[0], 0, 1)); y.push(clampf(nd[1], -1, 1)); c.push(clampf(nd[2], -1.5, 1.5)); }
  if (x.length < 2) { x = [0, 0.25, 0.75, 1]; y = [0, 1, -1, 0]; c = [0.5, 1, -0.5, 0]; }
  const order = x.map((_, i) => i).sort((a, b) => x[a] - x[b]);
  x = order.map((i) => x[i]); y = order.map((i) => y[i]); c = order.map((i) => c[i]);
  const n = x.length; x[0] = 0; x[n - 1] = 1;
  let k = 0;
  for (let i = 0; i <= kLfoTable; ++i) {
    const px = i / kLfoTable;
    while (k < n - 2 && px > x[k + 1]) ++k;
    const span = x[k + 1] - x[k], t = span > 1e-6 ? clampf((px - x[k]) / span, 0, 1) : 1, u = 1 - t;
    out[i] = clampf(u * u * y[k] + 2 * u * t * c[k] + t * t * y[k + 1], -1, 1);
  }
  return out;
}
class Lfo {
  constructor() { this.table = buildLfoTable(null, new Float32Array(kLfoTable + 1)); this.rng = new Rng(); this.phase = 0; this.prev = 0; this.next = 0; this.sh = 0; this.cycles = -1; this.done = false; this.value = 0; }
  seed(s) { this.rng.seed(s); this.next = this.rng.bi(); this.prev = 0; this.sh = this.rng.bi(); }
  reset() { this.phase = 0; this.done = false; this.cycles = -1; this.value = 0; }
  retrigger() { this.phase = 0; this.done = false; this.newCycle(); }
  newCycle() { this.prev = this.next; this.next = this.rng.bi(); this.sh = this.rng.bi(); }
  process(s, dt, b1, bps, hostPlaying) {
    if (s.sync && hostPlaying && !s.retrig && !s.hold) {
      const pos = b1 / LFO_SYNC_BEATS[clampf(s.syncRate, 0, 19)], cyc = Math.floor(pos);
      if (cyc !== this.cycles) { this.cycles = cyc; this.newCycle(); }
      this.phase = pos - cyc;
    } else if (!this.done) {
      const freq = s.sync ? bps / LFO_SYNC_BEATS[clampf(s.syncRate, 0, 19)] : s.rate;
      this.phase += freq * dt;
      if (this.phase >= 1) {
        if (s.hold) { this.phase = 1; this.done = true; } else { this.phase -= Math.floor(this.phase); this.newCycle(); }
      }
    }
    let ph = this.phase + s.phase;
    if (ph >= 1 && !(this.done && s.phase === 0)) ph -= Math.floor(ph);
    if (ph > 1) ph = 1;
    this.value = this.shape(s.shape, ph);
    return this.value;
  }
  shape(s, ph) {
    switch (s) {
      case LS.Sine: return Math.sin(kTwoPi * ph);
      case LS.Triangle: return ph < 0.25 ? 4 * ph : ph < 0.75 ? 2 - 4 * ph : 4 * ph - 4;
      case LS.SawUp: return 2 * ph - 1;
      case LS.SawDown: return 1 - 2 * ph;
      case LS.Square: return ph < 0.5 ? 1 : -1;
      case LS.Pulse: return ph < 0.25 ? 1 : -1;
      case LS.Noise: { const w = 0.5 - 0.5 * Math.cos(kPi * ph); return this.prev + (this.next - this.prev) * w; }
      case LS.SampleHold: return this.sh;
      default: {
        const f = clampf(ph, 0, 1) * kLfoTable, i = Math.floor(f);
        if (i >= kLfoTable) return this.table[kLfoTable];
        return this.table[i] + (this.table[i + 1] - this.table[i]) * (f - i);
      }
    }
  }
}

// ---------------------------------------------------------------- arpeggiator and vector recorder

const ARP_RATE_BEATS = [4, 2, 1, 2 / 3, 0.5, 0.75, 1 / 3, 0.25, 0.375, 1 / 6, 0.125];
class Arpeggiator {
  constructor() { this.rng = new Rng(); this.held = []; this.ev = []; this.orderCounter = 0; this.lastVel = 0.8; this.lastNote = -1; this.nextStep = 0; this.reset(); }
  reset() { this.held = []; this.ev = []; this.stepIndex = 0; this.seqIndex = 0; this.repeatLeft = 0; this.walk = 0; this.running = false; this.rng.seed(0xA4B1); }
  keyDown(note, vel) {
    if (this.held.some((h) => h.note === note) || this.held.length >= 16) return;
    this.held.push({ note, vel, order: this.orderCounter++ }); this.lastVel = vel;
  }
  keyUp(note) { const i = this.held.findIndex((h) => h.note === note); if (i >= 0) this.held.splice(i, 1); }
  clearHeld() { this.held = []; }
  process(b0, b1, s, hostPlaying, bps, emit) {
    const stepLen = ARP_RATE_BEATS[clampf(s.rate, 0, 10)];
    if (this.held.length === 0) { if (this.running) { this.running = false; this.flushOffs(b0, emit); } }
    else if (!this.running) {
      this.running = true; this.stepIndex = 0; this.seqIndex = 0; this.repeatLeft = 0; this.walk = 0;
      this.nextStep = hostPlaying ? Math.ceil(b0 / stepLen - 1e-9) * stepLen : b0;
    }
    if (this.running) { let guard = 0; while (this.nextStep < b1 && guard++ < 64) { this.fireStep(this.nextStep, stepLen, s, bps); this.nextStep += stepLen; } }
    for (;;) {
      let best = -1;
      for (let i = 0; i < this.ev.length; ++i) if (this.ev[i].beat < b1 && (best < 0 || this.ev[i].beat < this.ev[best].beat)) best = i;
      if (best < 0) break;
      const e = this.ev[best]; this.ev[best] = this.ev[this.ev.length - 1]; this.ev.pop();
      emit(e);
    }
  }
  flushOffs(beat, emit) { for (const e of this.ev) if (!e.on) emit({ beat, note: e.note, vel: 0, on: false }); this.ev = []; }
  push(e) { if (this.ev.length < 96) this.ev.push(e); }
  buildSequence(s) {
    const base = this.held.slice();
    if (s.mode === 5) base.sort((a, b) => a.order - b.order); else base.sort((a, b) => a.note - b.note);
    const oct = s.octMode === 3 ? 1 : clampf(s.octaves, 1, 4), order = [];
    if (s.octMode === 1) for (let o = oct - 1; o >= 0; --o) order.push(o);
    else if (s.octMode === 2) { for (let o = 0; o < oct; ++o) order.push(o); for (let o = oct - 2; o >= 1; --o) order.push(o); }
    else for (let o = 0; o < oct; ++o) order.push(o);
    const seq = [];
    for (const o of order) for (const h of base) if (seq.length < 64) seq.push(h.note + 12 * o);
    return seq;
  }
  pick(s, len) {
    const i = this.seqIndex++;
    switch (s.mode) {
      case 1: return len - 1 - (i % len);
      case 2: { if (len < 2) return 0; const p = 2 * len - 2, k = i % p; return k < len ? k : p - k; }
      case 3: { if (len < 2) return 0; const p = 2 * len - 2, k = i % p; return k < len ? len - 1 - k : k - len + 1; }
      case 4: { const p = 2 * len, k = i % p; return k < len ? k : p - 1 - k; }
      case 6: return this.rng.next() % len;
      case 7: { this.walk += (this.rng.next() & 1) ? 1 : -1; this.walk = ((this.walk % len) + len) % len; return this.walk; }
      case 8: { const k = i % len; return (k & 1) ? len - 1 - (k >> 1) : k >> 1; }
      case 9: { const k = i % len, mid = (len - 1) >> 1, off = (k + 1) >> 1; return (k & 1) ? Math.min(len - 1, mid + off) : Math.max(0, mid - off); }
      case 10: { if (len < 2) return 0; const k = i % (2 * (len - 1)); return (k & 1) ? 1 + (k >> 1) : 0; }
      case 11: { if (len < 2) return 0; const k = i % (2 * (len - 1)); return (k & 1) ? k >> 1 : len - 1; }
      default: return i % len;
    }
  }
  fireStep(t, stepLen, s, bps) {
    const patternStep = this.stepIndex % clampf(s.steps, 1, 16), stepNo = this.stepIndex++;
    const swingDelay = (stepNo & 1) ? s.swing * stepLen * 0.5 : 0;
    const pv = s.pattern[patternStep];
    if (pv === 0) return;
    if (this.rng.uni() > s.prob) return;
    const seq = this.buildSequence(s), len = seq.length;
    if (len === 0) return;
    const notes = [];
    if (s.mode === 12) { for (let i = 0; i < len && notes.length < 16; ++i) notes.push(seq[i]); }
    else {
      if (this.repeatLeft <= 0) { this.lastNote = seq[this.pick(s, len) % len]; this.repeatLeft = Math.max(1, s.repeat); }
      --this.repeatLeft;
      let note = this.lastNote;
      if (s.octMode === 3) note += 12 * (this.rng.next() % clampf(s.octaves, 1, 4));
      notes.push(note);
    }
    const ratchet = s.ratchetProb > 0 && this.rng.uni() < s.ratchetProb;
    const hits = ratchet ? clampf(s.ratchet, 1, 4) : 1, hitLen = stepLen / hits;
    const vel = this.lastVel * (pv === 2 ? 1 + 0.6 * s.accent : 1 - 0.25 * s.accent);
    for (let h = 0; h < hits; ++h) {
      let on = t + swingDelay + h * hitLen;
      if (s.humanize > 0) on += this.rng.bi() * s.humanize * 0.015 * bps;
      const off = on + Math.max(0.02, hitLen * s.gate);
      const v = clampf(vel * (1 + (s.humanize > 0 ? this.rng.bi() * 0.2 * s.humanize : 0)) * (h === 0 ? 1 : 0.85), 0.05, 1);
      for (const nn of notes) {
        if (nn < 0 || nn > 127) continue;
        this.push({ beat: Math.max(on, t), note: nn, vel: v, on: true });
        this.push({ beat: off, note: nn, vel: 0, on: false });
      }
    }
  }
}

// Records the X/Y position at 16 points per beat for 1, 4, 8 or 16 bars of 4/4, then loops it in time.
const VEC_PER_BEAT = 16, VEC_MAX_POINTS = 1024;
class VectorRecorder {
  constructor() { this.px = new Float32Array(VEC_MAX_POINTS); this.py = new Float32Array(VEC_MAX_POINTS); this.points = 0; this.lengthBeats = 0; this.startBeat = 0; this.state = 0; this.pendingBars = 4; this.outX = 0.5; this.outY = 0.5; }
  reset() { if (this.state === 1 || this.state === 2) this.state = this.points > 0 ? 3 : 0; }
  arm(bars) { this.pendingBars = bars; this.state = 1; }
  stop() { this.state = 0; }
  play() { if (this.points > 0) this.state = 3; }
  clear() { this.points = 0; this.lengthBeats = 0; this.state = 0; }
  process(b0, b1, hostPlaying, x, y) {
    this.outX = x; this.outY = y;
    if (this.state === 1) {
      const start = hostPlaying ? Math.ceil(b0 / 4 - 1e-9) * 4 : b0;
      if (start < b1) { this.startBeat = start; this.lengthBeats = this.pendingBars * 4; this.points = 0; this.state = 2; }
    }
    if (this.state === 2) {
      const target = Math.min(VEC_MAX_POINTS, this.lengthBeats * VEC_PER_BEAT);
      const upto = Math.floor((b1 - this.startBeat) * VEC_PER_BEAT);
      while (this.points < upto && this.points < target) { this.px[this.points] = x; this.py[this.points] = y; ++this.points; }
      if (this.points >= target) { this.points = target; this.state = 3; }
      return;
    }
    if (this.state === 3 && this.points > 1 && this.lengthBeats > 0) {
      let pos = (b0 - this.startBeat) % this.lengthBeats; if (pos < 0) pos += this.lengthBeats;
      const f = pos * VEC_PER_BEAT, i0 = Math.floor(f) % this.points, i1 = (i0 + 1) % this.points, t = f - Math.floor(f);
      this.outX = this.px[i0] + (this.px[i1] - this.px[i0]) * t;
      this.outY = this.py[i0] + (this.py[i1] - this.py[i0]) * t;
    }
  }
  progress(b1) {
    if (this.lengthBeats <= 0) return 0;
    if (this.state === 2) return (b1 - this.startBeat) / this.lengthBeats;
    if (this.state === 3) { let p = (b1 - this.startBeat) % this.lengthBeats; if (p < 0) p += this.lengthBeats; return p / this.lengthBeats; }
    return 0;
  }
}
function vectorWeights(x, y, w) {
  x = clampf(x, 0, 1); y = clampf(y, 0, 1);
  w[0] = Math.sqrt((1 - x) * (1 - y)); w[1] = Math.sqrt(x * (1 - y)); w[2] = Math.sqrt((1 - x) * y); w[3] = Math.sqrt(x * y);
}

// ---------------------------------------------------------------- lyrics (port of VVLyrics.hpp)

const PH_NAMES = ['_', 'AA', 'AE', 'AH', 'AO', 'AW', 'AY', 'EH', 'ER', 'EY', 'IH', 'IY', 'OW', 'OY', 'UH', 'UW', 'AX',
  'B', 'CH', 'D', 'DH', 'F', 'G', 'HH', 'JH', 'K', 'L', 'M', 'N', 'NG', 'P', 'R', 'S', 'SH', 'T', 'TH', 'V', 'W', 'Y', 'Z', 'ZH'];
const PH = {}; PH_NAMES.forEach((n, i) => { PH[n === '_' ? 'SIL' : n] = i; });
const PH_COUNT = PH_NAMES.length;
const phonemeFromName = (s) => { const u = String(s).replace(/[^A-Za-z]/g, '').toUpperCase(); if (u === 'WH') return PH.W; const i = PH_NAMES.indexOf(u); return i > 0 ? i : -1; };
const isVowelPh = (p) => p >= PH.AA && p <= PH.AX;
/*LYRIC_DATA_BEGIN*/
// generated from DSP/VVLyrics.hpp by gen_lyrics.py
const LYRIC_DICT = [["a", "AX"], ["the", "DH AX"], ["of", "AX V"], ["to", "T UW"], ["you", "Y UW"], ["your", "Y AO R"], ["you're", "Y AO R"], ["i", "AY"], ["i'm", "AY M"], ["i'll", "AY L"], ["i've", "AY V"], ["me", "M IY"], ["my", "M AY"], ["we", "W IY"], ["we're", "W IY R"], ["be", "B IY"], ["he", "HH IY"], ["she", "SH IY"], ["they", "DH EY"], ["are", "AA R"], ["is", "IH Z"], ["was", "W AA Z"], ["were", "W ER"], ["have", "HH AE V"], ["has", "HH AE Z"], ["do", "D UW"], ["does", "D AH Z"], ["done", "D AH N"], ["one", "W AH N"], ["once", "W AH N S"], ["two", "T UW"], ["who", "HH UW"], ["what", "W AH T"], ["where", "W EH R"], ["there", "DH EH R"], ["their", "DH EH R"], ["here", "HH IY R"], ["come", "K AH M"], ["some", "S AH M"], ["love", "L AH V"], ["above", "AX B AH V"], ["heart", "HH AA R T"], ["heaven", "HH EH V AX N"], ["eyes", "AY Z"], ["eye", "AY"], ["light", "L AY T"], ["night", "N AY T"], ["tonight", "T AX N AY T"], ["high", "HH AY"], ["higher", "HH AY ER"], ["sky", "S K AY"], ["fly", "F L AY"], ["world", "W ER L D"], ["through", "TH R UW"], ["though", "DH OW"], ["thought", "TH AO T"], ["enough", "IH N AH F"], ["again", "AX G EH N"], ["alive", "AX L AY V"], ["forever", "F ER EH V ER"], ["never", "N EH V ER"], ["ever", "EH V ER"], ["every", "EH V R IY"], ["everything", "EH V R IY TH IH NG"], ["together", "T AX G EH DH ER"], ["believe", "B IH L IY V"], ["feel", "F IY L"], ["free", "F R IY"], ["fire", "F AY ER"], ["desire", "D IH Z AY ER"], ["soul", "S OW L"], ["home", "HH OW M"], ["gone", "G AO N"], ["only", "OW N L IY"], ["oh", "OW"], ["ooh", "UW"], ["ah", "AA"], ["aah", "AA"], ["la", "L AA"], ["na", "N AA"], ["yeah", "Y EH"], ["hey", "HH EY"], ["whoa", "W OW"], ["mmm", "M"], ["hmm", "HH M"], ["don't", "D OW N T"], ["won't", "W OW N T"], ["can't", "K AE N T"], ["know", "N OW"], ["knew", "N UW"], ["water", "W AO T ER"], ["ocean", "OW SH AX N"], ["energy", "EH N ER JH IY"], ["euphoria", "Y UW F AO R IY AX"], ["human", "HH Y UW M AX N"], ["humans", "HH Y UW M AX N Z"], ["command", "K AX M AE N D"], ["commander", "K AX M AE N D ER"], ["accepted", "AE K S EH P T IH D"], ["system", "S IH S T AX M"], ["systems", "S IH S T AX M Z"], ["online", "AO N L AY N"], ["offline", "AO F L AY N"], ["protocol", "P R OW T AX K AO L"], ["initiate", "IH N IH SH IY EY T"], ["initiated", "IH N IH SH IY EY T IH D"], ["sequence", "S IY K W AX N S"], ["activate", "AE K T IH V EY T"], ["activated", "AE K T IH V EY T IH D"], ["warning", "W AO R N IH NG"], ["target", "T AA R G IH T"], ["acquired", "AX K W AY ER D"], ["resistance", "R IH Z IH S T AX N S"], ["unit", "Y UW N IH T"], ["units", "Y UW N IH T S"], ["machine", "M AX SH IY N"], ["machines", "M AX SH IY N Z"], ["robot", "R OW B AA T"], ["data", "D EY T AX"], ["signal", "S IH G N AX L"], ["error", "EH R ER"], ["engage", "IH N G EY JH"], ["engaged", "IH N G EY JH D"], ["obey", "OW B EY"], ["comply", "K AX M P L AY"], ["directive", "D ER EH K T IH V"], ["orbit", "AO R B IH T"], ["galaxy", "G AE L AX K S IY"], ["future", "F Y UW CH ER"], ["universe", "Y UW N IH V ER S"], ["music", "M Y UW Z IH K"], ["beautiful", "B Y UW T IH F UH L"], ["people", "P IY P AX L"], ["voice", "V OY S"], ["voices", "V OY S IH Z"], ["rise", "R AY Z"], ["shine", "SH AY N"], ["star", "S T AA R"], ["stars", "S T AA R Z"], ["dream", "D R IY M"], ["dreams", "D R IY M Z"], ["away", "AX W EY"], ["today", "T AX D EY"], ["tomorrow", "T AX M AA R OW"], ["because", "B IH K AH Z"], ["before", "B IH F AO R"], ["inside", "IH N S AY D"], ["outside", "AW T S AY D"], ["into", "IH N T UW"], ["lose", "L UW Z"], ["move", "M UW V"], ["give", "G IH V"], ["live", "L IH V"], ["breathe", "B R IY DH"], ["said", "S EH D"], ["says", "S EH Z"], ["many", "M EH N IY"], ["any", "EH N IY"], ["been", "B IH N"], ["could", "K UH D"], ["would", "W UH D"], ["should", "SH UH D"], ["hello", "HH AX L OW"], ["goodbye", "G UH D B AY"], ["okay", "OW K EY"], ["yes", "Y EH S"], ["no", "N OW"], ["go", "G OW"], ["so", "S OW"], ["oxygen", "AA K S IH JH AX N"], ["vektur", "V EH K T ER"], ["child", "CH AY L D"], ["children", "CH IH L D R AX N"], ["rhythm", "R IH DH AX M"], ["woman", "W UH M AX N"], ["women", "W IH M AX N"], ["angel", "EY N JH AX L"], ["angels", "EY N JH AX L Z"], ["vocal", "V OW K AX L"], ["cymatics", "S AY M AE T IH K S"], ["temple", "T EH M P AX L"]];
const LYRIC_RULES = [" |a| |AX", "|are| |AA R", " |ar|o|AX R", "|ar|#|EH R", "^|as|#|EY S", "|a|wa|AX", "|aw||AO", " :|any||EH N IY", "|a|^+#|EY", "#:|ally||AX L IY", " |al|#|AX L", "|again||AX G EH N", "#:|ag|e|IH JH", "|a|^+:#|AE", " :|a|^+ |EY", "|a|^%|EY", " |arr||AX R", "|arr||AE R", " :|ar| |AA R", "|ar| |ER", "|ar||AA R", "|air||EH R", "|ai||EY", "|ay||EY", "|au||AO", "#:|al| |AX L", "#:|als| |AX L Z", "|alk||AO K", "|al|^|AO L", " :|able||EY B AX L", "|able||AX B AX L", "|ang|+|EY N JH", "|a||AE", " |be|^#|B IH", "|being||B IY IH NG", " |both| |B OW TH", " |bus|#|B IH Z", "|buil||B IH L", "|b||B", " |ch|^|K", "^e|ch||K", "|ch||CH", " s|ci|#|S AY", "|ci|a|SH", "|ci|o|SH", "|ci|en|SH", "|c|+|S", "|ck||K", "|com|%|K AH M", "|c||K", "#:|ded| |D IH D", ".e|d| |D", "#^:e|d| |T", " |de|^#|D IH", " |do| |D UW", " |does||D AH Z", " |doing||D UW IH NG", " |dow||D AW", "|du|a|JH UW", "|d||D", "#:|e| |", " :^|e| |", " :|e| |IY", "#|ed| |D", "#:|e|d |", "|ev|er|EH V", "|e|^%|IY", "|eri|#|IY R IY", "|eri||EH R IH", "#:|er|#|ER", "|er|#|EH R", "|er||ER", " |even||IY V EH N", "#:|e|w|", "@|ew||UW", "|ew||Y UW", "|e|o|IY", "#:s|es| |IH Z", "#:c|es| |IH Z", "#:g|es| |IH Z", "#:z|es| |IH Z", "#:x|es| |IH Z", "#:j|es| |IH Z", "#:ch|es| |IH Z", "#:sh|es| |IH Z", "#:|e|s |", "#:|ely| |L IY", "#:|ement||M EH N T", "|eful||F UH L", "|ee||IY", "|earn||ER N", " |ear|^|ER", "|ead||EH D", "#:|ea| |IY AX", "|ea|su|EH", "|ea||IY", "|eigh||EY", "|ei||IY", " |eye||AY", "|ey||IY", "|eu||Y UW", "|e||EH", "|ful||F UH L", "|f||F", "|giv||G IH V", " |g|i^|G", "|ge|t|G EH", "su|gges||G JH EH S", "|gg||G", " b#|g||G", "|g|+|JH", "|great||G R EY T", "#|gh||", "|g||G", " |hav||HH AE V", " |here||HH IY R", " |hour||AW ER", "|how||HH AW", "|h|#|HH", "|h||", " |in||IH N", " |i| |AY", "|in|d|AY N", "|ier||IY ER", "#:r|ied||IY D", "|ied| |AY D", "|ien||IY EH N", "|ie|t|AY EH", " :|i|%|AY", "|i|%|IY", "|ie||IY", "|i|^+:#|IH", "|ir|#|AY R", "|iz|%|AY Z", "|is|%|AY Z", "|i|d%|AY", "+^|i|^+|IH", "|i|t%|AY", "#^:|i|^+|IH", "|i|^+|AY", "|ir||ER", "|igh||AY", "|ild||AY L D", "|ign| |AY N", "|ign|^|AY N", "|ign|%|AY N", "|ique||IY K", "|i||IH", "|j||JH", " |k|n|", "|k||K", "|lo|c#|L OW", "l|l||", "#^:|l|%|AX L", "|lead||L IY D", "|l||L", "|mov||M UW V", "|m||M", "e|ng|+|N JH", "|ng|r|NG G", "|ng|#|NG G", "|ngl|%|NG G AX L", "|ng||NG", "|nk||NG K", " |now| |N AW", "|n||N", "|of| |AX V", "|orough||ER OW", "#:|or| |ER", "#:|ors| |ER Z", "|or||AO R", " |one||W AH N", "|ow||OW", " |over||OW V ER", "|ov||AH V", "|o|^%|OW", "|o|^en|OW", "|o|^i#|OW", "|ol|d|OW L", "|ought||AO T", "|ough||AH F", " |ou||AW", "h|ou|s#|AW", "|ous||AX S", "|our||AO R", "|ould||UH D", "^|ou|^l|AH", "|oup||UW P", "|ou||AW", "|oy||OY", "|oing||OW IH NG", "|oi||OY", "|oor||AO R", "|ook||UH K", "|ood||UH D", "|oo||UW", "|o|e|OW", "|o| |OW", "|oa||OW", " |only||OW N L IY", " |once||W AH N S", "|on't||OW N T", "c|o|n|AA", "|o|ng|AO", " :^|o|n|AH", "i|on||AX N", "#:|on| |AX N", "#^|on||AX N", "|o|st |OW", "|of|^|AO F", "|other||AH DH ER", "|oss| |AO S", "#:^|om||AH M", "|o||AA", "|ph||F", "|peop||P IY P", "|pow||P AW", "|put| |P UH T", "|p||P", "|quar||K W AO R", "|qu||K W", "|q||K", " |re|^#|R IY", "|rh||R", "|r||R", "|sh||SH", "#|sion||ZH AX N", "|some||S AH M", "#|sur|#|ZH ER", "|sur|#|SH ER", "#|su|#|ZH UW", "#|ssu|#|SH UW", "#|sed| |Z D", "#|s|#|Z", "|said||S EH D", "^|sion||SH AX N", "|s|s|", ".|s| |Z", "#:.e|s| |Z", "#^:##|s| |Z", "#^:#|s| |S", "u|s| |S", " :#|s| |Z", " |sch||S K", "|s|c+|", "#|sm||Z M", "|s||S", " |the| |DH AX", "|to| |T UW", "|that| |DH AE T", " |this| |DH IH S", " |they||DH EY", " |there||DH EH R", "|ther||DH ER", "|their||DH EH R", " |than| |DH AE N", " |them| |DH EH M", "|these| |DH IY Z", " |then||DH EH N", "|through||TH R UW", "|those||DH OW Z", "|though| |DH OW", " |thus||DH AH S", "|th||TH", "#:|ted| |T IH D", "s|ti|#n|CH", "|ti|o|SH", "|ti|a|SH", "|tien||SH AX N", "|tur|#|CH ER", "|tu|a|CH UW", " |two||T UW", "|t||T", " |un|i|Y UW N", " |un||AH N", " |upon||AX P AO N", "@|ur|#|UH R", "|ur|#|Y UH R", "|ur|^|ER", "|u|^ |AH", "|u|^^|AH", "|uy||AY", " g|u|#|", "g|u|%|", "g|u|#|W", "#n|u||Y UW", "@|u||UW", "|u||Y UW", "|view||V Y UW", "|v||V", " |were||W ER", "|wa|s|W AA", "|wa|t|W AA", "|where||W EH R", "|what||W AH T", "|whol||HH OW L", "|who||HH UW", "|wh||W", "|war||W AO R", "|wor|^|W ER", "|wr||R", "|w||W", "|x||K S", "|young||Y AH NG", " |you||Y UW", " |yes||Y EH S", " |y||Y", "#:^|y| |IY", "#:^|y|i|IY", " :|y| |AY", " :|y|#|AY", " :|y|^+:#|IH", " :|y|^#|AY", "|y||IH", "|z||Z"];
/*LYRIC_DATA_END*/
const LYRIC_DICT_MAP = new Map(LYRIC_DICT);
const LYRIC_RULES_PARSED = LYRIC_RULES.map((r) => { const p = r.split('|'); return { left: p[0], match: p[1], right: p[2], phon: p[3] }; });
const lyrIsV = (c) => c === 'a' || c === 'e' || c === 'i' || c === 'o' || c === 'u' || c === 'y';
const lyrIsL = (c) => c >= 'a' && c <= 'z' && c.length === 1;
const lyrIsC = (c) => lyrIsL(c) && !lyrIsV(c);
function lyrMatchLeft(ctx, w, end) {
  let p = end - 1;
  for (let i = ctx.length - 1; i >= 0; --i) {
    const c = ctx[i], x = p >= 0 ? w[p] : ' ';
    switch (c) {
      case ' ': if (lyrIsL(x)) return false; --p; break;
      case '#': if (!lyrIsV(x)) return false; --p; while (p >= 0 && lyrIsV(w[p])) --p; break;
      case ':': while (p >= 0 && lyrIsC(w[p])) --p; break;
      case '^': if (!lyrIsC(x)) return false; --p; break;
      case '.': if ('bdvgjlmnrwz'.indexOf(x) < 0) return false; --p; break;
      case '+': if (!(x === 'e' || x === 'i' || x === 'y')) return false; --p; break;
      case '@':
        if (p >= 1 && ['th', 'ch', 'sh'].includes(w.substr(p - 1, 2))) { p -= 2; break; }
        if ('tsrdlznj'.indexOf(x) < 0 || x === ' ') return false;
        --p; break;
      default: if (x !== c) return false; --p; break;
    }
  }
  return true;
}
function lyrMatchRight(ctx, w, start) {
  let p = start; const n = w.length;
  for (let i = 0; i < ctx.length; ++i) {
    const c = ctx[i], x = p < n ? w[p] : ' ';
    switch (c) {
      case ' ': if (lyrIsL(x)) return false; ++p; break;
      case '#': if (!lyrIsV(x)) return false; ++p; while (p < n && lyrIsV(w[p])) ++p; break;
      case ':': while (p < n && lyrIsC(w[p])) ++p; break;
      case '^': if (!lyrIsC(x)) return false; ++p; break;
      case '.': if ('bdvgjlmnrwz'.indexOf(x) < 0 || x === ' ') return false; ++p; break;
      case '+': if (!(x === 'e' || x === 'i' || x === 'y')) return false; ++p; break;
      case '%': {
        let ok = false;
        for (const s of ['ing', 'ely', 'er', 'es', 'ed', 'e']) {
          if (w.substr(Math.min(p, n), s.length) === s && (p + s.length >= n || !lyrIsL(w[p + s.length]))) { p += s.length; ok = true; break; }
        }
        if (!ok) return false;
        break;
      }
      default: if (x !== c) return false; ++p; break;
    }
  }
  return true;
}
const lyrAppend = (text, out) => { for (const t of text.split(' ')) if (t) { const p = phonemeFromName(t); if (p > 0) out.push(p); } };
function pronounceWord(word) {
  const out = [];
  const d = LYRIC_DICT_MAP.get(word);
  if (d) { lyrAppend(d, out); return out; }
  const w = word.split('').filter(lyrIsL).join('');
  let pos = 0;
  while (pos < w.length) {
    let matched = false;
    for (const r of LYRIC_RULES_PARSED) {
      if (!r.match || r.match[0] !== w[pos]) continue;
      if (w.substr(pos, r.match.length) !== r.match) continue;
      if (!lyrMatchLeft(r.left, w, pos)) continue;
      if (!lyrMatchRight(r.right, w, pos + r.match.length)) continue;
      lyrAppend(r.phon, out); pos += r.match.length; matched = true; break;
    }
    if (!matched) ++pos;
  }
  const dd = [];
  for (const p of out) if (!dd.length || p !== dd[dd.length - 1] || isVowelPh(p)) dd.push(p);
  return dd;
}
const LEGAL_ONSETS = [['P', 'R'], ['P', 'L'], ['B', 'R'], ['B', 'L'], ['T', 'R'], ['D', 'R'], ['K', 'R'], ['K', 'L'], ['G', 'R'], ['G', 'L'],
  ['F', 'R'], ['F', 'L'], ['TH', 'R'], ['SH', 'R'], ['S', 'T'], ['S', 'P'], ['S', 'K'], ['S', 'L'], ['S', 'M'], ['S', 'N'], ['S', 'W'],
  ['K', 'W'], ['T', 'W'], ['D', 'W'], ['P', 'Y'], ['B', 'Y'], ['F', 'Y'], ['M', 'Y'], ['K', 'Y'], ['HH', 'Y'], ['V', 'Y']].map(([a, b]) => PH[a] * 64 + PH[b]);
const legalOnset = (a, b) => LEGAL_ONSETS.includes(a * 64 + b);
const newSyllable = () => ({ onset: [], coda: [], vowel: PH.AX, text: '', cont: false, wordStart: false, stressed: false, punct: '' });
function splitSpelling(word, n) {
  if (n <= 1) return [word];
  const groups = [];
  for (let i = 0; i < word.length; ++i) {
    const c = word[i].toLowerCase();
    const v = lyrIsV(c) && !(c === 'y' && i === 0);
    if (v && (i === 0 || !lyrIsV(word[i - 1].toLowerCase()))) groups.push(i);
  }
  if (groups.length > n && word.length && word[word.length - 1].toLowerCase() === 'e' && groups[groups.length - 1] === word.length - 1) groups.pop();
  if (groups.length !== n) { const o = [word]; for (let i = 1; i < n; ++i) o.push('-'); return o; }
  const out = []; let prev = 0;
  for (let g = 1; g < n; ++g) {
    let cut = groups[g];
    if (cut > groups[g - 1] + 1 && lyrIsC(word[cut - 1].toLowerCase())) --cut;
    out.push(word.substring(prev, cut)); prev = cut;
  }
  out.push(word.substring(prev));
  return out;
}
function syllabify(ph) {
  const out = [], vowels = [];
  for (let i = 0; i < ph.length; ++i) if (isVowelPh(ph[i])) vowels.push(i);
  if (!vowels.length) {
    const s = newSyllable();
    if (ph.length && (ph[0] === PH.M || ph[0] === PH.N || ph[0] === PH.NG)) s.vowel = ph[0]; else { s.onset = ph.slice(); s.vowel = PH.AX; }
    out.push(s); return out;
  }
  let start = 0;
  for (let v = 0; v < vowels.length; ++v) {
    const s = newSyllable(), vi = vowels[v];
    for (let i = start; i < vi; ++i) s.onset.push(ph[i]);
    s.vowel = ph[vi];
    let end;
    if (v + 1 < vowels.length) {
      const next = vowels[v + 1], nc = next - vi - 1;
      let toOnset = nc === 0 ? 0 : 1;
      if (nc >= 2 && legalOnset(ph[next - 2], ph[next - 1])) toOnset = 2;
      end = next - toOnset;
    } else end = ph.length;
    for (let i = vi + 1; i < end; ++i) s.coda.push(ph[i]);
    start = end; out.push(s);
  }
  return out;
}
const isSpace = (c) => c === ' ' || c === '\t' || c === '\n' || c === '\r';
const isAlpha = (c) => /[A-Za-z]/.test(c);
function lyricsToSyllables(text) {
  const out = []; let i = 0; const n = text.length;
  while (i < n) {
    const c = text[i];
    if (isSpace(c)) { ++i; continue; }
    if (',.?!;:'.includes(c)) { if (out.length) out[out.length - 1].punct = c === ';' || c === ':' ? ',' : c; ++i; continue; }
    if ((c === '-' || c === '_') && (i + 1 >= n || isSpace(text[i + 1]) || text[i + 1] === '-' || text[i + 1] === '_')) {
      const s = newSyllable(); s.cont = true; s.text = '~'; if (out.length) s.vowel = out[out.length - 1].vowel; out.push(s); ++i; continue;
    }
    if (c === '[') {
      let close = text.indexOf(']', i); if (close < 0) close = n;
      const inner = text.substring(i + 1, close); i = close < n ? close + 1 : n;
      const parts = [[]];
      for (const tok of inner.split(/\s+/)) {
        if (tok === '-') parts.push([]);
        else if (tok) { const p = phonemeFromName(tok); if (p > 0) parts[parts.length - 1].push(p); }
      }
      let first = true;
      for (const part of parts) {
        if (!part.length) continue;
        for (const s of syllabify(part)) {
          s.wordStart = first; s.stressed = first; first = false;
          s.text = (s.onset.length ? PH_NAMES[s.onset[0]] : '') + PH_NAMES[s.vowel];
          out.push(s);
        }
      }
      continue;
    }
    let j = i;
    while (j < n && (isAlpha(text[j]) || text[j] === "'" || (text[j] === '-' && j + 1 < n && isAlpha(text[j + 1])))) ++j;
    if (j === i) { ++i; continue; }
    const word = text.substring(i, j); i = j;
    const pieces = word.split('-');
    let first = true;
    if (pieces.length > 1) {
      for (const piece of pieces) {
        const syl = syllabify(pronounceWord(piece.toLowerCase()));
        const s = syl[0];
        for (let k = 1; k < syl.length; ++k) { s.coda.push(...syl[k].onset, ...syl[k].coda); }
        s.text = piece; s.wordStart = first; s.stressed = first; first = false;
        out.push(s);
      }
    } else {
      const syl = syllabify(pronounceWord(word.replace(/-/g, '').toLowerCase()));
      const spelling = splitSpelling(word, syl.length);
      syl.forEach((s, k) => { s.text = k < spelling.length ? spelling[k] : '-'; s.wordStart = k === 0; s.stressed = k === 0; out.push(s); });
    }
  }
  return out;
}
const fmt4 = (v) => { const s = Number(v).toPrecision(4); return String(parseFloat(s)); };
const clipClean = (s) => String(s || '').replace(/[|~"\n\r]/g, '');
function clipToText(c) {
  return clipClean(c.name) + '|' + c.bars + '|' + (c.loop ? '1' : '0') + '|' + clipClean(c.lyrics) + '|' +
    (c.notes || []).map((n) => [fmt4(n.start), fmt4(n.length), n.pitch | 0, fmt4(n.velocity), n.glide ? 1 : 0, fmt4(n.vibrato)].join(':')).join(',');
}
function clipFromText(text) {
  const c = { name: 'Clip', bars: 4, loop: true, lyrics: '', notes: [] };
  const f = String(text || '').split('|');
  if (f.length > 0 && f[0]) c.name = f[0];
  if (f.length > 1) { const b = parseInt(f[1], 10); c.bars = [1, 2, 4, 8, 16].includes(b) ? b : 4; }
  if (f.length > 2) c.loop = f[2] !== '0';
  if (f.length > 3) c.lyrics = f[3];
  if (f.length > 4 && f[4]) {
    for (const item of f[4].split(',')) {
      const v = [0, 1, 60, 0.8, 0, 0], parts = item.split(':');
      if (parts.length < 3) continue;
      parts.slice(0, 6).forEach((x, k) => { if (x !== '') v[k] = parseFloat(x) || 0; });
      c.notes.push({ start: Math.max(0, v[0]), length: Math.max(1 / 32, v[1]), pitch: clampf(Math.round(v[2]), 0, 127),
        velocity: clampf(v[3], 0, 1), glide: v[4] > 0.5, vibrato: clampf(v[5], 0, 1) });
    }
  }
  return c;
}
function phonemeSeconds(p) {
  if (p === PH.AW || p === PH.AY || p === PH.EY || p === PH.OW || p === PH.OY) return 0.17;
  if (isVowelPh(p)) return p === PH.AX ? 0.07 : 0.12;
  if (p === PH.P || p === PH.T || p === PH.K) return 0.09;
  if (p === PH.B || p === PH.D || p === PH.G) return 0.07;
  if (p === PH.S || p === PH.SH || p === PH.F || p === PH.TH) return 0.1;
  if (p === PH.Z || p === PH.ZH || p === PH.V || p === PH.DH) return 0.07;
  if (p === PH.CH || p === PH.JH) return 0.11;
  if (p === PH.HH) return 0.06;
  return 0.065;
}
function speechNotes(text, basePitch, rate, monotone, bpm) {
  const out = [], syl = lyricsToSyllables(text), bps = bpm / 60;
  rate = clampf(rate, 0.3, 3);
  let t = 0, phraseStart = 0;
  for (let i = 0; i < syl.length; ++i) {
    const s = syl[i];
    if (s.cont) continue;
    let sec = phonemeSeconds(s.vowel);
    for (const p of s.onset) sec += phonemeSeconds(p);
    for (const p of s.coda) sec += phonemeSeconds(p);
    sec = Math.max(0.12, sec) / rate;
    let phraseEnd = i;
    while (phraseEnd < syl.length && !syl[phraseEnd].punct) ++phraseEnd;
    const span = Math.max(1, phraseEnd - phraseStart), pos = (i - phraseStart) / span;
    let pitch = basePitch;
    if (!monotone) {
      pitch += 2 - 3 * pos;
      if (s.stressed && s.wordStart) pitch += 1.5;
      if (s.punct === '?') pitch += 5; else if (s.punct === '.') pitch -= 2; else if (s.punct === '!') pitch += 2;
    }
    out.push({ start: t * bps, length: sec * bps * 0.94, pitch: clampf(Math.round(pitch), 0, 127), velocity: s.stressed ? 0.85 : 0.7, glide: !monotone && out.length > 0, vibrato: 0 });
    t += sec;
    if (s.punct) { t += (s.punct === ',' ? 0.18 : 0.38) / rate; phraseStart = i + 1; }
  }
  return out;
}

// ---------------------------------------------------------------- the Singer (port of VVSinger.hpp)

const SU = { CloseVL: PH_COUNT, CloseV: PH_COUNT + 1, BurstLab: PH_COUNT + 2, BurstAlv: PH_COUNT + 3, BurstVel: PH_COUNT + 4,
  Asp: PH_COUNT + 5, GlideIY: PH_COUNT + 6, GlideUW: PH_COUNT + 7, Count: PH_COUNT + 8 };
// f1 f2 f3 voice asp fric fricF fricBW dur useNext nasal
const UNIT_TABLE = [
  [500, 1500, 2500, 0, 0, 0, 0, 1, 0.05, 1, 0],
  [730, 1090, 2440, 1, 0, 0, 0, 1, 0.12, 0, 0], [660, 1720, 2410, 1, 0, 0, 0, 1, 0.12, 0, 0], [640, 1190, 2390, 1, 0, 0, 0, 1, 0.12, 0, 0],
  [570, 840, 2410, 1, 0, 0, 0, 1, 0.12, 0, 0], [730, 1090, 2440, 1, 0, 0, 0, 1, 0.12, 0, 0], [730, 1090, 2440, 1, 0, 0, 0, 1, 0.12, 0, 0],
  [530, 1840, 2480, 1, 0, 0, 0, 1, 0.12, 0, 0], [490, 1350, 1690, 1, 0, 0, 0, 1, 0.12, 0, 0], [480, 1900, 2500, 1, 0, 0, 0, 1, 0.12, 0, 0],
  [390, 1990, 2550, 1, 0, 0, 0, 1, 0.12, 0, 0], [270, 2290, 3010, 1, 0, 0, 0, 1, 0.12, 0, 0], [520, 880, 2400, 1, 0, 0, 0, 1, 0.12, 0, 0],
  [570, 840, 2410, 1, 0, 0, 0, 1, 0.12, 0, 0], [440, 1020, 2240, 1, 0, 0, 0, 1, 0.12, 0, 0], [300, 870, 2240, 1, 0, 0, 0, 1, 0.12, 0, 0],
  [500, 1500, 2500, 1, 0, 0, 0, 1, 0.07, 0, 0],
  [200, 900, 2100, 0.1, 0, 0, 0, 1, 0.045, 0, 0], [270, 2000, 2500, 0, 0, 0.8, 3200, 1600, 0.07, 1, 0], [200, 1700, 2600, 0.1, 0, 0, 0, 1, 0.045, 0, 0],
  [300, 1400, 2600, 0.55, 0, 0.12, 5500, 4000, 0.06, 0, 0], [300, 1100, 2100, 0, 0.05, 0.35, 5000, 4000, 0.09, 1, 0], [200, 1990, 2850, 0.1, 0, 0, 0, 1, 0.045, 0, 0],
  [500, 1500, 2500, 0, 0.7, 0, 0, 1, 0.06, 1, 0], [270, 2000, 2500, 0.45, 0, 0.4, 3200, 1600, 0.06, 0, 0], [200, 1990, 2850, 0, 0, 0, 0, 1, 0.055, 1, 0],
  [360, 1100, 2700, 0.7, 0, 0, 0, 1, 0.06, 0, 0], [250, 1000, 2300, 0.55, 0, 0, 0, 1, 0.065, 0, 1], [250, 1500, 2500, 0.55, 0, 0, 0, 1, 0.065, 0, 1],
  [250, 2000, 2600, 0.5, 0, 0, 0, 1, 0.065, 0, 1], [200, 900, 2100, 0, 0, 0, 0, 1, 0.055, 1, 0], [400, 1100, 1500, 0.75, 0, 0, 0, 1, 0.06, 0, 0],
  [250, 1700, 2600, 0, 0, 0.9, 6500, 1800, 0.1, 1, 0], [270, 2000, 2500, 0, 0, 0.8, 3200, 1600, 0.1, 1, 0], [200, 1700, 2600, 0, 0, 0, 0, 1, 0.055, 1, 0],
  [300, 1400, 2600, 0, 0.05, 0.25, 5500, 4000, 0.08, 1, 0], [300, 1100, 2100, 0.5, 0, 0.2, 5000, 4000, 0.06, 0, 0], [300, 700, 2200, 0.75, 0, 0, 0, 1, 0.055, 0, 0],
  [280, 2200, 3000, 0.75, 0, 0, 0, 1, 0.055, 0, 0], [250, 1700, 2600, 0.45, 0, 0.45, 6500, 1800, 0.07, 0, 0], [270, 2000, 2500, 0.45, 0, 0.4, 3200, 1600, 0.07, 0, 0],
  [200, 1500, 2500, 0, 0, 0, 0, 1, 0.05, 1, 0], [200, 1500, 2500, 0.12, 0, 0, 0, 1, 0.04, 1, 0], [200, 900, 2100, 0, 0, 1.1, 1200, 1800, 0.012, 1, 0],
  [200, 1700, 2600, 0, 0, 1.0, 4200, 2500, 0.012, 1, 0], [200, 1990, 2850, 0, 0, 1.0, 2200, 1200, 0.014, 1, 0], [500, 1500, 2500, 0, 0.6, 0, 0, 1, 0.035, 1, 0],
  [300, 2200, 2900, 1, 0, 0, 0, 1, 0.09, 0, 0], [330, 900, 2250, 1, 0, 0, 0, 1, 0.09, 0, 0],
].map((r) => ({ f1: r[0], f2: r[1], f3: r[2], voice: r[3], asp: r[4], fric: r[5], fricF: r[6], fricBW: r[7], dur: r[8], useNext: !!r[9], nasal: !!r[10] }));
const unitInfo = (u) => UNIT_TABLE[u >= 0 && u < SU.Count ? u : 0];
const unitIsVowel = (u) => isVowelPh(u) || u === SU.GlideIY || u === SU.GlideUW;
function expandPhoneme(p, out) {
  switch (p) {
    case PH.P: out.push(SU.CloseVL, SU.BurstLab, SU.Asp); break;
    case PH.B: out.push(SU.CloseV, SU.BurstLab); break;
    case PH.T: out.push(SU.CloseVL, SU.BurstAlv, SU.Asp); break;
    case PH.D: out.push(SU.CloseV, SU.BurstAlv); break;
    case PH.K: out.push(SU.CloseVL, SU.BurstVel, SU.Asp); break;
    case PH.G: out.push(SU.CloseV, SU.BurstVel); break;
    case PH.CH: out.push(SU.CloseVL, SU.BurstAlv, PH.SH); break;
    case PH.JH: out.push(SU.CloseV, SU.BurstAlv, PH.ZH); break;
    default: out.push(p); break;
  }
}
const diphthongGlide = (v) => (v === PH.AY || v === PH.EY || v === PH.OY ? SU.GlideIY : v === PH.AW || v === PH.OW ? SU.GlideUW : -1);
const kMaxClips = 8, kMaxClipNotes = 256, kMaxUnits = 14;
function makeSungSyllable(s, withCoda) {
  const on = []; for (const p of s.onset) expandPhoneme(p, on);
  const coda = [];
  if (withCoda) { const g = diphthongGlide(s.vowel); if (g >= 0) coda.push(g); for (const p of s.coda) expandPhoneme(p, coda); }
  const o = { on: on.slice(0, kMaxUnits), vowel: s.vowel, coda: coda.slice(0, kMaxUnits), codaSec: 0 };
  for (const u of o.coda) o.codaSec += unitInfo(u).dur;
  return o;
}
const emptySung = () => ({ on: [], vowel: PH.AA, coda: [], codaSec: 0 });
function compileClip(src) {
  const notes = (src.notes || []).slice().sort((a, b) => a.start - b.start).slice(0, kMaxClipNotes);
  let syl = lyricsToSyllables(src.lyrics || '');
  if (!syl.length) { const a = newSyllable(); a.vowel = PH.AA; a.text = 'ah'; syl = [a]; }
  const out = { lengthBeats: Math.max(1, src.bars) * 4, loop: !!src.loop, notes: [], syl: [] };
  for (const s of syl) if (!s.cont && out.syl.length < kMaxClipNotes) out.syl.push(makeSungSyllable(s, true));
  const S = syl.length, at = (i) => syl[i % S];
  for (let i = 0; i < notes.length; ++i) {
    const n = notes[i];
    const cont = i > 0 && at(i).cont, endsGroup = !(i + 1 < notes.length && at(i + 1).cont);
    let k = i; while (k > 0 && at(k).cont) --k;
    let s = at(k);
    if (s.cont) { s = newSyllable(); s.vowel = PH.AA; }
    if (cont) s = { ...s, onset: [] };
    out.notes.push({ start: n.start, len: n.length, vel: n.velocity, vib: n.vibrato, pitch: n.pitch, glide: !!n.glide, cont, endsGroup, syl: makeSungSyllable(s, endsGroup) });
  }
  return out;
}
const emptyClip = () => ({ lengthBeats: 16, loop: true, notes: [], syl: [] });

// fscale oq tilt breath jitter buzz ringHz ringMix combMs combFb decim robot subOctave gain
const SING_VOICES = [
  [1.17, 0.65, 0.55, 0.12, 0.004, 0.0, 0, 0, 0, 0, 1, 0, 0, 1.0], [1.20, 0.55, 0.20, 0.06, 0.003, 0.1, 0, 0, 0, 0, 1, 0, 0, 0.85],
  [1.15, 0.72, 0.60, 0.45, 0.005, 0.0, 0, 0, 0, 0, 1, 0, 0, 1.05], [1.00, 0.60, 0.45, 0.08, 0.004, 0.0, 0, 0, 0, 0, 1, 0, 0, 1.0],
  [0.90, 0.58, 0.60, 0.10, 0.005, 0.0, 0, 0, 0, 0, 1, 0, 0, 1.05], [1.05, 0.52, 0.25, 0.05, 0.003, 0.08, 0, 0, 0, 0, 1, 0, 0, 0.9],
  [1.32, 0.62, 0.30, 0.10, 0.004, 0.0, 0, 0, 0, 0, 1, 0, 0, 0.95], [1.00, 0.50, 0.15, 0.00, 0.0, 1.0, 0, 0, 0, 0, 1, 1, 0, 0.85],
  [1.18, 0.50, 0.20, 0.02, 0.0, 0.8, 0, 0, 0, 0, 1, 1, 0, 0.9], [0.95, 0.50, 0.10, 0.00, 0.0, 1.0, 55, 0.55, 6.5, 0.55, 1, 1, 1, 0.8],
  [1.00, 0.50, 0.05, 0.03, 0.0, 1.0, 0, 0, 3.0, 0.35, 3, 1, 0, 0.75], [1.10, 0.60, 0.30, 1.00, 0.0, 0.0, 0, 0, 0, 0, 1, 0, 0, 1.6],
].map((r) => ({ fscale: r[0], oq: r[1], tilt: r[2], breath: r[3], jitter: r[4], buzz: r[5], ringHz: r[6], ringMix: r[7], combMs: r[8], combFb: r[9], decim: r[10], robot: !!r[11], subOctave: !!r[12], gain: r[13] }));
const SING_VOICE_NAMES = ['Aria (female, soft)', 'Nova (female, bright)', 'Mira (female, breathy)', 'Theo (male, warm)', 'Orin (male, deep)',
  'Kai (male, tenor)', 'Pip (child)', 'Unit-7 (robot, male)', 'Unit-9 (robot, female)', 'Centurion (metal robot)', 'Vox Box (vocoder)', 'Whisper'];
const singVoice = (i) => SING_VOICES[i < 0 ? 0 : i > 11 ? 11 : i];
const kRestF = [500, 1500, 2500, 3300];

class SingThroat {
  constructor() { this.sr = 48000; this.rng = new Rng(); this.detune = 0; this.fmul = 1; this.delaySec = 0; this.fr = new BiquadCoef(); this.reset(); }
  prepare(sr) { this.sr = sr; this.reset(); }
  reset() {
    this.units = []; this.durs = []; this.idx = 0; this.tIn = 0; this.active = false; this.sustain = false; this.env = 0;
    this.pend = 0; this.delay = 0; this.pendOff = false; this.pendType = 0;
    this.res = [0, 1, 2, 3, 4].map(() => ({ a: 1, b: 0, c: 0, y1: 0, y2: 0 }));
    this.fx1 = this.fx2 = this.fy1 = this.fy2 = 0;
    this.phase = 0; this.gPrev = 0; this.tiltY = 0; this.radPrev = 0;
    this.voice = this.asp = this.fric = 0; this.fricF = 3000; this.fricBW = 2000;
    this.F = kRestF.slice();
    this.pitch = 60; this.glideFrom = 60; this.glideTarget = 60; this.glideT = 1; this.glideDur = 0; this.havePitch = false;
    this.vibPh = 0; this.vibAmt = 0; this.noteTime = 0; this.vel = 0.8; this.scoop = 0; this.drift = 0; this.driftT = 0;
    this.coda = emptySung();
  }
  setVariation(cents, fmul, delaySec, seed) { this.detune = cents; this.fmul = fmul; this.delaySec = delaySec; this.rng.seed(seed); }
  noteOn(pitch, vel, glide, vib, s, hold) {
    this.pendType = hold ? 2 : 1; this.pendPitch = pitch; this.pendVel = vel; this.pendGlide = glide; this.pendVib = vib; this.pendSyl = s;
    this.pend = 1; this.delay = Math.trunc(this.delaySec * this.sr);
  }
  noteOff() { if (this.pend && this.pendType !== 3) { this.pendOff = true; return; } this.pendType = 3; this.pend = 1; this.delay = Math.trunc(this.delaySec * this.sr); }
  allOff() { this.units = []; this.durs = []; this.idx = 0; this.active = false; this.pend = 0; this.pendOff = false; }
  busy() { return this.active || this.env > 1e-4 || this.pend !== 0; }
  render(out, n, s, v, amp) {
    let pos = 0;
    while (pos < n) {
      if (this.pend && this.delay <= 0) this.applyPending(s);
      let c = Math.min(16, n - pos);
      if (this.pend && this.delay > 0) c = Math.min(c, this.delay);
      if (this.pend) this.delay -= c;
      this.chunk(out, pos, c, s, v, amp);
      pos += c;
    }
  }
  push(u, d) { if (this.units.length < 2 * kMaxUnits + 4) { this.units.push(u); this.durs.push(d); } }
  applyPending(s) {
    this.pend = 0;
    if (this.pendType === 3) { this.release(s); return; }
    const hold = this.pendType === 2 && this.active, p = this.pendPitch;
    if (this.pendGlide && this.havePitch) { this.glideFrom = this.pitch; this.glideTarget = p; this.glideT = 0; this.glideDur = Math.max(0.005, s.glideMs * 0.001); }
    else { this.pitch = this.glideFrom = this.glideTarget = p; this.glideT = 1; }
    this.havePitch = true; this.vibAmt = this.pendVib; this.vel = this.pendVel;
    const syl = this.pendSyl;
    if (!hold) {
      this.noteTime = 0;
      this.scoop = this.active ? 0 : -0.35 * s.human;
      this.units = []; this.durs = []; this.idx = 0; this.tIn = 0;
      for (const u of syl.on) this.push(u, unitInfo(u).dur * s.artic);
      this.push(syl.vowel, 1e9);
      this.sustain = true; this.coda = syl; this.active = true;
    } else this.coda = syl;
    if (this.pendOff) { this.pendOff = false; this.release(s); }
  }
  release(s) {
    if (!this.active || !this.sustain) return;
    let keep = -1;
    for (let k = this.idx; k < this.units.length; ++k) if (this.durs[k] > 1e8) { keep = k; break; }
    if (keep < 0) return;
    this.durs[keep] = keep === this.idx ? Math.max(0.04, this.tIn + 0.001) : 0.06;
    this.units.length = keep + 1; this.durs.length = keep + 1;
    for (const u of this.coda.coda) this.push(u, unitInfo(u).dur * s.artic);
    this.push(PH.SIL, 0.08);
    this.sustain = false;
  }
  chunk(out, off, c, s, v, amp) {
    const sr = this.sr, dt = c / sr;
    let u = PH.SIL;
    if (this.active) {
      this.tIn += dt;
      while (this.idx < this.units.length && this.tIn >= this.durs[this.idx]) { this.tIn -= this.durs[this.idx]; ++this.idx; }
      if (this.idx >= this.units.length) { this.active = false; u = PH.SIL; } else u = this.units[this.idx];
    }
    const ui = unitInfo(u);
    let fi = ui;
    if (ui.useNext && this.active) {
      for (let k = this.idx + 1; k < this.units.length; ++k) {
        const x = this.units[k];
        if (unitIsVowel(x) || x === PH.L || x === PH.R || x === PH.W || x === PH.Y || x === PH.M || x === PH.N) { fi = unitInfo(x); break; }
      }
    }
    const fs = v.fscale * this.fmul * semisToRatio(s.formant);
    const tgt = [fi.f1 * fs, fi.f2 * fs, fi.f3 * fs, 3300 * fs];
    const isBurst = u === SU.BurstLab || u === SU.BurstAlv || u === SU.BurstVel;
    const rate = sr / c, fc = onePoleCoef(0.014, rate), ac = onePoleCoef(isBurst ? 0.001 : 0.006, rate);
    for (let k = 0; k < 4; ++k) this.F[k] += (tgt[k] - this.F[k]) * fc;
    const breath = clampf(v.breath + s.breath, 0, 1), whisper = v.breath >= 0.99 ? 1 : 0;
    const tv = ui.voice * (1 - whisper), ta = ui.asp + breath * ui.voice * 0.6 + whisper * ui.voice * 0.9;
    this.voice += (tv - this.voice) * ac; this.asp += (ta - this.asp) * ac; this.fric += (ui.fric - this.fric) * ac;
    if (ui.fric > 0) { this.fricF = ui.fricF; this.fricBW = ui.fricBW; }
    this.env += ((this.active ? 1 : 0) - this.env) * onePoleCoef(this.active ? 0.008 : 0.05, rate);
    const bw = [ui.nasal ? 100 : 60 + breath * 40, ui.nasal ? 250 : 90, ui.nasal ? 300 : 140, 220, 350];
    for (let k = 0; k < 5; ++k) {
      const f = clampf(k === 4 ? 4500 * fs : this.F[k], 80, sr * 0.45);
      const C = -Math.exp(-kTwoPi * bw[k] / sr), B = 2 * Math.exp(-kPi * bw[k] / sr) * Math.cos(kTwoPi * f / sr);
      const r = this.res[k]; r.c = C; r.b = B; r.a = 1 - B - C;
    }
    this.fr.bandpass(clampf(this.fricF, 300, sr * 0.45), clampf(this.fricF / Math.max(100, this.fricBW), 0.4, 8), sr);
    this.noteTime += dt;
    if (this.glideT < 1) {
      this.glideT = Math.min(1, this.glideT + dt / this.glideDur);
      const e = this.glideT * this.glideT * (3 - 2 * this.glideT);
      this.pitch = this.glideFrom + (this.glideTarget - this.glideFrom) * e;
    } else this.pitch = this.glideTarget;
    this.scoop *= Math.exp(-dt / 0.06);
    this.driftT += dt;
    if (this.driftT > 0.25) { this.driftT = 0; this.drift = this.rng.bi(); }
    const vibRamp = clampf(this.noteTime / Math.max(0.02, s.vibDelayMs * 0.001), 0, 1);
    this.vibPh += s.vibRate * dt; if (this.vibPh >= 1) this.vibPh -= 1;
    const robot = v.robot || s.robot > 0.6;
    const semis = this.pitch + this.detune * 0.01 + (robot ? 0 : this.scoop + this.drift * 0.05 * s.human)
      + (this.vibAmt + s.vibExtra) * s.vibCents * 0.01 * vibRamp * Math.sin(kTwoPi * this.vibPh);
    const f0 = clampf(midiToHz(semis) * s.tuneRatio, 30, 2000);
    const buzz = clampf(v.buzz + s.robot, 0, 1), tiltA = 1 - clampf(v.tilt, 0, 0.95) * 0.85;
    const tp = v.oq * 0.6, tn = v.oq * 0.4;
    const level = amp * this.env * (0.45 + 0.55 * this.vel), jit = robot ? 0 : v.jitter;
    const q = this.fr, res = this.res, fric = this.fric, voice = this.voice, asp = this.asp;
    for (let i = 0; i < c; ++i) {
      const f = f0 * (1 + jit * this.rng.bi()), inc = f / sr;
      this.phase += inc; if (this.phase >= 1) this.phase -= 1;
      const ph = this.phase;
      let g;
      if (ph < tp) g = 0.5 * (1 - Math.cos(kPi * ph / tp)); else if (ph < tp + tn) g = Math.cos(0.5 * kPi * (ph - tp) / tn); else g = 0;
      const dg = (g - this.gPrev) / Math.max(inc, 1e-5) * 0.12; this.gPrev = g;
      let saw = 2 * ph - 1;
      if (ph < inc) { const t = ph / inc; saw -= t + t - t * t - 1; } else if (ph > 1 - inc) { const t = (ph - 1) / inc; saw -= t * t + t + t + 1; }
      let src = dg * (1 - buzz) + saw * 0.55 * buzz;
      this.tiltY += tiltA * (src - this.tiltY); src = this.tiltY;
      const noise = this.rng.bi();
      let x = src * voice + noise * asp * (0.35 + 0.65 * g) * 0.5;
      for (let k = 0; k < 5; ++k) { const r = res[k]; const y = r.a * x + r.b * r.y1 + r.c * r.y2; r.y2 = r.y1; r.y1 = undenorm(y); x = y; }
      const fy = q.b0 * noise + q.b1 * this.fx1 + q.b2 * this.fx2 - q.a1 * this.fy1 - q.a2 * this.fy2;
      this.fx2 = this.fx1; this.fx1 = noise; this.fy2 = this.fy1; this.fy1 = undenorm(fy);
      const rad = x - 0.97 * this.radPrev; this.radPrev = x;
      out[off + i] += (rad * 4.0 + fy * fric * 0.35) * level;
    }
  }
}

class Singer {
  constructor() { this.sr = 48000; this.th = [new SingThroat(), new SingThroat(), new SingThroat(), new SingThroat()]; this.comb = new Float32Array(8); this.scratch = new Float32Array(3 * 128); this.reset(); }
  prepare(sr) {
    this.sr = sr;
    for (const t of this.th) t.prepare(sr);
    this.th[0].setVariation(0, 1, 0, 0x5150); this.th[1].setVariation(-11, 1.025, 0.009, 0x7A11);
    this.th[2].setVariation(9, 0.975, 0.016, 0x3C3C); this.th[3].setVariation(-1200, 1.0, 0.004, 0x9911);
    this.comb = new Float32Array(Math.trunc(sr * 0.05) + 8);
    this.reset();
  }
  reset() { for (const t of this.th) t.reset(); this.comb.fill(0); this.cw = 0; this.ringPh = 0; this.holdN = 0; this.holdL = this.holdR = 0; }
  noteOn(pitch, vel, glide, vib, s, hold) { for (const t of this.th) t.noteOn(pitch, vel, glide, vib, s, hold); }
  noteOff() { for (const t of this.th) t.noteOff(); }
  allOff() { for (const t of this.th) t.allOff(); }
  busy() { return this.th.some((t) => t.busy()); }
  render(Lb, Rb, n, s) {
    const v = singVoice(s.voice);
    if (this.scratch.length < 3 * n) this.scratch = new Float32Array(3 * n);
    const m = this.scratch.subarray(0, n), c1 = this.scratch.subarray(n, 2 * n), c2 = this.scratch.subarray(2 * n, 3 * n);
    this.scratch.fill(0, 0, 3 * n);
    const lead = v.gain, ch = clampf(s.choir, 0, 1);
    this.th[0].render(m, n, s, v, lead);
    if (ch > 0.001 || this.th[1].busy()) this.th[1].render(c1, n, s, v, lead * ch * 0.8);
    if (ch > 0.001 || this.th[2].busy()) this.th[2].render(c2, n, s, v, lead * ch * 0.8);
    const sub = v.subOctave;
    if (sub || ch > 0.5 || this.th[3].busy()) this.th[3].render(c1, n, s, v, lead * (sub ? 0.6 : (ch - 0.5) * 0.9));
    const ringMix = clampf(v.ringMix + s.robot * 0.4, 0, 1), ringHz = v.ringHz > 0 ? v.ringHz : 48;
    const combMs = v.combMs > 0 ? v.combMs : (s.robot > 0 ? 5 : 0), combFb = clampf(v.combFb + s.robot * 0.3, 0, 0.85);
    const decim = Math.max(1, v.decim + (s.robot > 0.7 ? 1 : 0));
    const combLen = Math.max(1, Math.min(this.comb.length - 1, Math.trunc(combMs * 0.001 * this.sr)));
    const pan = clampf(s.pan, -1, 1), gl = Math.cos((pan + 1) * 0.25 * kPi), gr = Math.sin((pan + 1) * 0.25 * kPi);
    const outGain = s.level * s.level * 1.41 / (1 + 0.9 * ch), sr = this.sr;   // a fuller choir, not a louder one
    for (let i = 0; i < n; ++i) {
      let l = m[i] * gl + c1[i] * 0.85 + c2[i] * 0.35, r = m[i] * gr + c2[i] * 0.85 + c1[i] * 0.35;
      if (ringMix > 0.001) {
        this.ringPh += ringHz / sr; if (this.ringPh >= 1) this.ringPh -= 1;
        const rm = (1 - ringMix) + ringMix * Math.sin(kTwoPi * this.ringPh) * 1.4; l *= rm; r *= rm;
      }
      if (combMs > 0) {
        let rd = this.cw - combLen; if (rd < 0) rd += this.comb.length;
        const d = this.comb[rd];
        this.comb[this.cw] = undenorm(0.5 * (l + r) + d * combFb);
        if (++this.cw >= this.comb.length) this.cw = 0;
        l += d * 0.7; r += d * 0.7;
      }
      if (decim > 1) { if (this.holdN <= 0) { this.holdL = l; this.holdR = r; this.holdN = decim; } --this.holdN; l = this.holdL; r = this.holdR; }
      Lb[i] += l * outGain; Rb[i] += r * outGain;
    }
  }
}

const CQ = { Immediate: 0, Beat: 1, Bar: 2 };
class ClipPlayer {
  constructor() { this.playing = -1; this.queued = -1; this.startBeat = 0; this.queuedBeat = 0; this.position = 0; this.followMode = false; this.gate = false; this.next = 0; this.offAt = -1; this.prevPos = -1; }
  stop(s) { this.pause(s); this.playing = -1; this.queued = -1; this.next = 0; this.position = 0; }
  pause(s) { if (this.gate) s.noteOff(); this.gate = false; this.offAt = -1; this.prevPos = -1; }
  queue(slot, at) { this.queued = slot; this.queuedBeat = at; }
  process(b0, b1, bps, clips, singer) {
    if (this.queued >= 0 && this.queuedBeat < b1) {
      const at = Math.max(b0, this.queuedBeat);
      if (this.gate) { singer.noteOff(); this.gate = false; }
      this.playing = this.queued; this.startBeat = this.followMode ? 0 : at; this.queued = -1; this.next = 0; this.offAt = -1; this.prevPos = -1;
      this.run(at, b1, bps, clips[this.playing], singer);
      return;
    }
    if (this.playing >= 0) this.run(b0, b1, bps, clips[this.playing], singer);
  }
  run(b0, b1, bps, c, singer) {
    const len = Math.max(0.25, c.lengthBeats);
    let p0 = b0 - this.startBeat, p1 = b1 - this.startBeat;
    if (c.loop) {
      const base = Math.floor(p0 / len) * len;
      p0 -= base; p1 -= base;
      if (p0 < this.prevPos - 1e-6) this.next = 0;
      if (p1 > len) {
        this.window(p0, len, bps, c, singer);
        this.next = 0; this.offAt = this.offAt >= 0 ? this.offAt - len : -1;
        this.window(0, p1 - len, bps, c, singer);
        this.prevPos = p1 - len; this.position = this.prevPos;
        return;
      }
    } else if (p0 >= len) {
      if (this.gate) { singer.noteOff(); this.gate = false; }
      this.playing = -1; this.position = 0; return;
    }
    if (p0 < this.prevPos - 1e-6) { this.next = 0; this.offAt = -1; }
    this.window(p0, p1, bps, c, singer);
    this.prevPos = p1; this.position = p1;
  }
  window(p0, p1, bps, c, singer) {
    const notes = c.notes;
    for (;;) {
      const tOff = (this.gate && this.offAt >= 0) ? this.offAt : 1e18;
      const tOn = this.next < notes.length ? notes[this.next].start : 1e18;
      if (Math.min(tOff, tOn) >= p1) break;
      if (tOn <= tOff) {
        if (tOn < p0 - 1e-6) { ++this.next; continue; }
        const nt = notes[this.next];
        singer.noteOn(nt.pitch, nt.vel, nt.glide, nt.vib, nt.syl, nt.cont && this.gate);
        this.gate = true;
        const codaBeats = Math.min(nt.syl.codaSec * bps, nt.len * 0.45);
        this.offAt = nt.endsGroup ? nt.start + nt.len - codaBeats : -1;
        ++this.next;
      } else { singer.noteOff(); this.gate = false; this.offAt = -1; }
    }
  }
}

// ---------------------------------------------------------------- chord generator (port of VVChords.hpp)

const CH = { Diatonic: 0, Major: 1, Minor: 2, Dim: 3, Aug: 4, Dom7: 5, Power: 6, Count: 7 };
const kMaxChords = 256, kMaxChordNotes = 8, kChordChannel = 15;
const CHORD_BARS = [4, 8, 16, 32, 64, 128];
const newChordSlot = (o = {}) => Object.assign({ start: 0, len: 4, degree: 0, offset: 0, quality: 0, sus: 0, ext: 0, inv: 0, oct: 0 }, o);
const fmtG4 = (v) => String(parseFloat(Number(v).toPrecision(4)));
function progressionToText(p) {
  return p.bars + '|' + (p.seed >>> 0) + '|' + p.chords.map((c) => [fmtG4(c.start), fmtG4(c.len), c.degree, c.offset, c.quality, c.sus, c.ext, c.inv, c.oct].join(':')).join(',');
}
function progressionFromText(text) {
  const p = { bars: 8, seed: 1, chords: [] };
  const f = String(text || '').split('|');
  if (f.length > 0) { const b = parseInt(f[0], 10); p.bars = CHORD_BARS.includes(b) ? b : 8; }
  if (f.length > 1) p.seed = (parseInt(f[1], 10) >>> 0) || 0;
  if (f.length > 2 && f[2]) {
    for (const item of f[2].split(',')) {
      const parts = item.split(':');
      if (parts.length < 3 || p.chords.length >= kMaxChords) continue;
      const v = [0, 4, 0, 0, 0, 0, 0, 0, 0];
      parts.slice(0, 9).forEach((x, k) => { if (x !== '') v[k] = parseFloat(x) || 0; });
      const ci = (x, lo, hi) => clampf(Math.round(x), lo, hi);
      p.chords.push({ start: Math.max(0, v[0]), len: Math.max(0.25, v[1]), degree: ci(v[2], 0, 13), offset: ci(v[3], -11, 11), quality: ci(v[4], 0, CH.Count - 1),
        sus: ci(v[5], 0, 2), ext: ci(v[6], 0, 5), inv: ci(v[7], 0, 4), oct: ci(v[8], -2, 2) });
    }
  }
  return p;
}
function scaleStepsOf(mask) { const s = []; for (let i = 0; i < 12; ++i) if ((mask >> i) & 1) s.push(i); return s.length ? s : [0]; }
const MAJOR_STEPS = [0, 2, 4, 5, 7, 9, 11];
const CHORD_BASE = [[0, 4, 7, 11, 14, 17, 21], [0, 4, 7, 11, 14, 18, 21], [0, 3, 7, 10, 14, 17, 21], [0, 3, 6, 9, 14, 17, 20],
  [0, 4, 8, 10, 14, 18, 21], [0, 4, 7, 10, 14, 17, 21], [0, 7, 12, 19, 24, 24, 24]];
// returns { root, iv } (root in semitones above the key, iv intervals above the root)
function chordTones(c, mask, density) {
  let st = scaleStepsOf(mask), n = st.length;
  if (!(n >= 5 && n <= 8)) { st = MAJOR_STEPS; n = 7; }
  const stepAt = (k) => st[k % n] + 12 * Math.floor(k / n);
  const root = stepAt(c.degree) + c.offset;
  let tones = c.ext === 0 ? 3 + Math.floor(clampf(density, 0, 1) * 4 + 0.5) : 2 + c.ext;
  tones = clampf(tones, 3, 7);
  let iv = [];
  if (c.quality === CH.Diatonic) {
    const r = stepAt(c.degree);
    for (let k = 0; k < tones; ++k) iv.push(stepAt(c.degree + 2 * k) - r);
    if (tones >= 6 && iv[1] === 4) iv.splice(4, 1);
  } else {
    let t = tones;
    if (c.quality === CH.Dom7) t = Math.max(4, t);
    if (c.quality === CH.Power) t = Math.min(t - 1, 4);
    iv = CHORD_BASE[c.quality].slice(0, t);
    if ((c.quality === CH.Major || c.quality === CH.Dom7) && t >= 6) iv.splice(4, 1);
  }
  if (c.sus !== 0 && iv.length >= 2 && c.quality !== CH.Power) iv[1] = c.sus === 1 ? 2 : 5;
  return { root, iv };
}
const pmod = (a, m) => ((a % m) + m) % m;
function voiceChord(c, key, mask, density, octave, bass, prev) {
  const { root, iv } = chordTones(c, mask, density);
  const nt = iv.length, rootPc = pmod(key + root, 12), center = 60 + 12 * (octave + c.oct);
  const upper = [];
  for (let k = 0; k < nt; ++k) { if (bass && k === 0 && nt >= 5) continue; upper.push(iv[k]); }
  const un = upper.length, invCount = Math.min(un, 4);
  let best = [], bestScore = 1e9;
  for (let k = 0; k < invCount; ++k) {
    if (c.inv > 0 && k !== (c.inv - 1) % Math.max(1, invCount)) continue;
    const notes = [];
    const lowPc = pmod(rootPc + upper[k], 12);
    const low = center - 7 + pmod(lowPc - (center - 7), 12);
    notes.push(low);
    let last = low;
    for (let j = 1; j < un; ++j) {
      const tone = upper[(k + j) % un] + (k + j >= un ? 12 : 0);
      const pc = pmod(rootPc + tone, 12);
      let nn = last + 1 + pmod(pc - (last + 1), 12);
      if (tone - upper[k] >= 12 && nn - low < 12) nn += 12;
      notes.push(nn); last = nn;
    }
    let score = 0;
    if (prev.length) for (const x of notes) { let d = 99; for (const q of prev) d = Math.min(d, Math.abs(x - q)); score += d; }
    score += Math.abs(notes.reduce((a, b) => a + b, 0) / un - center) * 0.6;
    if (c.inv > 0 || score < bestScore) { bestScore = score; best = notes; }
  }
  const out = [];
  if (bass) { let b = 36 + 12 * (octave + c.oct) + rootPc; if (b >= best[0] - 4) b -= 12; out.push(Math.max(12, b)); }
  for (const x of best) if (out.length < kMaxChordNotes) out.push(clampf(x, 0, 127));
  return out.sort((a, b) => a - b);
}
const CHORD_NOTE_NAMES = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
function chordName(c, key, mask, density) {
  const { root, iv } = chordTones(c, mask, density);
  const s = CHORD_NOTE_NAMES[pmod(key + root, 12)];
  if (c.quality === CH.Power) return s + '5';
  const has = (x) => iv.includes(x);
  const minor3 = has(3), major3 = has(4), dim5 = has(6) && !has(7), aug5 = has(8) && !has(7);
  const top = Math.max(...iv), ext = top >= 20 ? 13 : top >= 17 ? 11 : top >= 13 ? 9 : 0;
  const maj7 = has(11), min7 = has(10), dim7 = has(9) && dim5 && minor3;
  let q = '';
  if (minor3 && dim5) q = min7 ? 'm7b5' : dim7 ? 'dim7' : 'dim';
  else if (major3 && aug5) q = min7 ? '+7' : '+';
  else {
    if (minor3 && !major3) q = 'm';
    if (maj7) q += ext ? 'maj' + ext : 'maj7';
    else if (min7) q += ext ? String(ext) : '7';
    else if (ext) q += 'add' + ext;
  }
  if (c.sus === 1) q += 'sus2'; else if (c.sus === 2) q += 'sus4';
  return s + q;
}
function chordNumeral(c, mask) {
  const up = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'], lo = ['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii'];
  const { iv } = chordTones({ ...c, ext: 1, sus: 0 }, mask, 0);
  let s = c.offset > 0 ? '#' : c.offset < 0 ? 'b' : '';
  s += (iv[1] === 3 ? lo : up)[c.degree % 7];
  if (iv[1] === 3 && iv[2] === 6) s += '°';
  return s;
}
// the same integer random numbers as the C++ generator, so a seed gives the same progression everywhere
class XRng {
  constructor(s) { this.s = s >>> 0; }
  next() { let s = this.s; s = (s ^ (s << 13)) >>> 0; s = (s ^ (s >>> 17)) >>> 0; s = (s ^ (s << 5)) >>> 0; this.s = s; return s; }
  pick(n) { return this.next() % Math.max(1, n); }
  chance(p) { return this.pick(100) < p; }
}
const CHORD_MOVE = [[0, 2, 1, 3, 3, 3, 0], [0, 0, 0, 1, 5, 1, 1], [0, 1, 0, 2, 0, 4, 0], [2, 2, 0, 0, 4, 1, 1], [5, 0, 1, 1, 0, 3, 0], [0, 3, 1, 4, 2, 0, 0], [4, 0, 2, 0, 0, 1, 0]];
function chordWeighted(r, w) { const total = w.reduce((a, b) => a + b, 0); let x = r.pick(total); for (let i = 0; i < w.length; ++i) { if (x < w[i]) return i; x -= w[i]; } return 0; }
function chordSubstitute(r, d) {
  switch (d) { case 0: return r.chance(60) ? 5 : 2; case 3: return 1; case 1: return 3; case 4: return r.chance(50) ? 6 : 2; case 5: return 0; case 2: return 4; default: return 4; }
}
function generateProgression(bars, rhythm, seed) {
  const p = { bars: CHORD_BARS.includes(bars) ? bars : 8, seed: (seed >>> 0) || 1, chords: [] };
  const r = new XRng((Math.imul(p.seed, 2654435761) + 12345) >>> 0);
  for (let i = 0; i < 3; ++i) r.next();
  const secBars = Math.min(p.bars, 8), sections = p.bars / secBars;
  const durations = () => {
    const d = [], beats = secBars * 4; let t = 0;
    while (t < beats - 0.01) {
      let len = rhythm === 0 ? 8 : rhythm === 1 ? 4 : rhythm === 2 ? 2 : 4;
      if (rhythm === 3) {
        const bar = Math.floor(t / 4), lastBars = bar >= secBars - 2;
        if (r.chance(lastBars ? 45 : 22)) len = 2;
        else if (!lastBars && r.chance(18) && t + 8 <= beats - 4) len = 8;
      }
      if (t + len > beats) len = beats - t;
      d.push(len); t += len;
    }
    return d;
  };
  const makeSection = (first, endHome, durs) => {
    const n = durs.length, deg = new Array(n).fill(0);
    deg[0] = first;
    for (let i = 1; i < n; ++i) {
      deg[i] = chordWeighted(r, CHORD_MOVE[deg[i - 1]].map((x) => x * 2));
      if (deg[i] === deg[i - 1]) deg[i] = (deg[i] + 3) % 7;
    }
    if (n >= 3) {
      if (endHome) { deg[n - 1] = r.chance(80) ? 0 : 5; deg[n - 2] = r.chance(70) ? 4 : 3; }
      else { deg[n - 1] = r.chance(75) ? 4 : 3; if (deg[n - 2] === deg[n - 1]) deg[n - 2] = 1; }
    }
    return deg;
  };
  const forms = ['A', 'AA', 'AABA', 'AABACBAA', 'AABACBAAAABBCCAA'];
  const form = forms[sections <= 1 ? 0 : sections === 2 ? 1 : sections === 4 ? 2 : sections === 8 ? 3 : 4];
  const firsts = [0, r.chance(50) ? 3 : 5, r.chance(50) ? 5 : 1];
  const base = [];
  for (let s = 0; s < 3; ++s) { const durs = durations(); base.push({ durs, deg: makeSection(firsts[s], s === 0, durs) }); }
  const seen = [0, 0, 0];
  let t = 0;
  for (let s = 0; s < sections; ++s) {
    const id = form.charCodeAt(s) - 65;
    const sec = { durs: base[id].durs, deg: base[id].deg.slice() };
    const variation = seen[id]++, last = s === sections - 1, n = sec.deg.length;
    if (variation > 0) for (let i = 1; i < n - 2; ++i) if (r.chance(20 + 12 * Math.min(variation, 3))) sec.deg[i] = chordSubstitute(r, sec.deg[i]);
    if (n === 2 && last) sec.deg[1] = r.chance(70) ? 4 : 3;
    else if (n >= 3) {
      if (last) { sec.deg[n - 1] = 0; sec.deg[n - 2] = r.chance(75) ? 4 : 3; }
      else if (form[s + 1] === 'A' && id !== 0) sec.deg[n - 1] = 4;
    }
    for (let i = 0; i < n && p.chords.length < kMaxChords; ++i) { p.chords.push(newChordSlot({ start: t, len: sec.durs[i], degree: sec.deg[i] })); t += sec.durs[i]; }
  }
  return p;
}
function compileProgression(p) {
  const len = p.bars * 4;
  return { lengthBeats: len, chords: p.chords.filter((c) => c.start < len).slice(0, kMaxChords).sort((a, b) => a.start - b.start) };
}
function chordHash(a) { a >>>= 0; a ^= a >>> 16; a = Math.imul(a, 0x7feb352d) >>> 0; a ^= a >>> 15; a = Math.imul(a, 0x846ca68b) >>> 0; a ^= a >>> 16; return (a & 0xFFFFFF) / 16777216; }
class ChordPlayer {
  constructor() { this.playing = false; this.armed = false; this.followMode = false; this.queuedBeat = 0; this.startBeat = 0; this.position = 0; this.current = -1;
    this.q = []; this.sounding = []; this.voiced = []; this.lastB1 = -1; this.discontinuity = false; this.paused = false; this.salt = 0; }
  launch(at) { this.armed = true; this.queuedBeat = at; }
  stop(off) { this.allOff(off); this.playing = false; this.armed = false; this.current = -1; this.position = 0; }
  pause(off) { this.allOff(off); this.paused = true; }
  allOff(off) { this.q = []; for (const n of this.sounding) off(n); this.sounding = []; }
  process(b0, b1, cc, f, on, off) {
    if (this.armed && this.queuedBeat < b1) {
      this.armed = false; this.playing = true; this.startBeat = this.followMode ? 0 : Math.max(b0, this.queuedBeat);
      this.allOff(off); this.discontinuity = true;
    }
    if (this.playing && cc.chords.length) {
      const len = Math.max(1, cc.lengthBeats), s0 = Math.max(b0, this.startBeat);
      if (b1 > this.startBeat) {
        if (this.paused || Math.abs(b0 - this.lastB1) > 1e-6) this.discontinuity = true;
        this.paused = false;
        let p0 = s0 - this.startBeat;
        const p1 = b1 - this.startBeat, cyc = Math.floor(p0 / len) * len;
        if (this.discontinuity) {
          this.discontinuity = false;
          const local = p0 - cyc;
          let idx = 0;
          cc.chords.forEach((c, i) => { if (c.start <= local + 1e-6) idx = i; });
          this.startChord(idx, cc, f, s0, on, off);
          p0 += 1e-6;
        }
        for (let k = 0; k < 2; ++k) {
          const base = cyc + k * len;
          for (let i = 0; i < cc.chords.length; ++i) { const t = base + cc.chords[i].start; if (t >= p0 && t < p1) this.startChord(i, cc, f, this.startBeat + t, on, off); }
        }
        this.position = p1 % len;
      }
    } else if (this.playing) this.allOff(off);
    this.lastB1 = b1;
    this.flush(b1, on, off);
  }
  flush(until, on, off) {
    for (;;) {
      let best = -1;
      for (let i = 0; i < this.q.length; ++i) {
        const e = this.q[i];
        if (e.beat < until && (best < 0 || e.beat < this.q[best].beat || (e.beat === this.q[best].beat && !e.on && this.q[best].on))) best = i;
      }
      if (best < 0) break;
      const e = this.q[best];
      this.q[best] = this.q[this.q.length - 1]; this.q.pop();
      if (e.on) { on(e.note, e.vel); if (this.sounding.length < 16) this.sounding.push(e.note); }
      else { const i = this.sounding.indexOf(e.note); if (i >= 0) { this.sounding.splice(i, 1); off(e.note); } }
    }
  }
  pendingOff(note) { return this.q.some((e) => !e.on && e.note === note); }
  startChord(idx, cc, f, at, on, off) {
    const c = cc.chords[idx];
    this.current = idx; this.salt = (this.salt + 1) >>> 0;
    const salt = this.salt;
    const notes = voiceChord(c, f.key, f.mask, f.density, f.octave, f.bass, this.voiced);
    const n = notes.length;
    this.flush(at, on, off);
    this.q = this.q.filter((e) => !e.on);
    const lg = clampf(f.legato, 0, 1), keep = new Array(n).fill(false);
    for (const note of this.sounding.slice()) {
      const inNew = notes.indexOf(note);
      if (inNew >= 0 && lg >= 0.35 && !this.pendingOff(note)) { keep[inNew] = true; continue; }
      if (this.pendingOff(note)) continue;
      let tail = 0;
      if (inNew < 0 && lg > 0) tail = lg * 0.75 * (0.55 + 0.45 * chordHash(Math.imul(salt, 131) + note));
      if (this.q.length < 96) this.q.push({ beat: at + tail - (tail === 0 ? 1e-7 : 0), note, vel: 0, on: false });
    }
    for (let j = 0; j < n; ++j) {
      if (keep[j]) continue;
      const i = this.q.findIndex((e) => !e.on && e.note === notes[j] && e.beat > at);
      if (i >= 0) { this.q.splice(i, 1); keep[j] = true; }
    }
    this.flush(at, on, off);
    const h = clampf(f.humanise, 0, 1), nat = clampf(f.naturalise, 0, 1), downbeat = (c.start % 4) < 1e-3;
    for (let j = 0; j < n; ++j) {
      if (keep[j]) continue;
      const r1 = chordHash(Math.imul(salt, 977) + j * 31), r2 = chordHash(Math.imul(salt, 4099) + j * 7 + 5);
      const delay = h * (0.012 * j + 0.05 * r1);
      let vel = 0.7 + (downbeat ? 0.06 : 0) + (j === n - 1 ? 0.05 : 0) - (j === 0 && f.bass ? 0.04 : 0);
      vel += nat * 0.32 * (r2 * 2 - 1);
      if (this.q.length < 96) this.q.push({ beat: at + delay, note: notes[j], vel: clampf(vel, 0.12, 1), on: true });
    }
    this.voiced = notes;
  }
}

class Engine {
  constructor(sampleRate) {
    this.kMaxNotes = 16;
    this.params = new Float64Array(kNumParams);
    this.ranges = [];
    for (let i = 0; i < kNumParams; ++i) this.ranges.push([0, 1]);
    this.rangeInfo = [];
    for (let i = 0; i < kNumParams; ++i) this.rangeInfo.push({ mn: 0, mx: 1, log: false, discrete: false });
    for (const p of paramTable) {
      const i = addressToIndex(p.address); this.params[i] = p.def; this.ranges[i] = [p.min, p.max];
      this.rangeInfo[i] = { mn: p.min, mx: p.max, log: (p.unit === U.Hz || p.unit === U.Ms || p.unit === U.Sec) && p.min > 0, discrete: p.unit === U.Bool || p.unit === U.Indexed || p.unit === U.Note || p.address === globalAddress(G.Polyphony) || p.address === globalAddress(G.ChordOctave) };
    }
    this.eff = Float64Array.from(this.params);
    this.discrete = this.rangeInfo.map((r) => r.discrete);
    this.lfos = []; this.lfoSet = [];
    for (let l = 0; l < kNumLfos; ++l) { const o = new Lfo(); o.seed(0x51F0 + 977 * l); this.lfos.push(o); this.lfoSet.push({ shape: 0, syncRate: 10, rate: 1, phase: 0, sync: false, hold: false, retrig: false }); }
    this.wires = []; for (let w = 0; w < kMaxWires; ++w) this.wires.push({ src: 0, dst: -1, amt: 0 });
    this.ccMap = new Int32Array(120).fill(-1); this.ccCount = 0; this.ccEvent = 0;
    this.lastVel = 0.8; this.lastNote = 60; this.noteRandom = 0; this.vecSrcX = 0.5; this.vecSrcY = 0.5; this.lastBendCh = 0;
    this.notes = [];
    for (let i = 0; i < this.kMaxNotes; ++i) {
      this.notes.push({ active: false, held: false, sustained: false, keyDown: false, note: 60, channel: 0, age: 0, glide: 60, target: 60, seconds: 0, pan: 0,
        ctx: { pitch: 60, bend: 0, input: null, velocity: 1, pressure: 0, hasVowel: false, vowelX: 0.5, vowelY: 0.9 }, lv: [new LayerVoice(), new LayerVoice(), new LayerVoice(), new LayerVoice()] });
    }
    this.bus = [];
    for (let l = 0; l < 4; ++l) this.bus.push({ hp: new StereoBiquad(), lp: new StereoBiquad(), nasal1: new StereoBiquad(), nasal2: new StereoBiquad(), cHp: -1, cLp: -1, cNasal: -1, gainL: 0, gainR: 0 });
    this.ctl = [makeLayerCtl(), makeLayerCtl(), makeLayerCtl(), makeLayerCtl()];
    this.ageCounter = 0; this.panCounter = 0; this.lastPitch = -1;
    this.bend = new Float64Array(16); this.pressure = new Float64Array(16); this.timbre = new Float64Array(16).fill(0.5);
    this.modWheel = 0; this.sustain = false; this.monoStack = []; this.vibPhase = 0; this.master = 0;
    this.seqPos = 0; this.sinceNoteOn = 10; this.rng = new Rng();
    this.mic = new MicModel(); this.pop = new PopTamer(); this.deEss = new DeEsser(); this.eq = new Equaliser();
    this.delay = new Delay(); this.reverb = new Reverb(); this.limiter = new Limiter();
    this.chorus = new EnsembleChorus(); this.spectral = new SpectralFx(); this.granular = new Granular(); this.glitch = new Glitch(); this.haas = new Haas();
    this.speaker = new SpeakerModel(); this.arp = new Arpeggiator(); this.arpWas = false; this.vec = new VectorRecorder(); this.vecW = [1, 1, 1, 1];
    this.beatPos = 0; this.hostTempo = 0; this.hostBeat = null; this.lastHostBeat = null; this.hostPlaying = false;
    this.arpSettings = { mode: 0, rate: 7, octaves: 1, octMode: 0, steps: 16, ratchet: 2, repeat: 1, gate: 0.6, swing: 0, prob: 1, ratchetProb: 0, accent: 0.5, humanize: 0, pattern: new Array(16).fill(1) };
    this.inputBank = new InputAnalyser();
    this.chain = []; this.setChainOrder([]);
    this.keysDown = 0; this.latchWas = false; this.keyMap = new Int16Array(16 * 128).fill(-1);
    this.quality = 2;
    this.face = { jaw: 0, pucker: 0, smile: 0, brow: 0, tilt: 0, active: false };
    this.seq = [];
    this.peakL = 0; this.peakR = 0; this.activeVoices = 0;
    this.busL = []; this.busR = []; for (let l = 0; l < 4; ++l) { this.busL.push(new Float32Array(kCtlBlock)); this.busR.push(new Float32Array(kCtlBlock)); }
    this.tmp = new Float32Array(kCtlBlock); this.pg = [0, 0];
    this.eqF = [0, 0, 0, 0, 0, 0]; this.eqG = [0, 0, 0, 0, 0, 0]; this.eqQ = [0, 0, 0, 0, 0, 0];
    this.singer = new Singer(); this.clipPlayer = new ClipPlayer(); this.followPaused = false;
    this.clips = []; this.clipTexts = []; for (let c = 0; c < kMaxClips; ++c) { this.clips.push(emptyClip()); this.clipTexts.push(''); }
    this.clipCmd = -1; this.selClip = 0; this.singStack = []; this.sylIndex = 0; this.lastKeySyl = emptySung();
    this.chordPlayer = new ChordPlayer(); this.chords = compileProgression({ bars: 8, chords: [] }); this.chordText = ''; this.chordCmd = 0; this.chordPaused = false;
    this.chordFeel = { key: 0, mask: 0xAB5, density: 0.25, humanise: 0.2, naturalise: 0.3, legato: 0.3, octave: 0, bass: true };
    this.singSettings = { voice: 0, level: 0.8, glideMs: 120, vibRate: 5.5, vibCents: 40, vibDelayMs: 250, choir: 0, formant: 0, breath: 0, robot: 0, artic: 1, pan: 0, human: 0.5, tuneRatio: 1, vibExtra: 0 };
    this.prepare(sampleRate || 48000);
  }
  prepare(sr) {
    this.sr = sr > 8000 ? sr : 48000;
    for (const m of [this.delay, this.reverb, this.chorus, this.spectral, this.granular, this.glitch, this.haas, this.inputBank, this.speaker]) m.prepare(this.sr);
    this.singer.prepare(this.sr);
    this.reset();
  }
  setChainOrder(order) {
    const used = new Array(M.Count).fill(false), out = [];
    for (const id of order) if (id >= 0 && id < M.Count && !used[id]) { used[id] = true; out.push(id); }
    for (const id of DEFAULT_CHAIN) if (!used[id]) out.push(id);
    this.chain = out;
  }
  reset() {
    for (const n of this.notes) { n.active = false; for (const v of n.lv) { v.kill(); v.resetFilters(); } }
    for (const b of this.bus) { b.hp.reset(); b.lp.reset(); b.nasal1.reset(); b.nasal2.reset(); b.gainL = b.gainR = 0; }
    this.mic.reset(); this.pop.reset(); this.deEss.reset(); this.eq.reset(); this.delay.reset(); this.reverb.reset(); this.limiter.reset();
    for (const m of [this.chorus, this.spectral, this.granular, this.glitch, this.haas, this.inputBank, this.speaker]) m.reset();
    this.arp.reset(); this.vec.reset(); this.arpWas = this.gp(G.ArpOn) > 0.5;
    if (this.singer) { this.singer.reset(); this.clipPlayer.stop(this.singer); this.singStack = []; this.sylIndex = 0; }
    if (this.chordPlayer) this.chordPlayer.stop(() => {});
    this.keysDown = 0; this.latchWas = this.gp(G.Latch) > 0.5; this.keyMap.fill(-1);
    this.bend.fill(0); this.pressure.fill(0); this.timbre.fill(0.5);
    this.modWheel = 0; this.sustain = false; this.monoStack = []; this.lastPitch = -1; this.master = 0;
  }
  p(i) { return this.params[i]; }
  // Parameters as the audio code sees them: stored value plus modulation; switches and menus read the stored value.
  pv(i) { return this.discrete[i] ? this.params[i] : this.eff[i]; }
  lp(l, i) { return this.pv(l * L.Count + i); }
  gp(i) { return this.pv(kNumLayers * L.Count + i); }
  // master frequency and polyphony are parameters, so presets save them
  setTuning(t) { this.setParam(globalAddress(G.Tuning), clampf(t | 0, 0, 2)); }
  get tuning() { return Math.round(this.params[globalIndex(G.Tuning)]); }
  get tuneRatio() { return TUNING_RATIOS[clampf(this.tuning, 0, 2)]; }
  get polyphony() { return clampf(Math.round(this.params[globalIndex(G.Polyphony)]), 1, 16); }
  set polyphony(v) { this.setParam(globalAddress(G.Polyphony), v); }
  isModulatable(address) { const i = addressToIndex(address); return i >= 0 && !this.rangeInfo[i].discrete; }
  setWire(slot, src, address, amount) {
    if (slot < 0 || slot >= kMaxWires) return;
    if (address >= 0 && !this.isModulatable(address)) address = -1;
    this.wires[slot] = { src: clampf(src | 0, 0, MS.Count - 1), dst: address, amt: clampf(amount, -1, 1) };
  }
  clearWires() { for (const w of this.wires) w.dst = -1; }
  setLfoNodes(l, nodes) { if (l >= 0 && l < kNumLfos) buildLfoTable(nodes, this.lfos[l].table); }
  setMidiMap(cc, address) { if (cc >= 0 && cc < 120) this.ccMap[cc] = address; }
  clearMidiMap() { this.ccMap.fill(-1); }
  toNorm(r, v) { return r.log ? Math.log(v / r.mn) / Math.log(r.mx / r.mn) : (v - r.mn) / (r.mx - r.mn); }
  fromNorm(r, n) { n = clampf(n, 0, 1); return r.log ? r.mn * Math.pow(r.mx / r.mn, n) : r.mn + n * (r.mx - r.mn); }
  applyCC(cc, value) {
    const i = addressToIndex(this.ccMap[cc]); if (i < 0) return;
    const r = this.rangeInfo[i]; let v = this.fromNorm(r, value / 127);
    if (r.discrete) v = Math.floor(v + 0.5);
    this.params[i] = clampf(v, r.mn, r.mx);
  }
  applyModulation() {
    const eff = this.eff; eff.set(this.params);
    let pressure = 0; for (let c = 0; c < 16; ++c) pressure = Math.max(pressure, this.pressure[c]);
    const src = new Array(MS.Count);
    for (let l = 0; l < kNumLfos; ++l) src[l] = this.lfos[l].value;
    src[MS.ModWheel] = this.modWheel; src[MS.Pressure] = pressure; src[MS.Bend] = this.bend[this.lastBendCh];
    src[MS.Velocity] = this.lastVel; src[MS.Note] = clampf((this.lastNote - 60) / 48, -1, 1);
    src[MS.VecX] = this.vecSrcX; src[MS.VecY] = this.vecSrcY; src[MS.Random] = this.noteRandom;
    const offset = new Map();
    for (const w of this.wires) {
      if (w.dst < 0) continue;
      const i = addressToIndex(w.dst); if (i < 0) continue;
      offset.set(i, (offset.get(i) || 0) + w.amt * src[w.src]);
    }
    for (const [i, o] of offset) { const r = this.rangeInfo[i]; if (!r.discrete) eff[i] = this.fromNorm(r, this.toNorm(r, eff[i]) + o); }
  }
  runLfos(dt, b1, bps) {
    for (let l = 0; l < kNumLfos; ++l) {
      const s = this.lfoSet[l], gi = (p) => this.gp(lfoParam(l, p));
      s.shape = Math.floor(gi(LF.Shape) + 0.5); s.rate = gi(LF.Rate); s.sync = gi(LF.Sync) > 0.5; s.syncRate = Math.floor(gi(LF.SyncRate) + 0.5);
      s.phase = gi(LF.Phase); s.hold = gi(LF.Hold) > 0.5; s.retrig = gi(LF.Retrig) > 0.5;
      this.lfos[l].process(s, dt, b1, bps, this.hostPlaying);
    }
  }
  setParam(address, value) {
    const i = addressToIndex(address);
    if (i < 0 || !(value === value)) return;
    this.params[i] = clampf(value, this.ranges[i][0], this.ranges[i][1]);
  }
  getParam(address) { const i = addressToIndex(address); return i < 0 ? 0 : this.params[i]; }
  setFace(jaw, pucker, smile, brow, tilt, active) {
    this.face = { jaw: clampf(jaw, 0, 1), pucker: clampf(pucker, 0, 1), smile: clampf(smile, 0, 1), brow: clampf(brow, 0, 1), tilt: clampf(tilt, -1, 1), active: !!active };
  }
  setVowelSequence(list) { this.seq = list.slice(0, 32).map((v) => clampf(v | 0, 0, 4)); }

  midi(status, d1, d2) {
    const ch = status & 0x0f;
    switch (status & 0xf0) {
      case 0x90: if (d2 > 0) this.keyOn(ch, d1 & 0x7f, d2 / 127); else this.keyOff(ch, d1 & 0x7f); break;
      case 0x80: this.keyOff(ch, d1 & 0x7f); break;
      case 0xa0: this.pressure[ch] = d2 / 127; break;
      case 0xd0: this.pressure[ch] = d1 / 127; break;
      case 0xe0: this.bend[ch] = (((d2 << 7) | d1) - 8192) / 8192; this.lastBendCh = ch; break;
      case 0xb0:
        if (d1 < 120) {
          this.ccEvent = { count: ++this.ccCount, cc: d1, value: d2 };
          if (this.ccMap[d1] >= 0) { this.applyCC(d1, d2); break; }
        }
        if (d1 === 1) this.modWheel = d2 / 127;
        else if (d1 === 74) this.timbre[ch] = d2 / 127;
        else if (d1 === 64) {
          this.sustain = d2 >= 64;
          if (!this.sustain) for (const n of this.notes) if (n.active && n.sustained && !n.held) { n.sustained = false; for (const v of n.lv) v.releaseNote(); }
        } else if (d1 === 120 || d1 === 123) this.allNotesOff();
        break;
      default: break;
    }
  }
  startNote(n, ch, note, vel, glideFromLast) {
    n.active = true; n.held = true; n.sustained = false; n.note = note; n.channel = ch; n.age = ++this.ageCounter;
    n.target = note;
    n.glide = glideFromLast && this.lastPitch >= 0 && this.gp(G.Glide) > 0.5 ? this.lastPitch : note;
    n.seconds = 0; n.pan = ((this.panCounter++ % 5) - 2) * 0.5; n.ctx.velocity = vel;
    this.lastVel = vel; this.lastNote = note; this.noteRandom = this.rng.bi();
    for (let l = 0; l < kNumLfos; ++l) if (this.gp(lfoParam(l, LF.Retrig)) > 0.5) this.lfos[l].retrigger();
    if (this.gp(G.VowelSeqOn) > 0.5 && this.seq.length > 0) {
      if (this.sinceNoteOn > 2) this.seqPos = 0;
      const v = this.seq[this.seqPos % this.seq.length];
      this.seqPos = (this.seqPos + 1) % this.seq.length;
      n.ctx.hasVowel = true; n.ctx.vowelX = VOWEL_POS[v][0]; n.ctx.vowelY = VOWEL_POS[v][1];
    } else n.ctx.hasVowel = false;
    this.sinceNoteOn = 0;
    const zones = this.gp(G.ZonesOn) > 0.5;
    for (let l = 0; l < 4; ++l) {
      if (this.lp(l, L.On) <= 0.5) continue;
      if (zones && (note < Math.floor(this.lp(l, L.ZoneLo) + 0.5) || note > Math.floor(this.lp(l, L.ZoneHi) + 0.5))) continue;
      n.lv[l].trigger(this.rng.next());
    }
    this.lastPitch = note;
  }
  releaseNote(n) {
    n.held = false;
    if (this.sustain) { n.sustained = true; return; }
    for (const v of n.lv) v.releaseNote();
  }
  // Keys pass Scale Lock and Latch here, then go to the arpeggiator or straight to the voices.
  keyOn(ch, note, vel) {
    const lock = Math.floor(this.gp(G.ScaleLock) + 0.5);
    let played = note;
    if (lock !== 0 && ch !== kChordChannel) {
      const key = Math.floor(this.gp(G.Key) + 0.5), mask = scaleMask(Math.floor(this.gp(G.Scale) + 0.5));
      if (!inScale(note, key, mask)) {
        if (lock === 1) { this.keyMap[ch * 128 + note] = -2; return; }
        played = snapToScale(note, key, mask);
        if (played < 0 || played > 127) played = note;
      }
    }
    const arp = this.gp(G.ArpOn) > 0.5, k = ch * 128 + note;
    if (this.gp(G.Latch) > 0.5 && this.keysDown === 0) {
      if (arp) this.arp.clearHeld();
      this.monoStack = [];
      for (const n of this.notes) if (n.active && n.held) this.releaseNote(n);
    }
    if (this.keyMap[k] >= 0) { if (arp) this.arp.keyUp(this.keyMap[k]); else this.voiceOff(ch, this.keyMap[k]); }
    else ++this.keysDown;
    this.keyMap[k] = played;
    if (arp) this.arp.keyDown(played, vel); else this.voiceOn(ch, played, vel);
  }
  keyOff(ch, note) {
    const k = ch * 128 + note, played = this.keyMap[k];
    this.keyMap[k] = -1;
    if (played === -2) return;
    if (played >= 0 && this.keysDown > 0) --this.keysDown;
    const target = played >= 0 ? played : note;
    if (this.gp(G.Latch) > 0.5) {
      for (const n of this.notes) if (n.active && n.note === target && n.channel === ch) n.keyDown = false;
      if (this.keysDown === 0) for (const n of this.notes) n.keyDown = false;
      return;
    }
    if (this.gp(G.ArpOn) > 0.5) this.arp.keyUp(target); else this.voiceOff(ch, target);
  }
  voiceOn(ch, note, vel) {
    const singKeys = Math.round(this.gp(G.SingKeys));
    if (singKeys > 0) { this.singKeyOn(note, vel); if (singKeys === 1) return; }
    if (this.gp(G.Mono) > 0.5) {
      if (this.monoStack.length < 16) this.monoStack.push(note);
      const n = this.notes[0];
      if (n.active && n.held) { n.note = note; n.channel = ch; n.target = note; this.lastPitch = note; return; }
      for (let i = 1; i < this.kMaxNotes; ++i) if (this.notes[i].active) this.releaseNote(this.notes[i]);
      this.startNote(n, ch, note, vel, true);
      n.keyDown = true;
      return;
    }
    let slot = null, activeCount = 0;
    for (const n of this.notes) if (n.active) { ++activeCount; if (n.note === note && n.channel === ch) slot = n; }
    if (!slot && activeCount < this.polyphony) for (const n of this.notes) if (!n.active) { slot = n; break; }
    if (!slot) {
      let oldest = null, oldestFree = null;
      for (const n of this.notes) {
        if (!n.active) continue;
        if (!oldest || n.age < oldest.age) oldest = n;
        if (!n.held && (!oldestFree || n.age < oldestFree.age)) oldestFree = n;
      }
      slot = oldestFree || oldest;
    }
    if (slot) { this.startNote(slot, ch, note, vel, true); slot.keyDown = true; }
  }
  voiceOff(ch, note) {
    const singKeys = Math.round(this.gp(G.SingKeys));
    if (singKeys > 0 || this.singStack.length > 0) { this.singKeyOff(note); if (singKeys === 1) return; }
    if (this.gp(G.Mono) > 0.5) {
      this.monoStack = this.monoStack.filter((x) => x !== note);
      const n = this.notes[0];
      if (n.active && n.held && n.note === note) {
        if (this.monoStack.length > 0) { n.note = this.monoStack[this.monoStack.length - 1]; n.target = n.note; this.lastPitch = n.target; }
        else this.releaseNote(n);
      }
      return;
    }
    for (const n of this.notes) if (n.active && n.held && n.note === note && n.channel === ch) { n.keyDown = false; this.releaseNote(n); }
  }
  refillArp() {
    this.arp.clearHeld();
    for (let k = 0; k < this.keyMap.length; ++k) if (this.keyMap[k] >= 0) this.arp.keyDown(this.keyMap[k], 0.8);
  }
  applyLatchChange(latch) {
    if (latch === this.latchWas) return;
    this.latchWas = latch;
    if (!latch) {
      if (this.gp(G.ArpOn) > 0.5) this.refillArp();
      for (const n of this.notes) if (n.active && n.held && !n.keyDown) this.releaseNote(n);
      if (this.keysDown === 0) this.monoStack = [];
    }
  }
  // Host timing (from the page's tempo source); with no host the Tempo parameter drives the transport.
  setHostTiming(bpm, beat) { this.hostTempo = bpm > 0 ? bpm : 0; this.hostBeat = beat == null ? null : beat; }
  currentTempo() { return this.hostTempo > 0 ? this.hostTempo : this.gp(G.Tempo); }
  vectorCommand(cmd, bars) {
    if (cmd === 'record') this.vec.arm(bars); else if (cmd === 'stop') this.vec.stop(); else if (cmd === 'play') this.vec.play(); else if (cmd === 'clear') this.vec.clear();
  }
  vectorPath() { const xy = []; for (let i = 0; i < this.vec.points; ++i) xy.push(this.vec.px[i], this.vec.py[i]); return { xy, lengthBeats: this.vec.lengthBeats }; }
  setVectorPath(xy, lengthBeats, play) {
    const n = Math.max(0, Math.min(VEC_MAX_POINTS, Math.floor((xy || []).length / 2)));
    for (let i = 0; i < n; ++i) { this.vec.px[i] = clampf(xy[2 * i], 0, 1); this.vec.py[i] = clampf(xy[2 * i + 1], 0, 1); }
    this.vec.points = n; this.vec.lengthBeats = n > 1 ? lengthBeats : 0; this.vec.startBeat = 0;
    this.vec.state = play && n > 1 ? 3 : 0;
  }
  // Keys sing the selected clip's lyrics, one syllable per key; overlapping keys glide (legato).
  singKeyOn(note, vel) {
    const c = this.clips[this.selClip & 7];
    let s;
    if (c.syl.length > 0) { s = c.syl[this.sylIndex % c.syl.length]; this.sylIndex = (this.sylIndex + 1) % c.syl.length; } else s = emptySung();
    const legato = this.singStack.length > 0;
    this.singStack = this.singStack.filter((x) => x !== note);
    if (this.singStack.length < 16) this.singStack.push(note);
    this.lastKeySyl = s;
    this.singer.noteOn(note, vel, legato, 1, s, false);
  }
  singKeyOff(note) {
    const before = this.singStack.length;
    this.singStack = this.singStack.filter((x) => x !== note);
    if (this.singStack.length === before) return;
    if (!this.singStack.length) this.singer.noteOff();
    else this.singer.noteOn(this.singStack[this.singStack.length - 1], this.lastVel, true, 1, this.lastKeySyl, true);
  }
  // Clips: the text format of clipToText. Launch waits for the Clip Launch quantise.
  setClipText(slot, text) {
    if (slot < 0 || slot >= kMaxClips) return;
    this.clipTexts[slot] = text || '';
    this.clips[slot] = compileClip(clipFromText(text || ''));
  }
  launchClip(slot) { if (slot >= 0 && slot < kMaxClips) this.clipCmd = slot; }
  stopClips() { this.clipCmd = -2; }
  selectClip(slot) { if (slot >= 0 && slot < kMaxClips) { this.selClip = slot; this.sylIndex = 0; } }
  // Chord generator: progression text (see progressionToText). Starts at the Clip Launch quantise.
  setChordText(text) { this.chordText = text || ''; this.chords = compileProgression(progressionFromText(this.chordText)); }
  playChords() { this.chordCmd = 1; }
  stopChords() { this.chordCmd = 2; }
  allNotesOff() {
    if (this.singStack.length) this.singer.noteOff();
    this.singStack = [];
    this.monoStack = []; this.sustain = false; this.keysDown = 0; this.keyMap.fill(-1);
    this.arp.clearHeld(); this.arp.flushOffs(this.beatPos, (e) => this.voiceOff(0, e.note));
    for (const n of this.notes) if (n.active) { n.held = false; n.sustained = false; for (const v of n.lv) v.releaseNote(); }
  }

  render(Lb, Rb, n, inL = null, inR = null) {
    const block = [64, 32, 16, 8][this.quality & 3];
    if (inL && !inR) inR = inL;
    this.hostPlaying = false;
    if (this.hostBeat != null) {
      if (this.lastHostBeat == null) this.beatPos = this.hostBeat;   // first report: where the host is, not yet moving
      else if (this.hostBeat !== this.lastHostBeat) { this.beatPos = this.hostBeat; this.hostPlaying = true; }
      this.lastHostBeat = this.hostBeat;
    }
    for (let pos = 0; pos < n;) {
      const c = Math.min(block, n - pos);
      this.renderBlock(Lb.subarray(pos, pos + c), Rb.subarray(pos, pos + c), c,
        inL ? inL.subarray(pos, pos + c) : null, inR ? inR.subarray(pos, pos + c) : null);
      pos += c;
    }
  }

  renderBlock(Lb, Rb, n, inL, inR) {
    const sr = this.sr, dt = n / sr, blockRate = 1 / dt, quality = this.quality;
    this.applyModulation();
    this.applyLatchChange(this.gp(G.Latch) > 0.5);
    // transport: the beats this block covers
    const bps = this.currentTempo() / 60, b0 = this.beatPos, b1 = b0 + n / sr * bps;
    this.beatPos = b1;
    this.runLfos(n / sr, b1, bps);
    const vec = this.vec, vecW = this.vecW;
    vec.process(b0, b1, this.hostPlaying, this.gp(G.VecX), this.gp(G.VecY));
    this.vecSrcX = vec.outX; this.vecSrcY = vec.outY;
    if (this.gp(G.VecOn) > 0.5) vectorWeights(vec.outX, vec.outY, vecW); else vecW.fill(1);
    const arpOn = this.gp(G.ArpOn) > 0.5;
    if (arpOn !== this.arpWas) {
      this.arpWas = arpOn;
      if (arpOn) { for (const nt of this.notes) if (nt.active && nt.held) this.releaseNote(nt); this.monoStack = []; this.refillArp(); }
      else { this.arp.clearHeld(); this.arp.flushOffs(b0, (e) => this.voiceOff(0, e.note)); }
    }
    if (arpOn) {
      const a = this.arpSettings, gi = (g) => Math.floor(this.gp(g) + 0.5);
      a.mode = gi(G.ArpMode); a.rate = gi(G.ArpRate); a.octaves = gi(G.ArpOctaves); a.octMode = gi(G.ArpOctMode);
      a.gate = this.gp(G.ArpGate); a.swing = this.gp(G.ArpSwing); a.steps = gi(G.ArpSteps); a.prob = this.gp(G.ArpProb);
      a.ratchet = gi(G.ArpRatchet); a.ratchetProb = this.gp(G.ArpRatchetProb); a.accent = this.gp(G.ArpAccent);
      a.humanize = this.gp(G.ArpHumanize); a.repeat = gi(G.ArpRepeat);
      for (let k = 0; k < 16; ++k) a.pattern[k] = gi(G.ArpStep1 + k);
      this.arp.process(b0, b1, a, this.hostPlaying, bps, (e) => { if (e.on) this.voiceOn(0, e.note, e.vel); else this.voiceOff(0, e.note); });
    }
    if (inL) this.inputBank.process(inL, inR, n);
    const key = Math.floor(this.gp(G.Key) + 0.5), mask = scaleMask(Math.floor(this.gp(G.Scale) + 0.5));
    const face = this.face.active;
    const faceY = clampf(0.08 + this.face.jaw * 1.2, 0, 1);
    const faceX = clampf(0.5 + 0.6 * this.face.pucker - 0.6 * this.face.smile, 0, 1);
    for (let l = 0; l < 4; ++l) {
      const c = this.ctl[l];
      c.on = this.lp(l, L.On) > 0.5;
      c.engine = Math.floor(this.lp(l, L.Engine) + 0.5);
      const follow = face && this.lp(l, L.FaceFollow) > 0.5;
      c.vowelX = follow ? faceX : this.lp(l, L.VowelX);
      c.vowelY = follow ? faceY : this.lp(l, L.VowelY);
      c.shiftRatio = semisToRatio(this.lp(l, L.FormantShift));
      c.breath = this.lp(l, L.Breath); c.tense = this.lp(l, L.Tense);
      c.shapeA = this.lp(l, L.ShapeA); c.shapeB = this.lp(l, L.ShapeB); c.throat = this.lp(l, L.Throat);
      c.attack = this.lp(l, L.Attack) * 0.001; c.decay = this.lp(l, L.Decay) * 0.001;
      c.sustain = this.lp(l, L.Sustain); c.release = this.lp(l, L.Release) * 0.001;
      c.bendOn = this.lp(l, L.BendOn) > 0.5; c.vocSource = Math.floor(this.lp(l, L.VocSource) + 0.5);
      c.vocBands = Math.floor(this.lp(l, L.VocBands) + 0.5); c.vocAttack = this.lp(l, L.VocAttack) * 0.001; c.vocRelease = this.lp(l, L.VocRelease) * 0.001;
      c.vocWidth = this.lp(l, L.VocWidth); c.vocSib = this.lp(l, L.VocSib); c.vocShift = this.lp(l, L.VocShift);
      c.vocCarrier = Math.floor(this.lp(l, L.VocCarrier) + 0.5); c.vocFreeze = this.lp(l, L.VocFreeze) > 0.5; c.vocEmph = this.lp(l, L.VocEmph);
      c.tuneOn = this.lp(l, L.TuneOn) > 0.5; c.tuneSpeed = this.lp(l, L.TuneSpeed) * 0.001; c.human = this.lp(l, L.Human);
      c.transpose = Math.floor(this.lp(l, L.Octave) + 0.5) * 12 + Math.floor(this.lp(l, L.Semi) + 0.5) + this.lp(l, L.Fine) * 0.01;
      for (let h = 0; h < 4; ++h) {
        const hc = c.harm[h];
        hc.on = this.lp(l, L.H1On + h * 4) > 0.5;
        const s = Math.floor(this.lp(l, L.H1Semi + h * 4) + 0.5);
        hc.semis = h < 2 ? s : -s;
        hc.fine = this.lp(l, L.H1Fine + h * 4); hc.level = this.lp(l, L.H1Level + h * 4);
      }
      c.key = key; c.mask = mask; c.tuneRatio = this.tuneRatio;
    }
    this.vibPhase += kTwoPi * this.gp(G.VibRate) * dt; if (this.vibPhase > kTwoPi) this.vibPhase -= kTwoPi;
    const vib = Math.sin(this.vibPhase);
    const vibDepth = this.gp(G.VibDepth) + this.modWheel * 50 + (face ? this.face.brow * 40 : 0);
    const vibDelay = this.gp(G.VibDelay) * 0.001, bendRange = this.gp(G.BendRange);
    const faceBend = face ? this.face.tilt * 2 : 0, glide = this.gp(G.Glide) * 0.001;
    this.sinceNoteOn += dt;

    const busUsed = [false, false, false, false], tmp = this.tmp, pg = this.pg;
    for (let l = 0; l < 4; ++l) { this.busL[l].fill(0, 0, n); this.busR[l].fill(0, 0, n); }
    let activeCount = 0;
    for (const nt of this.notes) {
      if (!nt.active) continue;
      nt.seconds += dt;
      if (glide <= 0) nt.glide = nt.target; else nt.glide += (nt.target - nt.glide) * onePoleCoef(glide * 0.3, blockRate);
      const fade = clampf((nt.seconds - vibDelay) / 0.25, 0, 1);
      nt.ctx.pitch = nt.glide + vib * vibDepth * fade * 0.01;
      nt.ctx.bend = this.bend[nt.channel] * bendRange + faceBend;
      nt.ctx.input = inL ? this.inputBank : null;
      nt.ctx.pressure = clampf(this.pressure[nt.channel] + Math.max(0, this.timbre[nt.channel] - 0.5) * 2, 0, 1);
      let alive = false;
      for (let l = 0; l < 4; ++l) {
        const v = nt.lv[l];
        if (!v.active()) continue;
        if (!this.ctl[l].on) { v.kill(); continue; }
        tmp.fill(0, 0, n);
        if (v.render(this.ctl[l], nt.ctx, sr, quality, tmp, n)) alive = true;
        panGains(nt.pan * this.lp(l, L.Spread) * 0.8, pg);
        const bl = this.busL[l], br = this.busR[l];
        for (let i = 0; i < n; ++i) { bl[i] += tmp[i] * pg[0]; br[i] += tmp[i] * pg[1]; }
        busUsed[l] = true;
      }
      if (!alive) nt.active = false; else ++activeCount;
    }
    this.activeVoices = activeCount;

    Lb.fill(0, 0, n); Rb.fill(0, 0, n);
    const gC = onePoleCoef(0.01, sr);
    for (let l = 0; l < 4; ++l) {
      const b = this.bus[l];
      if (!busUsed[l]) { b.gainL = b.gainR = 0; continue; }
      const lowCut = this.lp(l, L.LowCut), highCut = this.lp(l, L.HighCut), nasal = this.lp(l, L.Nasal);
      if (lowCut !== b.cHp) { b.cHp = lowCut; if (lowCut > 21) b.hp.c.highpass(lowCut, 0.707, sr); else b.hp.c.identity(); }
      if (highCut !== b.cLp) { b.cLp = highCut; if (highCut < 19900) b.lp.c.lowpass(highCut, 0.707, sr); else b.lp.c.identity(); }
      if (nasal !== b.cNasal) { b.cNasal = nasal; b.nasal1.c.peak(270, nasal * 10, 1.4, sr); b.nasal2.c.peak(1050, -nasal * 12, 1.6, sr); }
      const drive = this.lp(l, L.Drive), dg = 1 + drive * 8, dn = 1 / (0.6 + 0.4 * dg);
      panGains(this.lp(l, L.Pan), pg);
      const level = this.lp(l, L.Level), tl = pg[0] * level * level * 0.5 * vecW[l], tr = pg[1] * level * level * 0.5 * vecW[l];
      const bl = this.busL[l], br = this.busR[l];
      for (let i = 0; i < n; ++i) {
        let x = bl[i], y = br[i];
        if (nasal > 0) { x = b.nasal1.sl.tick(b.nasal1.c, x); y = b.nasal1.sr.tick(b.nasal1.c, y); x = b.nasal2.sl.tick(b.nasal2.c, x); y = b.nasal2.sr.tick(b.nasal2.c, y); }
        x = b.hp.sl.tick(b.hp.c, x); y = b.hp.sr.tick(b.hp.c, y);
        x = b.lp.sl.tick(b.lp.c, x); y = b.lp.sr.tick(b.lp.c, y);
        if (drive > 0) { x = Math.tanh(x * dg) * dn * (1 + drive); y = Math.tanh(y * dg) * dn * (1 + drive); }
        b.gainL += gC * (tl - b.gainL); b.gainR += gC * (tr - b.gainR);
        Lb[i] += x * b.gainL; Rb[i] += y * b.gainR;
      }
    }

    // the Singer: clips from the clip player, then keys; joins the layers before the studio chain
    {
      const follow = this.gp(G.ClipFollow) > 0.5 && this.hostBeat != null;
      const cp = this.clipPlayer, singer = this.singer;
      cp.followMode = follow;
      const cmd = this.clipCmd; this.clipCmd = -1;
      if (cmd === -2) cp.stop(singer);
      else if (cmd >= 0) {
        const q = Math.round(this.gp(G.ClipQuant));
        let at = b0;
        if (follow && !this.hostPlaying) at = -1e12;
        else if (q === CQ.Beat) at = Math.ceil(b0 - 1e-9);
        else if (q === CQ.Bar) at = Math.ceil(b0 / 4 - 1e-9) * 4;
        cp.queue(cmd, at);
      }
      if (follow && !this.hostPlaying) { if (!this.followPaused) { cp.pause(singer); this.followPaused = true; } }
      else { this.followPaused = false; cp.process(b0, b1, bps, this.clips, singer); }
      if (this.gp(G.SingOn) > 0.5 && singer.busy()) {
        const ss = this.singSettings;
        ss.voice = Math.round(this.gp(G.SingVoice)); ss.level = this.gp(G.SingLevel); ss.glideMs = this.gp(G.SingGlide);
        ss.vibRate = this.gp(G.SingVibRate); ss.vibCents = this.gp(G.SingVibDepth); ss.vibDelayMs = this.gp(G.SingVibDelay);
        ss.choir = this.gp(G.SingChoir); ss.formant = this.gp(G.SingFormant); ss.breath = this.gp(G.SingBreath); ss.robot = this.gp(G.SingRobot);
        ss.artic = this.gp(G.SingArtic); ss.pan = this.gp(G.SingPan); ss.human = this.gp(G.SingHuman); ss.tuneRatio = this.tuneRatio; ss.vibExtra = this.modWheel;
        singer.render(Lb, Rb, n, ss);
      } else if (this.gp(G.SingOn) <= 0.5 && singer.busy()) singer.allOff();
    }
    // the chord generator plays into the keys (Latch, the arpeggiator and Keys Sing Lyrics apply)
    {
      const follow = this.gp(G.ClipFollow) > 0.5 && this.hostBeat != null, cp = this.chordPlayer;
      cp.followMode = follow;
      const on = (note, vel) => this.keyOn(kChordChannel, note, vel), off = (note) => this.keyOff(kChordChannel, note);
      const cmd = this.chordCmd; this.chordCmd = 0;
      if (cmd === 2) cp.stop(off);
      else if (cmd === 1) {
        const q = Math.round(this.gp(G.ClipQuant));
        let at = b0;
        if (follow && !this.hostPlaying) at = -1e12;
        else if (q === CQ.Beat) at = Math.ceil(b0 - 1e-9);
        else if (q === CQ.Bar) at = Math.ceil(b0 / 4 - 1e-9) * 4;
        cp.launch(at);
      }
      const f = this.chordFeel;
      f.key = Math.round(this.gp(G.Key)); f.mask = scaleMask(Math.round(this.gp(G.Scale)));
      f.density = this.gp(G.ChordDensity); f.humanise = this.gp(G.ChordHuman); f.naturalise = this.gp(G.ChordNatural);
      f.legato = this.gp(G.ChordLegato); f.octave = Math.round(this.gp(G.ChordOctave)); f.bass = this.gp(G.ChordBass) > 0.5;
      if (follow && !this.hostPlaying) { if (!this.chordPaused) { cp.pause(off); this.chordPaused = true; } }
      else { this.chordPaused = false; cp.process(b0, b1, this.chords, f, on, off); }
    }
    if (inL) { const g = this.gp(G.InputLevel); for (let i = 0; i < n; ++i) { Lb[i] += inL[i] * g; Rb[i] += inR[i] * g; } }

    for (const id of this.chain) {
      switch (id) {
        case M.Mic:
          this.mic.update(Math.floor(this.gp(G.MicModel) + 0.5), this.gp(G.MicProx), this.gp(G.MicDrive), sr);
          this.mic.process(Lb, Rb, n);
          break;
        case M.Pop: if (this.gp(G.PopOn) > 0.5) this.pop.process(Lb, Rb, n, this.gp(G.PopCutoff), this.gp(G.PopSens), sr); break;
        case M.DeEss:
          if (this.gp(G.DeEssOn) > 0.5) this.deEss.process(Lb, Rb, n, this.gp(G.DeEssFreq), this.gp(G.DeEssThresh), this.gp(G.DeEssRange), sr);
          else this.deEss.reductionDb = 0;
          break;
        case M.Eq:
          if (this.gp(G.EqOn) > 0.5) {
            for (let b = 0; b < 6; ++b) { this.eqF[b] = this.gp(G.Eq1Freq + b * 3); this.eqG[b] = this.gp(G.Eq1Gain + b * 3); this.eqQ[b] = this.gp(G.Eq1Q + b * 3); }
            this.eq.update(this.eqF, this.eqG, this.eqQ, sr);
            this.eq.process(Lb, Rb, n);
          }
          break;
        case M.Chorus: if (this.gp(G.ChorusOn) > 0.5) this.chorus.process(Lb, Rb, n, Math.floor(this.gp(G.ChorusMode) + 0.5), this.gp(G.ChorusMix)); break;
        case M.Spectral:
          if (this.gp(G.SpecOn) > 0.5) this.spectral.process(Lb, Rb, n, Math.floor(this.gp(G.SpecMode) + 0.5), this.gp(G.SpecAmount), this.gp(G.SpecFreeze) > 0.5, this.gp(G.SpecMix));
          break;
        case M.Granular:
          if (this.gp(G.GranOn) > 0.5) this.granular.process(Lb, Rb, n, this.gp(G.GranSize), this.gp(G.GranDensity), this.gp(G.GranPitch), this.gp(G.GranSpray), this.gp(G.GranReverse), this.gp(G.GranMix));
          break;
        case M.Glitch:
          if (this.gp(G.GlitchOn) > 0.5) this.glitch.process(Lb, Rb, n, this.currentTempo(), Math.floor(this.gp(G.GlitchDiv) + 0.5), this.gp(G.GlitchChance), this.gp(G.GlitchCrush), this.gp(G.GlitchMix));
          break;
        case M.Delay:
          if (this.gp(G.DlyOn) > 0.5) {
            let timeMs = this.gp(G.DlyTime);
            const sync = Math.floor(this.gp(G.DlySync) + 0.5);
            if (sync > 0) { const beats = [0, 2, 1, 0.75, 0.5, 1 / 3, 0.25]; timeMs = beats[Math.min(sync, 6)] * 60000 / clampf(this.currentTempo(), 20, 400); }
            this.delay.process(Lb, Rb, n, Math.floor(this.gp(G.DlyType) + 0.5), timeMs, this.gp(G.DlyFeedback), this.gp(G.DlyTone), this.gp(G.DlyMix));
          }
          break;
        case M.Reverb:
          if (this.gp(G.RevOn) > 0.5) {
            this.reverb.configure(Math.floor(this.gp(G.RevType) + 0.5), this.gp(G.RevSize), this.gp(G.RevDecay), this.gp(G.RevDamp));
            this.reverb.process(Lb, Rb, n, this.gp(G.RevPreDelay), this.gp(G.RevMix));
          }
          break;
        case M.Haas: if (this.gp(G.HaasOn) > 0.5) this.haas.process(Lb, Rb, n, this.gp(G.HaasTime)); break;
        case M.Speaker: this.speaker.process(Lb, Rb, n, Math.floor(this.gp(G.SpkModel) + 0.5), this.gp(G.SpkDrive), this.gp(G.SpkMix)); break;
        default: break;
      }
    }
    const mTarget = this.gp(G.Master);
    for (let i = 0; i < n; ++i) { this.master += gC * (mTarget - this.master); const g = this.master * this.master * 1.6; Lb[i] *= g; Rb[i] *= g; }
    if (this.gp(G.LimiterOn) > 0.5) this.limiter.process(Lb, Rb, n, sr);

    let pl = 0, pr = 0, bad = false;
    for (let i = 0; i < n; ++i) {
      if (!(Lb[i] === Lb[i]) || !(Rb[i] === Rb[i]) || Math.abs(Lb[i]) > 64 || Math.abs(Rb[i]) > 64) { bad = true; Lb[i] = Rb[i] = 0; }
      Lb[i] = clampf(Lb[i], -4, 4); Rb[i] = clampf(Rb[i], -4, 4);
      pl = Math.max(pl, Math.abs(Lb[i])); pr = Math.max(pr, Math.abs(Rb[i]));
    }
    if (bad) {
      this.mic.reset(); this.pop.reset(); this.deEss.reset(); this.eq.reset(); this.delay.reset(); this.reverb.reset(); this.limiter.reset();
      for (const m of [this.chorus, this.spectral, this.granular, this.glitch, this.haas, this.speaker]) m.reset();
      for (const b of this.bus) { b.hp.reset(); b.lp.reset(); b.nasal1.reset(); b.nasal2.reset(); }
      for (const nt of this.notes) for (const v of nt.lv) v.resetFilters();
    }
    const decay = Math.exp(-dt / 0.3);
    this.peakL = Math.max(pl, this.peakL * decay); this.peakR = Math.max(pr, this.peakR * decay);
  }

  // EQ magnitude in dB for the interface (does not touch audio state).
  eqResponse(freqs, enabled, values) {
    const c = new BiquadCoef(), out = new Float64Array(freqs.length).fill(0);
    if (!enabled) return out;
    for (let b = 0; b < 6; ++b) {
      designEqBand(c, b, values[b * 3], values[b * 3 + 1], values[b * 3 + 2], this.sr);
      for (let i = 0; i < freqs.length; ++i) out[i] += linToDb(c.magnitude(Math.min(freqs[i], this.sr * 0.49), this.sr));
    }
    return out;
  }
}

// ---------------------------------------------------------------- AudioWorklet wrapper

if (typeof registerProcessor === 'function') {
  class VectaVocalProcessor extends AudioWorkletProcessor {
    constructor() {
      super();
      this.engine = new Engine(sampleRate);
      this.frame = 0;
      this.scratch = new Float32Array(128);
      this.port.onmessage = (e) => {
        const m = e.data;
        switch (m.type) {
          case 'param': this.engine.setParam(m.address, m.value); break;
          case 'params': for (const [a, v] of m.values) this.engine.setParam(a, v); break;
          case 'midi': this.engine.midi(m.data[0], m.data[1] || 0, m.data[2] || 0); break;
          case 'quality': this.engine.quality = clampf(m.value | 0, 0, 3); break;
          case 'polyphony': this.engine.polyphony = clampf(m.value | 0, 1, 16); break;
          case 'tempo': this.engine.setParam(globalAddress(G.Tempo), m.value); break;
          case 'wires': this.engine.clearWires(); (m.value || []).forEach((w, i) => this.engine.setWire(i, w.src, w.dst, w.amt)); break;
          case 'lfoNodes': this.engine.setLfoNodes(m.lfo, m.nodes); break;
          case 'midiMap': this.engine.clearMidiMap(); for (const [cc, a] of (m.value || [])) this.engine.setMidiMap(cc, a); break;
          case 'tuning': this.engine.setTuning(m.value); break;
          case 'host': this.engine.setHostTiming(m.bpm, m.beat); break;
          case 'vector': this.engine.vectorCommand(m.cmd, m.bars); if (m.cmd === 'record' || m.cmd === 'clear') this.pathSent = false; break;
          case 'vectorPath': this.engine.setVectorPath(m.xy, m.lengthBeats, m.play); this.pathSent = false; break;
          case 'face': this.engine.setFace(m.jaw, m.pucker, m.smile, m.brow, m.tilt, m.active); break;
          case 'sequence': this.engine.setVowelSequence(m.value); break;
          case 'panic': this.engine.allNotesOff(); break;
          case 'chain': this.engine.setChainOrder(m.value); break;
          case 'clip': this.engine.setClipText(m.slot, m.text); break;
          case 'clips': (m.value || []).forEach((t, i) => this.engine.setClipText(i, t)); break;
          case 'clipLaunch': this.engine.launchClip(m.slot); break;
          case 'clipStop': this.engine.stopClips(); break;
          case 'clipSelect': this.engine.selectClip(m.slot); break;
          case 'chords': this.engine.setChordText(m.text); break;
          case 'chordPlay': this.engine.playChords(); break;
          case 'chordStop': this.engine.stopChords(); break;
          default: break;
        }
      };
    }
    // Values of parameters moved by learned MIDI controllers, so the page can follow them.
    mappedValues() { const out = []; for (let cc = 0; cc < 120; ++cc) { const a = this.engine.ccMap[cc]; if (a >= 0) out.push([a, this.engine.getParam(a)]); } return out; }
    process(inputs, outputs) {
      const out = outputs[0];
      const input = inputs[0] && inputs[0].length ? inputs[0] : null;
      const Lb = out[0];
      if (this.scratch.length < Lb.length) this.scratch = new Float32Array(Lb.length);
      const Rb = out[1] || this.scratch.subarray(0, Lb.length);
      this.engine.render(Lb, Rb, Lb.length, input ? input[0] : null, input ? (input[1] || input[0]) : null);
      if (out[1] === undefined) for (let i = 0; i < Lb.length; ++i) Lb[i] = 0.5 * (Lb[i] + Rb[i]);
      if (++this.frame % 6 === 0) {
        const e = this.engine, v = e.vec;
        this.port.postMessage({ type: 'meters', peakL: e.peakL, peakR: e.peakR, deEss: e.deEss.reductionDb, voices: e.activeVoices,
          vecState: v.state, vecX: v.outX, vecY: v.outY, vecProgress: v.progress(e.beatPos), tempo: e.currentTempo(), beat: e.beatPos,
          lfo: e.lfos.map((o) => o.value), cc: e.ccEvent, mapped: this.mappedValues(),
          clipPlaying: e.clipPlayer.playing, clipQueued: e.clipPlayer.queued, clipPos: e.clipPlayer.position, singing: e.singer.busy(),
          chordPlaying: e.chordPlayer.playing || e.chordPlayer.armed, chord: e.chordPlayer.playing ? e.chordPlayer.current : -1, chordPos: e.chordPlayer.position });
        // when a recording finishes, send the path once so the page can save it with the session and presets
        if (v.state === 3 && !this.pathSent) { this.pathSent = true; this.port.postMessage({ type: 'vectorPath', ...e.vectorPath() }); }
      }
      return true;
    }
  }
  registerProcessor('vecta-vocal', VectaVocalProcessor);
}

if (typeof module !== 'undefined') {
  module.exports = { generateProgression, progressionToText, progressionFromText, chordName, chordNumeral, voiceChord, chordTones, CH, CHORD_BARS, newChordSlot, lyricsToSyllables, pronounceWord, speechNotes, clipToText, clipFromText, compileClip, PH_NAMES, SING_VOICE_NAMES, CQ, buildLfoTable, MOD_SOURCES, LFO_SHAPES, LFO_SYNC_RATES, lfoParam, LF, Engine, M, CHAIN_NAMES, DEFAULT_CHAIN, MIC_LABELS, SPK_LABELS, ARP_MODES, ARP_RATES, SCALES, paramTable, addressToIndex, layerAddress, globalAddress, L, G, BiquadCoef, designEqBand };
}
