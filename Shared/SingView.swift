// Vektur Vocal - SING page: typed lyrics, the Singer, eight launchable clips and the piano roll
// Dream Music Temple
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// MARK: Clip model (the same text format as the engine and the web version)

public struct SingNote: Equatable {
    public var start: Double      // beats
    public var length: Double     // beats
    public var pitch: Int         // MIDI note
    public var velocity: Double = 0.8
    public var glide = false      // slide in from the note before
    public var vibrato: Double = 0   // 0...1 of the Vibrato depth
}

/// One clip: name|bars|loop|lyrics|start:length:pitch:velocity:glide:vibrato,...
public struct SingClip: Equatable {
    public var name = "Clip"
    public var bars = 4
    public var loop = true
    public var lyrics = ""
    public var notes: [SingNote] = []

    public static let barChoices = [1, 2, 4, 8, 16]
    public var lengthBeats: Double { Double(bars * 4) }
    public var isEmpty: Bool { lyrics.isEmpty && notes.isEmpty }

    public init(name: String = "Clip") { self.name = name }

    public init(text: String) {
        let f = text.components(separatedBy: "|")
        if f.count > 0, !f[0].isEmpty { name = f[0] }
        if f.count > 1, let b = Int(f[1]), Self.barChoices.contains(b) { bars = b }
        if f.count > 2 { loop = f[2] != "0" }
        if f.count > 3 { lyrics = f[3] }
        if f.count > 4 { notes = Self.parseNotes(f[4]) }
    }

    public static func parseNotes(_ text: String) -> [SingNote] {
        var out: [SingNote] = []
        for item in text.components(separatedBy: ",") where !item.isEmpty {
            let p = item.components(separatedBy: ":")
            guard p.count >= 3 else { continue }
            let v = p.map { Double($0) ?? 0 }
            out.append(SingNote(start: max(0, v[0]), length: max(1.0 / 32, v[1]), pitch: max(0, min(127, Int(v[2].rounded()))),
                                velocity: p.count > 3 ? max(0, min(1, v[3])) : 0.8, glide: p.count > 4 && v[4] > 0.5,
                                vibrato: p.count > 5 ? max(0, min(1, v[5])) : 0))
        }
        return out
    }

    private static func clean(_ s: String) -> String { s.filter { !"|~\"\n\r".contains($0) } }
    private static func fmt(_ v: Double) -> String { String(format: "%.4g", v) }

    public var text: String {
        let n = notes.map { "\(Self.fmt($0.start)):\(Self.fmt($0.length)):\($0.pitch):\(Self.fmt($0.velocity)):\($0.glide ? 1 : 0):\(Self.fmt($0.vibrato))" }
        return "\(Self.clean(name))|\(bars)|\(loop ? 1 : 0)|\(Self.clean(lyrics))|" + n.joined(separator: ",")
    }
}

/// One syllable of the lyrics, for display.
public struct SungSyllable: Identifiable {
    public let id: Int
    public let text: String
    public let phonemes: String
    public let hold: Bool
}

// MARK: Store

public final class SingStore: ObservableObject {
    let audioUnit: VectaVocalAudioUnit
    @Published public var clips: [SingClip]
    @Published public var selected: Int
    @Published public var selection: Set<Int> = []
    @Published public private(set) var playing = -1
    @Published public private(set) var queued = -1
    @Published public private(set) var position: Double = 0
    @Published public var snap: Double = 0.25
    @Published public var view = RollViewport()
    /// Settings new notes take when nothing is selected.
    @Published public var newGlide = false
    @Published public var newVibrato: Double = 0
    /// Changes when the piano roll should fit the clip again (another clip selected, or a preset loaded).
    @Published public private(set) var fitToken = 0
    var lastLength: Double = 1
    private var timer: Timer?

    init(audioUnit: VectaVocalAudioUnit) {
        self.audioUnit = audioUnit
        clips = Self.read(audioUnit)
        selected = audioUnit.selectedClip
    }

    private static func read(_ au: VectaVocalAudioUnit) -> [SingClip] {
        (0..<8).map { i in
            let t = i < au.lyricClips.count ? au.lyricClips[i] : ""
            return t.isEmpty ? SingClip(name: "Clip \(i + 1)") : SingClip(text: t)
        }
    }

    /// After a preset or a host session restore.
    func refresh() {
        let c = Self.read(audioUnit)
        if c != clips { clips = c; selection = []; fitToken += 1 }
        if selected != audioUnit.selectedClip { selected = audioUnit.selectedClip; fitToken += 1 }
    }

    var clip: SingClip {
        get { clips[selected] }
        set { clips[selected] = newValue; commit() }
    }

    func commit(_ i: Int? = nil) {
        let i = i ?? selected
        var texts = audioUnit.lyricClips
        while texts.count < 8 { texts.append("") }
        texts[i] = clips[i].isEmpty && clips[i].name == "Clip \(i + 1)" ? "" : clips[i].text
        audioUnit.lyricClips = texts
    }

    func select(_ i: Int) {
        selected = i
        selection = []
        audioUnit.selectedClip = i
        fitToken += 1
    }

    func launch(_ i: Int) {
        if selected != i { select(i) }
        audioUnit.bridge.launchClip(i)
    }

    func stopAll() { audioUnit.bridge.stopClips() }

    func syllables(_ lyrics: String) -> [SungSyllable] {
        VVEngineBridge.syllables(forLyrics: lyrics).enumerated().map { i, d in
            SungSyllable(id: i, text: d["text"] as? String ?? "", phonemes: d["phonemes"] as? String ?? "",
                         hold: (d["hold"] as? NSNumber)?.boolValue ?? false)
        }
    }

    /// Notes timed and pitched like speech.
    func speak(pitch: Int, rate: Double, monotone: Bool) {
        var c = clip
        let text = VVEngineBridge.speechNotes(forLyrics: c.lyrics, pitch: pitch, rate: Float(rate), monotone: monotone,
                                              tempo: audioUnit.bridge.currentTempo)
        c.notes = SingClip.parseNotes(text)
        let end = c.notes.last.map { $0.start + $0.length } ?? 4
        c.bars = SingClip.barChoices.first(where: { Double($0 * 4) >= end }) ?? 16
        selection = []
        clip = c
        fitToken += 1
    }

    /// One note for every syllable, on one pitch, ready to be dragged into a melody.
    func notePerSyllable(pitch: Int) {
        var c = clip
        let syl = syllables(c.lyrics)
        guard !syl.isEmpty else { return }
        let step = snap > 0 ? max(0.25, snap * 2) : 0.5
        c.notes = syl.enumerated().map { i, s in SingNote(start: Double(i) * step, length: step * 0.95, pitch: pitch, glide: s.hold) }
        c.bars = SingClip.barChoices.first(where: { Double($0 * 4) >= Double(syl.count) * step }) ?? 16
        selection = []
        clip = c
        fitToken += 1
    }

    /// The syllable each note sings (notes in time order take the syllables in turn; the lyrics repeat if they run out).
    func labels() -> [String] {
        let c = clip
        let syl = syllables(c.lyrics)
        var out = [String](repeating: "ah", count: c.notes.count)
        guard !syl.isEmpty else { return out }
        let order = c.notes.indices.sorted { c.notes[$0].start < c.notes[$1].start }
        for (k, i) in order.enumerated() { out[i] = syl[k % syl.count].text }
        return out
    }

    // Transport display: polled while the page is open.
    func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            let b = self.audioUnit.bridge
            if self.playing != b.playingClip { self.playing = b.playingClip }
            if self.queued != b.queuedClip { self.queued = b.queuedClip }
            if self.playing >= 0 { self.position = Double(b.clipPosition) }
        }
    }
    func stopPolling() { timer?.invalidate(); timer = nil }
}

/// What the piano roll shows: the first beat at the left, pixels per beat, the top note and pixels per semitone.
public struct RollViewport: Equatable {
    public var x0: Double = 0
    public var ppb: Double = 60
    public var top: Double = 79
    public var pps: Double = 14
    static let gutter: Double = 46, ruler: Double = 22
}

// MARK: Page

struct SingView: View {
    let store: ParamStore
    @ObservedObject var sing: SingStore

    var body: some View {
        VStack(spacing: 8) {
            PianoRollPanel(sing: sing)
            MasonryLayout(minColumnWidth: 320) {
                ClipsPanel(store: store, sing: sing)
                LyricsPanel(sing: sing)
                SingerPanel(store: store)
            }
        }
        .onAppear { sing.startPolling() }
        .onDisappear { sing.stopPolling() }
    }
}

private func noteName(_ p: Int) -> String {
    let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    return names[((p % 12) + 12) % 12] + "\(p / 12 - 1)"
}

struct SingerPanel: View {
    let store: ParamStore
    var body: some View {
        Panel(title: "Singer", accent: Theme.magenta, trailing: "TYPED WORDS, SUNG") {
            FlowLayout(spacing: 8) {
                PillToggle(model: store.g("sing_on"), label: "Singer", color: Theme.magenta, minWidth: 90)
                ChoiceMenu(model: store.g("sing_voice"), color: Theme.magenta, title: "Voice").frame(width: 210)
            }
            FlowLayout(spacing: 8) {
                Knob(model: store.g("sing_level"), label: "Level", color: Theme.magenta)
                Knob(model: store.g("sing_choir"), label: "Choir", color: Theme.cyan)
                Knob(model: store.g("sing_formant"), label: "Formant", color: Theme.lime)
                Knob(model: store.g("sing_breath"), label: "Breath", color: Theme.cyan)
                Knob(model: store.g("sing_robot"), label: "Robot", color: Theme.amber)
                Knob(model: store.g("sing_human"), label: "Humanise", color: Theme.lime)
                Knob(model: store.g("sing_artic"), label: "Consonants", color: Theme.amber)
                Knob(model: store.g("sing_pan"), label: "Pan", color: Theme.cyan)
            }
            Text("GLIDE AND VIBRATO").font(Theme.label(9)).tracking(1.2).foregroundColor(Theme.dim)
            FlowLayout(spacing: 8) {
                Knob(model: store.g("sing_glide"), label: "Glide time", color: Theme.cyan)
                Knob(model: store.g("sing_vib_rate"), label: "Vib rate", color: Theme.magenta)
                Knob(model: store.g("sing_vib_depth"), label: "Vib depth", color: Theme.magenta)
                Knob(model: store.g("sing_vib_delay"), label: "Vib delay", color: Theme.magenta)
            }
            ChoiceMenu(model: store.g("sing_keys"), color: Theme.lime, title: "Keys sing lyrics").frame(width: 200)
            Text("Glide time sets how long a glide note takes to slide from the note before it. A note's vibrato amount (set on the piano roll) is a share of Vib depth; the mod wheel adds more. With Keys sing lyrics on, each key you play sings the next syllable of the selected clip's lyrics.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LyricsPanel: View {
    @ObservedObject var sing: SingStore
    @State private var pitch = 52
    @State private var rate = 1.0
    @State private var monotone = false

    var body: some View {
        let lyrics = Binding(get: { sing.clip.lyrics }, set: { sing.clip.lyrics = $0.filter { !"|~\"".contains($0) } })
        let syl = sing.syllables(sing.clip.lyrics)
        Panel(title: "Lyrics", accent: Theme.lime, trailing: "SPEAK OR SING") {
            TextEditor(text: lyrics)
                .font(.system(size: 15))
                .frame(minHeight: 84)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(Theme.well))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.track, lineWidth: 1))
                .accessibilityLabel("Lyrics")
            Text("\(syl.count) syllables · \(sing.clip.notes.count) notes" + (sing.clip.notes.count > syl.count && !syl.isEmpty ? " (the lyrics repeat)" : ""))
                .font(.system(size: 11)).foregroundColor(Theme.dim)
            FlowLayout(spacing: 4) {
                ForEach(syl.prefix(120)) { s in
                    Text(s.hold ? "~" : s.text)
                        .font(Theme.mono(11))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill((s.hold ? Theme.amber : Theme.cyan).opacity(0.16)))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.track, lineWidth: 1))
                        .help(s.phonemes)
                        .accessibilityLabel(s.hold ? "hold" : s.text + ", " + s.phonemes)
                }
            }
            FlowLayout(spacing: 8) {
                ActionButton(title: "Speak it", color: Theme.lime, filled: true) { sing.speak(pitch: pitch, rate: rate, monotone: monotone) }
                ActionButton(title: "One note per syllable", color: Theme.cyan) { sing.notePerSyllable(pitch: pitch + 12) }
            }
            FlowLayout(spacing: 10) {
                Menu {
                    ForEach(36..<73, id: \.self) { p in Button(noteName(p)) { pitch = p } }
                } label: {
                    Text("PITCH  \(noteName(pitch))").font(Theme.mono(12, weight: .semibold)).foregroundColor(Theme.lime)
                        .padding(.horizontal, 10).frame(minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
                }
                HStack(spacing: 6) {
                    Text("SPEED").font(Theme.label(9)).foregroundColor(Theme.silk)
                    Slider(value: $rate, in: 0.5...2).frame(width: 120)
                }
                Toggle("Monotone (robot)", isOn: $monotone).toggleStyle(.switch).font(.system(size: 12)).fixedSize()
            }
            Text("Each note on the piano roll sings the next syllable. Split words yourself with hyphens (beau-ti-ful). A lone - holds the last vowel over another note, so a word can slide across several pitches. Spell sounds exactly with phonemes in brackets: [HH AH - L OW]. Speak it writes notes timed and pitched like speech (commas and full stops pause; a question rises).")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ClipsPanel: View {
    let store: ParamStore
    @ObservedObject var sing: SingStore

    var body: some View {
        let name = Binding(get: { sing.clip.name }, set: { sing.clip.name = String($0.filter { !"|~\"".contains($0) }.prefix(24)) })
        Panel(title: "Clips", accent: Theme.amber, trailing: "LAUNCH") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], spacing: 6) {
                ForEach(0..<8, id: \.self) { i in slot(i) }
            }
            FlowLayout(spacing: 8) {
                ActionButton(title: "Stop clips", color: Theme.magenta) { sing.stopAll() }
                ChoiceMenu(model: store.g("clip_quant"), color: Theme.amber, title: "Launch").frame(width: 150)
                PillToggle(model: store.g("clip_follow"), label: "Follow host", color: Theme.amber, minWidth: 110)
            }
            Text("SELECTED CLIP").font(Theme.label(9)).tracking(1.2).foregroundColor(Theme.dim)
            FlowLayout(spacing: 8) {
                TextField("Name", text: name)
                    .textFieldStyle(.plain).font(.system(size: 14))
                    .padding(.horizontal, 10).frame(width: 160, height: 40)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
                    .accessibilityLabel("Clip name")
                Menu {
                    ForEach(SingClip.barChoices, id: \.self) { b in Button(b == 1 ? "1 bar" : "\(b) bars") { sing.clip.bars = b } }
                } label: {
                    Text(sing.clip.bars == 1 ? "1 BAR" : "\(sing.clip.bars) BARS").font(Theme.mono(12, weight: .semibold)).foregroundColor(Theme.cyan)
                        .padding(.horizontal, 10).frame(minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
                }
                .accessibilityLabel("Clip length")
                Button { sing.clip.loop.toggle() } label: {
                    LEDButtonFace(label: "Loop", on: sing.clip.loop, color: Theme.lime, minWidth: 80)
                }
                .buttonStyle(.plain)
            }
            Text("Tap a clip to edit it on the piano roll; tap ▶ to launch it. Launch sets when a clip starts: immediately, on the next beat, or on the next bar, so clips change in time. With Follow host on (in a host such as AUM, Cubasis, GarageBand or Logic), clips play only while the host plays, and bar 1 of a clip lines up with the host's bars.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func slot(_ i: Int) -> some View {
        let c = sing.clips[i]
        let playing = sing.playing == i, queued = sing.queued == i
        return HStack(spacing: 6) {
            Button { sing.launch(i) } label: {
                Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                    .foregroundColor(playing ? .black : (queued ? Theme.amber : Theme.lime))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(playing ? Theme.lime : Theme.panel))
                    .overlay(Circle().stroke(queued ? Theme.amber : Theme.track, lineWidth: 1))
                    .shadow(color: playing ? Theme.lime : .clear, radius: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Launch clip \(i + 1)")
            VStack(alignment: .leading, spacing: 1) {
                Text(c.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundColor(c.isEmpty ? Theme.dim : Theme.text)
                Text(c.notes.isEmpty ? (c.lyrics.isEmpty ? "empty" : "lyrics") : "\(c.notes.count) notes · \(c.bars) bar\(c.bars == 1 ? "" : "s")")
                    .font(Theme.mono(9)).foregroundColor(Theme.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.well))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(sing.selected == i ? Theme.cyan : Theme.track, lineWidth: sing.selected == i ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture { sing.select(i) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Clip \(i + 1), \(c.name)" + (playing ? ", playing" : queued ? ", waiting to start" : ""))
    }
}

// MARK: Piano roll

struct PianoRollPanel: View {
    @ObservedObject var sing: SingStore
    @StateObject private var ctl = RollController()

    var body: some View {
        Panel(title: "Piano roll", accent: Theme.cyan, trailing: "NOTES SING THE LYRICS") {
            FlowLayout(spacing: 8) {
                Menu {
                    ForEach([("1/4", 1.0), ("1/8", 0.5), ("1/16", 0.25), ("1/32", 0.125), ("Off", 0.0)], id: \.1) { item in Button(item.0) { sing.snap = item.1 } }
                } label: {
                    Text("SNAP \(snapName)").font(Theme.mono(12, weight: .semibold)).foregroundColor(Theme.cyan)
                        .padding(.horizontal, 10).frame(minHeight: 40).background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
                }
                ActionButton(title: "Time −") { ctl.zoom(sx: 1 / 1.4, sy: 1, at: nil) }
                ActionButton(title: "Time +") { ctl.zoom(sx: 1.4, sy: 1, at: nil) }
                ActionButton(title: "Pitch −") { ctl.zoom(sx: 1, sy: 1 / 1.25, at: nil) }
                ActionButton(title: "Pitch +") { ctl.zoom(sx: 1, sy: 1.25, at: nil) }
                ActionButton(title: "Fit") { ctl.fit() }
                ActionButton(title: "Select all") { sing.selection = Set(sing.clip.notes.indices) }
                ActionButton(title: "Delete", color: Theme.magenta) { ctl.deleteSelection() }
            }
            GeometryReader { geo in
                ZStack {
                    PianoRollCanvas(sing: sing, size: geo.size)
                    RollGestureSurface(ctl: ctl)
                }
                .onAppear { ctl.attach(sing, size: geo.size); ctl.fit() }
                .onChange(of: geo.size) { ctl.size = $0 }
                .onChange(of: sing.fitToken) { _ in ctl.fit() }
            }
            .frame(height: 340)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement()
            .accessibilityLabel("Piano roll, \(sing.clip.notes.count) notes")
            .accessibilityHint("Tap empty space to add a note, drag a note to move it, drag its right edge to change its length, double tap to delete. Two fingers pan and pinch to zoom.")
            inspector
            Text("Tap empty space to add a note; drag a note to move it, drag its right edge to change its length, double-tap it to delete. One finger on empty space scrolls; two fingers pan, and pinch to zoom: spread sideways to zoom time, up and down to zoom pitch. On a Mac: scroll to move, pinch to zoom time, Option + scroll to zoom pitch, Delete removes the selected notes.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var snapName: String { [1.0: "1/4", 0.5: "1/8", 0.25: "1/16", 0.125: "1/32"][sing.snap] ?? "OFF" }

    private var inspector: some View {
        let sel = sing.selection.filter { $0 < sing.clip.notes.count }.sorted()
        let first = sel.first.map { sing.clip.notes[$0] }
        let glide = Binding(get: { first?.glide ?? sing.newGlide }, set: { v in
            sing.newGlide = v
            guard !sel.isEmpty else { return }
            var c = sing.clip; for i in sel { c.notes[i].glide = v }; sing.clip = c
        })
        let vib = Binding(get: { first?.vibrato ?? sing.newVibrato }, set: { v in
            sing.newVibrato = v
            guard !sel.isEmpty else { return }
            var c = sing.clip; for i in sel { c.notes[i].vibrato = v }; sing.clip = c
        })
        let vel = Binding(get: { first?.velocity ?? 0.8 }, set: { v in
            guard !sel.isEmpty else { return }
            var c = sing.clip; for i in sel { c.notes[i].velocity = v }; sing.clip = c
        })
        return FlowLayout(spacing: 12) {
            Text(sel.isEmpty ? "No note selected: new notes use these settings"
                 : sel.count == 1 ? "\(noteName(first!.pitch)) at beat \(String(format: "%.2f", first!.start + 1))" : "\(sel.count) notes selected")
                .font(.system(size: 11)).foregroundColor(Theme.dim)
            Toggle("Glide in", isOn: glide).toggleStyle(.switch).font(.system(size: 12)).fixedSize()
            HStack(spacing: 6) { Text("VIBRATO").font(Theme.label(9)).foregroundColor(Theme.silk); Slider(value: vib, in: 0...1).frame(width: 130) }
            HStack(spacing: 6) { Text("VELOCITY").font(Theme.label(9)).foregroundColor(Theme.silk); Slider(value: vel, in: 0.05...1).frame(width: 130).disabled(sel.isEmpty) }
        }
    }
}

/// Editing logic for the piano roll, shared by the touch and Mac gesture surfaces.
final class RollController: ObservableObject {
    weak var sing: SingStore?
    var size: CGSize = .zero
    private enum Mode { case none, move, resize, pan }
    private var mode: Mode = .none
    private var startView = RollViewport()
    private var startPoint: CGPoint = .zero
    private var startBeat: Double = 0, startPitch = 0, anchor: Double = 0
    private var originals: [(Int, Double, Double, Int)] = []
    private var lastTap = (time: Date.distantPast, index: -1)
    private var pinchStart = RollViewport()
    private var pinchMid: CGPoint = .zero

    func attach(_ s: SingStore, size: CGSize) { sing = s; self.size = size }

    private var v: RollViewport { sing?.view ?? RollViewport() }
    private func beat(_ x: CGFloat, _ vp: RollViewport) -> Double { vp.x0 + (Double(x) - RollViewport.gutter) / vp.ppb }
    private func pitch(_ y: CGFloat, _ vp: RollViewport) -> Int { Int(floor(vp.top - (Double(y) - RollViewport.ruler) / vp.pps)) + 1 }
    private func snapped(_ b: Double) -> Double {
        guard let s = sing?.snap, s > 0 else { return (b * 64).rounded() / 64 }
        return (b / s).rounded() * s
    }

    func clamp(_ vp: inout RollViewport) {
        guard let sing else { return }
        vp.ppb = min(480, max(12, vp.ppb)); vp.pps = min(40, max(6, vp.pps))
        let w = Double(size.width), h = Double(size.height)
        let visBeats = (w - RollViewport.gutter) / vp.ppb, visRows = (h - RollViewport.ruler) / vp.pps
        vp.x0 = max(-0.5, min(max(0, sing.clip.lengthBeats - visBeats * 0.5), vp.x0))
        vp.top = max(min(127, 24 + visRows), min(127, vp.top))
    }

    func hit(_ p: CGPoint) -> (Int, Bool)? {
        guard let sing, Double(p.x) > RollViewport.gutter, Double(p.y) > RollViewport.ruler else { return nil }
        let vp = sing.view, notes = sing.clip.notes
        for i in notes.indices.reversed() {
            let n = notes[i]
            let x = RollViewport.gutter + (n.start - vp.x0) * vp.ppb, w = max(3, n.length * vp.ppb)
            let y = RollViewport.ruler + (vp.top - Double(n.pitch)) * vp.pps
            if Double(p.x) >= x - 2, Double(p.x) <= x + w + 2, Double(p.y) >= y, Double(p.y) <= y + vp.pps {
                return (i, Double(p.x) > x + w - min(12, w * 0.35))
            }
        }
        return nil
    }

    // one-finger tap: select, double-tap to delete, or add a note on empty space
    func tap(_ p: CGPoint, extend: Bool = false) {
        guard let sing else { return }
        if let h = hit(p) {
            let i = h.0
            if Date().timeIntervalSince(lastTap.time) < 0.32, lastTap.index == i { delete([i]); lastTap = (.distantPast, -1); return }
            lastTap = (Date(), i)
            if extend { if sing.selection.contains(i) { sing.selection.remove(i) } else { sing.selection.insert(i) } }
            else { sing.selection = [i] }
            return
        }
        guard Double(p.x) > RollViewport.gutter, Double(p.y) > RollViewport.ruler else { return }
        var c = sing.clip
        let vp = sing.view
        let b0 = beat(p.x, vp)
        let b = sing.snap > 0 ? floor(b0 / sing.snap) * sing.snap : b0
        guard b >= 0, b < c.lengthBeats, c.notes.count < 256 else { return }
        let len = min(sing.snap > 0 ? max(sing.snap, sing.lastLength) : sing.lastLength, c.lengthBeats - b)
        let hasPrev = c.notes.contains { $0.start < b }
        c.notes.append(SingNote(start: b, length: len, pitch: max(24, min(108, pitch(p.y, vp))), glide: hasPrev && sing.newGlide, vibrato: sing.newVibrato))
        sing.clip = c
        sing.selection = [c.notes.count - 1]
    }

    func dragBegan(_ p: CGPoint) {
        guard let sing else { return }
        startPoint = p; startView = sing.view
        if let h = hit(p) {
            let i = h.0, edge = h.1
            if !sing.selection.contains(i) { sing.selection = [i] }
            let c = sing.clip
            mode = edge ? .resize : .move
            startBeat = beat(p.x, startView); startPitch = pitch(p.y, startView); anchor = c.notes[i].start
            originals = sing.selection.filter { $0 < c.notes.count }.map { ($0, c.notes[$0].start, c.notes[$0].length, c.notes[$0].pitch) }
        } else { mode = .pan }
    }

    func dragChanged(_ p: CGPoint) {
        guard let sing else { return }
        switch mode {
        case .pan:
            var vp = startView
            vp.x0 -= Double(p.x - startPoint.x) / vp.ppb
            vp.top += Double(p.y - startPoint.y) / vp.pps
            clamp(&vp); sing.view = vp
        case .move:
            var c = sing.clip
            let db = snapped(anchor + beat(p.x, startView) - startBeat) - anchor, dp = pitch(p.y, startView) - startPitch
            for (k, s, _, pt) in originals where k < c.notes.count {
                c.notes[k].start = max(0, min(c.lengthBeats - 1.0 / 32, s + db))
                c.notes[k].pitch = max(24, min(108, pt + dp))
            }
            sing.clip = c
        case .resize:
            var c = sing.clip
            let step = sing.snap > 0 ? sing.snap : 1.0 / 32
            for (k, _, l, _) in originals where k < c.notes.count {
                c.notes[k].length = max(step, ((l + beat(p.x, startView) - startBeat) / step).rounded() * step)
                sing.lastLength = c.notes[k].length
            }
            sing.clip = c
        case .none: break
        }
    }

    func dragEnded() { mode = .none; originals = [] }

    // two fingers: pan with the midpoint, zoom along the axis the fingers spread on
    func pinchBegan(mid: CGPoint) { pinchStart = v; pinchMid = mid }
    func pinchChanged(mid: CGPoint, sx: Double, sy: Double) {
        guard let sing else { return }
        let s = pinchStart
        let beatAt = s.x0 + (Double(pinchMid.x) - RollViewport.gutter) / s.ppb
        let pitchAt = s.top - (Double(pinchMid.y) - RollViewport.ruler) / s.pps
        var vp = s
        vp.ppb = s.ppb * sx; vp.pps = s.pps * sy
        clamp(&vp)
        vp.x0 = beatAt - (Double(mid.x) - RollViewport.gutter) / vp.ppb
        vp.top = pitchAt + (Double(mid.y) - RollViewport.ruler) / vp.pps
        clamp(&vp); sing.view = vp
    }

    func scroll(dx: Double, dy: Double) {
        guard let sing else { return }
        var vp = sing.view
        vp.x0 += dx / vp.ppb; vp.top -= dy / vp.pps
        clamp(&vp); sing.view = vp
    }

    func zoom(sx: Double, sy: Double, at point: CGPoint?) {
        guard let sing else { return }
        let p = point ?? CGPoint(x: RollViewport.gutter + (Double(size.width) - RollViewport.gutter) / 2, y: RollViewport.ruler + (Double(size.height) - RollViewport.ruler) / 2)
        var vp = sing.view
        let b = beat(p.x, vp), pt = vp.top - (Double(p.y) - RollViewport.ruler) / vp.pps
        vp.ppb *= sx; vp.pps *= sy
        clamp(&vp)
        vp.x0 = b - (Double(p.x) - RollViewport.gutter) / vp.ppb
        vp.top = pt + (Double(p.y) - RollViewport.ruler) / vp.pps
        clamp(&vp); sing.view = vp
    }

    func fit() {
        guard let sing else { return }
        var vp = sing.view
        let w = max(200, Double(size.width)), h = max(120, Double(size.height))
        vp.ppb = max(12, (w - RollViewport.gutter) / sing.clip.lengthBeats); vp.x0 = 0
        let notes = sing.clip.notes
        if let lo = notes.map(\.pitch).min(), let hi = notes.map(\.pitch).max() {
            vp.pps = max(8, min(24, (h - RollViewport.ruler) / Double(max(12, hi - lo + 5))))
            vp.top = Double(hi) + max(2, ((h - RollViewport.ruler) / vp.pps - Double(hi - lo + 1)) / 2)
        } else { vp.pps = 14; vp.top = 79 }
        clamp(&vp); sing.view = vp
    }

    func delete(_ indices: Set<Int>) {
        guard let sing, !indices.isEmpty else { return }
        var c = sing.clip
        c.notes = c.notes.enumerated().filter { !indices.contains($0.offset) }.map(\.element)
        sing.selection = []
        sing.clip = c
    }
    func deleteSelection() { if let s = sing?.selection { delete(s) } }

    func nudge(pitch dp: Int, beats db: Double) {
        guard let sing, !sing.selection.isEmpty else { return }
        var c = sing.clip
        for i in sing.selection where i < c.notes.count {
            c.notes[i].pitch = max(24, min(108, c.notes[i].pitch + dp))
            c.notes[i].start = max(0, c.notes[i].start + db)
        }
        sing.clip = c
    }
}

struct PianoRollCanvas: View {
    @ObservedObject var sing: SingStore
    let size: CGSize

    var body: some View {
        let labels = sing.labels()
        Canvas { g, sz in
            let vp = sing.view, c = sing.clip, gut = RollViewport.gutter, rul = RollViewport.ruler
            let W = Double(sz.width), H = Double(sz.height)
            let bx = { (b: Double) in gut + (b - vp.x0) * vp.ppb }
            let py = { (p: Int) in rul + (vp.top - Double(p)) * vp.pps }
            g.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(Theme.well))
            let pLo = Int(floor(vp.top - (H - rul) / vp.pps)), pHi = Int(ceil(vp.top))
            let rows = Array(stride(from: max(0, pLo), through: min(127, pHi), by: 1))
            for p in rows {
                let y = py(p), pc = ((p % 12) + 12) % 12
                if [1, 3, 6, 8, 10].contains(pc) { g.fill(Path(CGRect(x: gut, y: y, width: W - gut, height: vp.pps)), with: .color(.black.opacity(0.18))) }
                g.fill(Path(CGRect(x: gut, y: y + vp.pps - 1, width: W - gut, height: 1)), with: .color(.white.opacity(pc == 0 ? 0.10 : 0.03)))
            }
            let sub = vp.ppb > 140 ? 0.25 : (vp.ppb > 60 ? 0.5 : 1)
            var b = floor(vp.x0 / sub) * sub
            let bEnd = vp.x0 + (W - gut) / vp.ppb
            while b <= bEnd {
                let x = bx(b)
                if x >= gut {
                    let bar = abs(b.truncatingRemainder(dividingBy: 4)) < 1e-6, beat = abs(b.truncatingRemainder(dividingBy: 1)) < 1e-6
                    g.fill(Path(CGRect(x: x, y: rul, width: 1, height: H - rul)), with: .color(bar ? Theme.silk.opacity(0.55) : (beat ? Theme.track : .white.opacity(0.05))))
                }
                b += sub
            }
            let xe = bx(c.lengthBeats)
            if xe < W { g.fill(Path(CGRect(x: max(gut, xe), y: rul, width: W - max(gut, xe), height: H - rul)), with: .color(.black.opacity(0.35))) }
            let order = c.notes.indices.sorted { c.notes[$0].start < c.notes[$1].start }
            for (k, i) in order.enumerated() {
                let n = c.notes[i], x = bx(n.start), w = max(3, n.length * vp.ppb), y = py(n.pitch)
                if x > W || x + w < gut { continue }
                if n.glide, k > 0 {
                    let pn = c.notes[order[k - 1]]
                    var path = Path()
                    let x0 = min(bx(pn.start + pn.length), x), y0 = py(pn.pitch) + vp.pps / 2
                    path.move(to: CGPoint(x: x0, y: y0))
                    path.addCurve(to: CGPoint(x: x + 2, y: y + vp.pps / 2), control1: CGPoint(x: x - 10, y: y0), control2: CGPoint(x: x0 + 10, y: y + vp.pps / 2))
                    g.stroke(path, with: .color(Theme.amber), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                }
                let sel = sing.selection.contains(i)
                let rect = CGRect(x: x + 0.5, y: y + 1, width: w - 1, height: vp.pps - 2)
                let shape = Path(roundedRect: rect, cornerRadius: 3)
                g.fill(shape, with: .color((sel ? Theme.magenta : Theme.cyan).opacity(0.35 + 0.6 * n.velocity)))
                g.stroke(shape, with: .color(sel ? .white : .black.opacity(0.5)), lineWidth: sel ? 1.5 : 1)
                if n.vibrato > 0.01, w > 12 {
                    var wave = Path()
                    let amp = min(vp.pps * 0.3, 2 + n.vibrato * 4), yy = y + vp.pps - 3.5
                    var xx = x + 4
                    wave.move(to: CGPoint(x: xx, y: yy))
                    while xx < x + w - 3 { wave.addLine(to: CGPoint(x: xx, y: yy - amp * 0.5 * (1 + sin((xx - x) * 0.6)))); xx += 1 }
                    g.stroke(wave, with: .color(.white.opacity(0.85)), lineWidth: 1.2)
                }
                if w > 14, vp.pps >= 10, i < labels.count {
                    var inner = g
                    inner.clip(to: Path(CGRect(x: x, y: y, width: w - 3, height: vp.pps)))
                    inner.draw(Text(labels[i]).font(.system(size: 11, weight: .semibold)).foregroundColor(Color(white: 0.03)),
                               at: CGPoint(x: x + 4, y: y + vp.pps / 2), anchor: .leading)
                }
            }
            for p in rows {
                let y = py(p), pc = ((p % 12) + 12) % 12, black = [1, 3, 6, 8, 10].contains(pc)
                g.fill(Path(CGRect(x: 0, y: y, width: gut - 2, height: vp.pps - 1)), with: .color(black ? Color(white: 0.1) : Color(white: 0.86)))
                if pc == 0 || vp.pps >= 16 {
                    g.draw(Text(noteName(p)).font(.system(size: 10, weight: .semibold)).foregroundColor(black ? Color(white: 0.8) : Color(white: 0.07)),
                           at: CGPoint(x: 4, y: y + vp.pps / 2), anchor: .leading)
                }
            }
            g.fill(Path(CGRect(x: 0, y: 0, width: W, height: rul)), with: .color(Theme.panel))
            var bar = max(0, floor(vp.x0 / 4) * 4)
            while bar <= bEnd {
                let x = bx(bar)
                if x >= gut {
                    g.fill(Path(CGRect(x: x, y: 12, width: 1, height: rul - 12)), with: .color(Theme.text))
                    g.draw(Text("\(Int(bar / 4) + 1)").font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.text), at: CGPoint(x: x + 3, y: 7), anchor: .leading)
                }
                bar += 4
            }
            if sing.playing == sing.selected {
                let ph = c.loop ? sing.position.truncatingRemainder(dividingBy: c.lengthBeats) : min(sing.position, c.lengthBeats)
                let x = bx(ph)
                if x >= gut, x <= W { g.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: H)), with: .color(Theme.lime)) }
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

// MARK: Gesture surfaces

#if os(iOS)
struct RollGestureSurface: UIViewRepresentable {
    let ctl: RollController

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        let drag = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.drag(_:)))
        drag.maximumNumberOfTouches = 1
        let pan2 = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.twoFinger(_:)))
        pan2.minimumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.twoFinger(_:)))
        for g in [tap, drag, pan2, pinch] as [UIGestureRecognizer] { g.delegate = context.coordinator; v.addGestureRecognizer(g) }
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.ctl = ctl }
    func makeCoordinator() -> Coordinator { Coordinator(ctl: ctl) }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var ctl: RollController
        private var spread0 = CGSize.zero
        private var active = false
        init(ctl: RollController) { self.ctl = ctl }

        // all together: a second finger landing during a one-finger drag hands over to pan and zoom
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func tap(_ g: UITapGestureRecognizer) { ctl.tap(g.location(in: g.view)) }

        @objc func drag(_ g: UIPanGestureRecognizer) {
            let p = g.location(in: g.view)
            if active { ctl.dragEnded(); return }   // two fingers are down: they pan and zoom instead
            switch g.state {
            case .began: ctl.dragBegan(CGPoint(x: p.x - g.translation(in: g.view).x, y: p.y - g.translation(in: g.view).y)); ctl.dragChanged(p)
            case .changed: ctl.dragChanged(p)
            default: ctl.dragEnded()
            }
        }

        @objc func twoFinger(_ g: UIGestureRecognizer) {
            guard let view = g.view else { return }
            if g.numberOfTouches < 2 {
                if g.state == .ended || g.state == .cancelled { active = false }
                return
            }
            let a = g.location(ofTouch: 0, in: view), b = g.location(ofTouch: 1, in: view)
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let spread = CGSize(width: abs(a.x - b.x), height: abs(a.y - b.y))
            if !active || g.state == .began {
                active = true; spread0 = spread; ctl.dragEnded(); ctl.pinchBegan(mid: mid); return
            }
            if g.state == .ended || g.state == .cancelled { active = false; return }
            // zoom along the axis the fingers spread on
            let sx = spread0.width > 40 ? Double(spread.width / spread0.width) : 1
            let sy = spread0.height > 40 ? Double(spread.height / spread0.height) : 1
            ctl.pinchChanged(mid: mid, sx: sx, sy: sy)
        }
    }
}
#else
struct RollGestureSurface: NSViewRepresentable {
    let ctl: RollController
    func makeNSView(context: Context) -> RollNSView { let v = RollNSView(); v.ctl = ctl; return v }
    func updateNSView(_ nsView: RollNSView, context: Context) { nsView.ctl = ctl }
}

final class RollNSView: NSView {
    var ctl: RollController?
    private var down: CGPoint?
    private var dragging = false
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(e.locationInWindow, from: nil)
        down = p; dragging = false
        if e.clickCount == 2, let h = ctl?.hit(p) { ctl?.delete([h.0]); down = nil }
    }
    override func mouseDragged(with e: NSEvent) {
        guard let start = down else { return }
        let p = convert(e.locationInWindow, from: nil)
        if !dragging, hypot(p.x - start.x, p.y - start.y) > 3 { dragging = true; ctl?.dragBegan(start) }
        if dragging { ctl?.dragChanged(p) }
    }
    override func mouseUp(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if dragging { ctl?.dragEnded() } else if down != nil, e.clickCount < 2 { ctl?.tap(p, extend: e.modifierFlags.contains(.shift)) }
        down = nil; dragging = false
    }
    override func scrollWheel(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if e.modifierFlags.contains(.option) { ctl?.zoom(sx: 1, sy: exp(Double(e.scrollingDeltaY) * 0.01), at: p) }
        else if e.modifierFlags.contains(.command) { ctl?.zoom(sx: exp(Double(e.scrollingDeltaY) * 0.01), sy: 1, at: p) }
        else { ctl?.scroll(dx: -Double(e.scrollingDeltaX), dy: -Double(e.scrollingDeltaY)) }
    }
    override func magnify(with e: NSEvent) { ctl?.zoom(sx: 1 + Double(e.magnification), sy: 1, at: convert(e.locationInWindow, from: nil)) }
    override func keyDown(with e: NSEvent) {
        let snap = ctl?.sing?.snap ?? 0.25
        let step = snap > 0 ? snap : 0.125
        switch e.keyCode {
        case 51, 117: ctl?.deleteSelection()
        case 126: ctl?.nudge(pitch: e.modifierFlags.contains(.shift) ? 12 : 1, beats: 0)
        case 125: ctl?.nudge(pitch: e.modifierFlags.contains(.shift) ? -12 : -1, beats: 0)
        case 124: ctl?.nudge(pitch: 0, beats: step)
        case 123: ctl?.nudge(pitch: 0, beats: -step)
        default: super.keyDown(with: e)
        }
    }
}
#endif
