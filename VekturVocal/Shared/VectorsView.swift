// Vektur Vocal - Vekturs page: an X/Y pad that mixes the four layers, with a tempo-synced movement recorder
// Dream Music Temple
import SwiftUI

struct VectorsView: View {
    let store: ParamStore

    var body: some View {
        MasonryLayout(minColumnWidth: 320) {
            Panel(title: "Vector pad", accent: Theme.cyan, trailing: "Layer mix") {
                VectorPadPanel(store: store, on: store.g("vec_on"), x: store.g("vec_x"), y: store.g("vec_y"))
            }
            Panel(title: "Record movement", accent: Theme.magenta) {
                VectorRecorderPanel(store: store, length: store.g("vec_len"))
            }
            Panel(title: "Layers at the corners", accent: Theme.lime) {
                VectorCornerList(store: store)
            }
        }
    }
}

/// Equal-power weights for the four layers, the same formula the engine uses.
func vectorWeights(_ x: Float, _ y: Float) -> [Float] {
    let x = max(0, min(1, x)), y = max(0, min(1, y))
    return [((1 - x) * (1 - y)).squareRoot(), (x * (1 - y)).squareRoot(), ((1 - x) * y).squareRoot(), (x * y).squareRoot()]
}

private struct VectorPadPanel: View {
    let store: ParamStore
    @ObservedObject var on: ParamModel
    @ObservedObject var x: ParamModel
    @ObservedObject var y: ParamModel
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isPhoneWidth: Bool { sizeClass == .compact }
    #else
    private var isPhoneWidth: Bool { false }
    #endif

    var body: some View {
        HStack(spacing: 8) {
            PillToggle(model: on, label: on.isOn ? "Vekturs on" : "Vekturs off", color: Theme.cyan, minWidth: 130)
            Spacer()
            ActionButton(title: "Centre") { x.set(0.5); y.set(0.5) }
        }
        // On a phone the pad is kept smaller than the screen width: the pad takes every drag as movement, so it
        // must leave room at its sides for a finger to scroll the page down to the recorder.
        let maxSide: CGFloat = isPhoneWidth ? 280 : 460
        GeometryReader { geo in
            let side = min(geo.size.width, maxSide)
            VectorPad(store: store, x: x, y: y, enabled: on.isOn)
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: maxSide)
        .frame(maxWidth: .infinity)
        TimelineView(.periodic(from: .now, by: 1.0 / 20)) { _ in
            let bridge = store.audioUnit.bridge
            let w = on.isOn ? vectorWeights(bridge.vectorX, bridge.vectorY) : [1, 1, 1, 1]
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { l in
                    VStack(spacing: 3) {
                        MeterBar(value: CGFloat(w[l]), color: Theme.layer(l))
                        Text("L\(l + 1) \(Int((w[l] * w[l] * 100).rounded()))%").font(Theme.mono(9)).foregroundColor(Theme.dim)
                    }
                }
            }
        }
        Text("Drag across the pad to blend the four layers: each corner is one layer, the centre is an even mix. The mix keeps the overall loudness steady as you move. Layers that are switched off stay silent wherever the pad is.")
            .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }
}

/// The square pad. The ring is your finger; the lit dot is the position the engine is using
/// (it follows the recording while one plays).
private struct VectorPad: View {
    let store: ParamStore
    @ObservedObject var x: ParamModel
    @ObservedObject var y: ParamModel
    let enabled: Bool

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 26
            let w = max(1, geo.size.width - inset * 2), h = max(1, geo.size.height - inset * 2)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6).fill(Theme.well)
                // corner glows in each layer's colour
                ForEach(0..<4, id: \.self) { l in
                    let cx = inset + (l % 2 == 0 ? 0 : w), cy = inset + (l < 2 ? 0 : h)
                    Circle()
                        .fill(RadialGradient(colors: [Theme.layer(l).opacity(enabled ? 0.35 : 0.12), .clear], center: .center, startRadius: 0, endRadius: w * 0.45))
                        .frame(width: w * 0.9, height: w * 0.9)
                        .position(x: cx, y: cy)
                }
                Path { p in
                    for i in 1..<8 {
                        let gx = inset + w * CGFloat(i) / 8, gy = inset + h * CGFloat(i) / 8
                        p.move(to: CGPoint(x: gx, y: inset)); p.addLine(to: CGPoint(x: gx, y: inset + h))
                        p.move(to: CGPoint(x: inset, y: gy)); p.addLine(to: CGPoint(x: inset + w, y: gy))
                    }
                }
                .stroke(Theme.border.opacity(0.7), lineWidth: 1)
                Rectangle().stroke(Theme.track, lineWidth: 1).frame(width: w, height: h).offset(x: inset, y: inset)
                ForEach(0..<4, id: \.self) { l in
                    Text("L\(l + 1)")
                        .font(Theme.mono(12, weight: .bold))
                        .foregroundColor(Theme.layer(l))
                        .position(x: l % 2 == 0 ? 14 : geo.size.width - 14, y: l < 2 ? 12 : geo.size.height - 12)
                }
                // recorded path
                RecordedPath(store: store, inset: inset, w: w, h: h)
                // finger
                Circle().stroke(Theme.text.opacity(0.7), lineWidth: 1.5).frame(width: 30, height: 30)
                    .position(x: inset + CGFloat(x.value) * w, y: inset + CGFloat(y.value) * h)
                // engine position
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                    let bridge = store.audioUnit.bridge
                    Circle()
                        .fill(enabled ? Theme.cyan : Theme.dim)
                        .frame(width: 18, height: 18)
                        .shadow(color: enabled ? Theme.cyan.opacity(0.9) : .clear, radius: 8)
                        .position(x: inset + CGFloat(bridge.vectorX) * w, y: inset + CGFloat(bridge.vectorY) * h)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.edge, lineWidth: Theme.edgeWidth))
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    let mod = store.mod
                    if mod.learnMode != .off {
                        if g.translation == .zero { mod.touched("vec_x") }   // the pad learns X, then Y
                        return
                    }
                    x.set(Float((g.location.x - inset) / w))
                    y.set(Float((g.location.y - inset) / h))
                }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vector pad")
        .accessibilityValue(String(format: "X %.0f percent, Y %.0f percent", x.value * 100, y.value * 100))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: x.set(x.value + 0.05)
            case .decrement: x.set(x.value - 0.05)
            @unknown default: break
            }
        }
    }
}

/// Draws the recorded loop on the pad (refreshed a few times a second; the path only changes after a recording).
private struct RecordedPath: View {
    let store: ParamStore
    let inset: CGFloat, w: CGFloat, h: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            Canvas { context, _ in
                var length: Double = 0
                let xy = store.audioUnit.bridge.vectorPath(withLength: &length)
                guard xy.count >= 4 else { return }
                var p = Path()
                for i in stride(from: 0, to: xy.count - 1, by: 2) {
                    let pt = CGPoint(x: inset + CGFloat(xy[i].floatValue) * w, y: inset + CGFloat(xy[i + 1].floatValue) * h)
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                context.stroke(p, with: .color(Theme.magenta.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [5, 4]))
            }
            .allowsHitTesting(false)
        }
    }
}

private struct VectorRecorderPanel: View {
    let store: ParamStore
    @ObservedObject var length: ParamModel
    /// The recorder's state (0 idle, 1 armed, 2 recording, 3 playing), published only when it changes so the
    /// buttons below are not rebuilt while a finger is on them.
    @StateObject private var recorder: EnginePoll<Int>

    init(store: ParamStore, length: ParamModel) {
        self.store = store
        self.length = length
        let bridge = store.audioUnit.bridge
        _recorder = StateObject(wrappedValue: EnginePoll(every: 1.0 / 15) { bridge.vectorState })
    }

    private var bars: Int { [1, 4, 8, 16][max(0, min(3, Int(length.value.rounded())))] }

    var body: some View {
        let bridge = store.audioUnit.bridge
        let state = recorder.value
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    let label = ["1 bar", "4 bars", "8 bars", "16 bars"][i]
                    Button { length.set(Float(i)) } label: {
                        LEDButtonFace(label: label, on: Int(length.value.rounded()) == i, color: Theme.magenta, minWidth: 66, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Record length \(label)")
                }
            }
            HStack(spacing: 6) {
                Button {
                    // read the state at the moment of the tap, not when the button was drawn
                    let now = bridge.vectorState
                    if now == 1 || now == 2 { bridge.vectorStop() } else { bridge.vectorRecordBars(bars) }
                } label: {
                    HStack(spacing: 6) {
                        Circle().fill(state == 2 ? Theme.magenta : (state == 1 ? Theme.amber : Theme.magenta.opacity(0.5)))
                            .frame(width: 12, height: 12)
                            .shadow(color: state >= 1 && state <= 2 ? Theme.magenta : .clear, radius: 5)
                        Text(state == 1 ? "ARMED" : (state == 2 ? "RECORDING" : "RECORD")).font(.system(size: 12, weight: .bold))
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 5).fill(LinearGradient(colors: [Theme.buttonTop, Theme.buttonBottom], startPoint: .top, endPoint: .bottom)))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.magenta.opacity(0.7), lineWidth: Theme.edgeWidth))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state == 1 || state == 2 ? "Stop recording" : "Record \(bars) bars of vector movement")
                ActionButton(title: state == 3 ? "Stop" : "Play", color: Theme.cyan) {
                    if bridge.vectorState == 3 { bridge.vectorStop() } else { bridge.vectorPlay() }
                }
                ActionButton(title: "Clear", color: Theme.dim) { bridge.vectorClear() }
            }
            // Only the progress bar redraws continuously; it takes no touches.
            TimelineView(.periodic(from: .now, by: 1.0 / 15)) { _ in
                ProgressView(value: Double(max(0, min(1, bridge.vectorProgress))))
                    .tint(state == 2 ? Theme.magenta : Theme.cyan)
            }
            .allowsHitTesting(false)
            Text(statusText(state))
                .font(Theme.mono(11)).foregroundColor(Theme.text)
        }
        TempoControl(store: store, tempo: store.g("tempo"))
        Text("Press Record, then move the pad. Recording starts on the next bar when the host is playing, or straight away on its own, and stops after the chosen length. The movement then loops in time. Moving the pad during playback does not change the loop; press Stop to play the pad by hand again. The loop is saved with presets and host projects.")
            .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func statusText(_ state: Int) -> String {
        switch state {
        case 1: return "Waiting for the next bar…"
        case 2: return "Recording \(bars) \(bars == 1 ? "bar" : "bars")"
        case 3: return "Looping the recorded movement"
        default:
            var length: Double = 0
            _ = store.audioUnit.bridge.vectorPath(withLength: &length)
            return length > 0 ? "Stopped. \(Int(length / 4)) bar loop ready" : "Nothing recorded"
        }
    }
}

/// Tempo for the arpeggiator, vector recorder, delay sync and glitch. In a host the host's tempo is used.
struct TempoControl: View {
    let store: ParamStore
    @ObservedObject var tempo: ParamModel
    @StateObject private var hostActive: EnginePoll<Bool>

    init(store: ParamStore, tempo: ParamModel) {
        self.store = store
        self.tempo = tempo
        let bridge = store.audioUnit.bridge
        _hostActive = StateObject(wrappedValue: EnginePoll(every: 0.5) { bridge.hostTempoActive })
    }

    var body: some View {
        let bridge = store.audioUnit.bridge
        HStack(spacing: 10) {
            if hostActive.value {
                Image(systemName: "link").foregroundColor(Theme.lime)
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(String(format: "Synced to host: %.1f BPM", bridge.currentTempo))
                        .font(Theme.mono(12, weight: .semibold)).foregroundColor(Theme.lime)
                }
            } else {
                // The dial sits outside any timer so a drag is never interrupted.
                Knob(model: tempo, label: "Tempo", color: Theme.lime, size: 40, format: { String(format: "%.0f BPM", $0) })
                Text("No host: Vektur Vocal keeps its own time at this tempo.")
                    .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct VectorCornerList: View {
    let store: ParamStore
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<4, id: \.self) { l in
                CornerRow(layer: l, on: store.l(l, "on"), engine: store.l(l, "engine"), level: store.l(l, "level"))
            }
        }
        Text("Corners: L1 top left, L2 top right, L3 bottom left, L4 bottom right. Switch layers on and choose their engines on the Layers page.")
            .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }
}

private struct CornerRow: View {
    let layer: Int
    @ObservedObject var on: ParamModel
    @ObservedObject var engine: ParamModel
    @ObservedObject var level: ParamModel
    var body: some View {
        HStack(spacing: 8) {
            Text("L\(layer + 1)").font(Theme.mono(12, weight: .bold)).foregroundColor(Theme.layer(layer)).frame(width: 26)
            PillToggle(model: on, label: on.isOn ? "On" : "Off", color: Theme.layer(layer), minWidth: 64)
            Text(engine.display).font(Theme.mono(11)).foregroundColor(Theme.text)
            Spacer()
            Text("Level \(level.display)").font(Theme.mono(10)).foregroundColor(Theme.dim)
        }
    }
}
