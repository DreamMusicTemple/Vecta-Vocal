// Vektur Vocal - hosts the audio unit inside the standalone app
// Dream Music Temple
//
// Robustness rules (App Review tests these):
// - Phone calls, Siri, alarms and other apps interrupting audio: the engine restarts when the interruption ends.
// - Headphones or Bluetooth unplugged or plugged in: the graph is rebuilt for the new route; live input is switched
//   off when headphones are removed so the microphone cannot feed back through the speaker.
// - Media services reset by the system: a new engine is built and the synth is re-attached.
// - Returning from the background: the engine is restarted if the system stopped it.
import AVFoundation
import Combine
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Everything the interface needs once the audio unit exists.
final class AppSession {
    let store: ParamStore
    let presets: PresetStore
    let face: FaceInput
    let liveInput: LiveInputModel

    init(audioUnit: VectaVocalAudioUnit, liveInput: LiveInputModel) {
        self.liveInput = liveInput
        store = ParamStore(audioUnit: audioUnit)
        presets = PresetStore(audioUnit: audioUnit)
        #if os(iOS)
        face = ARFaceInput(bridge: audioUnit.bridge)
        #else
        let input = FaceInput()
        input.unavailableReason = "Face control needs an iPhone or iPad with a TrueDepth camera. It is not available on the Mac."
        face = input
        #endif
        let store = self.store, presets = self.presets
        audioUnit.stateDidChange = { [weak store, weak presets] in
            store?.refreshAll()
            presets?.syncFromAudioUnit()
        }
    }
}

final class AudioHost: ObservableObject {
    @Published var session: AppSession?
    @Published var errorMessage: String?
    /// Short status for the interface, for example why live input was switched off.
    @Published var notice: String? { didSet { liveModel.notice = notice } }
    @Published private(set) var liveInput = false { didSet { liveModel.isOn = liveInput } }
    private(set) lazy var liveModel = LiveInputModel { [weak self] on in self?.setLiveInput(on) }

    private var engine = AVAudioEngine()
    private var unit: AVAudioUnit?
    /// Feeds silence into the unit while Live input is off. The standalone app runs the effect version, and
    /// AVAudioEngine does not render an effect node whose input is not connected.
    private var silence: AVAudioSourceNode?
    private var midi: MIDIInput?
    private var observers: [NSObjectProtocol] = []
    private var started = false
    private var interrupted = false
    /// Stopped because the app went to the background with nothing to play; only returning to the app restarts it.
    private var pausedInBackground = false

    func start() {
        guard !started else { return }
        started = true
        errorMessage = nil
        // Register the audio unit class in-process, so the app does not depend on the extension being loaded.
        AUAudioUnit.registerSubclass(VectaVocalAudioUnit.self, as: VectaVocalComponent.standalone,
                                     name: VectaVocalComponent.effectName, version: 1)
        AVAudioUnit.instantiate(with: VectaVocalComponent.standalone, options: []) { [weak self] unit, error in
            DispatchQueue.main.async {
                guard let self else { return }
                guard let unit, let audioUnit = unit.auAudioUnit as? VectaVocalAudioUnit else {
                    self.fail(error?.localizedDescription ?? "The synthesiser could not be created.")
                    return
                }
                self.unit = unit
                self.engine.attach(unit)
                do {
                    try self.rebuild()
                } catch {
                    self.fail(error.localizedDescription)
                    return
                }
                self.midi = MIDIInput { [weak audioUnit] status, data1, data2 in
                    audioUnit?.bridge.sendMIDIStatus(status, data1: data1, data2: data2)
                }
                self.observeChanges()
                self.restoreState(into: audioUnit)
                self.session = AppSession(audioUnit: audioUnit, liveInput: self.liveModel)
            }
        }
    }

    private func fail(_ message: String) {
        errorMessage = message
        started = false
    }

    // MARK: Live input

    /// Asks for microphone permission the first time, then routes the device input into the synth.
    func setLiveInput(_ on: Bool) {
        guard on != liveInput else { return }
        if !on { liveInput = false; try? rebuild(); return }
        requestMicrophone { [weak self] granted in
            guard let self else { return }
            guard granted else {
                self.notice = "Microphone access is off. Turn it on for Vektur Vocal in Settings to use live input."
                return
            }
            self.liveInput = true
            do { try self.rebuild() } catch {
                self.liveInput = false
                self.notice = "Live input could not start: \(error.localizedDescription)"
                try? self.rebuild()
            }
        }
    }

    private func requestMicrophone(_ done: @escaping (Bool) -> Void) {
        #if os(iOS)
        AVAudioSession.sharedInstance().requestRecordPermission { granted in DispatchQueue.main.async { done(granted) } }
        #else
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: done(true)
        case .notDetermined: AVCaptureDevice.requestAccess(for: .audio) { granted in DispatchQueue.main.async { done(granted) } }
        default: done(false)
        }
        #endif
    }

    // MARK: Graph

    /// Stops the engine, sets up the audio session, reconnects the nodes and starts again.
    private func rebuild() throws {
        guard let unit else { return }
        engine.stop()
        #if os(iOS)
        let audioSession = AVAudioSession.sharedInstance()
        if liveInput {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try audioSession.setCategory(.playback, mode: .default, options: [])
        }
        try? audioSession.setPreferredIOBufferDuration(0.005)
        try audioSession.setActive(true)
        #endif
        engine.disconnectNodeInput(unit)
        engine.disconnectNodeOutput(unit)
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        let rate = hardware.sampleRate > 0 ? hardware.sampleRate : 48_000
        let stereo = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)
        engine.connect(unit, to: engine.mainMixerNode, format: stereo)
        if liveInput {
            let inputFormat = engine.inputNode.outputFormat(forBus: 0)
            guard inputFormat.channelCount > 0, inputFormat.sampleRate > 0 else {
                liveInput = false
                notice = "No audio input is available on this device."
                connectSilence(to: unit, rate: rate)
                engine.prepare()
                try engine.start()
                return
            }
            // Microphone -> converter -> synth. The synth renders its input and output at one sample rate, and the
            // microphone often runs at another (Bluetooth headsets, some built-in mics), which the engine refuses to
            // connect directly. The mixer converts the rate and the channel count.
            let converter = inputConverter()
            engine.disconnectNodeOutput(converter)
            engine.connect(engine.inputNode, to: converter, format: inputFormat)
            engine.connect(converter, to: unit, format: AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        } else {
            if let converter = inputMixer, converter.engine === engine {
                engine.disconnectNodeInput(converter)
                engine.disconnectNodeOutput(converter)
            }
            connectSilence(to: unit, rate: rate)
        }
        engine.prepare()
        try engine.start()
    }

    private var inputMixer: AVAudioMixerNode?

    private func inputConverter() -> AVAudioMixerNode {
        if let mixer = inputMixer, mixer.engine === engine { return mixer }
        let mixer = AVAudioMixerNode()
        engine.attach(mixer)
        inputMixer = mixer
        return mixer
    }

    private func connectSilence(to unit: AVAudioUnit, rate: Double) {
        if silence == nil || silence?.engine !== engine {
            let node = AVAudioSourceNode { _, _, frameCount, bufferList -> OSStatus in
                for buffer in UnsafeMutableAudioBufferListPointer(bufferList) {
                    if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
                }
                return noErr
            }
            engine.attach(node)
            silence = node
        }
        guard let silence, let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        engine.disconnectNodeOutput(silence)
        engine.connect(silence, to: unit, format: mono)
    }

    // MARK: Session state

    /// The standalone app keeps the sound you were playing (every setting, clips, chords, wires and learned
    /// controllers) between launches. Hosts do this for the plug-in through fullState.
    private static var stateURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("VekturVocal", isDirectory: true)
            .appendingPathComponent("Session.plist")
    }

    func saveState() {
        guard let audioUnit = unit?.auAudioUnit, let url = Self.stateURL, let state = audioUnit.fullState else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: state, format: .binary, options: 0)
            try data.write(to: url, options: .atomic)
        } catch {
            // Not fatal: the next launch starts from the default sound.
        }
    }

    private func restoreState(into audioUnit: AUAudioUnit) {
        guard let url = Self.stateURL, let data = try? Data(contentsOf: url),
              let state = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return }
        audioUnit.fullState = state
    }

    #if os(iOS)
    /// In the background the engine keeps running only while it has something to do: notes or a clip or chords
    /// sounding, live input on, or a MIDI controller connected. Otherwise it stops, so a silent synth does not
    /// keep the audio hardware and the CPU busy. It starts again when the app returns.
    private func pauseIfIdle() {
        guard let audioUnit = unit?.auAudioUnit as? VectaVocalAudioUnit, engine.isRunning else { return }
        let bridge = audioUnit.bridge
        let busy = liveInput || bridge.activeVoices > 0 || bridge.playingClip >= 0 || bridge.chordsPlaying
            || MIDIInput.hasExternalSources()
        guard !busy else { return }
        engine.stop()
        pausedInBackground = true
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    #endif

    private func restartIfNeeded() {
        guard unit != nil, !interrupted, !pausedInBackground, !engine.isRunning else { return }
        do { try rebuild() } catch { notice = "Audio could not restart: \(error.localizedDescription)" }
    }

    // MARK: System events

    private func observeChanges() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            guard let self, (note.object as? AVAudioEngine) === self.engine, !self.pausedInBackground else { return }
            try? self.rebuild()
        })
        #if os(iOS)
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                self.interrupted = true
                self.unit?.auAudioUnit.reset()   // stop held notes so nothing hangs after the call
            case .ended:
                self.interrupted = false
                try? AVAudioSession.sharedInstance().setActive(true)
                self.restartIfNeeded()
            @unknown default:
                break
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            if reason == .oldDeviceUnavailable && self.liveInput {
                self.liveInput = false
                self.notice = "Headphones were disconnected, so live input was switched off to prevent feedback."
                try? self.rebuild()
            } else {
                self.restartIfNeeded()
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            self?.recoverFromMediaReset()
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.pausedInBackground = false
            self?.restartIfNeeded()
        })
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveState()
            self?.pauseIfIdle()
        })
        observers.append(center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveState()
        })
        #else
        observers.append(center.addObserver(forName: NSApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveState()
        })
        observers.append(center.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.saveState()
        })
        #endif
    }

    /// After the system resets media services every audio object is invalid: build a new engine around the same synth.
    private func recoverFromMediaReset() {
        guard let unit else { return }
        engine.stop()
        engine.detach(unit)
        engine = AVAudioEngine()
        engine.attach(unit)
        interrupted = false
        do { try rebuild() } catch { notice = "Audio could not restart: \(error.localizedDescription)" }
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }
}
