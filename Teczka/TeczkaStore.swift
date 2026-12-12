import Foundation
import Observation

@MainActor
@Observable
final class TeczkaStore {
    private let defaults: UserDefaults
    private var savedIDs: Set<String>
    private var personalResume: ResumeDocument?
    private(set) var versions: [ResumeVersion]

    private let bundledResume: ResumeDocument?

    var resume: ResumeDocument? { personalResume ?? bundledResume }
    var usesDemoResume: Bool { personalResume == nil && bundledResume != nil }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.savedIDs = Set(defaults.stringArray(forKey: "savedOffers") ?? [])
        self.personalResume = defaults.data(forKey: "baseResume").flatMap {
            try? ResumeDocument(data: $0)
        }
        self.versions = defaults.data(forKey: "resumeVersions").flatMap {
            try? JSONDecoder().decode([ResumeVersion].self, from: $0)
        } ?? []
        self.bundledResume = Bundle.main.url(forResource: "DemoResume", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? ResumeDocument(data: $0) }
    }

    func isSaved(_ offer: JobOffer) -> Bool {
        savedIDs.contains(offer.id)
    }

    func toggleSaved(_ offer: JobOffer) {
        if savedIDs.remove(offer.id) == nil {
            savedIDs.insert(offer.id)
        }
        defaults.set(savedIDs.sorted(), forKey: "savedOffers")
    }

    func importResume(data: Data) throws {
        saveResume(try ResumeDocument(data: data))
    }

    func saveResume(_ document: ResumeDocument) {
        defaults.set(document.data, forKey: "baseResume")
        personalResume = document
    }

    func restoreDemoResume() {
        defaults.removeObject(forKey: "baseResume")
        personalResume = nil
    }

    func version(for offer: JobOffer) -> ResumeVersion? {
        versions.first { $0.id == offer.id }
    }

    func suggestion(for offer: JobOffer) -> ResumeSuggestion? {
        guard usesDemoResume,
              let suggestion = offer.demoSuggestion,
              resume?.summary == suggestion.original
        else { return nil }

        return suggestion
    }

    func applySuggestion(for offer: JobOffer) throws -> ResumeVersion? {
        guard let suggestion = suggestion(for: offer), let resume else { return nil }
        let updatedResume = try resume.replacingSummary(with: suggestion.proposed)
        let version = ResumeVersion(
            id: offer.id,
            title: offer.title,
            company: offer.company,
            data: updatedResume.data
        )
        var updatedVersions = versions.filter { $0.id != offer.id }
        updatedVersions.insert(version, at: 0)
        let serialized = try JSONEncoder().encode(updatedVersions)
        defaults.set(serialized, forKey: "resumeVersions")
        versions = updatedVersions
        return version
    }
}
