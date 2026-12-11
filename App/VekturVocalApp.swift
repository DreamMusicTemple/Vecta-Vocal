// VekturVocalApp.swift — standalone app shell (Phase 1).
//
// Hosts the Vektur Vocal web engine (index.html: interface + AudioWorklet DSP)
// in a WKWebView. The native AUv3 instrument and FX come in Phase 2.
import AVFoundation
import SwiftUI

@main
struct VekturVocalApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AudioSessionController.configure()
    }

    var body: some Scene {
        WindowGroup {
            VocalWebView()
                .background(Color("LaunchBackground"))
                .ignoresSafeArea(.container, edges: .bottom)
                .preferredColorScheme(.dark)
                .statusBarHidden(false)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { AudioSessionController.activate() }
        }
    }
}

/// The app's audio session. WebKit plays the engine's AudioWorklet through it,
/// so `.playback` keeps the instrument audible with the ring/silent switch on.
/// WebKit moves the session to play-and-record by itself while Live input
/// (getUserMedia) is running.
enum AudioSessionController {
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setPreferredIOBufferDuration(0.005)
        } catch {
            NSLog("Vektur Vocal: audio session setup failed: \(error.localizedDescription)")
        }
        activate()
    }

    static func activate() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            NSLog("Vektur Vocal: audio session activation failed: \(error.localizedDescription)")
        }
    }
}
