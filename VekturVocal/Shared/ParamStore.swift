// Vektur Vocal - observable parameters for the interface
// Dream Music Temple
import AudioToolbox
import Combine
import Foundation

/// One parameter, observable by a single control so that turning a knob redraws only that knob.
public final class ParamModel: ObservableObject {
    public let info: VVParamInfo
    private let parameter: AUParameter?
    weak var store: ParamStore?
    @Published public var value: Float

    init(info: VVParamInfo, parameter: AUParameter?) {
        self.info = info
        self.parameter = parameter
        self.value = parameter?.value ?? info.defaultValue
    }

    /// Frequencies and times feel right on a logarithmic control.
    private var isLog: Bool { (info.unit == 3 || info.unit == 5 || info.unit == 6) && info.minValue > 0 }
    public var isStepped: Bool {
        info.unit == 1 || info.unit == 2 || info.unit == 10 || info.identifier == "chord_octave" || info.identifier.hasSuffix("_semi")
            || info.identifier.hasSuffix("octave") || info.identifier == "bend_range" || Self.counts.contains(info.identifier)
    }

    public func set(_ newValue: Float) {
        var v = min(info.maxValue, max(info.minValue, newValue))
        if isStepped { v = v.rounded() }
        guard v != value else { return }
        value = v
        if let parameter {
            if let token = store?.token { parameter.setValue(v, originator: token) } else { parameter.value = v }
        }
    }

    /// A value the engine changed by itself (a learned MIDI controller): show it and tell the host, which can
    /// then record it as automation. The engine already has it, so it is not sent back.
    func engineChanged(to v: Float, token: AUParameterObserverToken?) {
        guard v != value else { return }
        value = v
        if let parameter, let token { parameter.setValue(v, originator: token) }
    }

    /// Whole-number controls shown without a sign.
    static let counts: Set<String> = ["arp_octaves", "arp_steps", "arp_ratchet", "arp_repeat", "tempo", "polyphony"]

    public var isOn: Bool {
        get { value > 0.5 }
        set { set(newValue ? 1 : 0) }
    }

    public var normalized: Float {
        get {
            let range = info.maxValue - info.minValue
            guard range > 0 else { return 0 }
            if isLog { return log(value / info.minValue) / log(info.maxValue / info.minValue) }
            return (value - info.minValue) / range
        }
        set {
            let n = min(1, max(0, newValue))
            if isLog { set(info.minValue * pow(info.maxValue / info.minValue, n)) }
            else { set(info.minValue + n * (info.maxValue - info.minValue)) }
        }
    }

    public func resetToDefault() { set(info.defaultValue) }

    public var display: String {
        let v = value
        switch info.unit {
        case 1: return v > 0.5 ? "On" : "Off"
        case 2:
            let i = Int(v.rounded())
            return i >= 0 && i < info.labels.count ? info.labels[i] : "\(i)"
        case 3:
            if v >= 1000 { return String(format: "%.1f kHz", v / 1000) }
            return String(format: v >= 100 ? "%.0f Hz" : (v >= 10 ? "%.1f Hz" : "%.2f Hz"), v)
        case 4: return String(format: "%+.1f dB", v)
        case 5: return v >= 1000 ? String(format: "%.2f s", v / 1000) : String(format: "%.0f ms", v)
        case 6: return String(format: "%.1f s", v)
        case 7: return String(format: "%.0f%%", v * 100)
        case 8: return isStepped ? String(format: "%+.0f st", v) : String(format: "%+.1f st", v)
        case 9: return String(format: "%+.0f c", v)
        case 10:
            let n = Int(v.rounded()), names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
            return names[((n % 12) + 12) % 12] + "\(n / 12 - 1)"
        default:
            if info.identifier == "tempo" { return String(format: "%.0f BPM", v) }
            if Self.counts.contains(info.identifier) { return String(format: "%.0f", v) }
            if isStepped { return String(format: "%+.0f", v) }
            return String(format: "%.2f", v)
        }
    }
}

/// All parameters of one audio unit instance, addressed by identifier.
public final class ParamStore: ObservableObject {
    public let audioUnit: VectaVocalAudioUnit
    private var models: [String: ParamModel] = [:]
    private var byAddress: [AUParameterAddress: ParamModel] = [:]
    fileprivate var token: AUParameterObserverToken?
    private let fallback: ParamModel
    /// The studio chain order, mirrored from the audio unit so the FX page redraws when it changes.
    @Published public private(set) var chain: [ChainModule]
    /// Modulation wires, custom LFO shapes and MIDI Learn.
    public let mod: ModulationStore
    /// The Singer's clips, lyrics and piano roll.
    public let sing: SingStore
    /// The chord generator's progression and transport display.
    public let chords: ChordStore

    public init(audioUnit: VectaVocalAudioUnit) {
        self.audioUnit = audioUnit
        self.chain = audioUnit.chainOrder
        self.mod = ModulationStore(audioUnit: audioUnit)
        self.sing = SingStore(audioUnit: audioUnit)
        self.chords = ChordStore(audioUnit: audioUnit)
        let infos = VVEngineBridge.parameterInfo()
        fallback = ParamModel(info: infos[0], parameter: nil)
        let tree = audioUnit.parameterTree
        for info in infos {
            let model = ParamModel(info: info, parameter: tree?.parameter(withAddress: info.address))
            model.store = self
            models[info.identifier] = model
            byAddress[info.address] = model
        }
        mod.params = self
        // Host automation and preset changes arrive here; hop to the main queue for the interface.
        token = tree?.token(byAddingParameterObserver: { [weak self] address, value in
            DispatchQueue.main.async {
                guard let model = self?.byAddress[address], model.value != value else { return }
                model.value = value
            }
        })

        // Learned MIDI controllers change parameters inside the engine; follow them so the dials move and the
        // host hears about it. Checks a counter 15 times a second and does nothing when no controller is learned.
        let timer = Timer(timeInterval: 1.0 / 15, repeats: true) { [weak self] _ in self?.followControllers() }
        RunLoop.main.add(timer, forMode: .common)
        controllerTimer = timer
    }

    private var controllerTimer: Timer?
    private var lastControllerCount: UInt = 0

    private func followControllers() {
        guard !mod.midiMap.isEmpty else { return }
        let count = audioUnit.bridge.lastControlChange(nil, value: nil)
        guard count != lastControllerCount else { return }
        lastControllerCount = count
        for identifier in Set(mod.midiMap.values) {
            guard let model = models[identifier] else { continue }
            model.engineChanged(to: audioUnit.bridge.parameter(model.info.address), token: token)
        }
    }

    deinit {
        controllerTimer?.invalidate()
        if let token { audioUnit.parameterTree?.removeParameterObserver(token) }
    }

    /// Any parameter by identifier, or nil.
    public func models(_ identifier: String) -> ParamModel? { models[identifier] }

    /// Global parameter, for example `g("master")`.
    public func g(_ identifier: String) -> ParamModel {
        if let m = models[identifier] { return m }
        assertionFailure("Unknown parameter \(identifier)")
        return fallback
    }

    /// Layer parameter, for example `l(0, "vowel_x")`.
    public func l(_ layer: Int, _ name: String) -> ParamModel {
        g("l\(layer + 1)_\(name)")
    }

    /// Moves a chain module up (-1) or down (+1).
    public func move(_ module: ChainModule, by offset: Int) {
        var order = chain
        guard let i = order.firstIndex(of: module) else { return }
        let j = i + offset
        guard j >= 0, j < order.count else { return }
        order.swapAt(i, j)
        setChain(order)
    }

    public func setChain(_ order: [ChainModule]) {
        audioUnit.chainOrder = order
        chain = order
    }

    /// Notes of the current key and scale, as a 12-bit mask (bit 0 = C).
    public func scaleMaskFromC() -> UInt16 {
        let key = Int(g("key").value.rounded())
        let mask = VVEngineBridge.mask(forScale: Int(g("scale").value.rounded()))
        var out: UInt16 = 0
        for step in 0..<12 where (mask >> step) & 1 == 1 { out |= 1 << UInt16((step + key) % 12) }
        return out
    }

    /// Re-reads every value from the audio unit (after a preset or session restore).
    public func refreshAll() {
        if chain != audioUnit.chainOrder { chain = audioUnit.chainOrder }
        mod.refresh()
        sing.refresh()
        chords.refresh()
        let tree = audioUnit.parameterTree
        for model in models.values {
            if let v = tree?.parameter(withAddress: model.info.address)?.value, v != model.value { model.value = v }
        }
    }
}
