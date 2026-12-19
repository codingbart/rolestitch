import Foundation

struct JobRecommendations {
    struct Result: Identifiable {
        let offer: JobOffer
        let reason: String?
        var id: String { offer.id }
    }

    private let roles: Set<String>
    private let skills: Set<String>
    private let interests: Set<String>
    private let companies: Set<String>
    var hasSignals: Bool { !roles.isEmpty || !skills.isEmpty || !interests.isEmpty || !companies.isEmpty }

    init(profile: ResumeDocument?, saved: [JobOffer]) {
        let positions = profile?.records("work").compactMap { ($0 as? [String: Any])?["position"] as? String } ?? []
        roles = Set((positions + [profile?.headline ?? ""]).flatMap(Self.words))
        let groups = profile?.records("skills") as? [[String: Any]] ?? []
        skills = Set(groups.flatMap { group in
            ([group["name"] as? String ?? ""] + (group["keywords"] as? [String] ?? [])).flatMap(Self.words)
        })
        interests = Set(saved.flatMap { Self.words($0.title) })
        companies = Set(saved.map { $0.company.lowercased() }.filter { !$0.isEmpty })
    }

    private static let ignored: Set<String> = [
        "and", "the", "for", "with", "of", "in", "to", "remote", "hybrid", "senior", "junior", "mid",
        "lead", "staff", "principal", "manager", "specialist", "engineer", "developer", "full", "time",
        "specjalista", "ds", "ii", "iii", "job", "work", "team"
    ]

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "+" && $0 != "#" }
            .map(String.init).filter { $0.count > 1 && !ignored.contains($0) && $0.contains(where: \.isLetter) }
    }

    private func evaluate(_ job: JobOffer) -> (score: Int, result: Result) {
        let terms = Set(Self.words(job.title))
        let role = terms.intersection(roles)
        let skill = terms.intersection(skills)
        let similar = terms.intersection(interests)
        let knownCompany = companies.contains(job.company.lowercased())
        let score = role.count * 4 + skill.count * 3 + similar.count * 2 + (knownCompany ? 1 : 0)
        let reason: String?
        if !role.isEmpty { reason = "Similar to your experience" }
        else if !skill.isEmpty { reason = "Matches your skills" }
        else if !similar.isEmpty { reason = "Similar to saved jobs" }
        else if knownCompany { reason = "Company in your saved jobs" }
        else { reason = nil }
        return (score, Result(offer: job, reason: reason))
    }

    // Keep previously displayed pages in place as infinite scrolling appends results.
    func ranked(_ jobs: [JobOffer], batchSize: Int = 30) -> [Result] {
        stride(from: 0, to: jobs.count, by: batchSize).flatMap { start in
            jobs[start..<min(start + batchSize, jobs.count)].map(evaluate)
                .sorted { $0.score > $1.score }.map(\.result)
        }
    }
}
