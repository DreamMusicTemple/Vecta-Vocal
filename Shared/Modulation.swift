// Vektur Vocal - modulation sources, wires, custom LFO shapes and MIDI Learn
// Dream Music Temple
import Combine
import Foundation

/// Modulation sources. Raw values match the C++ engine (ModSource); `id` is what presets store.
public enum ModSource: Int, CaseIterable, Identifiable {
    case lfo1 = 0, lfo2, lfo3, lfo4, lfo5, lfo6, modWheel, pressure, bend, velocity, note, vecX, vecY, random
    public var id: Int { rawValue }
    public var key: String {
        ["lfo1", "lfo2", "lfo3", "lfo4", "lfo5", "lfo6", "modwheel", "pressure", "bend", "velocity", "note", "vecx", "vecy", "random"][rawValue]
    }
    public var name: String {
        switch self {
        case .lfo1, .lfo2, .lfo3, .lfo4, .lfo5, .lfo6: return "LFO \(rawValue + 1)"
        case .modWheel: return "Mod wheel"
        case .pressure: return "Aftertouch"
        case .bend: return "Pitch bend"
        case .velocity: return "Velocity"
        case .note: return "Note (key)"
        case .vecX: return "Vector X"
        case .vecY: return "Vector Y"
        case .random: return "Random per note"
        }
    }
    /// Branches of the source tree menu.
    public static let tree: [(title: String, sources: [ModSource])] = [
        ("LFOs", [.lfo1, .lfo2, .lfo3, .lfo4, .lfo5, .lfo6]),
        ("Performance", [.modWheel, .pressure, .bend, .velocity, .note]),
        ("Vectors", [.vecX, .vecY]),
        ("Random", [.random]),
    ]
    public init?(key: String) {
        guard let s = ModSource.allCases.first(where: { $0.key == key }) else { return nil }
        self = s
    }
}

/// One wire: source, destination (parameter identifier) and amount (-1...1 of the destination's range).
public struct ModWire: Identifiable, Equatable {
    public var id = UUID()
    public var source: ModSource
    public var destination: String
    public var amount: Float

    public static func == (a: ModWire, b: ModWire) -> Bool {
        a.source == b.source && a.destination == b.destination && a.amount == b.amount
    }

    /// "lfo1>l1_vowel_x>0.400;modwheel>l1_breath>0.500"
    public static func encode(_ wires: [ModWire]) -> String {
        wires.map { "\($0.source.key)>\($0.destination)>\(String(format: "%.3f", $0.amount))" }.joined(separator: ";")
    }
    public static func parse(_ text: String?) -> [ModWire] {
        (text ?? "").split(separator: ";").compactMap { part in
            let f = part.split(separator: ">").map(String.init)
            guard f.count == 3, let s = ModSource(key: f[0]), let a = Float(f[2]) else { return nil }
            return ModWire(source: s, destination: f[1], amount: max(-1, min(1, a)))
        }
    }
}

/// A point of a hand-drawn LFO. `c` is the y of the bezier control point of the curve to the next point.
public struct LfoNode: Equatable {
    public var x: Float, y: Float, c: Float

    public static let defaultShape: [LfoNode] = [LfoNode(x: 0, y: 0, c: 0.5), LfoNode(x: 0.25, y: 1, c: 1),
                                                LfoNode(x: 0.75, y: -1, c: -0.5), LfoNode(x: 1, y: 0, c: 0)]

    /// Six shapes joined by "|", each "x,y,c x,y,c ..." (empty = the default shape).
    public static func encode(_ shapes: [[LfoNode]]) -> String {
        shapes.map { nodes in
            nodes == defaultShape ? "" : nodes.map { String(format: "%.3f,%.3f,%.3f", $0.x, $0.y, $0.c) }.joined(separator: " ")
        }.joined(separator: "|")
    }
    public static func parse(_ text: String?) -> [[LfoNode]] {
        var out = [[LfoNode]](repeating: defaultShape, count: 6)
        for (i, part) in (text ?? "").split(separator: "|", omittingEmptySubsequences: false).prefix(6).enumerated() {
            let nodes: [LfoNode] = part.split(separator: " ").compactMap { item in
                let v = item.split(separator: ",").compactMap { Float($0) }
                return v.count == 3 ? LfoNode(x: v[0], y: v[1], c: v[2]) : nil
            }
            if nodes.count >= 2 { out[i] = nodes }
        }
        return out
    }

    /// Value of the shape at x (the same quadratic bezier the engine uses), for drawing.
    public static func value(_ nodes: [LfoNode], at x: Float) -> Float {
        guard nodes.count >= 2 else { return 0 }
        var k = 0
        while k < nodes.count - 2 && x > nodes[k + 1].x { k += 1 }
        let a = nodes[k], b = nodes[k + 1]
        let span = b.x - a.x
        let t = span > 1e-6 ? max(0, min(1, (x - a.x) / span)) : 1
        let u = 1 - t
        return max(-1, min(1, u * u * a.y + 2 * u * t * a.c + t * t * b.y))
    }
}

/// "21>l1_breath;22>vec_x"
enum MidiMapCoding {
    static func encode(_ map: [Int: String]) -> String {
        map.keys.sorted().map { "\($0)>\(map[$0]!)" }.joined(separator: ";")
    }
    static func parse(_ text: String?) -> [Int: String] {
        var out: [Int: String] = [:]
        for part in (text ?? "").split(separator: ";") {
            let f = part.split(separator: ">").map(String.init)
            if f.count == 2, let cc = Int(f[0]), cc >= 0, cc < 120 { out[cc] = f[1] }
        }
        return out
    }
}

/// The interface's view of modulation and MIDI Learn. The audio unit holds the real state; this mirrors it.
public final class ModulationStore: ObservableObject {
    public enum LearnMode { case off, learn, unlearn }

    let audioUnit: VectaVocalAudioUnit
    weak var params: ParamStore?

    @Published public private(set) var wires: [ModWire] = []
    @Published public private(set) var lfoNodes: [[LfoNode]] = []
    @Published public private(set) var midiMap: [Int: String] = [:]
    /// The control whose long-hold source menu is open.
    @Published public var menuTarget: String?
    @Published public private(set) var learnMode: LearnMode = .off
    /// Parameter waiting for a controller; the vector pad learns X, then Y.
    @Published public private(set) var learnTarget: String?
    @Published public private(set) var learnMessage = ""

    private var timer: Timer?
    private var lastCount: UInt = 0
    private var pendingY = false

    init(audioUnit: VectaVocalAudioUnit) {
        self.audioUnit = audioUnit
        refresh()
        startTimer()
    }
    deinit { timer?.invalidate() }

    func refresh() {
        if wires != audioUnit.modWires { wires = audioUnit.modWires }
        if lfoNodes != audioUnit.lfoNodes { lfoNodes = audioUnit.lfoNodes }
        if midiMap != audioUnit.midiMap { midiMap = audioUnit.midiMap }
    }

    // MARK: wires

    public func wires(to identifier: String) -> [ModWire] { wires.filter { $0.destination == identifier } }
    public func has(_ source: ModSource, to identifier: String) -> Bool { wires.contains { $0.source == source && $0.destination == identifier } }

    /// Adds the source to the control, or removes it when it is already there.
    public func toggle(_ source: ModSource, to identifier: String) {
        var w = audioUnit.modWires
        if let i = w.firstIndex(where: { $0.source == source && $0.destination == identifier }) { w.remove(at: i) }
        else if w.count < 64 { w.append(ModWire(source: source, destination: identifier, amount: 0.5)) }
        audioUnit.modWires = w
        wires = w
    }
    public func setAmount(_ id: UUID, _ amount: Float) {
        var w = audioUnit.modWires
        guard let i = w.firstIndex(where: { $0.id == id }) else { return }
        w[i].amount = max(-1, min(1, amount))
        audioUnit.modWires = w
        wires = w
    }
    public func setSource(_ id: UUID, _ source: ModSource) {
        var w = audioUnit.modWires
        guard let i = w.firstIndex(where: { $0.id == id }) else { return }
        w[i].source = source
        audioUnit.modWires = w
        wires = w
    }
    public func remove(_ id: UUID) {
        let w = audioUnit.modWires.filter { $0.id != id }
        audioUnit.modWires = w
        wires = w
    }
    public func removeAll() { audioUnit.modWires = []; wires = [] }

    // MARK: custom LFO shapes

    public func setNodes(_ lfo: Int, _ nodes: [LfoNode]) {
        guard lfo >= 0, lfo < 6 else { return }
        var all = audioUnit.lfoNodes
        all[lfo] = nodes
        audioUnit.lfoNodes = all
        lfoNodes = all
    }

    // MARK: MIDI Learn

    public func mapping(for identifier: String) -> Int? { midiMap.first(where: { $0.value == identifier })?.key }

    public func startLearn() {
        learnMode = .learn; learnTarget = nil; pendingY = false
        learnMessage = "MIDI Learn: touch a control, then move a knob or fader on your controller."
        lastCount = audioUnit.bridge.lastControlChange(nil, value: nil)
    }
    public func startUnlearn() {
        learnMode = .unlearn; learnTarget = nil
        learnMessage = "MIDI Unlearn: touch a control to remove its MIDI mapping."
    }
    public func stopLearn() { learnMode = .off; learnTarget = nil; learnMessage = "" }

    /// A control was touched while Learn or Unlearn is on.
    public func touched(_ identifier: String) {
        switch learnMode {
        case .learn:
            learnTarget = identifier
            pendingY = identifier == "vec_x"
            learnMessage = identifier == "vec_x"
                ? "Vector pad: move a controller for X, then another for Y."
                : "Now move a controller for \(name(identifier))."
            lastCount = audioUnit.bridge.lastControlChange(nil, value: nil)
        case .unlearn:
            var map = audioUnit.midiMap
            let removed = map.filter { $0.value == identifier || (identifier == "vec_x" && $0.value == "vec_y") }
            for cc in removed.keys { map[cc] = nil }
            audioUnit.midiMap = map
            midiMap = map
            learnMessage = removed.isEmpty ? "\(name(identifier)) has no MIDI mapping." : "Removed MIDI from \(name(identifier))."
        case .off:
            break
        }
    }

    public func removeMapping(_ cc: Int) {
        var map = audioUnit.midiMap
        map[cc] = nil
        audioUnit.midiMap = map
        midiMap = map
    }
    public func clearMappings() { audioUnit.midiMap = [:]; midiMap = [:] }

    func name(_ identifier: String) -> String {
        params?.models(identifier)?.info.name ?? identifier
    }

    private func startTimer() {
        let t = Timer(timeInterval: 1.0 / 20, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        // learning: the first controller that moves after a control was touched is bound to it
        if learnMode == .learn, let target = learnTarget {
            var cc = 0, value = 0
            let count = audioUnit.bridge.lastControlChange(&cc, value: &value)
            if count != lastCount {
                lastCount = count
                var map = audioUnit.midiMap
                for (k, v) in map where v == target { map[k] = nil }
                map[cc] = target
                audioUnit.midiMap = map
                midiMap = map
                if pendingY && target == "vec_x" {
                    learnTarget = "vec_y"; pendingY = false
                    learnMessage = "CC \(cc) → Vector X. Now move a different controller for Y."
                } else {
                    learnMessage = "CC \(cc) → \(name(target)). Touch another control, or tap Done."
                    learnTarget = nil
                }
            }
        }
        // controls moved by learned controllers: show the new value and tell the host
        guard !midiMap.isEmpty, let params else { return }
        for identifier in Set(midiMap.values) {
            guard let model = params.models(identifier) else { continue }
            let v = audioUnit.bridge.parameter(model.info.address)
            if v != model.value { model.set(v) }
        }
    }
}
