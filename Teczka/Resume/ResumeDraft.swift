import Foundation

struct ResumeDraft {
    static let fullName = ResumeField("name", "Full name")
    static let contactFields = [
        ResumeField("label", "Professional title"),
        ResumeField("email", "Email", kind: .email),
        ResumeField("phone", "Phone", kind: .phone),
        ResumeField("url", "Website", kind: .url),
        ResumeField("summary", "Professional summary", kind: .multiline)
    ]

    private let originalFields: [String: Any]
    var basics: ResumeEntry
    var entries: [ResumeSection: [ResumeEntry]]

    init(document: ResumeDocument? = nil) {
        let fields = document?.fields ?? [:]
        originalFields = fields
        basics = ResumeEntry(fields: fields["basics"] as? [String: Any] ?? [:])
        entries = Dictionary(uniqueKeysWithValues: ResumeSection.allCases.map { section in
            let records = fields[section.rawValue] as? [[String: Any]] ?? []
            return (section, records.map { ResumeEntry(fields: $0) })
        })
    }

    var hasName: Bool {
        !basics[Self.fullName].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func makeDocument() throws -> ResumeDocument {
        var fields = originalFields
        fields["basics"] = basics.fields
        for section in ResumeSection.allCases {
            let records = entries[section, default: []].map(\.fields).filter { !$0.isEmpty }
            if !records.isEmpty || originalFields[section.rawValue] is [[String: Any]] {
                fields[section.rawValue] = records
            }
        }
        let data = try JSONSerialization.data(withJSONObject: fields, options: [.prettyPrinted, .sortedKeys])
        return try ResumeDocument(data: data)
    }
}

struct ResumeEntry: Identifiable {
    let id = UUID()
    private let originalFields: [String: Any]
    private var edits: [ResumeField: String] = [:]

    init(fields: [String: Any] = [:]) {
        originalFields = fields
    }

    var fields: [String: Any] {
        var result = originalFields
        for (field, input) in edits {
            if let separator = field.kind.listSeparator {
                let items = input.components(separatedBy: separator.trimmingCharacters(in: .whitespaces))
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                result[field.id] = items.isEmpty ? nil : items
            } else {
                let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
                result[field.id] = text.isEmpty ? nil : text
            }
        }
        return result
    }

    subscript(field: ResumeField) -> String {
        get {
            if let input = edits[field] {
                return input
            }
            if let separator = field.kind.listSeparator {
                return (originalFields[field.id] as? [String] ?? []).joined(separator: separator)
            }
            return originalFields[field.id] as? String ?? ""
        }
        set { edits[field] = newValue }
    }
}

struct ResumeField: Identifiable, Hashable {
    enum Kind: Hashable {
        case text, multiline, email, phone, url, date, keywords, highlights

        var listSeparator: String? {
            switch self {
            case .keywords: ", "
            case .highlights: "\n"
            default: nil
            }
        }
    }

    let id: String
    let label: String
    let kind: Kind

    init(_ id: String, _ label: String, kind: Kind = .text) {
        self.id = id
        self.label = label
        self.kind = kind
    }
}

enum ResumeSection: String, CaseIterable, Identifiable {
    case work, education, skills, projects

    var id: String { rawValue }

    var title: String {
        switch self {
        case .work: "Work Experience"
        case .education: "Education"
        case .skills: "Skills"
        case .projects: "Projects"
        }
    }

    var itemName: String {
        switch self {
        case .work: "Job"
        case .education: "Education Entry"
        case .skills: "Skill Group"
        case .projects: "Project"
        }
    }

    var fields: [ResumeField] {
        let start = ResumeField("startDate", "Start date", kind: .date)
        let end = ResumeField("endDate", "End date", kind: .date)

        switch self {
        case .work:
            return [
                ResumeField("position", "Job title"), ResumeField("name", "Employer"),
                start, end, ResumeField("summary", "Description", kind: .multiline),
                ResumeField("highlights", "Achievements", kind: .highlights)
            ]
        case .education:
            return [
                ResumeField("institution", "School or university"), ResumeField("area", "Field of study"),
                ResumeField("studyType", "Degree or qualification"), start, end
            ]
        case .skills:
            return [
                ResumeField("name", "Category"), ResumeField("keywords", "Skills", kind: .keywords)
            ]
        case .projects:
            return [
                ResumeField("name", "Project name"), ResumeField("description", "Description", kind: .multiline),
                ResumeField("url", "Project link", kind: .url),
                ResumeField("keywords", "Technologies", kind: .keywords)
            ]
        }
    }
}
