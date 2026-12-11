// Vektur Vocal - Studio page (analyser, EQ, microphone, de-esser, pop tamer, output) and FX page
// Dream Music Temple
import SwiftUI

struct StudioView: View {
    let store: ParamStore
    @ObservedObject var liveInput: LiveInputModel

    var body: some View {
        VStack(spacing: 8) {
            Panel(title: "Equaliser and spectrum", accent: Theme.cyan, trailing: "Drag a band to move it") {
                SpectrumEQView(store: store)
                    .frame(height: 220)
                HStack(spacing: 14) {
                    PillToggle(model: store.g("eq_on"), label: "EQ", minWidth: 60)
                    legend("Spectrum", Theme.cyan)
                    legend("EQ curve", Theme.magenta)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(0..<6, id: \.self) { band in
                            EQBand(store: store, band: band)
                        }
                    }
                }
            }

            MasonryLayout(minColumnWidth: 320) {
                Panel(title: "Microphone model", accent: Theme.amber, trailing: "Dry signal") {
                    ChoiceMenu(model: store.g("mic_model"), color: Theme.amber)
                    FlowLayout(spacing: 6) {
                        Knob(model: store.g("mic_prox"), label: "Proximity", color: Theme.amber)
                        Knob(model: store.g("mic_drive"), label: "Drive", color: Theme.amber)
                    }
                }

                Panel(title: "Speaker model", accent: Theme.magenta, trailing: "Played back through") {
                    ChoiceMenu(model: store.g("spk_model"), color: Theme.magenta)
                    FlowLayout(spacing: 6) {
                        Knob(model: store.g("spk_drive"), label: "Drive", color: Theme.magenta)
                        Knob(model: store.g("spk_mix"), label: "Mix", color: Theme.magenta)
                    }
                    Text("Sends the voice through a speaker or cabinet: from studio monitors and hi-fi to guitar cab, megaphone, old TV and a spinning rotary speaker. Mix blends the speaker with the direct sound. Off bypasses it.")
                        .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
                }

                Panel(title: "De-esser", accent: Theme.lime) {
                    FlowLayout(spacing: 6) {
                        PillToggle(model: store.g("deess_on"), label: "On", color: Theme.lime, minWidth: 60)
                        Knob(model: store.g("deess_freq"), label: "Freq", color: Theme.lime)
                        Knob(model: store.g("deess_thresh"), label: "Thresh", color: Theme.lime)
                        Knob(model: store.g("deess_range"), label: "Range", color: Theme.lime)
                    }
                    TimelineView(.periodic(from: .now, by: 0.05)) { _ in
                        let reduction = CGFloat(store.audioUnit.bridge.deEsserReduction)
                        HStack(spacing: 8) {
                            Text("GR").font(Theme.label(9)).foregroundColor(Theme.dim)
                            MeterBar(value: reduction / 24, color: Theme.lime, reversed: true)
                            Text(String(format: "-%.1f dB", reduction)).font(Theme.mono(10)).frame(width: 60, alignment: .trailing)
                        }
                    }
                }

                Panel(title: "Pop tamer", accent: Theme.magenta) {
                    FlowLayout(spacing: 6) {
                        PillToggle(model: store.g("pop_on"), label: "On", color: Theme.magenta, minWidth: 60)
                        Knob(model: store.g("pop_cutoff"), label: "Cutoff", color: Theme.magenta)
                        Knob(model: store.g("pop_sens"), label: "Sens", color: Theme.magenta)
                    }
                    Text("Holds back sudden low-frequency thumps on note starts and plosive sounds.")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Panel(title: "Audio input", accent: Theme.lime) {
                    FlowLayout(spacing: 8) {
                        if liveInput.available {
                            Button { liveInput.set(!liveInput.isOn) } label: {
                                LEDButtonFace(label: "Live input", on: liveInput.isOn, color: Theme.lime, minWidth: 120)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Live input")
                            .accessibilityValue(liveInput.isOn ? "On" : "Off")
                        }
                        Knob(model: store.g("input_level"), label: "Input level", color: Theme.lime)
                    }
                    Text(inputHelp)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Panel(title: "Output", accent: Theme.cyan) {
                    TimelineView(.periodic(from: .now, by: 0.05)) { _ in
                        let bridge = store.audioUnit.bridge
                        VStack(spacing: 5) {
                            meterRow("L", CGFloat(bridge.peakLeft))
                            meterRow("R", CGFloat(bridge.peakRight))
                        }
                    }
                    FlowLayout(spacing: 6) {
                        Knob(model: store.g("master"), label: "Master")
                        PillToggle(model: store.g("limiter_on"), label: "Limiter", color: Theme.magenta, minWidth: 90)
                    }
                }
            }
        }
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(name).font(.system(size: 11)).foregroundColor(Theme.text.opacity(0.75))
        }
    }

    private func meterRow(_ name: String, _ peak: CGFloat) -> some View {
        // -60 dB ... 0 dB across the bar
        let db = 20 * log10(max(peak, 0.000001))
        return HStack(spacing: 8) {
            Text(name).font(Theme.mono(10)).foregroundColor(Theme.dim).frame(width: 12)
            MeterBar(value: (db + 60) / 60, color: peak > 0.89 ? Theme.magenta : Theme.lime)
            Text(String(format: "%.1f dB", db)).font(Theme.mono(10)).frame(width: 64, alignment: .trailing)
        }
    }
}

private struct EQBand: View {
    let store: ParamStore
    let band: Int

    var body: some View {
        let id = "eq\(band + 1)_"
        let names = ["Low cut", "Bell 2", "Bell 3", "Bell 4", "Bell 5", "High shelf"]
        VStack(spacing: 6) {
            Text(names[band].uppercased()).font(Theme.label(9)).foregroundColor(Theme.magenta)
            HStack(spacing: 2) {
                Knob(model: store.g(id + "freq"), label: "Freq", color: Theme.magenta, size: 40)
                if band != 0 {
                    Knob(model: store.g(id + "gain"), label: "Gain", color: Theme.magenta, size: 40)
                }
                Knob(model: store.g(id + "q"), label: "Q", color: Theme.magenta, size: 40)
            }
        }
        .padding(8)
        .background(Theme.control.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// Live spectrum with the EQ response drawn over it. Band handles can be dragged.
struct SpectrumEQView: View {
    let store: ParamStore
    @AppStorage(SettingsKey.analyser) private var analyserOn = true
    @State private var dragBand: Int?

    private static let lowHz: Float = 30
    private static let highHz: Float = 20_000
    private static let rangeDb: CGFloat = 18

    private static func x(_ hz: Float, _ width: CGFloat) -> CGFloat {
        CGFloat(log(hz / lowHz) / log(highHz / lowHz)) * width
    }
    private static func hz(_ x: CGFloat, _ width: CGFloat) -> Float {
        lowHz * pow(highHz / lowHz, Float(max(0, min(1, x / max(1, width)))))
    }
    private static func y(_ db: CGFloat, _ height: CGFloat) -> CGFloat {
        height * 0.5 - db / rangeDb * height * 0.5
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                Canvas { context, size in
                    _ = timeline.date
                    draw(&context, size)
                }
            }
            .background(Theme.well)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in drag(g.location, geo.size) }
                    .onEnded { _ in dragBand = nil }
            )
        }
        .accessibilityLabel("Spectrum analyser and equaliser curve")
    }

    private func drag(_ location: CGPoint, _ size: CGSize) {
        if dragBand == nil {
            var best = 0
            var bestDistance = CGFloat.greatestFiniteMagnitude
            for band in 0..<6 {
                let fx = Self.x(store.g("eq\(band + 1)_freq").value, size.width)
                let d = abs(fx - location.x)
                if d < bestDistance { bestDistance = d; best = band }
            }
            dragBand = best
        }
        guard let band = dragBand else { return }
        store.g("eq\(band + 1)_freq").set(Self.hz(location.x, size.width))
        if band != 0 {
            let db = (size.height * 0.5 - location.y) / (size.height * 0.5) * Self.rangeDb
            store.g("eq\(band + 1)_gain").set(Float(db))
        }
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let bridge = store.audioUnit.bridge
        // grid
        var grid = Path()
        for hz in [50, 100, 200, 500, 1000, 2000, 5000, 10000] as [Float] {
            let gx = Self.x(hz, size.width)
            grid.move(to: CGPoint(x: gx, y: 0)); grid.addLine(to: CGPoint(x: gx, y: size.height))
        }
        for db in [-12, -6, 6, 12] as [CGFloat] {
            let gy = Self.y(db, size.height)
            grid.move(to: CGPoint(x: 0, y: gy)); grid.addLine(to: CGPoint(x: size.width, y: gy))
        }
        context.stroke(grid, with: .color(Theme.border), lineWidth: 1)
        var zero = Path()
        zero.move(to: CGPoint(x: 0, y: size.height * 0.5)); zero.addLine(to: CGPoint(x: size.width, y: size.height * 0.5))
        context.stroke(zero, with: .color(Theme.track), lineWidth: 1)

        // spectrum, -84 dB at the bottom to 0 dB at the top
        if analyserOn {
            let bins = 96
            var mags = [Float](repeating: -96, count: bins)
            mags.withUnsafeMutableBufferPointer { buffer in
                if let base = buffer.baseAddress { bridge.spectrum(base, bins: bins) }
            }
            var spectrum = Path()
            spectrum.move(to: CGPoint(x: 0, y: size.height))
            for i in 0..<bins {
                let px = (CGFloat(i) + 0.5) / CGFloat(bins) * size.width
                let level = max(0, min(1, (CGFloat(mags[i]) + 84) / 84))
                spectrum.addLine(to: CGPoint(x: px, y: size.height * (1 - level)))
            }
            spectrum.addLine(to: CGPoint(x: size.width, y: size.height))
            spectrum.closeSubpath()
            context.fill(spectrum, with: .color(Theme.cyan.opacity(0.16)))
            context.stroke(spectrum, with: .color(Theme.cyan), lineWidth: 1.5)
        }

        // EQ response
        let points = 128
        var freqs = [Float](repeating: 0, count: points)
        for i in 0..<points { freqs[i] = Self.hz(CGFloat(i) / CGFloat(points - 1) * size.width, size.width) }
        var response = [Float](repeating: 0, count: points)
        freqs.withUnsafeBufferPointer { f in
            response.withUnsafeMutableBufferPointer { r in
                if let fb = f.baseAddress, let rb = r.baseAddress {
                    bridge.eqResponse(forFrequencies: fb, output: rb, count: points)
                }
            }
        }
        var curve = Path()
        for i in 0..<points {
            let pt = CGPoint(x: CGFloat(i) / CGFloat(points - 1) * size.width,
                             y: Self.y(CGFloat(max(-24, min(24, response[i]))), size.height))
            if i == 0 { curve.move(to: pt) } else { curve.addLine(to: pt) }
        }
        context.stroke(curve, with: .color(Theme.magenta), lineWidth: 2.5)

        // band handles
        for band in 0..<6 {
            let hz = store.g("eq\(band + 1)_freq").value
            let gain = band == 0 ? Float(0) : store.g("eq\(band + 1)_gain").value
            let centre = CGPoint(x: Self.x(hz, size.width), y: Self.y(CGFloat(gain), size.height))
            let rect = CGRect(x: centre.x - 11, y: centre.y - 11, width: 22, height: 22)
            context.fill(Path(ellipseIn: rect), with: .color(dragBand == band ? Theme.magenta : Theme.well))
            context.stroke(Path(ellipseIn: rect), with: .color(Theme.magenta), lineWidth: 2)
            context.draw(Text("\(band + 1)").font(Theme.mono(11, weight: .semibold)).foregroundColor(Theme.text), at: centre)
        }
    }
}

extension StudioView {
    fileprivate var inputHelp: String {
        if liveInput.available {
            return "Live input plays your microphone or audio interface through the studio chain, and Vocoder layers set to Audio input sing with it. Use headphones to avoid feedback."
        }
        if store.audioUnit.isEffect {
            return "Audio from the host track passes through the studio chain at this level. Vocoder layers set to Audio input use it as their voice."
        }
        return "This is the instrument version, which has no audio input. To process audio, load Vektur Vocal FX on an audio track instead."
    }
}

struct FXView: View {
    @ObservedObject var store: ParamStore

    var body: some View {
        VStack(spacing: 8) {
            ChainPanel(store: store)
            MasonryLayout(minColumnWidth: 340) {
                Panel(title: "Chorus", accent: Theme.cyan, trailing: "Ensemble") {
                    FlowLayout(spacing: 8) {
                        PillToggle(model: store.g("chorus_on"), label: "On", minWidth: 60)
                        ChoiceMenu(model: store.g("chorus_mode"), title: "Mode").frame(width: 110)
                        Knob(model: store.g("chorus_mix"), label: "Mix")
                    }
                    note("A two-mode bucket-brigade style ensemble. I is slow and wide, II is faster, I + II is a quick shimmer. Turns a single voice into a section.")
                }

                SpectralPanel(store: store, mode: store.g("spectral_mode"))

                Panel(title: "Granular", accent: Theme.lime) {
                    FlowLayout(spacing: 6) {
                        PillToggle(model: store.g("granular_on"), label: "On", color: Theme.lime, minWidth: 60)
                        Knob(model: store.g("granular_size"), label: "Size", color: Theme.lime)
                        Knob(model: store.g("granular_density"), label: "Density", color: Theme.lime)
                        Knob(model: store.g("granular_pitch"), label: "Pitch", color: Theme.lime)
                        Knob(model: store.g("granular_spray"), label: "Spray", color: Theme.lime)
                        Knob(model: store.g("granular_reverse"), label: "Reverse", color: Theme.lime)
                        Knob(model: store.g("granular_mix"), label: "Mix", color: Theme.lime)
                    }
                    note("Plays up to 32 short grains taken from the last three seconds. Spray scatters them in time and across the stereo field; Reverse is the chance of a grain playing backwards.")
                }

                Panel(title: "Glitch", accent: Theme.amber) {
                    FlowLayout(spacing: 6) {
                        PillToggle(model: store.g("glitch_on"), label: "On", color: Theme.amber, minWidth: 60)
                        ChoiceMenu(model: store.g("glitch_div"), color: Theme.amber, title: "Every").frame(width: 90)
                        Knob(model: store.g("glitch_chance"), label: "Chance", color: Theme.amber)
                        Knob(model: store.g("glitch_crush"), label: "Crush", color: Theme.amber)
                        Knob(model: store.g("glitch_mix"), label: "Mix", color: Theme.amber)
                    }
                    note("On each beat division a glitch may fire: a stutter repeat, a reverse, a tape stop or a gate chop. Crush lowers the bit depth and sample rate. Follows the host tempo.")
                }

                Panel(title: "Haas", accent: Theme.magenta) {
                    FlowLayout(spacing: 8) {
                        PillToggle(model: store.g("haas_on"), label: "On", color: Theme.magenta, minWidth: 60)
                        Knob(model: store.g("haas_time"), label: "Width", color: Theme.magenta, size: 56)
                    }
                    note("Delays the right channel by up to 40 ms so the sound spreads wide. Keep it under about 15 ms if the mix may be heard in mono.")
                }

                Panel(title: "Delay", accent: Theme.cyan) {
                    FlowLayout(spacing: 8) {
                        PillToggle(model: store.g("delay_on"), label: "On", minWidth: 60)
                        ChoiceMenu(model: store.g("delay_type"), title: "Type").frame(width: 150)
                        ChoiceMenu(model: store.g("delay_sync"), title: "Sync").frame(width: 150)
                    }
                    FlowLayout(spacing: 6) {
                        Knob(model: store.g("delay_time"), label: "Time")
                        Knob(model: store.g("delay_feedback"), label: "Feedback")
                        Knob(model: store.g("delay_tone"), label: "Tone")
                        Knob(model: store.g("delay_mix"), label: "Mix")
                    }
                    note("Tape wobbles and saturates. Ping-pong bounces left and right. Bucket is dark and gritty. Formant passes each echo through a moving vowel. When Sync is set, Time follows the host tempo.")
                }

                Panel(title: "Reverb", accent: Theme.magenta) {
                    FlowLayout(spacing: 8) {
                        PillToggle(model: store.g("reverb_on"), label: "On", color: Theme.magenta, minWidth: 60)
                        ChoiceMenu(model: store.g("reverb_type"), color: Theme.magenta, title: "Type").frame(width: 170)
                    }
                    FlowLayout(spacing: 6) {
                        Knob(model: store.g("reverb_predelay"), label: "Pre-delay", color: Theme.magenta)
                        Knob(model: store.g("reverb_decay"), label: "Decay", color: Theme.magenta)
                        Knob(model: store.g("reverb_size"), label: "Size", color: Theme.magenta)
                        Knob(model: store.g("reverb_damp"), label: "Damping", color: Theme.magenta)
                        Knob(model: store.g("reverb_mix"), label: "Mix", color: Theme.magenta)
                    }
                    note("Plate, Chamber, Hall, Spring, Shimmer (adds an octave above the tail) and Cathedral.")
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
    }
}

/// Spectral panel: the Amount knob changes meaning with the mode, so its label and readout follow it.
private struct SpectralPanel: View {
    let store: ParamStore
    @ObservedObject var mode: ParamModel

    var body: some View {
        let m = Int(mode.value.rounded())
        let label = ["Smear", "Shift", "Robot", "Whisper", "Threshold"][max(0, min(4, m))]
        let shiftFormat: (Float) -> String = { v in String(format: "%+.1f st", (v - 0.5) * 48) }
        let format: ((Float) -> String)? = m == 1 ? shiftFormat : nil
        Panel(title: "Spectral", accent: Theme.magenta) {
            FlowLayout(spacing: 6) {
                PillToggle(model: store.g("spectral_on"), label: "On", color: Theme.magenta, minWidth: 60)
                ChoiceMenu(model: mode, color: Theme.magenta, title: "Mode").frame(width: 120)
                Knob(model: store.g("spectral_amount"), label: label, color: Theme.magenta, format: format)
                PillToggle(model: store.g("spectral_freeze"), label: "Freeze", color: Theme.cyan, minWidth: 84)
                Knob(model: store.g("spectral_mix"), label: "Mix", color: Theme.magenta)
            }
            Text("Works on the sound's frequency spectrum. Blur smears it over time, Shift moves every partial up or down without changing speed, Robot and Whisper replace the phase, Gate keeps only the strongest partials. Freeze holds the current spectrum. Adds 21 ms of delay while on.")
                .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The signal chain in processing order. Move modules up and down; the limiter always stays last.
private struct ChainPanel: View {
    @ObservedObject var store: ParamStore

    var body: some View {
        Panel(title: "Signal chain", accent: Theme.lime, trailing: "Layers → chain → limiter") {
            FlowLayout(spacing: 6) {
                ForEach(Array(store.chain.enumerated()), id: \.element) { index, module in
                    ChainSlot(store: store, module: module, index: index, count: store.chain.count)
                }
            }
            HStack {
                Text("Effects run left to right, top row first. Use the arrows to move a module earlier or later. For example, put Glitch after Delay to cut up the echoes, or Granular before Reverb to blur the grains together.")
                    .font(.system(size: 11)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                ActionButton(title: "Default order", compact: true) { store.setChain(ChainModule.defaultOrder) }
            }
        }
    }
}

private struct ChainSlot: View {
    @ObservedObject var store: ParamStore
    let module: ChainModule
    let index: Int
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            Text("\(index + 1)").font(Theme.mono(10)).foregroundColor(Theme.dim).frame(width: 16)
            if let id = module.switchIdentifier {
                ChainSwitch(model: store.g(id), name: module.name)
            } else if let id = module.modelIdentifier {
                ModelIndicator(model: store.g(id), name: module.name)
            }
            VStack(spacing: 2) {
                arrow("chevron.left", enabled: index > 0) { store.move(module, by: -1) }
                    .accessibilityLabel("Move \(module.name) earlier")
                arrow("chevron.right", enabled: index < count - 1) { store.move(module, by: 1) }
                    .accessibilityLabel("Move \(module.name) later")
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 5).fill(Theme.well))
    }

    private func arrow(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                .frame(width: 28, height: 19)
                .foregroundColor(enabled ? Theme.text : Theme.track)
                .background(RoundedRectangle(cornerRadius: 3).fill(Theme.control))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

private struct ChainSwitch: View {
    @ObservedObject var model: ParamModel
    let name: String
    var body: some View {
        Button { model.isOn.toggle() } label: {
            LEDButtonFace(label: name, on: model.isOn, color: Theme.lime, minWidth: 104, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(model.isOn ? "On" : "Off")
    }
}

/// Microphone and speaker have no on switch: they are bypassed by choosing Off on the Studio page.
private struct ModelIndicator: View {
    @ObservedObject var model: ParamModel
    let name: String
    var body: some View {
        LEDButtonFace(label: name, on: model.value > 0.5, color: Theme.lime, minWidth: 104, height: 40)
            .accessibilityLabel("\(name) model")
            .accessibilityValue(model.display)
    }
}
