import CryptoKit
import Foundation
import SwiftData

struct AIUsage: Decodable {
    let remaining: Int
    let limit: Int
    let resetsAt: String

    var resetText: String {
        guard let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(resetsAt)
        else { return "Resets at \(resetsAt)." }
        return "Resets \(date.formatted(date: .abbreviated, time: .shortened))."
    }
}

struct MatchResponse: Decodable {
    struct Check: Codable {
        let quote: String
        let evidenceID: String
    }
    let checks: [Check]
    let revision: String?
    let usage: AIUsage?
}

@Model
final class SavedMatch {
    @Attribute(.unique) var key: String
    var profileHash: Data
    var revision: String?
    var data: Data
    var checkedAt: Date

    init(key: String, profileHash: Data, revision: String?, data: Data) {
        self.key = key
        self.profileHash = profileHash
        self.revision = revision
        self.data = data
        self.checkedAt = .now
    }

    static func fingerprint(_ items: [CareerProfileItem]) -> Data {
        // Only the fields submitted for matching affect the evidence IDs.
        var hash = SHA256()
        for item in items {
            for value in [item.id, item.text] {
                withUnsafeBytes(of: UInt64(value.utf8.count).bigEndian) { hash.update(bufferPointer: $0) }
                hash.update(data: Data(value.utf8))
            }
        }
        return Data(hash.finalize())
    }

    func checks(for items: [CareerProfileItem], revision current: String?) -> [MatchResponse.Check]? {
        guard current == nil || current == revision, profileHash == Self.fingerprint(items) else { return nil }
        return try? JSONDecoder().decode([MatchResponse.Check].self, from: data)
    }
}
