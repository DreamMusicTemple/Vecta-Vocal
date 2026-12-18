// Vektur Vocal - unit tests for the audio unit, presets and state restoration (run in the iOS Simulator).
// Dream Music Temple
import AVFoundation
import XCTest
@testable import VekturVocal

final class VekturVocalTests: XCTestCase {

    private func makeUnit(_ description: AudioComponentDescription = VectaVocalComponent.instrument) throws -> VectaVocalAudioUnit {
        try VectaVocalAudioUnit(componentDescription: description, options: [])
    }

    private struct Rendered { var rms: Float; var peak: Float; var finite: Bool; var maxVoices: Int; var seconds: Double }

    /// Renders like a host does: allocate, then call the render block in 256-frame slices.
    private func render(_ au: VectaVocalAudioUnit, seconds: Double, notes: [UInt8] = [], release: Bool = false,
                        silentInput: Bool = false) throws -> Rendered {
        let rate = 48_000.0, frames: AVAudioFrameCount = 256
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
        if !au.renderResourcesAllocated {
            try au.outputBusses[0].setFormat(format)
            if au.isEffect { try au.inputBusses[0].setFormat(format) }
            au.maximumFramesToRender = 4096
            try au.allocateRenderResources()
        }
        let block = au.renderBlock
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        let pull: AURenderPullInputBlock? = silentInput ? { _, _, count, _, list in
            for b in UnsafeMutableAudioBufferListPointer(list) {
                if let d = b.mData { memset(d, 0, Int(count) * MemoryLayout<Float>.size) }
            }
            return noErr
        } : nil
        for n in notes { au.bridge.sendMIDIStatus(0x90, data1: n, data2: 100) }
        var stamp = AudioTimeStamp()
        stamp.mFlags = .sampleTimeValid
        var sum = 0.0, count = 0.0, peak: Float = 0, finite = true, maxVoices = 0
        let total = Int(seconds * rate)
        var position = 0
        let start = Date()
        while position < total {
            if release, position >= total / 2 { for n in notes { au.bridge.sendMIDIStatus(0x80, data1: n, data2: 0) } }
            buffer.frameLength = frames
            var flags = AudioUnitRenderActionFlags()
            stamp.mSampleTime = Double(position)
            let status = block(&flags, &stamp, frames, 0, buffer.mutableAudioBufferList, pull)
            XCTAssertEqual(status, noErr)
            let list = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
            for b in list {
                guard let data = b.mData?.assumingMemoryBound(to: Float.self) else { continue }
                for i in 0..<Int(frames) {
                    let v = data[i]
                    if !v.isFinite { finite = false }
                    sum += Double(v * v); count += 1; peak = max(peak, abs(v))
                }
            }
            maxVoices = max(maxVoices, au.bridge.activeVoices)
            position += Int(frames)
        }
        return Rendered(rms: Float((sum / max(1, count)).squareRoot()), peak: peak, finite: finite,
                        maxVoices: maxVoices, seconds: Date().timeIntervalSince(start))
    }

    // MARK: Parameters

    func testParameterTreeIsComplete() throws {
        let au = try makeUnit()
        let params = try XCTUnwrap(au.parameterTree?.allParameters)
        XCTAssertGreaterThan(params.count, 300)
        XCTAssertEqual(Set(params.map(\.address)).count, params.count, "duplicate parameter addresses")
        XCTAssertEqual(Set(params.map(\.identifier)).count, params.count, "duplicate parameter identifiers")
        for p in params {
            XCTAssertLessThanOrEqual(p.minValue, p.value, p.identifier)
            XCTAssertLessThanOrEqual(p.value, p.maxValue, p.identifier)
        }
    }

    // MARK: Sound

    func testInstrumentPlaysAChordPolyphonically() throws {
        let au = try makeUnit()
        let r = try render(au, seconds: 1, notes: [60, 64, 67])
        XCTAssertTrue(r.finite)
        XCTAssertGreaterThan(r.rms, 0.001, "no sound from a held chord")
        XCTAssertGreaterThanOrEqual(r.maxVoices, 3, "a three-note chord did not use three voices")
    }

    func testStandaloneEffectVersionSoundsWithSilentInput() throws {
        // The standalone app runs the effect version with silence fed in while Live input is off.
        let au = try makeUnit(VectaVocalComponent.effect)
        let r = try render(au, seconds: 1, notes: [57, 60, 64], silentInput: true)
        XCTAssertTrue(r.finite)
        XCTAssertGreaterThan(r.rms, 0.001, "the effect version made no sound with silent input")
    }

    func testNotesReleaseAndVoicesFree() throws {
        let au = try makeUnit()
        _ = try render(au, seconds: 1, notes: [48, 55, 60, 64], release: true)
        _ = try render(au, seconds: 6)   // long enough for the release and the effect tails
        XCTAssertEqual(au.bridge.activeVoices, 0, "voices still active after release")
    }

    func testHighPolyphonyAndRapidMIDIStayStable() throws {
        let au = try makeUnit()
        au.polyphony = 16
        var finite = true
        for round in 0..<40 {   // 40 bursts of 16 notes with overlapping releases
            let notes: [UInt8] = (0..<16).map { (k: Int) -> UInt8 in
                let n: Int = 36 + (round * 7 + k * 3) % 60
                return UInt8(n)
            }
            let r = try render(au, seconds: 0.05, notes: notes)
            finite = finite && r.finite
            for n in notes where round % 2 == 0 { au.bridge.sendMIDIStatus(0x80, data1: n, data2: 0) }
        }
        XCTAssertTrue(finite)
        XCTAssertLessThanOrEqual(au.bridge.activeVoices, 16 * 4, "voice count exceeded polyphony limits")
    }

    func testRenderSpeed() throws {
        // Not a device measurement: the simulator runs on the Mac's CPU. Recorded to spot regressions.
        let au = try makeUnit()
        au.polyphony = 8
        let r = try render(au, seconds: 4, notes: [48, 52, 55, 59, 62, 64, 67, 71])
        XCTAssertTrue(r.finite)
        let realtime = 4 / max(r.seconds, 1e-6)
        print("RENDER_SPEED: 8 voices rendered at \(String(format: "%.1f", realtime))x real time on this machine")
        XCTAssertGreaterThan(realtime, 1, "slower than real time")
    }

    // MARK: State

    func testFullStateSurvivesPropertyListRoundTrip() throws {
        // The standalone app saves fullState as a property list between launches; hosts save it in projects.
        let au = try makeUnit()
        let tree = try XCTUnwrap(au.parameterTree)
        var expected: [String: Float] = [:]
        for (i, p) in tree.allParameters.enumerated() where i % 3 == 0 {
            let v = p.minValue + (p.maxValue - p.minValue) * 0.37
            let stored = (p.unit == .indexed || p.unit == .boolean) ? v.rounded() : v
            p.value = stored
            expected[p.identifier] = p.value
        }
        au.chainOrder = Array(au.chainOrder.reversed())
        let chain = au.chainOrder
        let state = try XCTUnwrap(au.fullState)
        let data = try PropertyListSerialization.data(fromPropertyList: state, format: .binary, options: 0)
        let decoded = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])

        let restored = try makeUnit()
        restored.fullState = decoded
        for p in try XCTUnwrap(restored.parameterTree).allParameters {
            if let e = expected[p.identifier] { XCTAssertEqual(p.value, e, accuracy: 1e-4, p.identifier) }
        }
        XCTAssertEqual(restored.chainOrder, chain)
    }

    func testEveryFactoryPresetLoadsAndRenders() throws {
        let au = try makeUnit()
        XCTAssertGreaterThan(FactoryPresets.all.count, 50)
        for preset in FactoryPresets.all {
            au.apply(values: preset.values, vowelSequence: preset.vowelSequence, chainOrder: preset.chainOrder,
                     name: preset.name, notes: preset.notes, vectorPath: preset.vectorPath, modWires: preset.modWires,
                     lfoShapes: preset.lfoShapes, clips: preset.clips, chords: preset.chords, midiMap: preset.midiMap)
            let r = try render(au, seconds: 0.25, notes: [60, 64])
            XCTAssertTrue(r.finite, "\(preset.name) produced NaN or infinity")
            XCTAssertLessThanOrEqual(r.peak, 4.01, "\(preset.name) exceeded the output clamp")
            for n: UInt8 in [60, 64] { au.bridge.sendMIDIStatus(0x80, data1: n, data2: 0) }
        }
    }

    func testHostFactoryPresetSelection() throws {
        let au = try makeUnit()
        let presets = try XCTUnwrap(au.factoryPresets)
        XCTAssertEqual(presets.count, FactoryPresets.all.count)
        au.currentPreset = presets[3]
        XCTAssertEqual(au.presetName, FactoryPresets.all[3].name)
        XCTAssertEqual(au.currentPreset?.number, 3)
    }

    // MARK: Presets on disk

    func testPresetSaveRenameDuplicateDeleteAndRapidUse() throws {
        let au = try makeUnit()
        let store = PresetStore(audioUnit: au)
        let tag = UUID().uuidString.prefix(8)
        let saved = store.saveAsNew(name: "Test \(tag)", notes: "unit test")
        store.reload()
        XCTAssertTrue(store.userPresets.contains { $0.id == saved.id })

        store.update(saved, name: "Renamed \(tag)", notes: "renamed")
        store.reload()
        XCTAssertEqual(store.userPresets.first { $0.id == saved.id }?.name, "Renamed \(tag)")

        let copy = store.duplicate(try XCTUnwrap(store.userPresets.first { $0.id == saved.id }))
        store.reload()
        XCTAssertTrue(store.userPresets.contains { $0.id == copy.id })

        // Rapid loading, editing and saving must leave every file readable.
        let tree = try XCTUnwrap(au.parameterTree)
        for i in 0..<200 {
            store.load(FactoryPresets.all[i % FactoryPresets.all.count])
            tree.allParameters[i % tree.allParameters.count].value = tree.allParameters[i % tree.allParameters.count].minValue
            if i % 5 == 0, let p = store.userPresets.first(where: { $0.id == saved.id }) { store.saveCurrentSettings(into: p) }
        }
        store.reload()
        XCTAssertNil(store.lastError)
        let reread = try XCTUnwrap(store.userPresets.first { $0.id == saved.id })
        XCTAssertFalse(reread.values.isEmpty)

        for p in store.userPresets where p.id == saved.id || p.id == copy.id { store.delete(p) }
        store.reload()
        XCTAssertFalse(store.userPresets.contains { $0.id == saved.id || $0.id == copy.id })
    }

    // MARK: Interface and engine stay in step

    func testHostAutomationReachesTheInterface() throws {
        let au = try makeUnit()
        let store = ParamStore(audioUnit: au)
        let model = store.g("master")
        let parameter = try XCTUnwrap(au.parameterTree?.parameter(withAddress: model.info.address))
        let target = parameter.minValue + (parameter.maxValue - parameter.minValue) * 0.25
        parameter.setValue(target, originator: nil)   // as a host automating the parameter
        // Observers are notified asynchronously; give the main queue up to two seconds.
        let deadline = Date().addingTimeInterval(2)
        while abs(model.value - target) > 1e-5 && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertEqual(model.value, target, accuracy: 1e-5, "host automation did not reach the interface")
        XCTAssertEqual(au.bridge.parameter(model.info.address), target, accuracy: 1e-5)
    }

    func testInterfaceChangeReachesTheEngine() throws {
        let au = try makeUnit()
        let store = ParamStore(audioUnit: au)
        let model = store.g("master")
        model.normalized = 0.2
        XCTAssertEqual(au.bridge.parameter(model.info.address), model.value, accuracy: 1e-5)
        XCTAssertEqual(au.parameterTree?.parameter(withAddress: model.info.address)?.value ?? -1, model.value, accuracy: 1e-5)
    }
}
