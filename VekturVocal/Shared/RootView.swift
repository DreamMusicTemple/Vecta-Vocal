// Vektur Vocal - main interface
// Dream Music Temple
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case layers = "Layers", voice = "Voice", sing = "Sing", chords = "Chords", vectors = "Vekturs", mod = "Mod", studio = "Studio", fx = "FX"
    var id: String { rawValue }
}

/// Face control input. The base class is inert; the app supplies a camera-backed subclass on devices that support it.
open class FaceInput: ObservableObject {
    @Published public var available = false
    @Published public var running = false
    @Published public var jaw: Float = 0
    @Published public var pucker: Float = 0
    @Published public var smile: Float = 0
    @Published public var brow: Float = 0
    @Published public var tilt: Float = 0
    /// Shown when face control cannot run here.
    public var unavailableReason = "Face control runs in the Vektur Vocal app on an iPhone or iPad with a TrueDepth camera."
    public init() {}
    open func start() {}
    open func stop() {}
}

public struct RootView: View {
    @ObservedObject var store: ParamStore
    @ObservedObject var presets: PresetStore
    @ObservedObject var face: FaceInput
    @ObservedObject var liveInput: LiveInputModel
    @ObservedObject private var theme = ThemeModel.shared
    @ObservedObject private var modStore: ModulationStore
    let isPlugin: Bool

    @State private var page: Page = .layers
    @State private var selectedLayer = 0
    @State private var showPresets = false
    @State private var showSettings = false
    @AppStorage(SettingsKey.showKeyboard) private var showKeyboard = true

    public init(store: ParamStore, presets: PresetStore, face: FaceInput, liveInput: LiveInputModel, isPlugin: Bool) {
        self.store = store
        self.presets = presets
        self.face = face
        self.liveInput = liveInput
        self.isPlugin = isPlugin
        _modStore = ObservedObject(wrappedValue: store.mod)
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView(.vertical) {
                Group {
                    switch page {
                    case .layers: LayersView(store: store, selectedLayer: $selectedLayer)
                    case .voice: VoiceView(store: store, face: face, selectedLayer: $selectedLayer)
                    case .sing: SingView(store: store, sing: store.sing)
                    case .chords: ChordsView(store: store, chords: store.chords)
                    case .vectors: VectorsView(store: store)
                    case .mod: ModView(store: store, mod: store.mod)
                    case .studio: StudioView(store: store, liveInput: liveInput)
                    case .fx: FXView(store: store)
                    }
                }
                .padding(12)
            }
            if showKeyboard {
                KeyboardView(store: store)
                    .frame(height: 118)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }
        }
        .background(ThemeBackdrop().ignoresSafeArea())
        .environment(\.themeArt, page == .studio || page == .fx ? 1 : 0)
        .foregroundColor(Theme.text)
        .tint(Theme.cyan)
        .preferredColorScheme(Theme.colorScheme)
        .id(theme.style)   // rebuild every view with the new palette when the theme changes
        .overlay(alignment: .top) { LearnBanner(mod: modStore).padding(.top, 64) }
        .sheet(isPresented: Binding(get: { modStore.menuTarget != nil }, set: { if !$0 { modStore.menuTarget = nil } })) {
            if let id = modStore.menuTarget {
                ModSourceMenu(mod: modStore, identifier: id, title: store.models(id)?.info.name ?? id) { page = .mod }
                    .presentationDetents([.medium, .large])
                    .preferredColorScheme(Theme.colorScheme)
            }
        }
        .sheet(isPresented: $showPresets) {
            PresetBrowser(presets: presets, audioUnit: store.audioUnit)
                .preferredColorScheme(Theme.colorScheme)
        }
        .overlay(alignment: .bottom) {
            if let notice = liveInput.notice {
                Text(notice)
                    .font(.system(size: 13))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.control))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.amber, lineWidth: 1))
                    .padding(.bottom, 140)
                    .padding(.horizontal, 16)
                    .onTapGesture { liveInput.notice = nil }
                    .task {
                        try? await Task.sleep(nanoseconds: 5_000_000_000)
                        liveInput.notice = nil
                    }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(audioUnit: store.audioUnit, mod: store.mod, liveInput: liveInput, isPlugin: isPlugin)
                .preferredColorScheme(Theme.colorScheme)
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                titleView
                presetStepper
                pageTabs
                Spacer(minLength: 4)
                keyboardToggle
                statusView
                settingsButton
            }
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    titleView
                    Spacer(minLength: 4)
                    keyboardToggle
                    statusView
                    settingsButton
                }
                HStack(spacing: 10) {
                    presetStepper
                    Spacer(minLength: 0)
                }
                ScrollView(.horizontal, showsIndicators: false) { pageTabs }
            }
            // Narrow phones (iPhone SE, mini): the keys button shows only its icon and the voice count is left out,
            // so nothing pushes the page wider than the screen.
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    titleView
                    Spacer(minLength: 4)
                    keyboardToggle(compact: true)
                    settingsButton
                }
                presetStepper
                    .frame(maxWidth: .infinity, alignment: .leading)
                ScrollView(.horizontal, showsIndicators: false) { pageTabs }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background {
            ZStack {
                Theme.bar
                ThemeArtLayer()
                if ThemeModel.shared.style == .mecha {
                    Image("MechaArt2").resizable().scaledToFill().opacity(0.3).allowsHitTesting(false)
                }
            }
            .clipped()
            // Decoration only. A stretched theme image makes this ZStack, and the colour in it, larger than the
            // bar; .clipped() hides the overflow but does not stop it taking touches meant for the page below.
            .allowsHitTesting(false)
        }
        .overlay(Rectangle().fill(Theme.border).frame(height: 1), alignment: .bottom)
    }

    private var titleView: some View {
        HStack(spacing: 8) {
            Text(store.audioUnit.isEffect && isPlugin ? "VEKTUR VOCAL FX" : "VEKTUR VOCAL")
                .font(.system(size: 16, weight: .bold))
                .tracking(2.4)
                .lineLimit(1)
                .fixedSize()
            if isPlugin {
                Text("AUv3")
                    .font(Theme.mono(10))
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.cyan, lineWidth: 1))
            }
        }
    }

    private var presetStepper: some View {
        HStack(spacing: 2) {
            Button { presets.step(-1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous preset")
            Button { showPresets = true } label: {
                VStack(spacing: 1) {
                    Text(presets.currentName)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(presets.currentBank.uppercased())
                        .font(Theme.label(8))
                        .foregroundColor(Theme.dim)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(minWidth: 170, minHeight: 40)
                .background(Theme.control)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.track, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Presets, current \(presets.currentName)")
            Button { presets.step(1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next preset")
        }
    }

    private var pageTabs: some View {
        HStack(spacing: 4) {
            ForEach(Page.allCases) { p in
                Button { page = p } label: {
                    Text(p.rawValue.uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(page == p ? Theme.onAccent : Theme.text.opacity(0.75))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 40)
                        .background(page == p ? Theme.cyan : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var statusView: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            Text("\(store.audioUnit.bridge.activeVoices) voices")
                .font(Theme.mono(11))
                .foregroundColor(Theme.dim)
                .fixedSize()
        }
    }

    /// Hide or show the keyboard. Sits to the left of the voice count.
    private var keyboardToggle: some View { keyboardToggle(compact: false) }

    private func keyboardToggle(compact: Bool) -> some View {
        Button { showKeyboard.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "pianokeys").font(.system(size: 13, weight: .semibold))
                if !compact {
                    Text(showKeyboard ? "HIDE KEYS" : "SHOW KEYS").font(Theme.label(10)).tracking(0.6).fixedSize()
                }
            }
            .foregroundColor(showKeyboard ? Theme.cyan : Theme.dim)
            .padding(.horizontal, 9)
            .frame(minHeight: 34)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(showKeyboard ? Theme.cyan.opacity(0.6) : Theme.track, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showKeyboard ? "Hide keyboard" : "Show keyboard")
    }

    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }
}
