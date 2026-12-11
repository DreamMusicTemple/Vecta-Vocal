// Vektur Vocal - preset browser: banks, rename, notes, save
// Dream Music Temple
import SwiftUI
import UniformTypeIdentifiers

/// A single preset file for the system's export sheet.
struct PresetFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct PresetBrowser: View {
    @ObservedObject var presets: PresetStore
    let audioUnit: VectaVocalAudioUnit
    @Environment(\.dismiss) private var dismiss

    @State private var bank = PresetBank.user
    @State private var selectedID: String?
    @State private var editName = ""
    @State private var editNotes = ""
    @State private var confirmDelete = false
    @State private var exporting = false
    @State private var importing = false
    @State private var exportDocument = PresetFileDocument(data: Data())
    @State private var exportName = "Preset"
    @State private var fileMessage: String?

    private var selected: VVPreset? {
        presets.presets(in: bank).first { $0.id == selectedID }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    list.frame(minWidth: 260, maxWidth: 340)
                    ScrollView { detail }.frame(minWidth: 320)
                }
                ScrollView {
                    VStack(spacing: 12) {
                        list.frame(height: 260)
                        detail
                    }
                }
            }
            .padding(12)
        }
        .background(Theme.background.ignoresSafeArea())
        .foregroundColor(Theme.text)
        .tint(Theme.cyan)
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 560)
        #endif
        .onAppear {
            bank = presets.currentBank
            select(presets.presets(in: bank).first { $0.id == presets.currentID })
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("PRESETS").font(.system(size: 14, weight: .bold)).tracking(2)
            Spacer()
            ActionButton(title: "Init", color: Theme.lime) { presets.loadInit(); dismiss() }
                .accessibilityHint("Start from a blank sound: every setting at its default, no clips, chords, modulation or learned controllers.")
            ActionButton(title: "Done", color: Theme.cyan, filled: true) { dismiss() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.bar)
    }

    private var list: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(PresetBank.all, id: \.self) { name in
                    Button {
                        bank = name
                        select(nil)
                    } label: {
                        Text(name.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundColor(bank == name ? Theme.onAccent : Theme.text.opacity(0.8))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(bank == name ? Theme.cyan : Theme.control)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            ScrollView {
                LazyVStack(spacing: 4) {
                    let items = presets.presets(in: bank)
                    if items.isEmpty {
                        Text("No presets here yet. Use Save as new to store the current sound in User Artist.")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.dim)
                            .padding(12)
                    }
                    ForEach(items) { preset in
                        Button { select(preset) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                    Text(preset.artist).font(Theme.label(9)).foregroundColor(Theme.dim)
                                }
                                Spacer()
                                if preset.id == presets.currentID {
                                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 11)).foregroundColor(Theme.cyan)
                                }
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(preset.id == selectedID ? Theme.control : Theme.panel)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(preset.id == selectedID ? Theme.cyan : Theme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("NAME").font(Theme.label()).foregroundColor(Theme.dim)
            TextField("Preset name", text: $editName)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .semibold))
                .padding(10)
                .frame(minHeight: 44)
                .background(Theme.well)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.track, lineWidth: 1))
            Text("NOTES").font(Theme.label()).foregroundColor(Theme.dim)
            TextEditor(text: $editNotes)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 120)
                .background(Theme.well)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.track, lineWidth: 1))

            if let preset = selected {
                FlowLayout(spacing: 8) {
                    ActionButton(title: "Load", color: Theme.cyan, filled: true) { presets.load(preset) }
                    ActionButton(title: "Save name and notes") {
                        presets.update(preset, name: editName, notes: editNotes)
                    }
                    ActionButton(title: "Overwrite with current sound", color: Theme.amber) {
                        var renamed = preset
                        let trimmed = editName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { renamed.name = trimmed }
                        renamed.notes = editNotes
                        presets.saveCurrentSettings(into: renamed)
                    }
                    ActionButton(title: "Copy to User Artist") { select(presets.duplicate(preset), switchBank: true) }
                    ActionButton(title: "Export…") {
                        exportDocument = PresetFileDocument(data: PresetStore.exportData(preset))
                        exportName = preset.name
                        exporting = true
                    }
                    if preset.bank == PresetBank.user {
                        ActionButton(title: "Delete", color: Theme.magenta) { confirmDelete = true }
                    } else if presets.isEditedFactoryPreset(preset) {
                        ActionButton(title: "Restore original", color: Theme.magenta) { confirmDelete = true }
                    }
                }
            }
            HStack(spacing: 8) {
                ActionButton(title: "Save current sound as new", color: Theme.lime, filled: true) {
                    select(presets.saveAsNew(name: editName, notes: editNotes), switchBank: true)
                }
                ActionButton(title: "Import preset…") { importing = true }
            }
            if let fileMessage {
                Text(fileMessage).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.lime)
            }
            Text("A preset stores every control on every page, the vowel sequence, the signal chain order, any recorded vector movement, modulation wires, hand-drawn LFO shapes, its name and these notes. New presets go to the User Artist bank. DMT CYMATICS presets can be renamed and edited too, and Restore original brings one back. Export saves the selected preset as a file you can share; Import adds a preset file to User Artist.")
                .font(.system(size: 11))
                .foregroundColor(Theme.dim)
                .fixedSize(horizontal: false, vertical: true)
            if let error = presets.lastError {
                Text(error).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.magenta)
            }
        }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json,
                      defaultFilename: exportName + ".vvpreset") { result in
            if case .success = result { fileMessage = "Exported \(exportName)." }
            if case .failure(let error) = result { fileMessage = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            var added = 0
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let n = try? presets.importPresets(from: data) { added += n }
            }
            fileMessage = added > 0 ? "Imported \(added) preset\(added == 1 ? "" : "s") into User Artist." : "That file is not a Vektur Vocal preset."
            if added > 0 { bank = PresetBank.user; select(nil) }
        }
        .confirmationDialog(selected?.bank == PresetBank.user ? "Delete this preset?" : "Restore the original preset?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(selected?.bank == PresetBank.user ? "Delete" : "Restore", role: .destructive) {
                if let preset = selected {
                    let wasUser = preset.bank == PresetBank.user
                    presets.delete(preset)
                    select(wasUser ? nil : presets.presets(in: bank).first { $0.id == preset.id })
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func select(_ preset: VVPreset?, switchBank: Bool = false) {
        if let preset {
            if switchBank { bank = preset.bank }
            selectedID = preset.id
            editName = preset.name
            editNotes = preset.notes
        } else {
            selectedID = nil
            editName = audioUnit.presetName
            editNotes = audioUnit.presetNotes
        }
    }
}
