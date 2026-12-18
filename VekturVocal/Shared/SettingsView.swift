// Vektur Vocal - settings: quality, audio input, display, MIDI, user manual, about
// Dream Music Temple
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

struct SettingsView: View {
    let audioUnit: VectaVocalAudioUnit
    @ObservedObject var mod: ModulationStore
    @ObservedObject var liveInput: LiveInputModel
    let isPlugin: Bool
    @Environment(\.dismiss) private var dismiss

    // Quality and polyphony belong to this instance (hosts save them with the project); the last choice also
    // becomes the starting value for new instances.
    @State private var quality = 2
    @State private var polyphony = 8
    @State private var tuning = 0
    @AppStorage(SettingsKey.analyser) private var analyser = true
    @AppStorage(SettingsKey.showKeyboard) private var showKeyboard = true
    @ObservedObject private var theme = ThemeModel.shared

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private var format: String {
        guard isPlugin else { return "Standalone app with Audio Unit v3 instrument and effect" }
        return audioUnit.isEffect ? "Audio Unit v3 music effect" : "Audio Unit v3 instrument"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Quality", selection: $quality) {
                        Text("Eco").tag(0)
                        Text("Standard").tag(1)
                        Text("High").tag(2)
                        Text("Ultra").tag(3)
                    }
                    .onChange(of: quality) { newValue in
                        audioUnit.quality = newValue
                        UserDefaults.standard.set(newValue, forKey: SettingsKey.quality)
                    }
                    Stepper("Polyphony: \(polyphony) notes", value: $polyphony, in: 1...16)
                        .onChange(of: polyphony) { newValue in
                            audioUnit.polyphony = newValue
                        }
                } header: {
                    Text("Sound quality")
                } footer: {
                    Text("Higher quality updates pitch, vowel shape and filters more often: every 64 samples on Eco, 32 on Standard, 16 on High and 8 on Ultra. Eco also runs the Articulatory engine at the host sample rate instead of twice the rate, which roughly halves its processor use. Lower the polyphony if you hear crackles. Each note plays every layer that is switched on. Polyphony is saved with each preset; quality stays the same for every preset.")
                }

                if liveInput.available {
                    Section {
                        Toggle("Live input", isOn: Binding(get: { liveInput.isOn }, set: { liveInput.set($0) }))
                    } header: {
                        Text("Audio input")
                    } footer: {
                        Text("Plays your microphone or audio interface through the studio chain, and lets Vocoder layers set to Audio input sing with it. Use headphones to avoid feedback; live input switches off if headphones are disconnected.")
                    }
                }

                Section {
                    ForEach(ThemeStyle.allCases) { style in
                        Button { theme.style = style } label: {
                            HStack(spacing: 12) {
                                ThemeSwatch(style: style)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.title).font(.system(size: 15, weight: .semibold))
                                    Text(style.blurb).font(.system(size: 12)).foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                                if theme.style == style { Image(systemName: "checkmark").foregroundColor(.accentColor) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(theme.style == style ? .isSelected : [])
                    }
                } header: {
                    Text("Interface design")
                } footer: {
                    Text("Each design has its own colours, panels and knobs. The choice is remembered on this device.")
                }

                Section("Display") {
                    Toggle("Spectrum analyser", isOn: $analyser)
                    Toggle("Performance strip and keyboard", isOn: $showKeyboard)
                }

                Section {
                    Picker("Tuning reference", selection: $tuning) {
                        Text("Standard 440 Hz (A = 440)").tag(0)
                        Text("432 Hz (A = 432)").tag(1)
                        Text("Special 528 Hz (C = 528, A = 444)").tag(2)
                    }
                    .onChange(of: tuning) { newValue in audioUnit.tuning = newValue }
                } header: {
                    Text("Master frequency")
                } footer: {
                    Text("Sets the pitch every note is tuned from. Standard is concert pitch. 432 Hz lowers everything by about a third of a semitone. Special 528 Hz tunes C to 528 Hz, which puts A at 444 Hz. Autotune, Scale lock and the extra voices follow it. Saved with each preset and with the host's project.")
                }

                Section {
                    HStack(spacing: 12) {
                        Button { dismiss(); mod.startLearn() } label: { Label("MIDI Learn", systemImage: "dot.radiowaves.left.and.right") }
                            .buttonStyle(.borderedProminent).tint(Theme.lime)
                        Button { dismiss(); mod.startUnlearn() } label: { Label("MIDI Unlearn", systemImage: "minus.circle") }
                            .buttonStyle(.bordered).tint(Theme.magenta)
                    }
                    ForEach(mod.midiMap.keys.sorted(), id: \.self) { cc in
                        HStack {
                            Text("CC \(cc)").font(Theme.mono(13, weight: .semibold))
                            Image(systemName: "arrow.right").foregroundColor(.secondary)
                            Text(mod.name(mod.midiMap[cc] ?? ""))
                            Spacer()
                            Button(role: .destructive) { mod.removeMapping(cc) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove CC \(cc)")
                        }
                    }
                    if !mod.midiMap.isEmpty {
                        Button("Clear all learned controllers", role: .destructive) { mod.clearMappings() }
                    }
                } header: {
                    Text("MIDI Learn")
                } footer: {
                    Text("MIDI Learn: press it, touch any dial or the vector pad, then move a knob or fader on your controller. The vector pad learns two controllers, X then Y. MIDI Unlearn: press it, then touch a control to remove its controller. Learned controllers work on every MIDI channel, are saved with host projects and are remembered for new instances.")
                }

                Section {
                    LabeledContent("Notes", value: "All channels, velocity sensitive")
                    LabeledContent("Pitch bend", value: "Per channel (MPE ready)")
                    LabeledContent("Mod wheel (CC 1)", value: "Vibrato depth")
                    LabeledContent("Pressure and CC 74", value: "Brightness")
                    LabeledContent("Sustain (CC 64)", value: "Hold notes")
                } header: {
                    Text("MIDI")
                } footer: {
                    Text(isPlugin
                         ? "MIDI comes from the host track. Every control is a host-automatable parameter."
                         : "The app listens to every connected MIDI source, including Bluetooth and network sessions set up in the system.")
                }

                Section {
                    ManualContents()
                } header: {
                    Text("User Manual")
                } footer: {
                    Text("Tap a heading to open or close it.")
                }

                Section("About") {
                    LabeledContent("Product", value: "Vektur Vocal")
                    LabeledContent("Version", value: version)
                    LabeledContent("Format", value: format)
                    LabeledContent("Developer", value: "Dream Music Temple")
                    LabeledContent("Sound design and presets", value: "DMT Cymatics")
                }

                Section {
                    AboutLink(title: "Email", value: "DMTcymatics@humanoid.net",
                              url: URL(string: "mailto:DMTcymatics@humanoid.net?subject=Vektur%20Vocal"), canOpen: !isPlugin)
                    AboutLink(title: "Website", value: "dreammusictemple.github.io/vektur-vocal.html",
                              url: URL(string: "https://dreammusictemple.github.io/vektur-vocal.html"), canOpen: !isPlugin)
                    AboutLink(title: "Privacy Policy", value: "dreammusictemple.github.io/privacy.html",
                              url: URL(string: "https://dreammusictemple.github.io/privacy.html"), canOpen: !isPlugin)
                } header: {
                    Text("Contact & support")
                } footer: {
                    Text("Bug reports are easiest to fix if you include your device, iOS version, host app and the preset you were using.")
                }

                Section("Privacy") {
                    Text("Vektur Vocal collects no data. No accounts, no ads, no tracking, and it works fully offline. Audio is processed on your device only.")
                    Text("The microphone is used only when you switch on Live input, and the front camera only when you switch on Follow face. Camera images and face data are processed on your device and are never recorded, stored or sent anywhere.")
                }
                .font(.system(size: 13))
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                quality = audioUnit.quality
                polyphony = audioUnit.polyphony
                tuning = audioUnit.tuning
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 640)
        #endif
    }
}

/// A small preview of a design: its panel, a knob colour and the four light colours.
private struct ThemeSwatch: View {
    let style: ThemeStyle
    var body: some View {
        let p = ThemePalette.of(style)
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [p.panelTop, p.panel], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 6).stroke(p.edge.opacity(0.7), lineWidth: p.edgeWidth)
            HStack(spacing: 5) {
                Circle().fill(RadialGradient(colors: [p.knobRim, p.knobBody], center: .topLeading, startRadius: 0, endRadius: 22))
                    .frame(width: 20, height: 20)
                    .overlay(Circle().stroke(p.edge.opacity(0.6), lineWidth: 1))
                VStack(spacing: 3) {
                    HStack(spacing: 3) { dot(p.accents[0]); dot(p.accents[1]) }
                    HStack(spacing: 3) { dot(p.accents[2]); dot(p.accents[3]) }
                }
            }
        }
        .frame(width: 64, height: 40)
        .accessibilityHidden(true)
    }
    private func dot(_ c: Color) -> some View { Circle().fill(c).frame(width: 7, height: 7) }
}

/// A contact or web link. Plug-ins cannot open links from inside a host, so there the row offers Copy instead.
private struct AboutLink: View {
    let title: String
    let value: String
    let url: URL?
    let canOpen: Bool
    @State private var copied = false

    var body: some View {
        if canOpen, let url {
            Link(destination: url) {
                LabeledContent(title) { Text(value).lineLimit(1).truncationMode(.middle) }
            }
            .accessibilityHint("Opens \(value)")
        } else {
            LabeledContent(title) {
                HStack(spacing: 8) {
                    Text(value).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy") {
                        #if os(iOS)
                        UIPasteboard.general.string = value
                        #else
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(value, forType: .string)
                        #endif
                        copied = true
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }
}
