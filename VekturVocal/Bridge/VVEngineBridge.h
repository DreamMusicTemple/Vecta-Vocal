// Vektur Vocal - Objective-C bridge between the C++ engine and Swift
// Dream Music Temple
#import <AudioToolbox/AudioToolbox.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One row of the engine's parameter table.
@interface VVParamInfo : NSObject
@property (nonatomic, readonly) AUParameterAddress address;
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) float minValue;
@property (nonatomic, readonly) float maxValue;
@property (nonatomic, readonly) float defaultValue;
/// 0 generic, 1 bool, 2 indexed, 3 Hz, 4 dB, 5 ms, 6 seconds, 7 percent (0...1), 8 semitones, 9 cents
@property (nonatomic, readonly) NSInteger unit;
@property (nonatomic, readonly, copy) NSArray<NSString *> *labels;
@end

@interface VVEngineBridge : NSObject

+ (NSArray<VVParamInfo *> *)parameterInfo;

/// Allocates for rendering. Call from allocateRenderResources, never from the audio thread.
/// inputChannels is 0 for the instrument, 1 or 2 for the effect version (audio input is pulled from the host).
- (void)prepareWithSampleRate:(double)sampleRate maxFrames:(AUAudioFrameCount)maxFrames inputChannels:(NSInteger)inputChannels;

/// Studio chain order as module ids (0 Mic, 1 Pop, 2 De-esser, 3 EQ, 4 Chorus, 5 Spectral, 6 Granular,
/// 7 Glitch, 8 Delay, 9 Reverb, 10 Haas, 11 Speaker). Safe from any thread.
@property (nonatomic, copy) NSArray<NSNumber *> *chainOrder;
/// 12-bit mask of the notes in a scale (bit 0 = the key). For drawing the keyboard.
+ (uint16_t)maskForScale:(NSInteger)scale;
- (void)reset;

- (void)setParameter:(AUParameterAddress)address value:(AUValue)value;
- (AUValue)parameter:(AUParameterAddress)address;

/// MIDI from the interface or CoreMIDI (any thread). Applied at the start of the next render.
- (void)sendMIDIStatus:(uint8_t)status data1:(uint8_t)data1 data2:(uint8_t)data2;

@property (nonatomic) NSInteger quality;      // 0 Eco, 1 Standard, 2 High, 3 Ultra
@property (nonatomic) NSInteger polyphony;    // 1...16

- (void)setFaceJaw:(float)jaw pucker:(float)pucker smile:(float)smile brow:(float)brow tilt:(float)tilt active:(BOOL)active;
/// Vowel indices: 0 A, 1 E, 2 I, 3 O, 4 U.
- (void)setVowelSequence:(NSArray<NSNumber *> *)vowels;

- (void)spectrum:(float *)outDb bins:(NSInteger)bins;
- (void)eqResponseForFrequencies:(const float *)frequencies output:(float *)outDb count:(NSInteger)count;
@property (nonatomic, readonly) float peakLeft;
@property (nonatomic, readonly) float peakRight;
@property (nonatomic, readonly) float deEsserReduction;
@property (nonatomic, readonly) NSInteger activeVoices;

/// Tempo in use: the host's when the plug-in runs in a host that reports one, otherwise the Tempo parameter.
@property (nonatomic, readonly) float currentTempo;
@property (nonatomic, readonly) BOOL hostTempoActive;
@property (nonatomic, readonly) double beatPosition;

/// Vector recorder (any thread). bars: 1, 4, 8 or 16. Recording starts on the next bar while the host plays, otherwise at once.
- (void)vectorRecordBars:(NSInteger)bars;
- (void)vectorStop;
- (void)vectorPlay;
- (void)vectorClear;
/// 0 idle, 1 armed, 2 recording, 3 playing
@property (nonatomic, readonly) NSInteger vectorState;
/// Position the layers are mixed from (the recorded path while it plays, otherwise the pad).
@property (nonatomic, readonly) float vectorX;
@property (nonatomic, readonly) float vectorY;
/// 0...1 through the recording or the loop.
@property (nonatomic, readonly) float vectorProgress;
/// The recorded path as x, y pairs (empty when nothing is recorded), and its length in beats.
- (NSArray<NSNumber *> *)vectorPathWithLength:(double *)lengthBeats;
- (void)setVectorPath:(NSArray<NSNumber *> *)xy lengthBeats:(double)lengthBeats play:(BOOL)play;

/// Master frequency: 0 Standard (A = 440 Hz), 1 A = 432 Hz, 2 Special 528 Hz (C = 528 Hz, A = 444 Hz).
@property (nonatomic) NSInteger tuning;

/// Modulation wires: up to 64 slots. address < 0 empties a slot. amount -1...1 of the destination's range.
- (void)setWireSlot:(NSInteger)slot source:(NSInteger)source address:(NSInteger)address amount:(float)amount;
- (void)clearWires;
+ (BOOL)isModulatable:(AUParameterAddress)address;
/// Custom LFO shape: x, y, c triples (c = bezier control y of the segment starting at the node).
- (void)setLfo:(NSInteger)lfo nodes:(NSArray<NSNumber *> *)xyc;
/// Current LFO output, -1...1, for drawing.
- (float)lfoValue:(NSInteger)lfo;

/// MIDI Learn: controller 0...119 to a parameter address (-1 removes).
- (void)setMidiMapController:(NSInteger)cc address:(NSInteger)address;
- (NSInteger)midiMapForController:(NSInteger)cc;
- (void)clearMidiMap;
/// Last controller received. Returns a counter that changes with every controller message.
- (NSUInteger)lastControlChange:(NSInteger * _Nullable)cc value:(NSInteger * _Nullable)value;

/// The Singer's eight clips. Clip text: name|bars|loop|lyrics|start:length:pitch:velocity:glide:vibrato,... (any thread;
/// compiled on the calling thread and handed to the audio thread).
- (void)setClipText:(NSString *)text slot:(NSInteger)slot;
/// Starts a clip at the next beat or bar (the Clip Launch parameter), or at once.
- (void)launchClip:(NSInteger)slot;
- (void)stopClips;
/// The clip whose lyrics the keys sing when Keys Sing Lyrics is on.
- (void)selectClip:(NSInteger)slot;
@property (nonatomic, readonly) NSInteger playingClip;   // -1 none
@property (nonatomic, readonly) NSInteger queuedClip;    // -1 none
@property (nonatomic, readonly) float clipPosition;      // beats into the playing clip
@property (nonatomic, readonly) BOOL singerActive;

/// Lyrics to syllables, for the piano roll: each item has "text" (NSString), "phonemes" (NSString) and "hold" (NSNumber bool).
+ (NSArray<NSDictionary<NSString *, id> *> *)syllablesForLyrics:(NSString *)lyrics;
/// Notes that speak the lyrics (the notes part of the clip text): pitch is a MIDI note, rate 0.5...2.
+ (NSString *)speechNotesForLyrics:(NSString *)lyrics pitch:(NSInteger)pitch rate:(float)rate monotone:(BOOL)monotone tempo:(float)tempo;
/// A clip with lyrics and no notes gets spoken notes (used for factory presets).
+ (NSString *)clipTextWithSpeech:(NSString *)text tempo:(float)tempo;

/// Chord generator. Progression text: bars|seed|start:len:degree:offset:quality:sus:ext:inv:oct,... (any thread).
- (void)setChordText:(NSString *)text;
/// Starts the progression at the Clip Launch quantise (or with the host when Follow Host is on); stop silences it.
- (void)playChords;
- (void)stopChords;
@property (nonatomic, readonly) BOOL chordsPlaying;
@property (nonatomic, readonly) NSInteger currentChord;   // -1 when stopped
/// A new progression. bars: 4, 8, 16, 32, 64 or 128. rhythm: 0 one chord every two bars, 1 one a bar, 2 two a bar, 3 mixed.
+ (NSString *)generateChordsWithBars:(NSInteger)bars rhythm:(NSInteger)rhythm seed:(uint32_t)seed;
/// Names ("Am9") and numerals ("vi") of every chord in a progression, in the given key, scale and density.
+ (NSArray<NSString *> *)chordNames:(NSString *)text key:(NSInteger)key scale:(NSInteger)scale density:(float)density;
+ (NSArray<NSString *> *)chordNumerals:(NSString *)text scale:(NSInteger)scale;
/// MIDI notes of one chord as the chord player would voice it (for auditioning it).
+ (NSArray<NSNumber *> *)chordNotes:(NSString *)text index:(NSInteger)index key:(NSInteger)key scale:(NSInteger)scale
                            density:(float)density octave:(NSInteger)octave bass:(BOOL)bass;

/// Set before rendering starts so tempo-synced features follow the host's tempo and beat position.
@property (nonatomic, copy, nullable) AUHostMusicalContextBlock musicalContextBlock;

/// The real-time render block. Captures no Objective-C objects.
@property (nonatomic, readonly) AUInternalRenderBlock internalRenderBlock;

@end

NS_ASSUME_NONNULL_END
