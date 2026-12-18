// Vektur Vocal - MOD page: six LFOs with a hand-drawn shape editor, and the wire list
// Dream Music Temple
import SwiftUI

struct ModView: View {
    let store: ParamStore
    @ObservedObject var mod: ModulationStore

    var body: some View {
        VStack(spacing: 8) {
            MasonryLayout(minColumnWidth: 320) {
                ForEach(0..<6, id: \.self) { l in
                    LfoPanel(store: store, mod: mod, lfo: l, shape: store.g("lfo\(l + 1)_shape"), sync: store.g("lfo\(l + 1)_sync"))
                }
            }
            WireListPanel(store: store, mod: mod)
        }
    }
}

/// Tick box bound to an on/off parameter.
struct CheckBox: View {
    @ObservedObject var model: ParamModel
    let label: String
    var color: Color = Theme.cyan

    var body: some View {
        Button { model.isOn.toggle() } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 3).stroke(model.isOn ? color : Theme.dim, lineWidth: 1.5)
                    if model.isOn {
                        RoundedRectangle(cornerRadius: 3).fill(color)
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.onAccent)
                    }
                }
                .frame(width: 18, height: 18)
                Text(label.uppercased()).font(Theme.label(11)).tracking(0.6).foregroundColor(Theme.silk)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(model.isOn ? .isSelected : [])
    }
}

private let lfoDefaultHz = ["0.25", "0.5", "2", "6", "1", "3"]

struct LfoPanel: View {
    let store: ParamStore
    @ObservedObject var mod: ModulationStore
    let lfo: Int
    @ObservedObject var shape: ParamModel
    @ObservedObject var sync: ParamModel

    private var color: Color { Theme.layer(lfo % 4) }
    private func id(_ p: String) -> String { "lfo\(lfo + 1)_\(p)" }

    var body: some View {
        let custom = Int(shape.value.rounded()) == 8
        Panel(title: "LFO \(lfo + 1)", accent: color, trailing: "\(lfoDefaultHz[lfo]) Hz default") {
            FlowLayout(spacing: 8) {
                ChoiceMenu(model: shape, color: color, title: "Shape").frame(width: 150)
                PillToggle(model: sync, label: "Tempo sync", color: color, minWidth: 116)
                if sync.isOn { ChoiceMenu(model: store.g(id("sync_rate")), color: color, title: "Sync rate").frame(width: 100) }
            }
            FlowLayout(spacing: 8) {
                if !sync.isOn { Knob(model: store.g(id("rate")), label: "Rate", color: color) }
                Knob(model: store.g(id("phase")), label: "Phase", color: color)
                CheckBox(model: store.g(id("hold")), label: "Hold", color: color)
                CheckBox(model: store.g(id("retrig")), label: "Retrig", color: color)
            }
            LfoScope(store: store, mod: mod, lfo: lfo, shape: Int(shape.value.rounded()), color: color)
                .frame(height: custom ? 170 : 110)
            if custom {
                HStack(alignment: .top, spacing: 8) {
                    ActionButton(title: "Reset shape") { mod.setNodes(lfo, LfoNode.defaultShape) }
                    Text("Tap to add a point. Drag points to move them; drag the small diamonds to bend the curve. Double tap a point to remove it.")
                        .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Draws an LFO's shape with its live output, and edits the Custom shape.
struct LfoScope: View {
    let store: ParamStore
    @ObservedObject var mod: ModulationStore
    let lfo: Int
    let shape: Int
    let color: Color

    @State private var drag: (kind: Int, index: Int)?   // kind 0 node, 1 curve handle
    @State private var lastTap = Date.distantPast
    @State private var lastTapNode = -1

    private var nodes: [LfoNode] { lfo < mod.lfoNodes.count ? mod.lfoNodes[lfo] : LfoNode.defaultShape }

    private func value(_ ph: Float) -> Float {
        switch shape {
        case 0: return sin(2 * .pi * ph)
        case 1: return ph < 0.25 ? 4 * ph : (ph < 0.75 ? 2 - 4 * ph : 4 * ph - 4)
        case 2: return 2 * ph - 1
        case 3: return 1 - 2 * ph
        case 4: return ph < 0.5 ? 1 : -1
        case 5: return ph < 0.25 ? 1 : -1
        case 6: return 0.8 * sin(2 * .pi * ph * 1.3) * cos(2 * .pi * ph * 0.7)          // picture of smooth noise
        case 7: return [0.6, -0.3, 0.9, -0.8, 0.1, -0.5, 0.7, -0.1][min(7, Int(ph * 8))] // picture of sample & hold
        default: return LfoNode.value(nodes, at: ph)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let pad: CGFloat = 10
            let w = geo.size.width - 2 * pad, h = geo.size.height
            let X = { (x: Float) in pad + CGFloat(x) * w }
            let Y = { (y: Float) in h / 2 - CGFloat(y) * (h / 2 - pad) }
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Theme.well)
                Canvas { context, _ in
                    var axis = Path(); axis.move(to: CGPoint(x: pad, y: h / 2)); axis.addLine(to: CGPoint(x: pad + w, y: h / 2))
                    context.stroke(axis, with: .color(Theme.border), lineWidth: 1)
                    var curve = Path()
                    for i in 0...200 {
                        let ph = Float(i) / 200
                        let pt = CGPoint(x: X(ph), y: Y(value(ph)))
                        if i == 0 { curve.move(to: pt) } else { curve.addLine(to: pt) }
                    }
                    context.stroke(curve, with: .color(color), lineWidth: 2)
                    if shape == 8 {
                        let ns = nodes
                        for k in 0..<(ns.count - 1) {
                            let mx = (ns[k].x + ns[k + 1].x) / 2
                            var guide = Path()
                            guide.move(to: CGPoint(x: X(ns[k].x), y: Y(ns[k].y)))
                            guide.addLine(to: CGPoint(x: X(mx), y: Y(ns[k].c)))
                            guide.addLine(to: CGPoint(x: X(ns[k + 1].x), y: Y(ns[k + 1].y)))
                            context.stroke(guide, with: .color(Theme.dim), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            let c = CGPoint(x: X(mx), y: Y(ns[k].c))
                            var diamond = Path()
                            diamond.move(to: CGPoint(x: c.x, y: c.y - 5)); diamond.addLine(to: CGPoint(x: c.x + 5, y: c.y))
                            diamond.addLine(to: CGPoint(x: c.x, y: c.y + 5)); diamond.addLine(to: CGPoint(x: c.x - 5, y: c.y)); diamond.closeSubpath()
                            context.fill(diamond, with: .color(Theme.well)); context.stroke(diamond, with: .color(color), lineWidth: 1)
                        }
                        for n in ns {
                            let r = CGRect(x: X(n.x) - 6, y: Y(n.y) - 6, width: 12, height: 12)
                            context.fill(Path(ellipseIn: r), with: .color(color))
                            context.stroke(Path(ellipseIn: r), with: .color(Theme.text), lineWidth: 1)
                        }
                    }
                }
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                    Circle().fill(color).frame(width: 9, height: 9)
                        .position(x: X(1), y: Y(store.audioUnit.bridge.lfoValue(lfo)))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in edit(g, X: X, Y: Y, w: w, h: h, pad: pad) }
                .onEnded { _ in drag = nil }, including: shape == 8 ? .all : .subviews)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("LFO \(lfo + 1) shape")
    }

    private func edit(_ g: DragGesture.Value, X: @escaping (Float) -> CGFloat, Y: @escaping (Float) -> CGFloat, w: CGFloat, h: CGFloat, pad: CGFloat) {
        let x = Float((g.location.x - pad) / w)
        let y = Float((h / 2 - g.location.y) / (h / 2 - pad))
        var ns = nodes
        if let d = drag {
            if d.kind == 0 {
                let i = d.index
                if i > 0 && i < ns.count - 1 { ns[i].x = max(ns[i - 1].x + 0.005, min(ns[i + 1].x - 0.005, x)) }
                ns[i].y = max(-1, min(1, y))
            } else {
                ns[d.index].c = max(-1.5, min(1.5, y))
            }
            mod.setNodes(lfo, ns)
            return
        }
        // first touch: a point, a curve handle, or empty space (adds a point)
        let near = { (px: Float, py: Float) in hypot(X(px) - g.location.x, Y(py) - g.location.y) < 16 }
        if let hit = ns.firstIndex(where: { near($0.x, $0.y) }) {
            let now = Date()
            if hit == lastTapNode, now.timeIntervalSince(lastTap) < 0.35, hit > 0, hit < ns.count - 1 {
                ns.remove(at: hit); mod.setNodes(lfo, ns); lastTapNode = -1
                drag = (2, 0)   // swallow the rest of this touch
                return
            }
            lastTapNode = hit; lastTap = now
            drag = (0, hit)
        } else if let ci = ns.indices.dropLast().first(where: { near((ns[$0].x + ns[$0 + 1].x) / 2, ns[$0].c) }) {
            drag = (1, ci)
        } else if ns.count < 32, x > 0, x < 1 {
            var k = ns.firstIndex(where: { $0.x > x }) ?? ns.count - 1
            if k < 1 { k = ns.count - 1 }
            let yy = max(-1, min(1, y))
            ns.insert(LfoNode(x: x, y: yy, c: (yy + ns[k].y) / 2), at: k)
            ns[k - 1].c = (ns[k - 1].y + yy) / 2
            mod.setNodes(lfo, ns)
            drag = (0, k)
        }
    }
}

struct WireListPanel: View {
    let store: ParamStore
    @ObservedObject var mod: ModulationStore
    @State private var newSource: ModSource = .lfo1
    @State private var newDestination = "l1_vowel_x"
    @State private var confirmClear = false

    private var destinations: [VVParamInfo] {
        VVEngineBridge.parameterInfo().filter { VVEngineBridge.isModulatable($0.address) }
    }

    var body: some View {
        Panel(title: "Wire list", accent: Theme.amber, trailing: "Source → destination") {
            if mod.wires.isEmpty {
                Text("No modulation yet. Press and hold any dial (on any page) to choose sources for it, or add one here.")
                    .font(.system(size: 12)).foregroundColor(Theme.dim)
            }
            ForEach(mod.wires) { wire in
                WireRow(mod: mod, wire: wire, destinationName: store.models(wire.destination)?.info.name ?? wire.destination)
            }
            FlowLayout(spacing: 8) {
                Menu {
                    ForEach(ModSource.allCases) { s in Button(s.name) { newSource = s } }
                } label: { menuLabel("Source", newSource.name) }
                Menu {
                    ForEach(destinations, id: \.identifier) { info in Button(info.name) { newDestination = info.identifier } }
                } label: { menuLabel("Destination", store.models(newDestination)?.info.name ?? newDestination) }
                ActionButton(title: "Add wire", color: Theme.lime) {
                    if !mod.has(newSource, to: newDestination) { mod.toggle(newSource, to: newDestination) }
                }
                ActionButton(title: "Remove all", color: Theme.magenta) { if !mod.wires.isEmpty { confirmClear = true } }
            }
            Text("Amount is a share of the destination control's full range, from −100% to +100%. Several wires on one control add together. LFOs swing both ways; the mod wheel, aftertouch, velocity and the vector axes push one way only.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
        .confirmationDialog("Remove every modulation wire?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Remove all", role: .destructive) { mod.removeAll() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func menuLabel(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.uppercased()).font(Theme.label(8)).foregroundColor(Theme.dim)
            Text(value).font(Theme.mono(12, weight: .semibold)).foregroundColor(Theme.cyan).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 140, minHeight: 44, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
    }
}

private struct WireRow: View {
    @ObservedObject var mod: ModulationStore
    let wire: ModWire
    let destinationName: String

    var body: some View {
        let color = wire.source.rawValue < 6 ? Theme.layer(wire.source.rawValue % 4) : Theme.silk
        HStack(spacing: 8) {
            Menu {
                ForEach(ModSource.allCases) { s in Button(s.name) { mod.setSource(wire.id, s) } }
            } label: {
                Text(wire.source.name).font(Theme.mono(12, weight: .semibold)).foregroundColor(color)
                    .frame(minWidth: 96, minHeight: 40, alignment: .leading)
            }
            .accessibilityLabel("Source, \(wire.source.name)")
            Image(systemName: "arrow.right").font(.system(size: 11)).foregroundColor(Theme.dim)
            Text(destinationName).font(.system(size: 13, weight: .semibold)).lineLimit(1).frame(minWidth: 90, alignment: .leading)
            Slider(value: Binding(get: { Double(wire.amount) }, set: { mod.setAmount(wire.id, Float($0)) }), in: -1...1)
                .tint(color)
                .frame(minWidth: 100)
                .accessibilityLabel("Amount")
                .accessibilityValue(String(format: "%.0f percent", wire.amount * 100))
            Text(String(format: "%+.0f%%", wire.amount * 100)).font(Theme.mono(10)).foregroundColor(Theme.dim).frame(width: 44, alignment: .trailing)
            Button { mod.remove(wire.id) } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundColor(Theme.magenta).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(wire.source.name) from \(destinationName)")
        }
        .padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.well))
        .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
    }
}

/// The long-hold menu: a tree of sources. Tapping a source adds it to the control or removes it.
struct ModSourceMenu: View {
    @ObservedObject var mod: ModulationStore
    let identifier: String
    let title: String
    var openWireList: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(ModSource.tree, id: \.title) { branch in
                    let count = branch.sources.filter { mod.has($0, to: identifier) }.count
                    DisclosureGroup {
                        ForEach(branch.sources) { source in sourceRow(source) }
                    } label: {
                        HStack {
                            Text(branch.title).font(.system(size: 15, weight: .semibold))
                            if count > 0 { Text("\(count)").font(Theme.mono(12, weight: .bold)).foregroundColor(Theme.lime) }
                        }
                    }
                }
            }
            .navigationTitle("Modulate \(title)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Wire list") { dismiss(); openWireList() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 460)
        #endif
    }

    private func sourceRow(_ source: ModSource) -> some View {
        let wire = mod.wires.first { $0.source == source && $0.destination == identifier }
        return VStack(alignment: .leading, spacing: 4) {
            Button { mod.toggle(source, to: identifier) } label: {
                HStack {
                    Image(systemName: wire == nil ? "square" : "checkmark.square.fill")
                        .foregroundColor(wire == nil ? Theme.dim : Theme.cyan)
                    Text(source.name)
                    Spacer()
                    if let wire { Text(String(format: "%+.0f%%", wire.amount * 100)).font(Theme.mono(12)).foregroundColor(Theme.dim) }
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(wire == nil ? [] : .isSelected)
            if let wire {
                Slider(value: Binding(get: { Double(wire.amount) }, set: { mod.setAmount(wire.id, Float($0)) }), in: -1...1)
                    .accessibilityLabel("Amount from \(source.name)")
            }
        }
    }
}

/// Banner shown while MIDI Learn or Unlearn is on.
struct LearnBanner: View {
    @ObservedObject var mod: ModulationStore
    var body: some View {
        if mod.learnMode != .off {
            HStack(spacing: 12) {
                Image(systemName: mod.learnMode == .learn ? "dot.radiowaves.left.and.right" : "minus.circle")
                    .foregroundColor(mod.learnMode == .learn ? Theme.lime : Theme.magenta)
                Text(mod.learnMessage).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                ActionButton(title: "Done", color: Theme.lime, filled: true) { mod.stopLearn() }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bar))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(mod.learnMode == .learn ? Theme.lime : Theme.magenta, lineWidth: 1.5))
            .padding(.horizontal, 12)
            .accessibilityElement(children: .combine)
        }
    }
}

/// On every knob: the modulation ring and the learned controller, kept up to date with the modulation store.
struct KnobModOverlay: View {
    @ObservedObject var mod: ModulationStore
    @ObservedObject var model: ParamModel
    let size: CGFloat

    var body: some View {
        let wires = mod.wires(to: model.info.identifier)
        let cc = mod.mapping(for: model.info.identifier)
        let learning = mod.learnMode != .off
        ZStack {
            if !wires.isEmpty {
                let n = Double(max(0, min(1, model.normalized)))
                let total = Double(wires.reduce(0) { $0 + abs($1.amount) })
                let lo = max(0, n - total), hi = min(1, n + total)
                Circle()
                    .trim(from: CGFloat(lo * 0.75), to: CGFloat(hi * 0.75))
                    .stroke(wires[0].source.rawValue < 6 ? Theme.layer(wires[0].source.rawValue % 4) : Theme.silk,
                            style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .frame(width: size + 24, height: size + 24)
            }
            if learning {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(mod.learnTarget == model.info.identifier ? Theme.lime : (mod.learnMode == .learn ? Theme.lime : Theme.magenta).opacity(0.6),
                            style: StrokeStyle(lineWidth: mod.learnTarget == model.info.identifier ? 2 : 1, dash: [4, 3]))
                    .frame(width: size + 18, height: size + 18)
            }
        }
        .frame(width: size + 18, height: size + 18)
        .overlay(alignment: .topTrailing) {
            if let cc {
                Text("CC\(cc)").font(Theme.mono(8, weight: .bold))
                    .foregroundColor(learning ? Theme.onAccent : Theme.lime)
                    .padding(.horizontal, learning ? 3 : 0)
                    .background(learning ? Theme.lime : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
