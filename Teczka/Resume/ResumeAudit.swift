import SwiftUI

struct ResumeAudit {
    struct Check: Identifiable {
        let title: String
        let tip: String
        let points: Int
        let passed: Bool
        var id: String { title }
    }

    let checks: [Check]
    var score: Int { checks.filter(\.passed).reduce(0) { $0 + $1.points } }

    init(_ document: ResumeDocument?) {
        typealias Row = [String: Any]
        func text(_ row: Row, _ field: String) -> String {
            (row[field] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func list(_ row: Row, _ field: String) -> [String] {
            (row[field] as? [String] ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        let basics = document?.fields["basics"] as? Row ?? [:]
        let work = document?.records("work") as? [Row] ?? []
        let projects = document?.records("projects") as? [Row] ?? []
        let skills = document?.records("skills") as? [Row] ?? []
        let email = text(basics, "email")
        let contact = email.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil ||
            text(basics, "phone").filter(\.isNumber).count >= 7
        let roles = work.filter { !text($0, "position").isEmpty && !text($0, "name").isEmpty }
        let examples = projects.filter { !text($0, "name").isEmpty }
        let details = roles.flatMap { [text($0, "summary")] + list($0, "highlights") }
            + examples.map { text($0, "description") }
        let keywords = skills.flatMap { list($0, "keywords") } + examples.flatMap { list($0, "keywords") }
        checks = [
            Check(title: "Contact details", tip: "Add an email address or a phone number with at least seven digits.",
                  points: 15, passed: contact),
            Check(title: "Professional title", tip: "Add a clear title such as “Product Designer”.",
                  points: 10, passed: !text(basics, "label").isEmpty),
            Check(title: "Summary", tip: "Use at least 50 characters to describe your specialty and a concrete result.",
                  points: 10, passed: text(basics, "summary").count >= 50),
            Check(title: "Experience or projects", tip: "List a role with an employer, or name a project you worked on.",
                  points: 20, passed: !roles.isEmpty || !examples.isEmpty),
            Check(title: "Specific contributions", tip: "Describe your contribution in a job or project entry using at least 40 characters.",
                  points: 20, passed: details.contains { $0.count >= 40 }),
            Check(title: "Evidence of impact", tip: "Add a nonempty achievement under a job or a link to a named project.",
                  points: 10, passed: roles.contains { !list($0, "highlights").isEmpty } ||
                    examples.contains { SharedJob.webURL(text($0, "url")) != nil }),
            Check(title: "Skills", tip: "List at least three distinct skills in Skills or project technologies.",
                  points: 15, passed: Set(keywords.map { $0.lowercased() }).count >= 3)
        ]
    }
}

struct ResumeAuditView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var editing = false

    var body: some View {
        let document = store.usesDemoResume ? nil : store.resume
        let audit = ResumeAudit(document)
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(audit.score) / 100").font(.largeTitle.bold()).monospacedDigit()
                    ProgressView(value: Double(audit.score), total: 100).tint(Palette.lime)
                    Text("This checklist measures profile completeness on this device. It can’t predict a hiring decision.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.vertical, 8)
                Button(document == nil ? "Create Career Profile" : "Edit Career Profile") { editing = true }
            }
            ForEach([false, true], id: \.self) { passed in
                let rows = audit.checks.filter { $0.passed == passed }
                if !rows.isEmpty {
                    Section(passed ? "Completed" : "Next steps") {
                        ForEach(rows) { row in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label(row.title, systemImage: passed ? "checkmark.circle.fill" : "circle")
                                    Spacer()
                                    Text("\(row.points) pts").font(.caption.bold()).foregroundStyle(.secondary)
                                }
                                if !passed { Text(row.tip).font(.subheadline).foregroundStyle(.secondary) }
                            }.padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .roleStitchList()
        .navigationTitle("Resume Score")
        .sheet(isPresented: $editing) { ResumeEditorView(document: document) }
    }
}
