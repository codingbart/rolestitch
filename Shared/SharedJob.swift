import Foundation

struct SharedJob: Identifiable, Codable, Equatable {
    let id: UUID
    let link: String
    let text: String

    init(link: String = "", text: String = "") {
        id = UUID()
        self.link = link
        self.text = text
    }

    static func webURL(_ raw: String) -> URL? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard input.utf8.count <= 4096, !input.contains(where: { $0.isWhitespace }),
              var parts = URLComponents(string: input), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil else { return nil }
        parts.scheme = "https"
        parts.host = host.lowercased()
        // These boards identify the posting by path. Do not retain referral data.
        if board(parts.url) != nil && parts.path.hasPrefix("/job-offer/") {
            parts.query = nil
            parts.fragment = nil
        }
        return parts.url
    }

    static func board(_ url: URL?) -> String? {
        guard let host = url?.host()?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) else { return nil }
        for (domain, name) in [("justjoin.it", "Just Join IT"), ("rocketjobs.pl", "RocketJobs")] {
            if host == domain || host.hasSuffix("." + domain) { return name }
        }
        return nil
    }

    static func fromText(_ raw: String) -> Self? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let url = webURL(text) { return Self(link: url.absoluteString) }
        if let match = text.firstMatch(of: /https:\/\/[^\s]+/), let url = webURL(String(match.output)) {
            return Self(link: url.absoluteString)
        }
        guard text.utf16.count <= 6200, !text.contains("://") else { return nil }
        return Self(text: text)
    }
}

// One file per share keeps consecutive shares independent across processes.
struct ShareInbox {
    let directory: URL
    static var shared: Self? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.pl.teczka.app")
            .map { Self(directory: $0.appendingPathComponent("SharedJobs", isDirectory: true)) }
    }

    func enqueue(_ job: SharedJob) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(job).write(to: file(job.id), options: [.atomic, .completeFileProtection])
    }

    func next() -> SharedJob? {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) else { return nil }
        func created(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast }
        for url in urls.sorted(by: { created($0) < created($1) }) where url.pathExtension == "json" {
            if let data = try? Data(contentsOf: url), let job = try? JSONDecoder().decode(SharedJob.self, from: data),
               url.lastPathComponent == file(job.id).lastPathComponent { return job }
        }
        return nil
    }

    func remove(_ job: SharedJob) throws { try FileManager.default.removeItem(at: file(job.id)) }
    private func file(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".json") }
}
