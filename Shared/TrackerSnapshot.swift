import Foundation

struct TrackerSnapshot: Codable, Equatable, Sendable {
    static let kind = "RoleStitchTracker"
    static let preference = "widget.showCounts"
    let tracked: Int
    let submitted: Int
    let interviewing: Int

    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.pl.teczka.app")?
            .appendingPathComponent("tracker-widget.json")
    }

    static func read() -> Self? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func update(_ value: Self?) throws {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        if let value {
            try JSONEncoder().encode(value).write(to: url, options: [.atomic, .completeFileProtection])
        } else if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
