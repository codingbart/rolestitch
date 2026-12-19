import CryptoKit
import Foundation

struct PrivateJobDraft {
    var link = ""
    var title = ""
    var company = ""
    var location = ""
    var summary = ""

    init(shared: SharedJob? = nil, existing: JobOffer? = nil) {
        link = existing?.originalURL?.absoluteString ?? shared?.link ?? ""
        title = existing?.title ?? ""
        company = existing?.company ?? ""
        location = existing?.location ?? ""
        summary = existing?.privateDescription ?? shared?.text ?? ""
    }

    var url: URL? { SharedJob.webURL(link) }
    var board: String? { SharedJob.board(url) }
    var problem: String? {
        if !link.trimmed.isEmpty && url == nil { return "Use a complete https:// link without login details." }
        if url == nil && summary.trimmed.isEmpty { return "Add a link or write a description." }
        if title.trimmed.utf16.count > 180 || company.trimmed.utf16.count > 180 || location.trimmed.utf16.count > 180 {
            return "Use up to 180 characters per field."
        }
        if summary.utf16.count > 6200 { return "Shorten your description to 6,200 characters." }
        return nil
    }

    func makeOffer(id: String = "private:" + UUID().uuidString) throws -> JobOffer {
        guard problem == nil else { throw CocoaError(.validationMissingMandatoryProperty) }
        let text = summary.trimmed
        let fallback = text.split(whereSeparator: \.isNewline).first.map { String($0.prefix(65)) }
        let name = title.trimmed.isEmpty ? (fallback ?? "Saved job link") : title.trimmed
        let employer = company.trimmed.isEmpty ? (board ?? url?.host() ?? "Private job") : company.trimmed
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let data = try encoder.encode([name, text])
        let revision = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return JobOffer(id: id, title: name, company: employer, location: location.trimmed,
                        arrangement: "", symbol: "bookmark", originalURL: url, revision: revision,
                        privateDescription: text)
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
