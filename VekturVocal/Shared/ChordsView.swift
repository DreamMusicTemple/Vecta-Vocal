// Vektur Vocal - CHORDS page: the chord generator, its feel controls, the progression and the chord editor
// Dream Music Temple
import SwiftUI

// MARK: Model (the same text format as the engine and the web version)

public struct ChordItem: Equatable {
    public var start: Double = 0, len: Double = 4
    public var degree = 0, offset = 0, quality = 0, sus = 0, ext = 0, inv = 0, oct = 0
}

/// bars|seed|start:len:degree:offset:quality:sus:ext:inv:oct,...
public struct ChordProgression: Equatable {
    public var bars = 8
    public var seed: UInt32 = 1
    public var chords: [ChordItem] = []
    public static let barChoices = [4, 8, 16, 32, 64, 128]

    public init() {}
    public init(text: String) {
        let f = text.components(separatedBy: "|")
        if f.count > 0, let b = Int(f[0]), Self.barChoices.contains(b) { bars = b }
        if f.count > 1, let s = UInt32(f[1]) { seed = s }
        guard f.count > 2, !f[2].isEmpty else { return }
        for item in f[2].components(separatedBy: ",") {
            let p = item.components(separatedBy: ":").map { Double($0) ?? 0 }
            guard p.count >= 3, chords.count < 256 else { continue }
            func i(_ k: Int, _ lo: Int, _ hi: Int) -> Int { k < p.count ? max(lo, min(hi, Int(p[k].rounded()))) : 0 }
            chords.append(ChordItem(start: max(0, p[0]), len: max(0.25, p[1]), degree: i(2, 0, 13), offset: i(3, -11, 11), quality: i(4, 0, 6),
                                    sus: i(5, 0, 2), ext: i(6, 0, 5), inv: i(7, 0, 4), oct: i(8, -2, 2)))
        }
    }
    public var text: String {
        func g(_ v: Double) -> String { String(format: "%.4g", v) }
        let c = chords.map { "\(g($0.start)):\(g($0.len)):\($0.degree):\($0.offset):\($0.quality):\($0.sus):\($0.ext):\($0.inv):\($0.oct)" }
        return "\(bars)|\(seed)|" + c.joined(separator: ",")
    }
}

// MARK: Store

public final class ChordStore: ObservableObject {
    let audioUnit: VectaVocalAudioUnit
    @Published public var progression: ChordProgression
    @Published public var selected = -1
    @Published public private(set) var playing = false
    @Published public private(set) var current = -1
    private var timer: Timer?

    init(audioUnit: VectaVocalAudioUnit) {
        self.audioUnit = audioUnit
        progression = ChordProgression(text: audioUnit.chordText)
    }

    func refresh() {
        let p = ChordProgression(text: audioUnit.chordText)
        if p != progression { progression = p; selected = -1 }
    }

    func commit() { audioUnit.chordText = progression.chords.isEmpty ? "" : progression.text }

    func generate(bars: Int, rhythm: Int) {
        let seed = UInt32.random(in: 1...UInt32.max)
        progression = ChordProgression(text: VVEngineBridge.generateChords(withBars: bars, rhythm: rhythm, seed: seed))
        selected = -1
        commit()
        if !playing { audioUnit.bridge.playChords() }
    }

    func togglePlay(bars: Int, rhythm: Int) {
        if progression.chords.isEmpty { generate(bars: bars, rhythm: rhythm); return }
        if playing { audioUnit.bridge.stopChords() } else { audioUnit.bridge.playChords() }
    }

    func update(_ change: (inout ChordItem) -> Void) {
        guard progression.chords.indices.contains(selected) else { return }
        change(&progression.chords[selected])
        commit()
    }

    func split() {
        guard progression.chords.indices.contains(selected) else { return }
        let c = progression.chords[selected]
        guard c.len >= 1 else { return }
        let half = (c.len / 2 * 4).rounded() / 4
        var second = c; second.start = c.start + half; second.len = c.len - half
        progression.chords[selected].len = half
        progression.chords.insert(second, at: selected + 1)
        commit()
    }

    func mergeWithNext() {
        guard progression.chords.indices.contains(selected), selected + 1 < progression.chords.count else { return }
        progression.chords[selected].len += progression.chords[selected + 1].len
        progression.chords.remove(at: selected + 1)
        commit()
    }

    func audition(key: Int, scale: Int, density: Float, octave: Int, bass: Bool) {
        let notes = VVEngineBridge.chordNotes(progression.text, index: selected, key: key, scale: scale, density: density, octave: octave, bass: bass)
        for n in notes { audioUnit.bridge.sendMIDIStatus(0x9E, data1: UInt8(n.intValue), data2: 90) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            for n in notes { self?.audioUnit.bridge.sendMIDIStatus(0x8E, data1: UInt8(n.intValue), data2: 0) }
        }
    }

    func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            guard let self else { return }
            let b = self.audioUnit.bridge
            if self.playing != b.chordsPlaying { self.playing = b.chordsPlaying }
            if self.current != b.currentChord { self.current = b.currentChord }
        }
    }
    func stopPolling() { timer?.invalidate(); timer = nil }
}

// MARK: Page

struct ChordsView: View {
    let store: ParamStore
    @ObservedObject var chords: ChordStore
    @ObservedObject private var key: ParamModel
    @ObservedObject private var scale: ParamModel
    @ObservedObject private var density: ParamModel

    init(store: ParamStore, chords: ChordStore) {
        self.store = store
        self.chords = chords
        _key = ObservedObject(wrappedValue: store.g("key"))
        _scale = ObservedObject(wrappedValue: store.g("scale"))
        _density = ObservedObject(wrappedValue: store.g("chord_density"))
    }

    private var names: [String] {
        VVEngineBridge.chordNames(chords.progression.text, key: Int(key.value.rounded()), scale: Int(scale.value.rounded()), density: density.value)
    }
    private var numerals: [String] { VVEngineBridge.chordNumerals(chords.progression.text, scale: Int(scale.value.rounded())) }
    private var bars: Int { ChordProgression.barChoices[max(0, min(5, Int(store.g("chord_bars").value.rounded())))] }
    private var rhythm: Int { Int(store.g("chord_rhythm").value.rounded()) }

    var body: some View {
        let names = self.names, numerals = self.numerals
        VStack(spacing: 8) {
            MasonryLayout(minColumnWidth: 320) {
                generatorPanel
                feelPanel
            }
            ProgressionPanel(chords: chords, names: names, numerals: numerals)
            MasonryLayout(minColumnWidth: 320) {
                ChordEditorPanel(store: store, chords: chords, names: names, numerals: numerals)
            }
        }
        .onAppear { chords.startPolling() }
        .onDisappear { chords.stopPolling() }
    }

    private var generatorPanel: some View {
        Panel(title: "Chord generator", accent: Theme.amber, trailing: "IN THE SELECTED SCALE") {
            FlowLayout(spacing: 8) {
                ChoiceMenu(model: store.g("key"), color: Theme.amber, title: "Key").frame(width: 90)
                ChoiceMenu(model: store.g("scale"), color: Theme.amber, title: "Scale").frame(width: 220)
                ChoiceMenu(model: store.g("chord_bars"), color: Theme.cyan, title: "Length").frame(width: 120)
                ChoiceMenu(model: store.g("chord_rhythm"), color: Theme.cyan, title: "Chord rhythm").frame(width: 150)
            }
            FlowLayout(spacing: 8) {
                ActionButton(title: "Generate", color: Theme.amber, filled: true) { chords.generate(bars: bars, rhythm: rhythm) }
                Button { chords.togglePlay(bars: bars, rhythm: rhythm) } label: {
                    LEDButtonFace(label: chords.playing ? "Stop" : "Play", on: chords.playing, color: Theme.lime, minWidth: 100)
                }
                .buttonStyle(.plain)
                ChoiceMenu(model: store.g("clip_quant"), color: Theme.lime, title: "Start").frame(width: 150)
                PillToggle(model: store.g("clip_follow"), label: "Follow host", color: Theme.lime, minWidth: 110)
            }
            Text("Generate writes a new progression in the key and scale (shared with the Voice page): phrases of four or eight bars that move the way songs do and come home at the end, repeating with variations over longer lengths. The chords play the layers through the keys, so Latch, the arpeggiator, key zones and Keys sing lyrics all work with them. In a host, Follow host starts and stops them with the transport.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var feelPanel: some View {
        Panel(title: "Feel", accent: Theme.magenta, trailing: "LIVE") {
            FlowLayout(spacing: 8) {
                Knob(model: store.g("chord_density"), label: "Density", color: Theme.magenta)
                Knob(model: store.g("chord_human"), label: "Humanise", color: Theme.cyan)
                Knob(model: store.g("chord_natural"), label: "Naturalise", color: Theme.lime)
                Knob(model: store.g("chord_legato"), label: "Legato smoother", color: Theme.amber)
                Knob(model: store.g("chord_octave"), label: "Octave", color: Theme.cyan)
            }
            PillToggle(model: store.g("chord_bass"), label: "Bass note", color: Theme.cyan, minWidth: 110)
            Text("Density: from plain triads through 7ths and 9ths to lush 11th and 13th chords built from the scale. Humanise: small timing differences, the notes of a chord rolled from the bottom up. Naturalise: varies how hard each note is played. Legato smoother: lets notes ring into the next chord and holds the notes two chords share, so the changes blend. All of them work live.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The progression in rows of eight bars; chord widths follow their lengths. Tap a chord to edit it.
private struct ProgressionPanel: View {
    @ObservedObject var chords: ChordStore
    let names: [String]
    let numerals: [String]

    var body: some View {
        Panel(title: "Progression", accent: Theme.cyan, trailing: "TAP A CHORD TO EDIT IT") {
            let p = chords.progression
            if p.chords.isEmpty {
                Text("No chords yet. Press Generate.").font(.system(size: 12)).foregroundColor(Theme.dim)
            } else {
                let total = Double(p.bars * 4)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(stride(from: 0.0, to: total, by: 32.0)), id: \.self) { r0 in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(Int(r0 / 4) + 1)").font(Theme.mono(10)).foregroundColor(Theme.dim).frame(width: 26, alignment: .trailing)
                            GeometryReader { geo in
                                let w = geo.size.width / 32
                                ZStack(alignment: .topLeading) {
                                    Color.clear
                                    ForEach(Array(p.chords.enumerated()), id: \.offset) { i, c in
                                        let a = max(c.start, r0), b = min(c.start + c.len, r0 + 32, total)
                                        if b > a {
                                            // padding, not offset: an offset moves the drawing but leaves the
                                            // block's frame behind, so later blocks could fall outside it
                                            block(i, width: CGFloat(b - a) * w - 3)
                                                .padding(.leading, CGFloat(a - r0) * w)
                                        }
                                    }
                                }
                            }
                            .frame(height: 48)
                        }
                    }
                }
            }
        }
    }

    private func block(_ i: Int, width: CGFloat) -> some View {
        let sel = chords.selected == i, playing = chords.current == i
        return Button { chords.selected = i } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(i < names.count ? names[i] : "").font(.system(size: 12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(i < numerals.count ? numerals[i] : "").font(Theme.mono(9)).foregroundColor(Theme.dim).lineLimit(1)
            }
            .padding(.horizontal, 4)
            .frame(width: max(8, width), height: 46, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5).fill(playing ? Theme.lime.opacity(0.3) : Theme.well))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(sel ? Theme.cyan : (playing ? Theme.lime : Theme.track), lineWidth: sel ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Chord \(i + 1), \(i < names.count ? names[i] : "")" + (playing ? ", playing" : ""))
    }
}

private struct ChordEditorPanel: View {
    let store: ParamStore
    @ObservedObject var chords: ChordStore
    let names: [String]
    let numerals: [String]

    private static let degrees = ["I", "II", "III", "IV", "V", "VI", "VII"]
    private static let qualities = ["From the scale", "Major", "Minor", "Diminished", "Augmented", "Dominant 7th", "Power (no third)"]
    private static let suspensions = ["None", "Sus2", "Sus4"]
    private static let extensions = ["Auto (Density)", "Triad", "7th", "9th", "11th", "13th"]
    private static let inversions = ["Auto (smoothest)", "Root position", "1st inversion", "2nd inversion", "3rd inversion"]

    var body: some View {
        Panel(title: "Selected chord", accent: Theme.lime, trailing: "EDIT") {
            let i = chords.selected
            if chords.progression.chords.indices.contains(i) {
                let c = chords.progression.chords[i]
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(i < names.count ? names[i] : "").font(.system(size: 22, weight: .bold)).foregroundColor(Theme.cyan)
                    Text("\(i < numerals.count ? numerals[i] : "") · bar \(Int(c.start / 4) + 1), \(String(format: "%g", c.len)) beats")
                        .font(Theme.mono(11)).foregroundColor(Theme.dim)
                }
                FlowLayout(spacing: 8) {
                    menu("Chord", Self.degrees.enumerated().map { "\($0.element)  ·  " + degreeName($0.offset) }, c.degree) { v in chords.update { $0.degree = v; $0.offset = 0 } }
                    menu("Quality", Self.qualities, c.quality) { v in chords.update { $0.quality = v } }
                    menu("Suspension", Self.suspensions, c.sus) { v in chords.update { $0.sus = v } }
                    menu("Extensions", Self.extensions, c.ext) { v in chords.update { $0.ext = v } }
                    menu("Inversion", Self.inversions, c.inv) { v in chords.update { $0.inv = v } }
                }
                FlowLayout(spacing: 8) {
                    stepper("Key shift", "\(c.offset > 0 ? "+" : "")\(c.offset) st") { d in chords.update { $0.offset = max(-11, min(11, $0.offset + d)) } }
                    stepper("Octave", "\(c.oct > 0 ? "+" : "")\(c.oct)") { d in chords.update { $0.oct = max(-2, min(2, $0.oct + d)) } }
                }
                FlowLayout(spacing: 8) {
                    ActionButton(title: "Audition", color: Theme.lime) {
                        chords.audition(key: Int(store.g("key").value.rounded()), scale: Int(store.g("scale").value.rounded()),
                                        density: store.g("chord_density").value, octave: Int(store.g("chord_octave").value.rounded()), bass: store.g("chord_bass").isOn)
                    }
                    ActionButton(title: "Re-roll") {
                        chords.update { c in var d = c.degree; var k = 0; while d == c.degree && k < 8 { d = Int.random(in: 0..<7); k += 1 }; c.degree = d; c.offset = 0; c.quality = 0 }
                    }
                    ActionButton(title: "Split") { chords.split() }
                    ActionButton(title: "Merge with next") { chords.mergeWithNext() }
                    ActionButton(title: "Reset chord") { chords.update { $0.offset = 0; $0.quality = 0; $0.sus = 0; $0.ext = 0; $0.inv = 0; $0.oct = 0 } }
                }
                Text("Chord: which note of the scale it is built on. Quality: built from the scale, or forced major, minor and so on. Suspension swaps the third for the second or fourth. Extensions: Auto follows the Density dial, or fix this chord as a triad, 7th, 9th, 11th or 13th. Inversion: Auto picks the smoothest move from the chord before. Key shift moves just this chord in semitones, for chords borrowed from another key.")
                    .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Tap a chord in the progression to change it.").font(.system(size: 12)).foregroundColor(Theme.dim)
            }
        }
    }

    private func degreeName(_ d: Int) -> String {
        var p = chords.progression
        guard p.chords.indices.contains(chords.selected) else { return "" }
        var c = p.chords[chords.selected]; c.degree = d; c.offset = 0
        p.chords = [c]
        return VVEngineBridge.chordNames(p.text, key: Int(store.g("key").value.rounded()), scale: Int(store.g("scale").value.rounded()),
                                         density: store.g("chord_density").value).first ?? ""
    }

    private func menu(_ title: String, _ options: [String], _ value: Int, _ set: @escaping (Int) -> Void) -> some View {
        Menu {
            ForEach(Array(options.enumerated()), id: \.offset) { i, name in Button(name) { set(i) } }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title.uppercased()).font(Theme.label(8)).foregroundColor(Theme.silk.opacity(0.8))
                Text((value >= 0 && value < options.count ? options[value] : "").uppercased())
                    .font(Theme.mono(12, weight: .semibold)).foregroundColor(Theme.cyan).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 10).frame(minWidth: 140, minHeight: 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
        }
        .accessibilityLabel(title)
    }

    private func stepper(_ title: String, _ value: String, _ step: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title.uppercased()).font(Theme.label(9)).foregroundColor(Theme.silk)
            ActionButton(title: "−") { step(-1) }
            Text(value).font(Theme.mono(12, weight: .semibold)).frame(minWidth: 44)
            ActionButton(title: "+") { step(1) }
        }
    }
}
