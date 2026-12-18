// Vektur Vocal - performance strip: pitch and mod wheels, per-layer bend switches, latch, and a keyboard that shows the scale
// Dream Music Temple
import SwiftUI

struct KeyboardView: View {
    @ObservedObject var store: ParamStore
    @ObservedObject var key: ParamModel
    @ObservedObject var scale: ParamModel
    @ObservedObject var lock: ParamModel

    init(store: ParamStore) {
        _store = ObservedObject(wrappedValue: store)
        _key = ObservedObject(wrappedValue: store.g("key"))
        _scale = ObservedObject(wrappedValue: store.g("scale"))
        _lock = ObservedObject(wrappedValue: store.g("scale_lock"))
    }

    @State private var octave = 3          // lowest key is C of this octave (C3 = MIDI 48)
    @State private var activeNotes: Set<Int> = []

    private var bridge: VVEngineBridge { store.audioUnit.bridge }
    private static let whiteSteps = [0, 2, 4, 5, 7, 9, 11]
    private static let blackAfterWhite: [Int: Int] = [0: 1, 1: 3, 3: 6, 4: 8, 5: 10]   // white index in octave -> semitone

    var body: some View {
        let mask = store.scaleMaskFromC()
        let root = Int(key.value.rounded()) % 12
        let blocking = Int(lock.value.rounded()) == 1
        HStack(spacing: 8) {
            Wheel(label: "Bend", springs: true, color: Theme.cyan) { v in
                // -1...1 to a 14-bit pitch bend message
                let raw = Int((v + 1) * 8191.5).clamped(0, 16383)
                bridge.sendMIDIStatus(0xE0, data1: UInt8(raw & 0x7F), data2: UInt8(raw >> 7))
            }
            Wheel(label: "Mod", springs: false, color: Theme.magenta) { v in
                bridge.sendMIDIStatus(0xB0, data1: 1, data2: UInt8((v * 127).rounded().clamped(0, 127)))
            }
            VStack(spacing: 4) {
                PillToggle(model: store.g("latch"), label: "Latch", color: Theme.lime, minWidth: 70)
                HStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { layer in
                        BendSwitch(model: store.l(layer, "bend_on"), layer: layer)
                    }
                }
                HStack(spacing: 4) {
                    Button { shift(-1) } label: { octaveLabel("minus") }.buttonStyle(.plain).accessibilityLabel("Octave down")
                    Text("C\(octave)").font(Theme.mono(10)).foregroundColor(Theme.dim).frame(width: 22)
                    Button { shift(1) } label: { octaveLabel("plus") }.buttonStyle(.plain).accessibilityLabel("Octave up")
                }
            }
            GeometryReader { geo in
                let whiteCount = max(8, Int(geo.size.width / 44))
                let keyWidth = geo.size.width / CGFloat(whiteCount)
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(0..<whiteCount, id: \.self) { index in
                            let note = whiteNote(index)
                            KeyFace(black: false, note: note, active: activeNotes.contains(note),
                                    inScale: (mask >> UInt16(note % 12)) & 1 == 1, root: note % 12 == root, blocking: blocking)
                                .padding(.horizontal, 0.5)
                        }
                    }
                    ForEach(0..<whiteCount, id: \.self) { index in
                        if let semitone = Self.blackAfterWhite[index % 7], index < whiteCount - 1 {
                            let note = (octave + 1) * 12 + (index / 7) * 12 + semitone
                            KeyFace(black: true, note: note, active: activeNotes.contains(note),
                                    inScale: (mask >> UInt16(note % 12)) & 1 == 1, root: note % 12 == root, blocking: blocking)
                                .frame(width: keyWidth * 0.6, height: geo.size.height * 0.58)
                                .offset(x: keyWidth * (CGFloat(index) + 0.7), y: 0)
                        }
                    }
                }
                .contentShape(Rectangle())
                #if os(iOS)
                .overlay(MultiTouchSurface { points in play(points, size: geo.size, whiteCount: whiteCount) })
                #else
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in play([g.location], size: geo.size, whiteCount: whiteCount) }
                        .onEnded { _ in release() }
                )
                #endif
            }
        }
        .padding(8)
        .background(ZStack { LinearGradient(colors: [Theme.panelTop, Theme.panel], startPoint: .top, endPoint: .bottom); ThemeArtLayer() }.clipped().allowsHitTesting(false))   // decoration only: see RootView.topBar
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.edge.opacity(0.7), lineWidth: Theme.edgeWidth))
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
        .onDisappear { release() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keyboard")
    }

    private func octaveLabel(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            .frame(width: 30, height: 26)
            .background(LinearGradient(colors: [Theme.buttonTop, Theme.buttonBottom], startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func whiteNote(_ index: Int) -> Int {
        (octave + 1) * 12 + (index / 7) * 12 + Self.whiteSteps[index % 7]
    }

    private func noteAt(_ location: CGPoint, size: CGSize, whiteCount: Int) -> Int {
        let keyWidth = size.width / CGFloat(whiteCount)
        let x = max(0, min(size.width - 1, location.x))
        if location.y < size.height * 0.58 {
            let slot = Int((x - keyWidth * 0.7) / keyWidth)
            let within = x - keyWidth * (CGFloat(slot) + 0.7)
            if slot >= 0, slot < whiteCount - 1, within >= 0, within <= keyWidth * 0.6,
               let semitone = Self.blackAfterWhite[slot % 7] {
                return (octave + 1) * 12 + (slot / 7) * 12 + semitone
            }
        }
        return whiteNote(min(whiteCount - 1, Int(x / keyWidth)))
    }

    /// Every finger on the keys plays its own note; notes no longer touched are released.
    private func play(_ points: [CGPoint], size: CGSize, whiteCount: Int) {
        var now: [Int: Int] = [:]   // note -> velocity
        for p in points {
            let note = noteAt(p, size: size, whiteCount: whiteCount)
            now[note] = 50 + Int(70 * max(0, min(1, p.y / max(1, size.height))))
        }
        for old in activeNotes where now[old] == nil {
            bridge.sendMIDIStatus(0x80, data1: UInt8(clamping: old), data2: 0)
        }
        for (note, velocity) in now where !activeNotes.contains(note) {
            bridge.sendMIDIStatus(0x90, data1: UInt8(clamping: note), data2: UInt8(clamping: velocity))
        }
        activeNotes = Set(now.keys)
    }

    private func release() {
        for old in activeNotes { bridge.sendMIDIStatus(0x80, data1: UInt8(clamping: old), data2: 0) }
        activeNotes = []
    }

    private func shift(_ direction: Int) {
        release()
        octave = max(0, min(6, octave + direction))
    }
}

/// One key. In-scale keys carry a coloured strip, the root a brighter one; out-of-scale keys are shaded,
/// and hatched dark when Scale Lock is set to Block because they will not play.
private struct KeyFace: View {
    let black: Bool
    let note: Int
    let active: Bool
    let inScale: Bool
    let root: Bool
    let blocking: Bool

    var body: some View {
        let base: Color = black ? Theme.keyBlack : Theme.keyWhite
        let shaded: Color = black ? Theme.keyBlackOut : Theme.keyWhiteOut
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 3)
                .fill(active ? Theme.cyan : (inScale ? base : shaded))
            if !inScale && blocking {
                Canvas { context, size in
                    var p = Path()
                    var x: CGFloat = -size.height
                    while x < size.width { p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0)); x += 6 }
                    context.stroke(p, with: .color(Color.black.opacity(black ? 0.6 : 0.25)), lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            if inScale {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(root ? Theme.magenta : Theme.cyan.opacity(black ? 0.9 : 0.75))
                    .frame(height: root ? 6 : 4)
                    .padding(.horizontal, 3)
                    .padding(.bottom, 4)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(black ? Theme.track : Theme.edge.opacity(0.6), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// Small LED switch that lets one layer follow the pitch wheel.
private struct BendSwitch: View {
    @ObservedObject var model: ParamModel
    let layer: Int

    var body: some View {
        Button { model.isOn.toggle() } label: {
            VStack(spacing: 2) {
                Circle().fill(model.isOn ? Theme.layer(layer) : Theme.ledOff).frame(width: 6, height: 6)
                    .shadow(color: model.isOn ? Theme.layer(layer).opacity(0.9) : .clear, radius: 3)
                Text("L\(layer + 1)").font(Theme.mono(9, weight: .semibold)).foregroundColor(Theme.silk)
            }
            .frame(width: 17, height: 28)
            .background(RoundedRectangle(cornerRadius: 3).fill(Theme.well))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Layer \(layer + 1) follows pitch bend")
        .accessibilityValue(model.isOn ? "On" : "Off")
    }
}

/// Vertical wheel. The bend wheel springs back to the centre when released.
private struct Wheel: View {
    let label: String
    let springs: Bool
    let color: Color
    let send: (Float) -> Void

    @State private var value: Float = 0          // bend: -1...1, mod: 0...1
    @State private var start: Float?

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { geo in
                let h = geo.size.height
                let pos = springs ? CGFloat((1 - value) / 2) : CGFloat(1 - value)
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 4).fill(Theme.well)
                    // ribbed wheel surface
                    Canvas { context, size in
                        let offset = (CGFloat(value) * 40).truncatingRemainder(dividingBy: 6)
                        var y = offset
                        while y < size.height {
                            var p = Path(); p.move(to: CGPoint(x: 3, y: y)); p.addLine(to: CGPoint(x: size.width - 3, y: y))
                            context.stroke(p, with: .color(Theme.highlight.opacity(0.07)), lineWidth: 1)
                            y += 6
                        }
                    }
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(height: 8)
                        .shadow(color: color.opacity(0.8), radius: 4)
                        .padding(.horizontal, 3)
                        .offset(y: max(0, min(h - 8, pos * (h - 8))))
                }
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.edge, lineWidth: 1))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            if start == nil { start = value }
                            let range: Float = springs ? 2 : 1
                            let v = (start ?? 0) - Float(g.translation.height / max(1, h)) * range
                            value = springs ? max(-1, min(1, v)) : max(0, min(1, v))
                            send(value)
                        }
                        .onEnded { _ in
                            start = nil
                            if springs { withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { value = 0 }; send(0) }
                        }
                )
            }
            Text(label.uppercased()).font(Theme.label(8.5)).foregroundColor(Theme.silk)
        }
        .frame(width: 30)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(springs ? "Pitch bend wheel" : "Modulation wheel")
        .accessibilityValue(String(format: "%.0f percent", value * 100))
        .accessibilityAdjustableAction { direction in
            let step: Float = 0.1
            switch direction {
            case .increment: value = min(1, value + step)
            case .decrement: value = max(springs ? -1 : 0, value - step)
            @unknown default: break
            }
            send(value)
        }
    }
}

private extension Comparable {
    func clamped(_ lo: Self, _ hi: Self) -> Self { min(max(self, lo), hi) }
}

#if os(iOS)

/// Reports the positions of every finger on the keys (SwiftUI's DragGesture follows only one).
struct MultiTouchSurface: UIViewRepresentable {
    var onChange: ([CGPoint]) -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) { view.onChange = onChange }

    final class TouchView: UIView {
        var onChange: (([CGPoint]) -> Void)?
        private var live = Set<UITouch>()

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { live.formUnion(touches); report() }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { report() }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { live.subtract(touches); report() }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { live.subtract(touches); report() }

        private func report() { onChange?(live.map { $0.location(in: self) }) }
    }
}
#endif
