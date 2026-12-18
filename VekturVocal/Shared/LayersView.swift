// Vektur Vocal - Layers page: four layers, each with its own engine, shaping, autotune and extra voices
// Dream Music Temple
import SwiftUI

struct LayersView: View {
    let store: ParamStore
    @Binding var selectedLayer: Int


    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MasonryLayout(minColumnWidth: 250) {
                ForEach(0..<4, id: \.self) { layer in
                    LayerCard(store: store, layer: layer, selected: selectedLayer == layer) { selectedLayer = layer }
                }
            }
            KeyZonesPanel(store: store)
            LayerDetail(store: store, layer: selectedLayer)
                .id(selectedLayer)
        }
    }
}

/// One row of the layer mixer. Tap to edit that layer below.
private struct LayerCard: View {
    let store: ParamStore
    let layer: Int
    let selected: Bool
    let select: () -> Void

    var body: some View {
        let color = Theme.layer(layer)
        HStack(spacing: 10) {
            Button(action: select) {
                Text("L\(layer + 1)")
                    .font(Theme.mono(13, weight: .semibold))
                    .foregroundColor(Theme.onAccent)
                    .frame(width: 40, height: 44)
                    .background(color)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit layer \(layer + 1)")
            VStack(spacing: 6) {
                ChoiceMenu(model: store.l(layer, "engine"), color: color)
                PillToggle(model: store.l(layer, "on"), label: "On", color: color, minWidth: 110)
            }
            Knob(model: store.l(layer, "level"), label: "Level", color: color)
        }
        .padding(10)
        // Tapping the card's empty space selects the layer. The tap belongs to the card's fill, behind the
        // controls: a tap gesture wrapped around the whole card can take touches meant for its button, switch and dial.
        .background(Theme.panel.contentShape(Rectangle()).onTapGesture(perform: select))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? color : Theme.border, lineWidth: selected ? 2 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct LayerDetail: View {
    let store: ParamStore
    let layer: Int


    var body: some View {
        let color = Theme.layer(layer)
        MasonryLayout(minColumnWidth: 320) {
            ShapingPanel(store: store, layer: layer, engine: store.l(layer, "engine"))
            VocoderPanel(store: store, layer: layer, engine: store.l(layer, "engine"))

            Panel(title: "Layer \(layer + 1) tone", accent: color) {
                FlowLayout(spacing: 6) {
                    Knob(model: store.l(layer, "low_cut"), label: "Low cut", color: color)
                    Knob(model: store.l(layer, "high_cut"), label: "High cut", color: color)
                    Knob(model: store.l(layer, "drive"), label: "Drive", color: color)
                    Knob(model: store.l(layer, "pan"), label: "Pan", color: color)
                    Knob(model: store.l(layer, "spread"), label: "Spread", color: color)
                }
            }

            Panel(title: "Envelope", accent: color) {
                FlowLayout(spacing: 6) {
                    Knob(model: store.l(layer, "attack"), label: "Attack", color: color)
                    Knob(model: store.l(layer, "decay"), label: "Decay", color: color)
                    Knob(model: store.l(layer, "sustain"), label: "Sustain", color: color)
                    Knob(model: store.l(layer, "release"), label: "Release", color: color)
                }
            }

            Panel(title: "Autotune", accent: color) {
                FlowLayout(spacing: 8) {
                    PillToggle(model: store.l(layer, "tune_on"), label: "Autotune", color: color, minWidth: 100)
                    Knob(model: store.l(layer, "tune_speed"), label: "Speed", color: color)
                    Knob(model: store.l(layer, "human"), label: "Humanise", color: color)
                    ChoiceMenu(model: store.g("key"), color: color, title: "Key").frame(width: 84)
                    ChoiceMenu(model: store.g("scale"), color: color, title: "Scale").frame(width: 170)
                }
                Text("Key and scale are shared by all layers. Speed 0 ms gives the hard stepped effect. With autotune on, the extra voices also snap to the scale.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Panel(title: "Pitch", accent: color) {
                FlowLayout(spacing: 6) {
                    Knob(model: store.l(layer, "octave"), label: "Octave", color: color)
                    Knob(model: store.l(layer, "semi"), label: "Semitone", color: color)
                    Knob(model: store.l(layer, "fine"), label: "Fine", color: color)
                    PillToggle(model: store.l(layer, "bend_on"), label: "Pitch bend", color: color, minWidth: 110)
                }
            }

            Panel(title: "Extra voices", accent: color) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(0..<4, id: \.self) { voice in
                        HarmonyRow(store: store, layer: layer, voice: voice)
                    }
                }
            }
        }
    }
}

/// Shaping controls. Shape A and Shape B change meaning with the engine, so their labels follow it.
private struct ShapingPanel: View {
    let store: ParamStore
    let layer: Int
    @ObservedObject var engine: ParamModel

    private var shapeLabels: (String, String) {
        switch Int(engine.value.rounded()) {
        case 1: return ("Tongue", "Lip round")
        case 2: return ("Skirt", "Grain decay")
        case 3: return ("Bands", "Carrier")
        default: return ("Resonance", "Presence")
        }
    }

    var body: some View {
        let color = Theme.layer(layer)
        Panel(title: "Layer \(layer + 1) shaping", accent: color, trailing: engine.display) {
            FlowLayout(spacing: 6) {
                Knob(model: store.l(layer, "formant_shift"), label: "Formant", color: color)
                Knob(model: store.l(layer, "throat"), label: "Throat", color: color)
                Knob(model: store.l(layer, "breath"), label: "Breath", color: color)
                Knob(model: store.l(layer, "tense"), label: "Tense", color: color)
                Knob(model: store.l(layer, "shape_a"), label: shapeLabels.0, color: color)
                Knob(model: store.l(layer, "shape_b"), label: shapeLabels.1, color: color)
                Knob(model: store.l(layer, "nasal"), label: "Nasal", color: color)
            }
        }
    }
}

/// The pro vocoder controls, shown when the layer's engine is Vocoder.
private struct VocoderPanel: View {
    let store: ParamStore
    let layer: Int
    @ObservedObject var engine: ParamModel

    var body: some View {
        let color = Theme.layer(layer)
        if Int(engine.value.rounded()) == 3 {
            Panel(title: "Layer \(layer + 1) vocoder", accent: color, trailing: "PRO") {
                FlowLayout(spacing: 8) {
                    ChoiceMenu(model: store.l(layer, "voc_source"), color: color, title: "Voice from").frame(width: 170)
                    ChoiceMenu(model: store.l(layer, "voc_bands"), color: color, title: "Bands").frame(width: 110)
                    ChoiceMenu(model: store.l(layer, "voc_carrier"), color: color, title: "Carrier").frame(width: 130)
                    PillToggle(model: store.l(layer, "voc_freeze"), label: "Freeze", color: color, minWidth: 90)
                }
                FlowLayout(spacing: 6) {
                    Knob(model: store.l(layer, "voc_attack"), label: "Attack", color: color)
                    Knob(model: store.l(layer, "voc_release"), label: "Release", color: color)
                    Knob(model: store.l(layer, "voc_width"), label: "Band width", color: color)
                    Knob(model: store.l(layer, "voc_shift"), label: "Formant", color: color)
                    Knob(model: store.l(layer, "voc_sib"), label: "Sibilance", color: color)
                    Knob(model: store.l(layer, "voc_emph"), label: "Emphasis", color: color)
                }
                Text("Bands: how finely the voice is split (Shape A sets it when this is on Shape A). Carrier: the sound the voice is printed on: Shape B blends saw, pulse and noise; Supersaw is seven detuned saws for huge chords; Noise whispers. Attack and Release: how fast the bands follow the voice. Band width: narrow bands ring, wide bands blend. Formant moves the voice up or down without changing the notes. Sibilance adds back S and T sounds. Emphasis lifts the upper bands. Freeze holds the spectrum. Audio input uses the sound coming into Vektur Vocal FX, or Live input in the app.")
                    .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Key zones: each layer can be limited to a range of keys, to split the keyboard. Saved with the preset.
struct KeyZonesPanel: View {
    let store: ParamStore
    @ObservedObject private var on: ParamModel
    init(store: ParamStore) { self.store = store; _on = ObservedObject(wrappedValue: store.g("zones_on")) }

    private func split(_ ranges: [(Float, Float)], enable: [Int] = []) {
        for (l, r) in ranges.enumerated() { store.l(l, "zone_lo").set(r.0); store.l(l, "zone_hi").set(r.1) }
        for l in enable { store.l(l, "on").set(1) }
        on.set(1)
    }

    var body: some View {
        Panel(title: "Key zones", accent: Theme.lime, trailing: "KEYBOARD SPLITS") {
            FlowLayout(spacing: 8) {
                PillToggle(model: on, label: "Key zones", color: Theme.lime, minWidth: 110)
                ActionButton(title: "Full range") { split([(0, 127), (0, 127), (0, 127), (0, 127)]) }
                ActionButton(title: "Split at C4") { split([(0, 59), (60, 127), (0, 127), (0, 127)], enable: [1]) }
                ActionButton(title: "Four zones") { split([(0, 47), (48, 59), (60, 71), (72, 127)], enable: [0, 1, 2, 3]) }
            }
            VStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { l in ZoneBar(lo: store.l(l, "zone_lo"), hi: store.l(l, "zone_hi"), layerOn: store.l(l, "on"), layer: l) }
            }
            FlowLayout(spacing: 10) {
                ForEach(0..<4, id: \.self) { l in
                    HStack(spacing: 4) {
                        Text("L\(l + 1)").font(Theme.mono(11, weight: .bold)).foregroundColor(Theme.layer(l))
                        Knob(model: store.l(l, "zone_lo"), label: "Lowest", color: Theme.layer(l), size: 40)
                        Knob(model: store.l(l, "zone_hi"), label: "Highest", color: Theme.layer(l), size: 40)
                    }
                }
            }
            Text("With Key zones on, each layer plays only the keys inside its range: a bass voice on the left hand and a choir on the right, or overlapping layers. Drag the ends of a bar, or its middle to move it. Zones are saved with the preset.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One layer's key range drawn over a piano's 88 keys; drag an end or the middle.
private struct ZoneBar: View {
    @ObservedObject var lo: ParamModel
    @ObservedObject var hi: ParamModel
    @ObservedObject var layerOn: ParamModel
    let layer: Int
    @State private var mode = 0   // 1 low end, 2 high end, 3 move
    @State private var start: (Float, Float, Int) = (0, 0, 0)
    private let low = 21, high = 108

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x = { (n: Float) in CGFloat((min(Float(high), max(Float(low), n)) - Float(low)) / Float(high - low)) * w }
            let note = { (px: CGFloat) in Int((Float(low) + Float(high - low) * Float(max(0, min(1, px / max(1, w))))).rounded()) }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.well)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.layer(layer).opacity(layerOn.isOn ? 0.55 : 0.2))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.layer(layer), lineWidth: 1))
                    .frame(width: max(2, x(hi.value) - x(lo.value)))
                    .offset(x: x(lo.value))
                    .padding(.vertical, 2)
                Text("L\(layer + 1)").font(Theme.mono(10, weight: .bold)).foregroundColor(Theme.onAccent).offset(x: x(lo.value) + 4)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let n = note(g.location.x)
                if mode == 0 {
                    let n0 = note(g.startLocation.x), a = Int(lo.value), b = Int(hi.value)
                    mode = abs(n0 - a) <= 2 ? 1 : abs(n0 - b) <= 2 ? 2 : (n0 > a && n0 < b ? 3 : (n0 < a ? 1 : 2))
                    start = (lo.value, hi.value, n0)
                }
                switch mode {
                case 1: lo.set(min(Float(n), hi.value))
                case 2: hi.set(max(Float(n), lo.value))
                default:
                    let d = max(-start.0, min(127 - start.1, Float(n - start.2)))
                    lo.set(start.0 + d); hi.set(start.1 + d)
                }
            }.onEnded { _ in mode = 0 })
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel("Layer \(layer + 1) key zone, \(lo.display) to \(hi.display)")
    }
}

/// One extra voice: on/off, quick octave and fifth buttons, interval in semitones, fine tune and level.
private struct HarmonyRow: View {
    let store: ParamStore
    let layer: Int
    let voice: Int

    var body: some View {
        let color = Theme.layer(layer)
        let prefix = "h\(voice + 1)_"
        let name = voice < 2 ? "Up \(voice + 1)" : "Down \(voice - 1)"
        let interval = store.l(layer, prefix + "semi")
        FlowLayout(spacing: 6) {
            PillToggle(model: store.l(layer, prefix + "on"), label: name, color: color, minWidth: 78)
            VStack(spacing: 4) {
                ActionButton(title: "Oct") { interval.set(interval.value == 12 ? 24 : 12) }
                ActionButton(title: "5th") { interval.set(interval.value == 7 ? 19 : 7) }
            }
            Knob(model: interval, label: voice < 2 ? "Up" : "Down", color: color, size: 40)
            Knob(model: store.l(layer, prefix + "fine"), label: "Fine", color: color, size: 40)
            Knob(model: store.l(layer, prefix + "level"), label: "Level", color: color, size: 40)
        }
    }
}
