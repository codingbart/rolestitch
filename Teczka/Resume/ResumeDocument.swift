import Foundation

struct ResumeDocument {
    let data: Data
    let fields: [String: Any]

    init(data: Data) throws {
        guard let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let basics = fields["basics"] as? [String: Any],
              let name = basics["name"] as? String,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw ImportError.missingName
        }
        self.fields = fields
        self.data = data
    }

    var name: String { basics["name"] as? String ?? "" }
    var headline: String? { basics["label"] as? String }
    var summary: String? { basics["summary"] as? String }

    private var basics: [String: Any] {
        fields["basics"] as? [String: Any] ?? [:]
    }

    func replacingSummary(with summary: String) throws -> Self {
        var updatedBasics = basics
        updatedBasics["summary"] = summary
        var updatedFields = fields
        updatedFields["basics"] = updatedBasics
        let updatedData = try JSONSerialization.data(
            withJSONObject: updatedFields,
            options: [.prettyPrinted, .sortedKeys]
        )
        return try Self(data: updatedData)
    }

    enum ImportError: LocalizedError {
        case missingName

        var errorDescription: String? {
            "Enter a full name. In a JSON Resume file, it goes in basics.name."
        }
    }
}

struct ResumeSuggestion {
    let requirement: String
    let original: String
    let proposed: String
}

struct ResumeVersion: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let company: String
    let data: Data
}
