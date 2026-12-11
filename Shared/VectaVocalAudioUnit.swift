// Vektur Vocal - AUv3 audio unit (instrument and effect versions share this class)
// Dream Music Temple
import AudioToolbox
import AVFoundation
import CoreAudioKit

/// Four-character codes that identify the plug-ins. They must match AUv3/Info.plist.
public enum VectaVocalComponent {
    public static let manufacturer: OSType = fourCC("DMTc")
    public static let instrumentName = "Dream Music Temple: Vektur Vocal"
    public static let effectName = "Dream Music Temple: Vektur Vocal FX"

    /// Instrument: MIDI in, stereo out.
    public static var instrument: AudioComponentDescription { make("aumu", "VVoc") }
    /// Music effect: audio in, MIDI in, stereo out. Host audio passes through the layers' vocoders and the studio chain.
    public static var effect: AudioComponentDescription { make("aumf", "VVfx") }
    /// The standalone app registers its own in-process copy of the effect version so that live input can be switched on.
    public static var standalone: AudioComponentDescription { make("aumf", "VVap") }

    static func make(_ type: String, _ subtype: String) -> AudioComponentDescription {
        AudioComponentDescription(componentType: fourCC(type), componentSubType: fourCC(subtype),
                                  componentManufacturer: manufacturer, componentFlags: 0, componentFlagsMask: 0)
    }

    static func fourCC(_ s: String) -> OSType {
        var result: OSType = 0
        for byte in s.utf8.prefix(4) { result = (result << 8) | OSType(byte) }
        return result
    }
}

/// Modules of the reorderable studio chain, in their default order. Raw values match the C++ engine.
public enum ChainModule: Int, CaseIterable, Identifiable {
    case mic = 0, pop, deEsser, eq, chorus, spectral, granular, glitch, delay, reverb, haas, speaker
    public var id: Int { rawValue }
    public var name: String {
        ["Microphone", "Pop tamer", "De-esser", "Equaliser", "Chorus", "Spectral", "Granular", "Glitch", "Delay", "Reverb", "Haas",
         "Speaker"][rawValue]
    }
    /// The parameter that switches the module on, if it has one. Microphone and speaker are bypassed by choosing Off.
    public var switchIdentifier: String? {
        ["", "pop_on", "deess_on", "eq_on", "chorus_on", "spectral_on", "granular_on", "glitch_on", "delay_on", "reverb_on", "haas_on",
         ""][rawValue].nilIfEmpty
    }
    /// The model parameter for modules bypassed by choosing Off.
    public var modelIdentifier: String? {
        switch self {
        case .mic: return "mic_model"
        case .speaker: return "spk_model"
        default: return nil
        }
    }
    /// Matches kDefaultChain in the C++ engine: the speaker sits after the EQ, before the creative effects.
    static let defaultOrder: [ChainModule] = [.mic, .pop, .deEsser, .eq, .speaker, .chorus, .spectral, .granular, .glitch, .delay, .reverb, .haas]

    /// "0,1,2,..." <-> modules. Unknown or missing ids fall back to the default order.
    static func parse(_ text: String?) -> [ChainModule] {
        var seen = Set<Int>()
        var out: [ChainModule] = []
        for part in (text ?? "").split(separator: ",") {
            if let v = Int(part.trimmingCharacters(in: .whitespaces)), let m = ChainModule(rawValue: v), !seen.contains(v) {
                seen.insert(v); out.append(m)
            }
        }
        for m in defaultOrder where !seen.contains(m.rawValue) { out.append(m) }
        return out
    }
    static func encode(_ order: [ChainModule]) -> String { order.map { String($0.rawValue) }.joined(separator: ",") }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

public final class VectaVocalAudioUnit: AUAudioUnit {
    public let bridge = VVEngineBridge()
    public let isEffect: Bool

    private var inputBusArray: AUAudioUnitBusArray!
    private var outputBusArray: AUAudioUnitBusArray!
    private var tree: AUParameterTree!
    private var addressByIdentifier: [String: AUParameterAddress] = [:]
    private var factoryList: [AUAudioUnitPreset] = []
    private var activePreset: AUAudioUnitPreset?

    /// Extra state that is not a parameter. Saved with every preset and host session.
    public var vowelSequence: String = "A E I O U" { didSet { pushVowelSequence() } }
    public var chainOrder: [ChainModule] = ChainModule.defaultOrder {
        didSet { bridge.chainOrder = chainOrder.map { NSNumber(value: $0.rawValue) } }
    }
    public var presetName: String = "Init Voice"
    /// Modulation wires (saved with presets and host sessions).
    public var modWires: [ModWire] = [] { didSet { pushWires() } }
    /// Hand-drawn shapes for the six LFOs' Custom setting (saved with presets and host sessions).
    public var lfoNodes: [[LfoNode]] = [[LfoNode]](repeating: LfoNode.defaultShape, count: 6) {
        didSet { for i in 0..<6 where i >= oldValue.count || lfoNodes[i] != oldValue[i] { pushLfo(i) } }
    }
    /// MIDI Learn: controller number to parameter identifier. Saved with presets and host sessions.
    public var midiMap: [Int: String] = [:] { didSet { pushMidiMap() } }
    /// Master frequency: 0 Standard 440 Hz, 1 432 Hz, 2 Special 528 Hz. A parameter, so presets and hosts save it.
    public var tuning: Int {
        get { bridge.tuning }
        set { setParameter("tuning", Float(max(0, min(2, newValue)))) }
    }
    /// The chord generator's progression (see ChordProgression). Saved with presets and host sessions.
    public var chordText: String = "" { didSet { if chordText != oldValue { bridge.setChordText(chordText) } } }
    public var chordsForPreset: String? { ChordProgression(text: chordText).chords.isEmpty ? nil : chordText }
    /// The recorded vector path, kept in the engine; read and written through these helpers.
    public var vectorPath: VectorPath? {
        get {
            var length: Double = 0
            let xy = bridge.vectorPath(withLength: &length).map { $0.floatValue }
            guard xy.count >= 4, length > 0 else { return nil }
            return VectorPath(xy: xy, lengthBeats: length, playing: bridge.vectorState == 3)
        }
        set {
            if let path = newValue, path.xy.count >= 4 {
                bridge.setVectorPath(path.xy.map { NSNumber(value: $0) }, lengthBeats: path.lengthBeats, play: path.playing)
            } else {
                bridge.setVectorPath([], lengthBeats: 0, play: false)
            }
        }
    }
    public var presetNotes: String = ""
    /// The Singer's eight clips, as clip text (see SingClip). Saved with presets and host sessions.
    public var lyricClips: [String] = Array(repeating: "", count: 8) {
        didSet {
            for i in 0..<8 {
                let text = i < lyricClips.count ? lyricClips[i] : ""
                if i >= oldValue.count || oldValue[i] != text { bridge.setClipText(text, slot: i) }
            }
        }
    }
    /// The clip shown on the piano roll; Keys Sing Lyrics sings its lyrics.
    public var selectedClip: Int = 0 { didSet { bridge.selectClip(max(0, min(7, selectedClip))) } }
    /// The clips for a preset: nil when every clip is empty.
    public var clipsForPreset: String? {
        lyricClips.contains(where: { !$0.isEmpty && !SingClip(text: $0).isEmpty }) ? lyricClips.joined(separator: "~") : nil
    }
    /// Quality (0 Eco ... 3 Ultra) is a setting of the device (saved with host sessions, not presets).
    public var quality: Int {
        get { bridge.quality }
        set { bridge.quality = max(0, min(3, newValue)) }
    }
    /// Polyphony is a parameter, so presets and hosts save it.
    public var polyphony: Int {
        get { bridge.polyphony }
        set { setParameter("polyphony", Float(max(1, min(16, newValue)))) }
    }
    private func setParameter(_ identifier: String, _ value: Float) {
        guard let a = address(for: identifier) else { return }
        tree?.parameter(withAddress: a)?.value = value
        bridge.setParameter(a, value: value)
    }
    /// Called on the main queue after a host or preset restores state, so the interface can refresh.
    public var stateDidChange: (() -> Void)?

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        isEffect = componentDescription.componentType == VectaVocalComponent.effect.componentType
        try super.init(componentDescription: componentDescription, options: options)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(kAudioUnitErr_FormatNotSupported))
        }
        let output = try AUAudioUnitBus(format: format)
        output.maximumChannelCount = 2
        outputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [output])
        if isEffect {
            let input = try AUAudioUnitBus(format: format)
            input.maximumChannelCount = 2
            inputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [input])
        } else {
            inputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [])
        }

        buildParameterTree()
        maximumFramesToRender = 4096

        let defaults = UserDefaults.standard
        quality = defaults.object(forKey: SettingsKey.quality) == nil ? 2 : defaults.integer(forKey: SettingsKey.quality)
        pushVowelSequence()
        bridge.chainOrder = chainOrder.map { NSNumber(value: $0.rawValue) }
        bridge.setChordText("")
        for i in 0..<6 { pushLfo(i) }
        for i in 0..<8 { bridge.setClipText("", slot: i) }

        factoryList = FactoryPresets.all.enumerated().map { index, preset in
            let p = AUAudioUnitPreset()
            p.number = index
            p.name = preset.name
            return p
        }
    }

    // MARK: Parameters

    private func buildParameterTree() {
        var layerChildren: [[AUParameterNode]] = [[], [], [], []]
        var globalChildren: [AUParameterNode] = []
        for info in VVEngineBridge.parameterInfo() {
            let unit: AudioUnitParameterUnit
            switch info.unit {
            case 1: unit = .boolean
            case 2: unit = .indexed
            case 3: unit = .hertz
            case 4: unit = .decibels
            case 5: unit = .milliseconds
            case 6: unit = .seconds
            case 8: unit = .relativeSemiTones
            case 9: unit = .cents
            default: unit = .generic
            }
            let param = AUParameterTree.createParameter(
                withIdentifier: info.identifier, name: info.name, address: info.address,
                min: info.minValue, max: info.maxValue, unit: unit, unitName: nil,
                flags: [.flag_IsReadable, .flag_IsWritable],
                valueStrings: info.labels.isEmpty ? nil : info.labels, dependentParameters: nil)
            param.value = info.defaultValue
            addressByIdentifier[info.identifier] = info.address
            if info.address < 1000 {
                layerChildren[Int(info.address) / 100].append(param)
            } else {
                globalChildren.append(param)
            }
        }
        var groups: [AUParameterNode] = []
        for (index, children) in layerChildren.enumerated() {
            groups.append(AUParameterTree.createGroup(withIdentifier: "layer\(index + 1)", name: "Layer \(index + 1)", children: children))
        }
        groups.append(AUParameterTree.createGroup(withIdentifier: "global", name: "Global", children: globalChildren))
        tree = AUParameterTree.createTree(withChildren: groups)

        let bridge = self.bridge
        tree.implementorValueObserver = { param, value in
            bridge.setParameter(param.address, value: value)
        }
        tree.implementorValueProvider = { param in
            bridge.parameter(param.address)
        }
        tree.implementorStringFromValueCallback = { param, valuePointer in
            let value = valuePointer?.pointee ?? param.value
            if let strings = param.valueStrings, !strings.isEmpty {
                let index = max(0, min(strings.count - 1, Int(value.rounded())))
                return strings[index]
            }
            return String(format: "%.2f", value)
        }
    }

    public override var parameterTree: AUParameterTree? {
        get { tree }
        set { /* the tree is fixed */ }
    }

    public func address(for identifier: String) -> AUParameterAddress? { addressByIdentifier[identifier] }

    // MARK: Busses and rendering

    public override var inputBusses: AUAudioUnitBusArray { inputBusArray }
    public override var outputBusses: AUAudioUnitBusArray { outputBusArray }

    public override func allocateRenderResources() throws {
        try super.allocateRenderResources()
        let format = outputBusArray[0].format
        let inputChannels = isEffect && inputBusArray.count > 0 ? Int(inputBusArray[0].format.channelCount) : 0
        bridge.musicalContextBlock = musicalContextBlock
        bridge.prepare(withSampleRate: format.sampleRate, maxFrames: maximumFramesToRender, inputChannels: inputChannels)
        // Engine state is rebuilt, so send every parameter again.
        for info in VVEngineBridge.parameterInfo() {
            if let p = tree.parameter(withAddress: info.address) { bridge.setParameter(info.address, value: p.value) }
        }
        pushVowelSequence()
        bridge.chainOrder = chainOrder.map { NSNumber(value: $0.rawValue) }
    }

    public override func deallocateRenderResources() {
        super.deallocateRenderResources()
        bridge.musicalContextBlock = nil
    }

    public override func reset() {
        super.reset()
        bridge.reset()
    }

    public override var internalRenderBlock: AUInternalRenderBlock { bridge.internalRenderBlock }

    /// Instrument: no input, stereo out. Effect: mono or stereo in, stereo out.
    public override var channelCapabilities: [NSNumber]? { isEffect ? [1, 2, 2, 2] : [0, 2] }
    public override var canProcessInPlace: Bool { false }
    public override var tailTime: TimeInterval { 20 }
    public override var latency: TimeInterval { 0 }
    public override var supportsMPE: Bool { true }

    // MARK: Host view sizes

    /// Every size a host offers is accepted: the interface reflows from a narrow rack to full screen.
    public override func supportedViewConfigurations(_ availableViewConfigurations: [AUAudioUnitViewConfiguration]) -> IndexSet {
        IndexSet(integersIn: 0..<availableViewConfigurations.count)
    }

    // MARK: State

    /// Every parameter by identifier, for presets.
    public func snapshotValues() -> [String: Float] {
        var values: [String: Float] = [:]
        for info in VVEngineBridge.parameterInfo() {
            values[info.identifier] = tree.parameter(withAddress: info.address)?.value ?? info.defaultValue
        }
        return values
    }

    /// Applies a full or partial set of values. Parameters missing from `values` return to their defaults.
    public func apply(values: [String: Float], vowelSequence: String?, chainOrder: String?, name: String, notes: String,
                      vectorPath: VectorPath? = nil, modWires: String? = nil, lfoShapes: String? = nil, clips: String? = nil,
                      chords: String? = nil, midiMap: String? = nil) {
        for info in VVEngineBridge.parameterInfo() {
            let value = values[info.identifier] ?? info.defaultValue
            let clamped = min(info.maxValue, max(info.minValue, value))
            tree.parameter(withAddress: info.address)?.value = clamped
            bridge.setParameter(info.address, value: clamped)
        }
        if let vowelSequence { self.vowelSequence = vowelSequence }
        self.chainOrder = ChainModule.parse(chainOrder)
        self.vectorPath = vectorPath
        self.modWires = ModWire.parse(modWires)
        self.lfoNodes = LfoNode.parse(lfoShapes)
        // a preset with clips brings its clips (lyrics with no notes are given spoken notes); one without leaves them
        if let clips {
            let tempo = bridge.currentTempo
            var texts = clips.components(separatedBy: "~").map { $0.isEmpty ? "" : VVEngineBridge.clipText(withSpeech: $0, tempo: tempo) }
            while texts.count < 8 { texts.append("") }
            lyricClips = Array(texts.prefix(8))
            selectedClip = 0
        }
        // chords: a preset with chords brings them; learned controllers always come from the preset (none if it has none)
        if let chords { chordText = chords }
        self.midiMap = MidiMapCoding.parse(midiMap)
        presetName = name
        presetNotes = notes
        notifyStateChange()
    }

    private func pushWires() {
        bridge.clearWires()
        for (slot, w) in modWires.prefix(64).enumerated() {
            guard let a = address(for: w.destination) else { continue }
            bridge.setWireSlot(slot, source: w.source.rawValue, address: Int(a), amount: w.amount)
        }
    }

    private func pushLfo(_ i: Int) {
        guard i < lfoNodes.count else { return }
        bridge.setLfo(i, nodes: lfoNodes[i].flatMap { [NSNumber(value: $0.x), NSNumber(value: $0.y), NSNumber(value: $0.c)] })
    }

    private func pushMidiMap() {
        bridge.clearMidiMap()
        for (cc, id) in midiMap { if let a = address(for: id) { bridge.setMidiMapController(cc, address: Int(a)) } }
    }

    private func notifyStateChange() {
        let callback = stateDidChange
        DispatchQueue.main.async { callback?() }
    }

    private func pushVowelSequence() {
        let map: [Character: Int] = ["A": 0, "E": 1, "I": 2, "O": 3, "U": 4]
        let indices = vowelSequence.uppercased().compactMap { map[$0] }.map { NSNumber(value: $0) }
        bridge.setVowelSequence(indices)
    }

    private static let stateKey = "VectaVocalState"

    public override var fullState: [String: Any]? {
        get {
            var state = super.fullState ?? [:]
            var values: [String: NSNumber] = [:]
            for (key, value) in snapshotValues() { values[key] = NSNumber(value: value) }
            state[Self.stateKey] = [
                "version": 2,
                "values": values,
                "vowelSequence": vowelSequence,
                "chainOrder": ChainModule.encode(chainOrder),
                "quality": quality,
                "polyphony": polyphony,
                "presetName": presetName,
                "presetNotes": presetNotes,
                "modWires": ModWire.encode(modWires),
                "lfoShapes": LfoNode.encode(lfoNodes),
                "midiMap": MidiMapCoding.encode(midiMap),
                "tuning": tuning,
                "clips": lyricClips.joined(separator: "~"),
                "chords": chordText,
                "selectedClip": selectedClip,
            ] as [String: Any]
            if let path = vectorPath, var own = state[Self.stateKey] as? [String: Any] {
                own["vectorPath"] = path.xy.map { NSNumber(value: $0) }
                own["vectorLength"] = path.lengthBeats
                own["vectorPlaying"] = path.playing
                state[Self.stateKey] = own
            }
            return state
        }
        set {
            guard let newValue, let own = newValue[Self.stateKey] as? [String: Any] else { return }
            var values: [String: Float] = [:]
            if let stored = own["values"] as? [String: NSNumber] {
                for (key, number) in stored { values[key] = number.floatValue }
            }
            if let q = own["quality"] as? Int { quality = q }
            apply(values: values,
                  vowelSequence: own["vowelSequence"] as? String,
                  chainOrder: own["chainOrder"] as? String,
                  name: own["presetName"] as? String ?? "Untitled",
                  notes: own["presetNotes"] as? String ?? "",
                  vectorPath: VectorPath(stateXY: own["vectorPath"] as? [NSNumber],
                                         lengthBeats: own["vectorLength"] as? Double,
                                         playing: own["vectorPlaying"] as? Bool),
                  modWires: own["modWires"] as? String,
                  lfoShapes: own["lfoShapes"] as? String,
                  clips: own["clips"] as? String,
                  chords: own["chords"] as? String,
                  midiMap: own["midiMap"] as? String)
            if let s = own["selectedClip"] as? Int { selectedClip = s }
            // sessions saved before polyphony and tuning were parameters
            if values["polyphony"] == nil, let p = own["polyphony"] as? Int { polyphony = p }
            if values["tuning"] == nil, let t = own["tuning"] as? Int { tuning = t }
        }
    }

    // MARK: Host presets

    public override var factoryPresets: [AUAudioUnitPreset]? { factoryList }
    public override var supportsUserPresets: Bool { true }

    public override var currentPreset: AUAudioUnitPreset? {
        get { activePreset }
        set {
            guard let preset = newValue else { activePreset = nil; return }
            if preset.number >= 0 {
                let all = FactoryPresets.all
                guard preset.number < all.count else { return }
                let p = all[preset.number]
                apply(values: p.values, vowelSequence: p.vowelSequence, chainOrder: p.chainOrder, name: p.name, notes: p.notes,
                      vectorPath: p.vectorPath, modWires: p.modWires, lfoShapes: p.lfoShapes, clips: p.clips,
                      chords: p.chords, midiMap: p.midiMap)
                activePreset = preset
            } else if let state = try? presetState(for: preset) {
                fullState = state
                activePreset = preset
            }
        }
    }
}

/// A recorded vector movement: x, y pairs at 16 points per beat, looped over lengthBeats.
public struct VectorPath: Codable, Equatable {
    public var xy: [Float]
    public var lengthBeats: Double
    public var playing: Bool

    public init(xy: [Float], lengthBeats: Double, playing: Bool) {
        self.xy = xy
        self.lengthBeats = lengthBeats
        self.playing = playing
    }

    init?(stateXY: [NSNumber]?, lengthBeats: Double?, playing: Bool?) {
        guard let stateXY, stateXY.count >= 4, let lengthBeats, lengthBeats > 0 else { return nil }
        self.init(xy: stateXY.map { $0.floatValue }, lengthBeats: lengthBeats, playing: playing ?? true)
    }

    /// Builds a loop from a few key positions, spread evenly and joined smoothly. Used by factory presets.
    public static func through(_ points: [(Float, Float)], bars: Int) -> VectorPath {
        let beats = Double(bars * 4)
        let total = Int(beats) * 16
        var xy: [Float] = []
        xy.reserveCapacity(total * 2)
        for i in 0..<total {
            let f = Float(i) / Float(total) * Float(points.count)
            let a = points[Int(f) % points.count], b = points[(Int(f) + 1) % points.count]
            let t = f - Float(Int(f))
            let s = t * t * (3 - 2 * t)   // smooth step between the key positions
            xy.append(a.0 + (b.0 - a.0) * s)
            xy.append(a.1 + (b.1 - a.1) * s)
        }
        return VectorPath(xy: xy, lengthBeats: beats, playing: true)
    }
}

enum SettingsKey {
    static let quality = "vv.quality"
    static let polyphony = "vv.polyphony"
    static let showKeyboard = "vv.showKeyboard"
    static let analyser = "vv.analyser"
    static let liveInput = "vv.liveInput"
    static let manualOpen = "vv.manualOpen"
    static let theme = "vv.theme"
    static let midiMap = "vv.midiMap"
    static let tuning = "vv.tuning"
}
