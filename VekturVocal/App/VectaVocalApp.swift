// Vektur Vocal - standalone app entry point
// Dream Music Temple
import SwiftUI

@main
struct VectaVocalApp: App {
    @StateObject private var host = AudioHost()

    var body: some Scene {
        WindowGroup {
            AppRootView(host: host)
                .onAppear { host.start() }
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 820)
        #endif
    }
}

private struct AppRootView: View {
    @ObservedObject var host: AudioHost
    @ObservedObject private var theme = ThemeModel.shared

    var body: some View {
        Group {
            if let session = host.session {
                RootView(store: session.store, presets: session.presets, face: session.face, liveInput: session.liveInput, isPlugin: false)
            } else if let message = host.errorMessage {
                VStack(spacing: 12) {
                    Text("Vektur Vocal could not start audio")
                        .font(.system(size: 17, weight: .bold))
                    Text(message)
                        .font(.system(size: 13))
                        .multilineTextAlignment(.center)
                    Button("Try again") { host.start() }
                }
                .padding(24)
            } else {
                ProgressView("Starting audio")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .foregroundColor(Theme.text)
        .preferredColorScheme(Theme.colorScheme)
    }
}
