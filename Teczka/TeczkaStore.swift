import Foundation
import CryptoKit
import Observation
import SwiftData

@MainActor
@Observable
final class TeczkaStore {
    private(set) var changes = 0
    let discovery: JobDiscovery
    private var matches: [String: SavedMatch] = [:]
    private let context: ModelContext
    private let profile: CareerProfile
    private var tailored: [TailoredResume]
    private var applications: [String: TrackedJob] = [:]
    private(set) var savedJobs: [JobOffer] = []
    private var personalResume: ResumeDocument?
    private let bundledResume: ResumeDocument?

    var versions: [ResumeVersion] { tailored.map(\.version) }
    var resume: ResumeDocument? { personalResume ?? bundledResume }
    var usesDemoResume: Bool { personalResume == nil && bundledResume != nil }

    static func container(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(for: CareerProfile.self, TrackedJob.self, TailoredResume.self, SavedMatch.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none))
    }

    init(container: ModelContainer, defaults: UserDefaults = .standard, userID: String? = nil) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        self.context = context
        let owner = userID.map { "account.\($0)." } ?? ""
        discovery = JobDiscovery(defaults: defaults, owner: owner)
        let profiles = FetchDescriptor<CareerProfile>(predicate: #Predicate { $0.owner == owner })
        if let existing = try context.fetch(profiles).first {
            profile = existing
        } else {
            profile = try Self.migrate(owner: owner, defaults: defaults, context: context)
        }
        personalResume = try profile.resumeData.map(ResumeDocument.init(data:))
        bundledResume = Bundle.main.url(forResource: "DemoResume", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? ResumeDocument(data: $0) }
        tailored = try context.fetch(FetchDescriptor<TailoredResume>(
            predicate: #Predicate { $0.owner == owner }, sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        ))
        let prefix = owner + "match."
        let records = try context.fetch(FetchDescriptor<SavedMatch>(predicate: #Predicate { $0.key.starts(with: prefix) }))
        matches = Dictionary(uniqueKeysWithValues: records.map { (String($0.key.dropFirst(prefix.count)), $0) })
        let jobs = try context.fetch(FetchDescriptor<TrackedJob>(
            predicate: #Predicate { $0.owner == owner }, sortBy: [SortDescriptor(\.savedAt, order: .reverse)]
        ))
        for job in jobs {
            let offer = try JSONDecoder().decode(JobOffer.self, from: job.offerData)
            // Keep historical application data on disk, but hide retired offline listings.
            guard !["ios", "mobile", "frontend", "qa"].contains(offer.id) else { continue }
            applications[offer.id] = job
            savedJobs.append(offer)
        }
    }

    // The profile is also the migration marker, even for an account using the sample resume.
    private static func migrate(owner: String, defaults: UserDefaults, context: ModelContext) throws -> CareerProfile {
        let data = defaults.data(forKey: owner + "baseResume")
        if let data { _ = try ResumeDocument(data: data) }
        let profile = CareerProfile(owner: owner, resumeData: data)
        context.insert(profile)
        let decoder = JSONDecoder()
        let jobs = try defaults.data(forKey: owner + "savedJobs").map {
            try decoder.decode([JobOffer].self, from: $0)
        } ?? []
        let versions = try defaults.data(forKey: owner + "resumeVersions").map {
            try decoder.decode([ResumeVersion].self, from: $0)
        } ?? []
        let now = Date.now
        for (index, offer) in jobs.enumerated() {
            context.insert(try TrackedJob(owner: owner, offer: offer, savedAt: now.addingTimeInterval(-Double(index))))
        }
        for (index, version) in versions.enumerated() {
            context.insert(TailoredResume(owner: owner, version: version, updatedAt: now.addingTimeInterval(-Double(index))))
        }
        try context.save()
        for key in ["savedOffers", "savedJobs", "baseResume", "resumeVersions"] {
            defaults.removeObject(forKey: owner + key)
        }
        return profile
    }

    func savedMatch(for offer: JobOffer) -> SavedMatch? { matches[offer.id] }

    func matchScore(for offer: JobOffer, profileHash: Data) -> Int? {
        guard let match = matches[offer.id], match.profileHash == profileHash,
              offer.revision == nil || match.revision == offer.revision,
              let checks = try? JSONDecoder().decode([MatchResponse.Check].self, from: match.data),
              !checks.isEmpty else { return nil }
        return Int((100 * Double(checks.filter { !$0.evidenceID.isEmpty }.count) / Double(checks.count)).rounded())
    }

    func isApplied(_ offer: JobOffer) -> Bool {
        guard let job = application(for: offer) else { return false }
        return job.stage != .saved || job.appliedAt != nil
    }

    func saveMatch(_ response: MatchResponse, for offer: JobOffer, items: [CareerProfileItem]) throws {
        guard !response.checks.isEmpty else { return }
        let hash = SavedMatch.fingerprint(items)
        let data = try JSONEncoder().encode(response.checks)
        if let match = savedMatch(for: offer) {
            match.data = data
            match.checkedAt = .now
            match.profileHash = hash
            match.revision = response.revision
        } else {
            let match = SavedMatch(key: profile.owner + "match." + offer.id, profileHash: hash,
                                   revision: response.revision, data: data)
            context.insert(match)
            try persist()
            matches[offer.id] = match
            return
        }
        try persist()
    }

    func application(for offer: JobOffer) -> TrackedJob? { applications[offer.id] }
    func isSaved(_ offer: JobOffer) -> Bool { application(for: offer) != nil }

    func persist() throws {
        do { try context.save(); changes += 1 }
        catch {
            context.rollback()
            throw error
        }
    }

    func updatePrivateJob(_ offer: JobOffer, replacing previous: JobOffer) throws {
        guard offer.isPrivate, offer.id == previous.id, let job = application(for: offer),
              let index = savedJobs.firstIndex(where: { $0.id == offer.id }),
              savedJobs[index].revision == previous.revision, savedJobs[index].originalURL == previous.originalURL,
              savedJobs[index].company == previous.company, savedJobs[index].location == previous.location else { throw CocoaError(.fileWriteUnknown) }
        job.offerData = try JSONEncoder().encode(offer)
        try persist()
        savedJobs[index] = offer
    }

    func toggleSaved(_ offer: JobOffer) throws {
        if let job = application(for: offer) {
            context.delete(job)
            try persist()
            applications.removeValue(forKey: offer.id)
            savedJobs.removeAll { $0.id == offer.id }
        } else {
            let job = try TrackedJob(owner: profile.owner, offer: offer)
            context.insert(job)
            try persist()
            applications[offer.id] = job
            savedJobs.insert(offer, at: 0)
        }
    }

    func importResume(data: Data) throws {
        try saveResume(ResumeDocument(data: data))
    }

    func saveResume(_ document: ResumeDocument?) throws {
        profile.resumeData = document?.data
        try persist()
        personalResume = document
    }

    func version(for offer: JobOffer) -> ResumeVersion? {
        tailored.first { $0.jobID == offer.id }?.version
    }

    func saveVersion(_ resume: ResumeDocument, for offer: JobOffer) throws -> ResumeVersion {
        let version = ResumeVersion(id: offer.id, title: offer.title, company: offer.company, data: resume.data)
        let record = TailoredResume(owner: profile.owner, version: version)
        let index = tailored.firstIndex { $0.jobID == offer.id }
        if let index { context.delete(tailored[index]) }
        context.insert(record)
        try persist()
        if let index { tailored.remove(at: index) }
        tailored.insert(record, at: 0)
        return version
    }
}

struct CandidateSnapshot: Codable {
    struct Application: Codable {
        let job: JobOffer
        let date: Date
        let stage: String
        let applied: Date?
        let notes: String
        let attached: Data?
    }
    struct Match: Codable {
        let hash: Data
        let revision: String?
        let checks: Data
        let date: Date
    }
    let resume: Data?
    let applications: [Application]
    let versions: [ResumeVersion]
    let matches: [String: Match]
}

extension TeczkaStore {
    var accountID: String? {
        profile.owner.isEmpty ? nil : String(profile.owner.dropFirst("account.".count).dropLast())
    }

    func snapshot() throws -> Data {
        let jobs = savedJobs.compactMap { offer -> CandidateSnapshot.Application? in
            guard let job = application(for: offer) else { return nil }
            return .init(job: offer, date: job.savedAt, stage: job.stageName, applied: job.appliedAt,
                         notes: job.notes, attached: job.submittedResume)
        }
        let results = matches.mapValues {
            CandidateSnapshot.Match(hash: $0.profileHash, revision: $0.revision, checks: $0.data, date: $0.checkedAt)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(CandidateSnapshot(resume: personalResume?.data, applications: jobs,
                                                    versions: versions, matches: results))
    }

    func restoreSnapshot(_ data: Data) throws -> [String] {
        let snapshot = try JSONDecoder().decode(CandidateSnapshot.self, from: data)
        let resume = try snapshot.resume.map(ResumeDocument.init(data:))
        let owner = profile.owner
        var restored: [String: TrackedJob] = [:]
        for entry in snapshot.applications {
            let id = entry.job.id
            let validLink = entry.job.originalURL.map { SharedJob.webURL($0.absoluteString) != nil }
                ?? (entry.job.isPrivate && entry.job.supportsAI)
            guard restored[id] == nil, validLink,
                  ApplicationStage(rawValue: entry.stage) != nil else { throw CocoaError(.fileReadCorruptFile) }
            let job = try TrackedJob(owner: owner, offer: entry.job, savedAt: entry.date)
            job.stageName = entry.stage
            job.notes = entry.notes
            job.appliedAt = entry.applied
            job.submittedResume = entry.attached
            if let local = applications[id] {
                job.reminderID = local.reminderID
                job.reminderDate = local.reminderDate
            }
            restored[id] = job
        }
        let versions = try snapshot.versions.enumerated().map { index, version in
            _ = try ResumeDocument(data: version.data)
            return TailoredResume(owner: owner, version: version, updatedAt: Date.now.addingTimeInterval(-Double(index)))
        }
        for match in snapshot.matches.values {
            _ = try JSONDecoder().decode([MatchResponse.Check].self, from: match.checks)
        }
        let removed = applications.compactMap { restored[$0.key] == nil ? $0.value.reminderID : nil }
        applications.values.forEach { context.delete($0) }
        tailored.forEach { context.delete($0) }
        restored.values.forEach { context.insert($0) }
        versions.forEach { context.insert($0) }
        var results: [String: SavedMatch] = [:]
        for (id, value) in snapshot.matches {
            let match = matches[id] ?? SavedMatch(key: owner + "match." + id, profileHash: value.hash,
                                                   revision: value.revision, data: value.checks)
            if matches[id] == nil { context.insert(match) }
            match.profileHash = value.hash
            match.revision = value.revision
            match.data = value.checks
            match.checkedAt = value.date
            results[id] = match
        }
        for (id, match) in matches where results[id] == nil { context.delete(match) }
        profile.resumeData = snapshot.resume
        try persist()
        personalResume = resume
        savedJobs = snapshot.applications.map(\.job)
        applications = restored
        tailored = versions
        matches = results
        return removed
    }
}

struct SyncCheckpoint: Codable {
    enum Direction { case upload, download, same, conflict }
    let version: String
    let digest: Data

    init(version: String, data: Data) {
        self.version = version
        digest = Data(SHA256.hash(data: data))
    }

    static func direction(previous: Self?, local: Data, remote: Data?, version: String?, empty: Bool) -> Direction {
        if local == remote { return .same }
        guard let previous else {
            if remote == nil { return empty ? .same : .upload }
            return empty ? .download : .conflict
        }
        guard remote != nil else { return .conflict }
        if previous.version == version { return .upload }
        return previous.digest == Data(SHA256.hash(data: local)) ? .download : .conflict
    }
}

extension TeczkaStore {
    var isEmpty: Bool { personalResume == nil && savedJobs.isEmpty && tailored.isEmpty && matches.isEmpty }

    func eraseAccountData() throws -> [String] {
        guard accountID != nil else { return [] }
        let owner = profile.owner
        let jobs = try context.fetch(FetchDescriptor<TrackedJob>(predicate: #Predicate { $0.owner == owner }))
        let ids = jobs.map(\.reminderID) + discovery.searches.map { $0.id.uuidString }
        jobs.forEach { context.delete($0) }
        tailored.forEach { context.delete($0) }
        matches.values.forEach { context.delete($0) }
        context.delete(profile)
        try context.save()
        discovery.erase()
        return ids
    }
}
