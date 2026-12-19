import Foundation
import Observation

struct JobFilters: Codable, Equatable {
    enum Level: String, Codable, CaseIterable { case junior = "Junior", mid = "Mid", senior = "Senior", lead = "Lead" }
    enum Mode: String, Codable, CaseIterable { case remote = "Remote", hybrid = "Hybrid", onsite = "On-site" }
    enum Age: Int, Codable, CaseIterable {
        case day = 1, week = 7, month = 30
        var title: String { self == .day ? "Last 24 hours" : "Last \(rawValue) days" }
    }
    var level: Level?
    var mode: Mode?
    var age: Age?
    var companies: Set<String> = []
    var hideApplied = false
}

struct JobSearch: Codable, Equatable {
    var text: String
    var region: JobRegion
    var specialties: Set<JobSpecialty>
    var filters: JobFilters
}

struct SavedSearch: Identifiable, Codable {
    let id: UUID
    let name: String
    let search: JobSearch
    var alertSince: Date?
    var followedCompany: String?
}

struct HiddenJob: Identifiable, Codable {
    let id: String
    let title: String
    let company: String
}

@MainActor
@Observable
final class JobDiscovery {
    private let defaults: UserDefaults
    private let prefix: String
    private(set) var searches: [SavedSearch]
    private(set) var hidden: [String: HiddenJob]
    private(set) var previousVisit: Date?

    init(defaults: UserDefaults, owner: String) {
        self.defaults = defaults
        let prefix = owner + "discovery."
        self.prefix = prefix
        let decoder = JSONDecoder()
        searches = defaults.data(forKey: prefix + "searches").flatMap {
            try? decoder.decode([SavedSearch].self, from: $0)
        } ?? []
        hidden = defaults.data(forKey: prefix + "hidden").flatMap {
            try? decoder.decode([String: HiddenJob].self, from: $0)
        } ?? [:]
        previousVisit = defaults.object(forKey: prefix + "visit") as? Date
    }

    func erase() {
        for key in ["searches", "hidden", "visit"] { defaults.removeObject(forKey: prefix + key) }
        searches = []
        hidden = [:]
        previousVisit = nil
    }

    func beginVisit() {
        previousVisit = defaults.object(forKey: prefix + "visit") as? Date
    }

    func recordVisit(at date: Date = .now) {
        defaults.set(date, forKey: prefix + "visit")
    }

    func isNew(_ offer: JobOffer) -> Bool {
        guard let previousVisit, let firstSeen = offer.firstSeen else { return false }
        return firstSeen > previousVisit.timeIntervalSince1970 * 1000
    }

    func save(_ search: JobSearch, name: String) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        searches.insert(SavedSearch(id: UUID(), name: title, search: search), at: 0)
        defaults.set(try? JSONEncoder().encode(searches), forKey: prefix + "searches")
    }

    func follow(_ company: String) {
        let name = company.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf16.count <= 120,
              !searches.contains(where: { $0.followedCompany == name }) else { return }
        let search = JobSearch(text: "", region: .all, specialties: [], filters: JobFilters(companies: [name]))
        searches.insert(SavedSearch(id: UUID(), name: name, search: search, followedCompany: name), at: 0)
        defaults.set(try? JSONEncoder().encode(searches), forKey: prefix + "searches")
    }

    func setAlert(_ id: UUID, since: Date?) {
        guard let index = searches.firstIndex(where: { $0.id == id }) else { return }
        searches[index].alertSince = since
        defaults.set(try? JSONEncoder().encode(searches), forKey: prefix + "searches")
    }

    func reloadSearches() {
        if let data = defaults.data(forKey: prefix + "searches"),
           let saved = try? JSONDecoder().decode([SavedSearch].self, from: data) { searches = saved }
    }

    func delete(_ search: SavedSearch) {
        searches.removeAll { $0.id == search.id }
        defaults.set(try? JSONEncoder().encode(searches), forKey: prefix + "searches")
    }

    func hide(_ job: JobOffer) {
        hidden[job.id] = HiddenJob(id: job.id, title: job.title, company: job.company)
        defaults.set(try? JSONEncoder().encode(hidden), forKey: prefix + "hidden")
    }

    func restore(_ id: String) {
        hidden.removeValue(forKey: id)
        defaults.set(try? JSONEncoder().encode(hidden), forKey: prefix + "hidden")
    }
}
