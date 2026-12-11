// Vektur Vocal - Voice page: vowel pad, performance controls, vowel sequence and face control
// Dream Music Temple
import SwiftUI

struct VoiceView: View {
    let store: ParamStore
    @ObservedObject var face: FaceInput
    @Binding var selectedLayer: Int

    @State private var sequenceText = ""

    var body: some View {
        let color = Theme.layer(selectedLayer)
        VStack(spacing: 8) {
        MasonryLayout(minColumnWidth: 320) {
            Panel(title: "Vowel pad", accent: color, trailing: "Layer \(selectedLayer + 1)") {
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { layer in
                        Button { selectedLayer = layer } label: {
                            Text("L\(layer + 1)")
                                .font(Theme.mono(12, weight: .semibold))
                                .foregroundColor(selectedLayer == layer ? Theme.onAccent : Theme.layer(layer))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(selectedLayer == layer ? Theme.layer(layer) : Theme.control)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Vowel pad for layer \(layer + 1)")
                    }
                }
                VowelPad(x: store.l(selectedLayer, "vowel_x"), y: store.l(selectedLayer, "vowel_y"), color: color)
                    .frame(height: 250)
                    .id(selectedLayer)
                PillToggle(model: store.l(selectedLayer, "face"), label: "Follow face", color: color, minWidth: 130)
                    .id("face-\(selectedLayer)")
            }

            Panel(title: "Performance") {
                FlowLayout(spacing: 6) {
                    Knob(model: store.g("glide"), label: "Glide")
                    Knob(model: store.g("vib_rate"), label: "Vib rate")
                    Knob(model: store.g("vib_depth"), label: "Vib depth")
                    Knob(model: store.g("vib_delay"), label: "Vib delay")
                    Knob(model: store.g("bend_range"), label: "Bend")
                    PillToggle(model: store.g("mono"), label: "Mono legato", minWidth: 120)
                }
                Text("Mod wheel adds vibrato. Pressure and MPE slide brighten the voice. Pitch bend is per channel, so MPE controllers bend each note on its own.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Panel(title: "Key and scale", accent: Theme.lime) {
                FlowLayout(spacing: 8) {
                    ChoiceMenu(model: store.g("key"), color: Theme.lime, title: "Key").frame(width: 84)
                    ChoiceMenu(model: store.g("scale"), color: Theme.lime, title: "Scale").frame(width: 230)
                    ChoiceMenu(model: store.g("scale_lock"), color: Theme.lime, title: "Scale lock").frame(width: 120)
                }
                ScaleStrip(store: store, key: store.g("key"), scale: store.g("scale"))
                Text("The keyboard marks the notes of the scale, with the key note in pink. Scale lock Block stops keys outside the scale from playing; Snap moves them to the nearest scale note. Autotune and the extra voices use the same key and scale.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Panel(title: "Vowel sequence") {
                PillToggle(model: store.g("vowel_seq_on"), label: "Sequence on", minWidth: 130)
                TextField("A E I O U", text: $sequenceText)
                    .font(Theme.mono(16, weight: .semibold))
                    .textFieldStyle(.plain)
                    .padding(10)
                    .frame(minHeight: 44)
                    .background(Theme.well)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.track, lineWidth: 1))
                    .autocorrectionDisabled(true)
                    .onChange(of: sequenceText) { newValue in
                        store.audioUnit.vowelSequence = newValue
                    }
                Text("Type vowels (A E I O U). Each new note sings the next one, up to 32 steps. The sequence restarts after two seconds of silence and is saved with the preset.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .onAppear { sequenceText = store.audioUnit.vowelSequence }

            FacePanel(face: face)
        }
            // full width: the pattern grid and knobs need the room
            Panel(title: "Arpeggiator", accent: Theme.amber, trailing: "Tempo synced") {
                ArpeggiatorPanel(store: store, on: store.g("arp_on"), steps: store.g("arp_steps"))
            }
        }
    }
}

private struct FacePanel: View {
    @ObservedObject var face: FaceInput

    var body: some View {
        Panel(title: "Face control", accent: Theme.magenta, trailing: face.running ? "TRACKING" : nil) {
            if face.available {
                ActionButton(title: face.running ? "Stop face control" : "Start face control",
                             color: Theme.magenta, filled: !face.running) {
                    if face.running { face.stop() } else { face.start() }
                }
                faceRow("Jaw open", face.jaw, "Vowel open")
                faceRow("Lip pucker", face.pucker, "Vowel back")
                faceRow("Smile", face.smile, "Vowel front")
                faceRow("Brow raise", face.brow, "Vibrato")
                faceRow("Head tilt", abs(face.tilt), "Pitch bend")
                Text("Layers with Follow face switched on take their vowel from your mouth while tracking runs. The camera image never leaves the device and is not recorded.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(face.unavailableReason)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func faceRow(_ name: String, _ value: Float, _ target: String) -> some View {
        HStack(spacing: 8) {
            Text(name).font(.system(size: 12, weight: .semibold)).frame(width: 84, alignment: .leading)
            MeterBar(value: CGFloat(value), color: Theme.magenta)
            Text(target).font(Theme.mono(10)).foregroundColor(Theme.dim).frame(width: 84, alignment: .trailing)
        }
        .frame(minHeight: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) controls \(target)")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// The twelve notes, lit when they belong to the current scale.
private struct ScaleStrip: View {
    let store: ParamStore
    @ObservedObject var key: ParamModel
    @ObservedObject var scale: ParamModel
    private let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    var body: some View {
        let mask = store.scaleMaskFromC()
        let root = Int(key.value.rounded()) % 12
        HStack(spacing: 3) {
            ForEach(0..<12, id: \.self) { i in
                let on = (mask >> UInt16(i)) & 1 == 1
                Text(names[i])
                    .font(Theme.mono(11, weight: .semibold))
                    .foregroundColor(on ? Theme.onAccent : Theme.dim)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: 3).fill(on ? (i == root ? Theme.magenta : Theme.lime) : Theme.well))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Notes in the scale")
        .accessibilityValue((0..<12).filter { (mask >> UInt16($0)) & 1 == 1 }.map { names[$0] }.joined(separator: ", "))
    }
}

/// Arpeggiator: the usual mode, rate, octaves and gate, plus swing, a 16-step rest/accent pattern, probability,
/// ratchets, note repeat and humanise.
private struct ArpeggiatorPanel: View {
    let store: ParamStore
    @ObservedObject var on: ParamModel
    @ObservedObject var steps: ParamModel

    var body: some View {
        FlowLayout(spacing: 8) {
            PillToggle(model: on, label: "Arp", color: Theme.amber, minWidth: 70)
            PillToggle(model: store.g("latch"), label: "Latch", color: Theme.lime, minWidth: 74)
            ChoiceMenu(model: store.g("arp_mode"), color: Theme.amber, title: "Mode").frame(width: 150)
            ChoiceMenu(model: store.g("arp_rate"), color: Theme.amber, title: "Rate").frame(width: 92)
            ChoiceMenu(model: store.g("arp_oct_mode"), color: Theme.amber, title: "Octave dir").frame(width: 112)
        }
        FlowLayout(spacing: 6) {
            Knob(model: store.g("arp_octaves"), label: "Octaves", color: Theme.amber)
            Knob(model: store.g("arp_gate"), label: "Gate", color: Theme.amber)
            Knob(model: store.g("arp_swing"), label: "Swing", color: Theme.amber)
            Knob(model: store.g("arp_accent"), label: "Accent", color: Theme.amber)
            Knob(model: store.g("arp_prob"), label: "Chance", color: Theme.amber)
            Knob(model: store.g("arp_repeat"), label: "Repeat", color: Theme.amber)
            Knob(model: store.g("arp_ratchet"), label: "Ratchet", color: Theme.magenta)
            Knob(model: store.g("arp_ratchet_prob"), label: "Ratch %", color: Theme.magenta)
            Knob(model: store.g("arp_humanize"), label: "Humanise", color: Theme.amber)
            Knob(model: store.g("arp_steps"), label: "Steps", color: Theme.amber)
        }
        Text("PATTERN").font(Theme.label(9)).tracking(1).foregroundColor(Theme.silk)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 8), spacing: 4) {
            ForEach(0..<16, id: \.self) { i in
                StepCell(model: store.g("arp_step\(i + 1)"), index: i, active: i < Int(steps.value.rounded()))
            }
        }
        TempoControl(store: store, tempo: store.g("tempo"))
        Text("Hold notes and the arpeggiator plays them in turn, in time with the host or the Tempo. Tap a pattern step to cycle On, Accent (louder) and Rest. Steps sets the pattern length, so 3, 5 or 7 make patterns that drift against the bar. Chance skips steps at random, Repeat plays each note more than once, and Ratchet splits a step into fast repeats with the Ratch % chance. Chord plays all held notes together. Use Latch to keep it running after you let go.")
            .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }
}

private struct StepCell: View {
    @ObservedObject var model: ParamModel
    let index: Int
    let active: Bool

    var body: some View {
        let v = Int(model.value.rounded())
        Button { model.set(Float((v + 1) % 3)) } label: {
            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(v == 0 ? Theme.ledOff : (v == 2 ? Theme.magenta : Theme.amber))
                    .frame(height: v == 2 ? 22 : 16)
                    .shadow(color: v == 0 || !active ? .clear : (v == 2 ? Theme.magenta : Theme.amber).opacity(0.7), radius: 3)
                Text("\(index + 1)").font(Theme.mono(9)).foregroundColor(Theme.dim)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottom)
            .opacity(active ? 1 : 0.3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Step \(index + 1)")
        .accessibilityValue(["Rest", "On", "Accent"][max(0, min(2, v))])
    }
}
