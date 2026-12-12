import Foundation
import Observation

@MainActor
@Observable
final class TeczkaStore {
    private let defaults: UserDefaults
    private let prefix: String
    private(set) var savedJobs: [JobOffer]
    private var personalResume: ResumeDocument?
    private(set) var versions: [ResumeVersion]

    private let bundledResume: ResumeDocument?

    var resume: ResumeDocument? { personalResume ?? bundledResume }
    var usesDemoResume: Bool { personalResume == nil && bundledResume != nil }

    init(defaults: UserDefaults = .standard, userID: String? = nil) {
        // Keep pre-account data in the guest namespace.
        let prefix = userID.map { "account.\($0)." } ?? ""
        self.prefix = prefix
        self.defaults = defaults
        let previousIDs = Set(defaults.stringArray(forKey: prefix + "savedOffers") ?? [])
        self.savedJobs = defaults.data(forKey: prefix + "savedJobs").flatMap {
            (try? JSONDecoder().decode([JobOffer].self, from: $0))?.map { saved in
                JobOffer.demoOffers.first { $0.id == saved.id } ?? saved
            }
        } ?? JobOffer.demoOffers.filter { previousIDs.contains($0.id) }
        self.personalResume = defaults.data(forKey: prefix + "baseResume").flatMap {
            try? ResumeDocument(data: $0)
        }
        self.versions = defaults.data(forKey: prefix + "resumeVersions").flatMap {
            try? JSONDecoder().decode([ResumeVersion].self, from: $0)
        } ?? []
        self.bundledResume = Bundle.main.url(forResource: "DemoResume", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? ResumeDocument(data: $0) }
    }

    func isSaved(_ offer: JobOffer) -> Bool {
        savedJobs.contains { $0.id == offer.id }
    }

    func toggleSaved(_ offer: JobOffer) {
        if let index = savedJobs.firstIndex(where: { $0.id == offer.id }) {
            savedJobs.remove(at: index)
        } else {
            savedJobs.insert(offer, at: 0)
        }
        if let data = try? JSONEncoder().encode(savedJobs) {
            defaults.set(data, forKey: prefix + "savedJobs")
        }
    }

    func importResume(data: Data) throws {
        saveResume(try ResumeDocument(data: data))
    }

    func saveResume(_ document: ResumeDocument) {
        defaults.set(document.data, forKey: prefix + "baseResume")
        personalResume = document
    }

    func restoreDemoResume() {
        defaults.removeObject(forKey: prefix + "baseResume")
        personalResume = nil
    }

    func version(for offer: JobOffer) -> ResumeVersion? {
        versions.first { $0.id == offer.id }
    }

    func saveVersion(_ resume: ResumeDocument, for offer: JobOffer) throws -> ResumeVersion {
        let version = ResumeVersion(
            id: offer.id,
            title: offer.title,
            company: offer.company,
            data: resume.data
        )
        var updatedVersions = versions.filter { $0.id != offer.id }
        updatedVersions.insert(version, at: 0)
        let serialized = try JSONEncoder().encode(updatedVersions)
        defaults.set(serialized, forKey: prefix + "resumeVersions")
        versions = updatedVersions
        return version
    }
}
