// Vektur Vocal - user manual, loaded from Manual.json (the same file the web version is built from)
// Dream Music Temple
import Foundation
import SwiftUI

struct ManualSection: Decodable, Identifiable {
    let title: String
    let body: String
    var id: String { title }
}

struct ManualChapter: Decodable, Identifiable {
    let title: String
    let sections: [ManualSection]
    var id: String { title }
}

enum Manual {
    /// Manual.json is bundled with both the app and the plug-in extension.
    static let chapters: [ManualChapter] = {
        guard let url = Bundle.main.url(forResource: "Manual", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let chapters = try? JSONDecoder().decode([ManualChapter].self, from: data) else {
            return [ManualChapter(title: "User Manual", sections: [
                ManualSection(title: "Not available", body: "The manual could not be loaded. Reinstall Vektur Vocal from the App Store."),
            ])]
        }
        return chapters
    }()
}

/// Contents of the manual as headings that open and close. Chapters contain sections, and each section opens to its text.
struct ManualContents: View {
    @State private var openChapters: Set<String> = []
    @State private var openSections: Set<String> = []

    var body: some View {
        HStack(spacing: 8) {
            ActionButton(title: "Expand all") {
                openChapters = Set(Manual.chapters.map(\.id))
                openSections = Set(Manual.chapters.flatMap { chapter in chapter.sections.map { section in section.id } })
            }
            ActionButton(title: "Collapse all") { openChapters = []; openSections = [] }
        }
        ForEach(Manual.chapters) { chapter in
            DisclosureGroup(isExpanded: binding(chapter.id, in: $openChapters)) {
                ForEach(chapter.sections) { section in
                    DisclosureGroup(isExpanded: binding(section.id, in: $openSections)) {
                        Text(section.body)
                            .font(.system(size: 14))
                            .foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.vertical, 4)
                    } label: {
                        Text(section.title).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                    }
                    .tint(Theme.cyan)
                }
            } label: {
                Text(chapter.title).font(.system(size: 16, weight: .bold)).foregroundColor(Theme.cyan)
            }
            .tint(Theme.cyan)
        }
    }

    private func binding(_ id: String, in set: Binding<Set<String>>) -> Binding<Bool> {
        Binding(get: { set.wrappedValue.contains(id) },
                set: { open in if open { set.wrappedValue.insert(id) } else { set.wrappedValue.remove(id) } })
    }
}
