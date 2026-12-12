import SwiftUI

struct ResumePreview: View {
    let document: ResumeDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 7) {
                Text(document.name).font(.title2.bold())
                if let headline = document.headline { Text(headline).foregroundStyle(.secondary) }
                if let basics = document.fields["basics"] as? [String: Any] {
                    let contact = ["email", "phone", "url"].compactMap { basics[$0] as? String }
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                    if !contact.isEmpty { Text(contact).font(.footnote).foregroundStyle(.secondary) }
                }
                if let summary = document.summary { Text(summary) }
            }
            resumeSection("Work Experience", key: "work", title: ["position", "name"], details: "summary", bullets: "highlights")
            resumeSection("Skills", key: "skills", title: ["name"], details: nil, bullets: "keywords", inline: true)
            resumeSection("Projects", key: "projects", title: ["name"], details: "description", bullets: "highlights")
            resumeSection("Education", key: "education", title: ["institution", "studyType", "area"], details: nil, bullets: nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private func resumeSection(
        _ label: String,
        key: String,
        title: [String],
        details: String?,
        bullets: String?,
        inline: Bool = false
    ) -> some View {
        let entries = document.records(key).compactMap { $0 as? [String: Any] }
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(label).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(entries.indices, id: \.self) { index in
                    let entry = entries[index]
                    let heading = title.compactMap { entry[$0] as? String }.filter { !$0.isEmpty }.joined(separator: " · ")
                    let dates = ["startDate", "endDate"].compactMap { entry[$0] as? String }
                        .filter { !$0.isEmpty }.joined(separator: " – ")
                    let lines = bullets.flatMap { entry[$0] as? [String] } ?? []
                    VStack(alignment: .leading, spacing: 6) {
                        if !heading.isEmpty { Text(heading).font(.subheadline.bold()) }
                        if !dates.isEmpty { Text(dates).font(.footnote).foregroundStyle(.secondary) }
                        if let details, let description = entry[details] as? String { Text(description) }
                        if inline {
                            if !lines.isEmpty { Text(lines.joined(separator: ", ")) }
                        } else {
                            ForEach(lines.indices, id: \.self) { line in
                                Text("• \(lines[line])")
                            }
                        }
                    }
                }
            }
        }
    }
}
