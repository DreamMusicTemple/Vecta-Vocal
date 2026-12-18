// Vektur Vocal - Objective-C++ bridge between the C++ engine and Swift
// Dream Music Temple
#import "VVEngineBridge.h"
#import <CoreMIDI/CoreMIDI.h>
#include <cstddef>
#include <cstdlib>
#include <vector>
#include "VVEngine.hpp"

@implementation VVParamInfo {
@public
    AUParameterAddress _address;
    NSString *_identifier;
    NSString *_name;
    float _minValue, _maxValue, _defaultValue;
    NSInteger _unit;
    NSArray<NSString *> *_labels;
}
- (AUParameterAddress)address { return _address; }
- (NSString *)identifier { return _identifier; }
- (NSString *)name { return _name; }
- (float)minValue { return _minValue; }
- (float)maxValue { return _maxValue; }
- (float)defaultValue { return _defaultValue; }
- (NSInteger)unit { return _unit; }
- (NSArray<NSString *> *)labels { return _labels; }
@end

namespace {
// Everything the render block touches. Plain C++ so the audio thread never retains or releases objects.
struct RenderState {
    vv::Engine engine;
    std::vector<float> scratchL, scratchR, inputL, inputR;
    AudioBufferList* inputList = nullptr;   // allocated in prepare, filled by the host's pull block
    UInt32 inputChannels = 0;
    AUAudioFrameCount maxFrames = 0;
    AUHostMusicalContextBlock contextBlock = nil;
    ~RenderState() { free(inputList); }
};

inline void handleMIDI1Word(vv::Engine &engine, UInt32 word) {
    // Universal MIDI Packet, message type 2: MIDI 1.0 channel voice
    if (((word >> 28) & 0xF) != 0x2) return;
    engine.midi((uint8_t)((word >> 16) & 0xFF), (uint8_t)((word >> 8) & 0x7F), (uint8_t)(word & 0x7F));
}

inline void handleEvent(vv::Engine &engine, const AURenderEvent *ev) {
    switch (ev->head.eventType) {
        case AURenderEventParameter:
        case AURenderEventParameterRamp:
            engine.setParam((uint32_t)ev->parameter.parameterAddress, ev->parameter.value);
            break;
        case AURenderEventMIDI: {
            const AUMIDIEvent &m = ev->MIDI;
            if (m.length >= 1 && m.data[0] >= 0x80 && m.data[0] < 0xF0)
                engine.midi(m.data[0], m.length > 1 ? m.data[1] : 0, m.length > 2 ? m.data[2] : 0);
            break;
        }
        case AURenderEventMIDIEventList: {
            const MIDIEventList *list = &ev->MIDIEventsList.eventList;
            const MIDIEventPacket *packet = &list->packet[0];
            for (UInt32 i = 0; i < list->numPackets; ++i) {
                for (UInt32 w = 0; w < packet->wordCount; ++w) handleMIDI1Word(engine, packet->words[w]);
                packet = MIDIEventPacketNext(packet);
            }
            break;
        }
        default:
            break;
    }
}
} // namespace

@implementation VVEngineBridge {
    RenderState *_state;
}

+ (NSArray<VVParamInfo *> *)parameterInfo {
    static NSArray<VVParamInfo *> *cached;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<VVParamInfo *> *out = [NSMutableArray array];
        for (const auto &p : vv::paramTable()) {
            VVParamInfo *info = [VVParamInfo new];
            info->_address = p.address;
            info->_identifier = [NSString stringWithUTF8String:p.identifier.c_str()];
            info->_name = [NSString stringWithUTF8String:p.name.c_str()];
            info->_minValue = p.min;
            info->_maxValue = p.max;
            info->_defaultValue = p.def;
            info->_unit = p.unit;
            NSMutableArray<NSString *> *labels = [NSMutableArray array];
            for (const auto &l : p.labels) [labels addObject:[NSString stringWithUTF8String:l.c_str()]];
            info->_labels = [labels copy];
            [out addObject:info];
        }
        cached = [out copy];
    });
    return cached;
}

- (instancetype)init {
    if ((self = [super init])) {
        _state = new RenderState();
        _state->maxFrames = 4096;
        _state->scratchL.assign(4096, 0.f);
        _state->scratchR.assign(4096, 0.f);
    }
    return self;
}

- (void)dealloc {
    delete _state;
}

- (void)prepareWithSampleRate:(double)sampleRate maxFrames:(AUAudioFrameCount)maxFrames inputChannels:(NSInteger)inputChannels {
    if (maxFrames < 64) maxFrames = 64;
    _state->maxFrames = maxFrames;
    _state->scratchL.assign(maxFrames, 0.f);
    _state->scratchR.assign(maxFrames, 0.f);
    _state->inputL.assign(maxFrames, 0.f);
    _state->inputR.assign(maxFrames, 0.f);
    free(_state->inputList);
    _state->inputList = nullptr;
    _state->inputChannels = (UInt32)MAX(0, MIN(2, inputChannels));
    if (_state->inputChannels > 0) {
        const size_t bytes = offsetof(AudioBufferList, mBuffers) + sizeof(AudioBuffer) * _state->inputChannels;
        _state->inputList = (AudioBufferList *)calloc(1, bytes);
        _state->inputList->mNumberBuffers = _state->inputChannels;
    }
    _state->engine.prepare(sampleRate);
}

- (NSArray<NSNumber *> *)chainOrder {
    int ids[vv::M_Count];
    _state->engine.chainOrder(ids);
    NSMutableArray<NSNumber *> *out = [NSMutableArray arrayWithCapacity:vv::M_Count];
    for (int i = 0; i < vv::M_Count; ++i) [out addObject:@(ids[i])];
    return out;
}

- (void)setChainOrder:(NSArray<NSNumber *> *)chainOrder {
    int ids[vv::M_Count];
    int n = 0;
    for (NSNumber *num in chainOrder) { if (n >= vv::M_Count) break; ids[n++] = num.intValue; }
    _state->engine.setChainOrder(ids, n);
}

+ (uint16_t)maskForScale:(NSInteger)scale {
    return vv::scaleMask((int)scale);
}

- (void)reset { _state->engine.reset(); }

- (void)setParameter:(AUParameterAddress)address value:(AUValue)value {
    _state->engine.setParam((uint32_t)address, value);
}

- (AUValue)parameter:(AUParameterAddress)address {
    return _state->engine.getParam((uint32_t)address);
}

- (void)sendMIDIStatus:(uint8_t)status data1:(uint8_t)data1 data2:(uint8_t)data2 {
    _state->engine.pushMidi(status, data1, data2);
}

- (NSInteger)quality { return _state->engine.quality(); }
- (void)setQuality:(NSInteger)quality { _state->engine.setQuality((int)quality); }
- (NSInteger)polyphony { return _state->engine.polyphony(); }
- (void)setPolyphony:(NSInteger)polyphony { _state->engine.setPolyphony((int)polyphony); }

- (void)setFaceJaw:(float)jaw pucker:(float)pucker smile:(float)smile brow:(float)brow tilt:(float)tilt active:(BOOL)active {
    _state->engine.setFace(jaw, pucker, smile, brow, tilt, active);
}

- (void)setVowelSequence:(NSArray<NSNumber *> *)vowels {
    int v[vv::Engine::kMaxSeq];
    int n = 0;
    for (NSNumber *num in vowels) {
        if (n >= vv::Engine::kMaxSeq) break;
        v[n++] = num.intValue;
    }
    _state->engine.setVowelSequence(v, n);
}

- (void)spectrum:(float *)outDb bins:(NSInteger)bins {
    if (bins > 0) _state->engine.getSpectrum(outDb, (int)bins);
}

- (void)eqResponseForFrequencies:(const float *)frequencies output:(float *)outDb count:(NSInteger)count {
    if (count > 0) _state->engine.eqResponse(frequencies, outDb, (int)count);
}

- (float)peakLeft { return _state->engine.peakL(); }
- (float)peakRight { return _state->engine.peakR(); }
- (float)deEsserReduction { return _state->engine.deEssReduction(); }
- (NSInteger)activeVoices { return _state->engine.activeVoices(); }

- (NSInteger)tuning { return _state->engine.tuning(); }
- (void)setTuning:(NSInteger)tuning { _state->engine.setTuning((int)tuning); }

- (void)setWireSlot:(NSInteger)slot source:(NSInteger)source address:(NSInteger)address amount:(float)amount {
    _state->engine.setWire((int)slot, (int)source, (int)address, amount);
}
- (void)clearWires { _state->engine.clearWires(); }
+ (BOOL)isModulatable:(AUParameterAddress)address { return vv::Engine::isModulatable((uint32_t)address); }

- (void)setLfo:(NSInteger)lfo nodes:(NSArray<NSNumber *> *)xyc {
    std::vector<float> buf(xyc.count + 3);
    for (NSUInteger i = 0; i < xyc.count; ++i) buf[i] = xyc[i].floatValue;
    _state->engine.setLfoNodes((int)lfo, buf.data(), (int)(xyc.count / 3));
}
- (float)lfoValue:(NSInteger)lfo { return _state->engine.lfoValue((int)lfo); }

- (void)setMidiMapController:(NSInteger)cc address:(NSInteger)address { _state->engine.setMidiMap((int)cc, (int)address); }
- (NSInteger)midiMapForController:(NSInteger)cc { return _state->engine.midiMap((int)cc); }
- (void)clearMidiMap { _state->engine.clearMidiMap(); }
- (NSUInteger)lastControlChange:(NSInteger *)cc value:(NSInteger *)value {
    int c = 0, v = 0;
    const uint32_t n = _state->engine.lastControlChange(&c, &v);
    if (cc) *cc = c;
    if (value) *value = v;
    return n;
}

- (void)setClipText:(NSString *)text slot:(NSInteger)slot { _state->engine.setClipText((int)slot, std::string(text.UTF8String ?: "")); }
- (void)launchClip:(NSInteger)slot { _state->engine.launchClip((int)slot); }
- (void)stopClips { _state->engine.stopClips(); }
- (void)selectClip:(NSInteger)slot { _state->engine.selectClip((int)slot); }
- (NSInteger)playingClip { return _state->engine.clipPlaying(); }
- (NSInteger)queuedClip { return _state->engine.clipQueued(); }
- (float)clipPosition { return _state->engine.clipPosition(); }
- (BOOL)singerActive { return _state->engine.singerActive(); }

+ (NSArray<NSDictionary<NSString *, id> *> *)syllablesForLyrics:(NSString *)lyrics {
    NSMutableArray *out = [NSMutableArray array];
    for (const auto &s : vv::lyricsToSyllables(std::string(lyrics.UTF8String ?: ""))) {
        std::string ph;
        for (int p : s.onset) { ph += vv::phonemeName(p); ph += ' '; }
        ph += vv::phonemeName(s.vowel);
        for (int p : s.coda) { ph += ' '; ph += vv::phonemeName(p); }
        [out addObject:@{ @"text": [NSString stringWithUTF8String:(s.cont ? "~" : s.text.c_str())] ?: @"",
                          @"phonemes": [NSString stringWithUTF8String:ph.c_str()] ?: @"",
                          @"hold": @(s.cont) }];
    }
    return out;
}

+ (NSString *)speechNotesForLyrics:(NSString *)lyrics pitch:(NSInteger)pitch rate:(float)rate monotone:(BOOL)monotone tempo:(float)tempo {
    vv::ClipSource c;
    c.notes = vv::speechNotes(std::string(lyrics.UTF8String ?: ""), (int)pitch, rate, monotone, tempo);
    const std::string text = vv::clipToText(c);
    const size_t bar = text.rfind('|');
    return [NSString stringWithUTF8String:(bar == std::string::npos ? "" : text.c_str() + bar + 1)] ?: @"";
}

+ (NSString *)clipTextWithSpeech:(NSString *)text tempo:(float)tempo {
    return [NSString stringWithUTF8String:vv::clipWithSpeech(std::string(text.UTF8String ?: ""), tempo).c_str()] ?: text;
}

- (void)setChordText:(NSString *)text { _state->engine.setChordText(std::string(text.UTF8String ?: "")); }
- (void)playChords { _state->engine.playChords(); }
- (void)stopChords { _state->engine.stopChords(); }
- (BOOL)chordsPlaying { return _state->engine.chordsPlaying(); }
- (NSInteger)currentChord { return _state->engine.currentChord(); }

+ (NSString *)generateChordsWithBars:(NSInteger)bars rhythm:(NSInteger)rhythm seed:(uint32_t)seed {
    return [NSString stringWithUTF8String:vv::progressionToText(vv::generateProgression((int)bars, (int)rhythm, seed)).c_str()] ?: @"";
}
+ (NSArray<NSString *> *)chordNames:(NSString *)text key:(NSInteger)key scale:(NSInteger)scale density:(float)density {
    NSMutableArray *out = [NSMutableArray array];
    for (const auto &c : vv::progressionFromText(std::string(text.UTF8String ?: "")).chords)
        [out addObject:[NSString stringWithUTF8String:vv::chordName(c, (int)key, vv::scaleMask((int)scale), density).c_str()] ?: @""];
    return out;
}
+ (NSArray<NSString *> *)chordNumerals:(NSString *)text scale:(NSInteger)scale {
    NSMutableArray *out = [NSMutableArray array];
    for (const auto &c : vv::progressionFromText(std::string(text.UTF8String ?: "")).chords)
        [out addObject:[NSString stringWithUTF8String:vv::chordNumeral(c, vv::scaleMask((int)scale)).c_str()] ?: @""];
    return out;
}
+ (NSArray<NSNumber *> *)chordNotes:(NSString *)text index:(NSInteger)index key:(NSInteger)key scale:(NSInteger)scale
                            density:(float)density octave:(NSInteger)octave bass:(BOOL)bass {
    const vv::Progression p = vv::progressionFromText(std::string(text.UTF8String ?: ""));
    if (index < 0 || index >= (NSInteger)p.chords.size()) return @[];
    int notes[vv::kMaxChordNotes];
    const int n = vv::voiceChord(p.chords[(size_t)index], (int)key, vv::scaleMask((int)scale), density, (int)octave, bass, nullptr, 0, notes);
    NSMutableArray *out = [NSMutableArray array];
    for (int i = 0; i < n; ++i) [out addObject:@(notes[i])];
    return out;
}

- (float)currentTempo { return _state->engine.interfaceTempo(); }
- (BOOL)hostTempoActive { return _state->engine.hostTempoActive(); }
- (double)beatPosition { return _state->engine.beatPosition(); }

- (void)vectorRecordBars:(NSInteger)bars { _state->engine.vectorRecord((int)bars); }
- (void)vectorStop { _state->engine.vectorStop(); }
- (void)vectorPlay { _state->engine.vectorPlay(); }
- (void)vectorClear { _state->engine.vectorClear(); }
- (NSInteger)vectorState { return _state->engine.vectorState(); }
- (float)vectorX { return _state->engine.vectorX(); }
- (float)vectorY { return _state->engine.vectorY(); }
- (float)vectorProgress { return _state->engine.vectorProgress(); }

- (NSArray<NSNumber *> *)vectorPathWithLength:(double *)lengthBeats {
    std::vector<float> xy(2 * vv::VectorRecorder::kMaxPoints);
    double len = 0;
    const int n = _state->engine.vectorPath(xy.data(), vv::VectorRecorder::kMaxPoints, &len);
    if (lengthBeats) *lengthBeats = len;
    NSMutableArray<NSNumber *> *out = [NSMutableArray arrayWithCapacity:(NSUInteger)(2 * n)];
    for (int i = 0; i < 2 * n; ++i) [out addObject:@(xy[(size_t)i])];
    return out;
}

- (void)setVectorPath:(NSArray<NSNumber *> *)xy lengthBeats:(double)lengthBeats play:(BOOL)play {
    const NSUInteger points = MIN(xy.count / 2, (NSUInteger)vv::VectorRecorder::kMaxPoints);
    std::vector<float> buf(2 * points + 2);
    for (NSUInteger i = 0; i < 2 * points; ++i) buf[i] = xy[i].floatValue;
    _state->engine.setVectorPath(buf.data(), (int)points, lengthBeats, play);
}

- (AUHostMusicalContextBlock)musicalContextBlock { return _state->contextBlock; }
- (void)setMusicalContextBlock:(AUHostMusicalContextBlock)block { _state->contextBlock = [block copy]; }

- (AUInternalRenderBlock)internalRenderBlock {
    RenderState *state = _state;   // raw pointer: the block must not capture self
    return ^AUAudioUnitStatus(AudioUnitRenderActionFlags *actionFlags, const AudioTimeStamp *timestamp,
                              AUAudioFrameCount frameCount, NSInteger outputBusNumber, AudioBufferList *outputData,
                              const AURenderEvent *realtimeEventListHead, AURenderPullInputBlock pullInputBlock) {
        if (frameCount > state->maxFrames) return kAudioUnitErr_TooManyFramesToProcess;
        if (outputData->mNumberBuffers < 1) return noErr;

        // Hosts may pass null buffers and expect the unit to supply its own.
        float *L = (float *)outputData->mBuffers[0].mData;
        if (L == nullptr) { L = state->scratchL.data(); outputData->mBuffers[0].mData = L; }
        outputData->mBuffers[0].mDataByteSize = frameCount * (UInt32)sizeof(float);
        float *R = state->scratchR.data();
        const bool stereo = outputData->mNumberBuffers > 1;
        if (stereo) {
            if (outputData->mBuffers[1].mData == nullptr) outputData->mBuffers[1].mData = R;
            else R = (float *)outputData->mBuffers[1].mData;
            outputData->mBuffers[1].mDataByteSize = frameCount * (UInt32)sizeof(float);
        }

        if (state->contextBlock) {
            double tempo = 120.0, beat = 0.0;
            if (state->contextBlock(&tempo, NULL, NULL, &beat, NULL, NULL) && tempo > 0)
                state->engine.setHostTiming(tempo, beat, true);   // the engine treats a moving beat as "host playing"
        }

        // Effect version: pull the host's audio into buffers allocated in prepare. If the pull fails, render without input.
        const float *inL = nullptr, *inR = nullptr;
        if (state->inputList != nullptr && pullInputBlock != nil) {
            AudioBufferList *in = state->inputList;
            for (UInt32 c = 0; c < in->mNumberBuffers; ++c) {
                in->mBuffers[c].mNumberChannels = 1;
                in->mBuffers[c].mDataByteSize = frameCount * (UInt32)sizeof(float);
                in->mBuffers[c].mData = c == 0 ? state->inputL.data() : state->inputR.data();
            }
            AudioUnitRenderActionFlags pullFlags = 0;
            if (pullInputBlock(&pullFlags, timestamp, frameCount, 0, in) == noErr) {
                inL = (const float *)in->mBuffers[0].mData;
                inR = in->mNumberBuffers > 1 ? (const float *)in->mBuffers[1].mData : inL;
            }
        }

        // Render in slices so parameter and MIDI events land on their exact sample.
        const AUEventSampleTime start = (AUEventSampleTime)timestamp->mSampleTime;
        const AURenderEvent *ev = realtimeEventListHead;
        AUAudioFrameCount done = 0;
        while (done < frameCount) {
            while (ev != NULL && ev->head.eventSampleTime <= start + (AUEventSampleTime)done) {
                handleEvent(state->engine, ev);
                ev = ev->head.next;
            }
            AUAudioFrameCount until = frameCount;
            if (ev != NULL) {
                const AUEventSampleTime offset = ev->head.eventSampleTime - start;
                if (offset < (AUEventSampleTime)frameCount) until = (AUAudioFrameCount)offset;
                if (until <= done) until = done + 1;
            }
            state->engine.render(L + done, R + done, (int)(until - done),
                                 inL ? inL + done : nullptr, inR ? inR + done : nullptr);
            done = until;
        }
        while (ev != NULL) { handleEvent(state->engine, ev); ev = ev->head.next; }

        if (!stereo) for (AUAudioFrameCount i = 0; i < frameCount; ++i) L[i] = 0.5f * (L[i] + R[i]);
        return noErr;
    };
}

@end
