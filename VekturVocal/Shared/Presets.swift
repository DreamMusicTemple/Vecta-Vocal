// Vektur Vocal - preset model and library
// Dream Music Temple
import Combine
import Foundation

public enum PresetBank {
    public static let user = "User Artist"
    public static let factory = "DMT CYMATICS"
    public static let all = [user, factory]
}

/// A preset stores every parameter plus the vowel sequence, a name and free-form notes.
public struct VVPreset: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var notes: String
    public var bank: String
    public var artist: String
    public var values: [String: Float]
    public var vowelSequence: String
    /// Studio chain order, e.g. "0,1,2,3,4,5,6,7,8,9,10". Nil (older presets) means the default order.
    public var chainOrder: String?
    /// Recorded vector movement, if the preset has one. Nil in older presets.
    public var vectorPath: VectorPath?
    /// Modulation wires and custom LFO shapes (see ModWire.encode, LfoNode.encode). Nil in older presets.
    public var modWires: String?
    public var lfoShapes: String?
    /// The Singer's clips as clip text joined with "~" (see SingClip). Nil when the preset has no clips: loading it
    /// then leaves the current clips as they are.
    public var clips: String?
    /// The chord generator's progression (ChordProgression text). Nil: loading keeps the current chords.
    public var chords: String?
    /// Learned MIDI controllers (MidiMapCoding text). Nil or empty: none.
    public var midiMap: String?
    public var modified: Date

    public init(id: String = UUID().uuidString, name: String, notes: String = "", bank: String,
                artist: String, values: [String: Float], vowelSequence: String = "A E I O U",
                chainOrder: String? = nil, vectorPath: VectorPath? = nil, modWires: String? = nil, lfoShapes: String? = nil,
                clips: String? = nil, chords: String? = nil, midiMap: String? = nil, modified: Date = Date()) {
        self.id = id
        self.name = name
        self.notes = notes
        self.bank = bank
        self.artist = artist
        self.values = values
        self.vowelSequence = vowelSequence
        self.chainOrder = chainOrder
        self.vectorPath = vectorPath
        self.modWires = modWires
        self.lfoShapes = lfoShapes
        self.clips = clips
        self.chords = chords
        self.midiMap = midiMap
        self.modified = modified
    }
}

public enum PresetFileError: LocalizedError {
    case notAPreset
    public var errorDescription: String? { "That file is not a Vektur Vocal preset." }
}

/// Loads, saves and applies presets. Shared by the app and the AUv3 extension.
public final class PresetStore: ObservableObject {
    @Published public private(set) var userPresets: [VVPreset] = []
    @Published public private(set) var factoryPresets: [VVPreset] = []
    @Published public var currentID: String?
    @Published public var currentBank: String = PresetBank.factory
    @Published public var currentName: String = "Init Voice"
    @Published public var lastError: String?

    private let audioUnit: VectaVocalAudioUnit
    private let baseURL: URL
    private static let appGroup = "group.com.vektur.vocal"

    public init(audioUnit: VectaVocalAudioUnit) {
        self.audioUnit = audioUnit
        self.baseURL = Self.resolveBaseURL()
        self.currentName = audioUnit.presetName
        reload()
        if let match = (factoryPresets + userPresets).first(where: { $0.name == audioUnit.presetName }) {
            currentID = match.id
            currentBank = match.bank
        }
    }

    // MARK: Storage

    /// Uses the shared App Group container when it is available so the app and the plug-in see the same
    /// library, and falls back to this process's own Application Support folder otherwise.
    private static func resolveBaseURL() -> URL {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let group = fm.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            candidates.append(group.appendingPathComponent("Presets", isDirectory: true))
        }
        if let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            candidates.append(support.appendingPathComponent("VectaVocal/Presets", isDirectory: true))
        }
        candidates.append(fm.temporaryDirectory.appendingPathComponent("VectaVocal/Presets", isDirectory: true))
        for url in candidates {
            do {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
                let probe = url.appendingPathComponent(".write-test")
                try Data().write(to: probe)
                try? fm.removeItem(at: probe)
                return url
            } catch {
                continue
            }
        }
        return candidates[candidates.count - 1]
    }

    private func directory(for bank: String) -> URL {
        let url = baseURL.appendingPathComponent(bank, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func fileURL(for preset: VVPreset) -> URL {
        directory(for: preset.bank).appendingPathComponent(preset.id + ".json")
    }

    private func readPresets(in bank: String) -> [VVPreset] {
        let dir = directory(for: bank)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? decoder.decode(VVPreset.self, from: data)
        }
    }

    private func write(_ preset: VVPreset) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(preset).write(to: fileURL(for: preset), options: .atomic)
            lastError = nil
        } catch {
            lastError = "Could not save the preset: \(error.localizedDescription)"
        }
    }

    public func reload() {
        userPresets = readPresets(in: PresetBank.user).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        // Edited factory presets are stored as overrides with the same id.
        let overrides = Dictionary(readPresets(in: PresetBank.factory).map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.modified >= b.modified ? a : b })
        factoryPresets = FactoryPresets.all.map { overrides[$0.id] ?? $0 }
    }

    public func presets(in bank: String) -> [VVPreset] {
        bank == PresetBank.user ? userPresets : factoryPresets
    }

    public func isEditedFactoryPreset(_ preset: VVPreset) -> Bool {
        guard preset.bank == PresetBank.factory else { return false }
        return FactoryPresets.all.first(where: { $0.id == preset.id }) != preset
    }

    // MARK: Actions

    public func load(_ preset: VVPreset) {
        audioUnit.apply(values: preset.values, vowelSequence: preset.vowelSequence, chainOrder: preset.chainOrder,
                        name: preset.name, notes: preset.notes, vectorPath: preset.vectorPath,
                        modWires: preset.modWires, lfoShapes: preset.lfoShapes, clips: preset.clips,
                        chords: preset.chords, midiMap: preset.midiMap ?? "")
        currentID = preset.id
        currentBank = preset.bank
        currentName = preset.name
    }

    /// Init: every setting at its default, with no clips, chords, modulation, vector loop or learned controllers.
    public func loadInit() {
        audioUnit.apply(values: [:], vowelSequence: "A E I O U", chainOrder: nil, name: "Init", notes: "Every setting at its default.",
                        vectorPath: nil, modWires: nil, lfoShapes: nil, clips: "", chords: "", midiMap: "")
        currentID = nil
        currentBank = PresetBank.factory
        currentName = "Init"
    }

    /// The web version writes learned controllers as [[cc, "identifier"], ...]; the app as MidiMapCoding text.
    static func midiMapText(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        guard let list = value as? [[Any]] else { return nil }
        var map: [Int: String] = [:]
        for pair in list where pair.count == 2 { if let cc = (pair[0] as? NSNumber)?.intValue, let id = pair[1] as? String { map[cc] = id } }
        return MidiMapCoding.encode(map)
    }

    /// Overwrites a preset with the current settings, keeping its name and notes.
    public func saveCurrentSettings(into preset: VVPreset) {
        var updated = preset
        updated.values = audioUnit.snapshotValues()
        updated.vowelSequence = audioUnit.vowelSequence
        updated.chainOrder = ChainModule.encode(audioUnit.chainOrder)
        updated.vectorPath = audioUnit.vectorPath
        updated.modWires = ModWire.encode(audioUnit.modWires)
        updated.lfoShapes = LfoNode.encode(audioUnit.lfoNodes)
        updated.clips = audioUnit.clipsForPreset
        updated.chords = audioUnit.chordsForPreset
        updated.midiMap = MidiMapCoding.encode(audioUnit.midiMap)
        updated.modified = Date()
        write(updated)
        reload()
        audioUnit.presetName = updated.name
        audioUnit.presetNotes = updated.notes
        currentID = updated.id
        currentBank = updated.bank
        currentName = updated.name
    }

    /// Saves the current settings as a new preset in the User Artist bank.
    @discardableResult
    public func saveAsNew(name: String, notes: String) -> VVPreset {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let preset = VVPreset(name: trimmed.isEmpty ? "Untitled" : trimmed, notes: notes, bank: PresetBank.user,
                              artist: PresetBank.user, values: audioUnit.snapshotValues(),
                              vowelSequence: audioUnit.vowelSequence, chainOrder: ChainModule.encode(audioUnit.chainOrder),
                              vectorPath: audioUnit.vectorPath, modWires: ModWire.encode(audioUnit.modWires),
                              lfoShapes: LfoNode.encode(audioUnit.lfoNodes), clips: audioUnit.clipsForPreset,
                              chords: audioUnit.chordsForPreset, midiMap: MidiMapCoding.encode(audioUnit.midiMap))
        write(preset)
        reload()
        audioUnit.presetName = preset.name
        audioUnit.presetNotes = preset.notes
        currentID = preset.id
        currentBank = preset.bank
        currentName = preset.name
        return preset
    }

    /// Renames a preset and updates its notes. Works in both banks.
    public func update(_ preset: VVPreset, name: String, notes: String) {
        var updated = preset
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.name = trimmed.isEmpty ? preset.name : trimmed
        updated.notes = notes
        updated.modified = Date()
        write(updated)
        reload()
        if currentID == updated.id {
            currentName = updated.name
            audioUnit.presetName = updated.name
            audioUnit.presetNotes = updated.notes
        }
    }

    /// Copies any preset into the User Artist bank.
    @discardableResult
    public func duplicate(_ preset: VVPreset) -> VVPreset {
        let copy = VVPreset(name: preset.name + " copy", notes: preset.notes, bank: PresetBank.user,
                            artist: PresetBank.user, values: preset.values, vowelSequence: preset.vowelSequence,
                            chainOrder: preset.chainOrder, vectorPath: preset.vectorPath,
                            modWires: preset.modWires, lfoShapes: preset.lfoShapes, clips: preset.clips,
                            chords: preset.chords, midiMap: preset.midiMap)
        write(copy)
        reload()
        return copy
    }

    // MARK: Export and import of single presets

    /// One preset as a shareable .vvpreset file (JSON, the same format the web version uses).
    public static func exportData(_ preset: VVPreset) -> Data {
        var p: [String: Any] = [
            "id": preset.id, "name": preset.name, "notes": preset.notes, "bank": preset.bank, "artist": preset.artist,
            "values": preset.values.mapValues { Double($0) }, "vowelSequence": preset.vowelSequence,
            "modified": ISO8601DateFormatter().string(from: preset.modified),
        ]
        if let c = preset.chainOrder { p["chainOrder"] = c }
        if let w = preset.modWires { p["modWires"] = w }
        if let l = preset.lfoShapes { p["lfoShapes"] = l }
        if let c = preset.clips { p["clips"] = c }
        if let c = preset.chords { p["chords"] = c }
        if let m = preset.midiMap, !m.isEmpty { p["midiMap"] = m }
        if let v = preset.vectorPath { p["vectorPath"] = ["xy": v.xy.map { Double($0) }, "lengthBeats": v.lengthBeats, "playing": v.playing] }
        let file: [String: Any] = ["format": "VekturVocalPreset", "version": 2, "preset": p]
        return (try? JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    /// Reads a single-preset file, or a bank file exported by the web version, into User Artist.
    /// Returns how many presets were added.
    @discardableResult
    public func importPresets(from data: Data) throws -> Int {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw PresetFileError.notAPreset }
        var items: [[String: Any]] = []
        if let one = root["preset"] as? [String: Any] { items = [one] }
        else if let many = root["presets"] as? [[String: Any]] { items = many }
        else if root["values"] != nil { items = [root] }
        let existing = Set(userPresets.map(\.id))
        var added = 0
        for item in items {
            guard let name = item["name"] as? String, let raw = item["values"] as? [String: Any] else { continue }
            var values: [String: Float] = [:]
            for (k, v) in raw { if let n = v as? NSNumber { values[k] = n.floatValue } }
            var path: VectorPath?
            if let v = item["vectorPath"] as? [String: Any], let xy = v["xy"] as? [NSNumber], let len = v["lengthBeats"] as? Double {
                path = VectorPath(stateXY: xy, lengthBeats: len, playing: v["playing"] as? Bool)
            }
            var id = item["id"] as? String ?? UUID().uuidString
            if existing.contains(id) || id.hasPrefix("dmt-cymatics") { id = UUID().uuidString }
            let preset = VVPreset(id: id, name: name, notes: item["notes"] as? String ?? "", bank: PresetBank.user,
                                  artist: PresetBank.user, values: values,
                                  vowelSequence: item["vowelSequence"] as? String ?? "A E I O U",
                                  chainOrder: item["chainOrder"] as? String, vectorPath: path,
                                  modWires: item["modWires"] as? String, lfoShapes: item["lfoShapes"] as? String,
                                  clips: item["clips"] as? String, chords: item["chords"] as? String,
                                  midiMap: Self.midiMapText(item["midiMap"]))
            write(preset)
            added += 1
        }
        if added == 0 { throw PresetFileError.notAPreset }
        reload()
        return added
    }

    /// Deletes a user preset, or restores an edited factory preset to its original.
    public func delete(_ preset: VVPreset) {
        try? FileManager.default.removeItem(at: fileURL(for: preset))
        reload()
        if currentID == preset.id, preset.bank == PresetBank.user { currentID = nil }
    }

    /// Steps to the next or previous preset in the current bank.
    public func step(_ direction: Int) {
        let list = presets(in: currentBank)
        guard !list.isEmpty else { return }
        let index = list.firstIndex(where: { $0.id == currentID }) ?? (direction > 0 ? -1 : 0)
        let next = ((index + direction) % list.count + list.count) % list.count
        load(list[next])
    }

    /// Refreshes the displayed name after a host restores a session.
    public func syncFromAudioUnit() {
        currentName = audioUnit.presetName
        if let match = (factoryPresets + userPresets).first(where: { $0.name == audioUnit.presetName }) {
            currentID = match.id
            currentBank = match.bank
        }
    }
}
