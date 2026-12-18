// swiftc -swift-version 6 Teczka/{Applications,TeczkaStore,Offers/JobOffer,Offers/JobDiscovery,Offers/JobRegion,Offers/JobSpecialty,Offers/SavedMatch,Resume/ResumeDocument,Resume/ResumeTailoring}.swift Tests/TrackerTests.swift -o /tmp/tracker-tests && /tmp/tracker-tests
import Foundation

@main
struct TrackerTests {
    @MainActor static func main() throws {
        var roles: Set<JobSpecialty> = [.technology, .education]
        JobSpecialty.toggle(.mobile, in: &roles)
        precondition(roles == [.mobile, .education])
        JobSpecialty.toggle(.technology, in: &roles)
        precondition(roles == [.technology, .education])
        precondition(JobSpecialty.technology.matches("Android Engineer"))
        precondition(JobSpecialty.education.matches("Math Teacher"))
        precondition(JobSpecialty.logistics.matches("Magazynier"))
        let suite = "tracker-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let container = try TeczkaStore.container(inMemory: true)
        func load(_ user: String? = nil) throws -> TeczkaStore {
            try TeczkaStore(container: container, defaults: defaults, userID: user)
        }

        func fixture(_ id: String) -> JobOffer {
            JobOffer(id: id, title: "Engineer", company: "Example", location: "Warsaw",
                     arrangement: "", symbol: "briefcase", originalURL: URL(string: "https://example.com/jobs"))
        }
        let jobs = [fixture("greenhouse:example:2"), fixture("greenhouse:example:1")]
        let offer = jobs[0]
        let data = Data(#"{"basics":{"name":"Sample Candidate"},"custom":{"extra":42}}"#.utf8)
        let version = ResumeVersion(id: offer.id, title: offer.title, company: offer.company, data: data)
        defaults.set(["ios"], forKey: "savedOffers")
        defaults.set(try JSONEncoder().encode([fixture("mobile"), offer]), forKey: "savedJobs")
        defaults.set(try JSONEncoder().encode(jobs), forKey: "account.one.savedJobs")
        defaults.set(data, forKey: "account.one.baseResume")
        defaults.set(try JSONEncoder().encode([version]), forKey: "account.one.resumeVersions")

        let guest = try load()
        precondition(guest.savedJobs.map(\.id) == [offer.id] && guest.versions.isEmpty)
        let first = try load("one")
        precondition(first.savedJobs.map(\.id) == jobs.map(\.id))
        precondition(first.resume?.data == data && first.versions == [version])
        precondition(defaults.data(forKey: "account.one.baseResume") == nil)
        let job = first.application(for: offer)!
        job.stageName = ApplicationStage.interview.rawValue
        job.notes = "Talk to the team"
        job.appliedAt = .now
        job.reminderDate = Date.now.addingTimeInterval(3600)
        job.submittedResume = first.version(for: offer)?.data
        try first.persist()
        let replacement = try ResumeDocument(data: Data(#"{"basics":{"name":"New Candidate"}}"#.utf8))
        _ = try first.saveVersion(replacement, for: offer)
        let items = [CareerProfileItem(id: "skills.0", text: "Swift")]
        let check = MatchResponse.Check(quote: "Swift required", evidenceID: "skills.0")
        try first.saveMatch(MatchResponse(checks: [check], revision: "v1", usage: nil), for: offer, items: items)
        let hash = SavedMatch.fingerprint(items)
        precondition(first.matchScore(for: offer, profileHash: hash) == 100)
        var newer = offer
        newer.revision = "v2"
        precondition(first.matchScore(for: newer, profileHash: hash) == nil)
        newer.firstSeen = 2000
        precondition(!first.discovery.isNew(newer))
        first.discovery.recordVisit(at: Date(timeIntervalSince1970: 1))
        first.discovery.beginVisit()
        precondition(first.discovery.isNew(newer))
        let search = JobSearch(text: "Swift", region: .poland, specialties: [.mobile],
                               filters: JobFilters(level: .junior, mode: .remote, age: .week,
                                                   companies: ["Example"], hideApplied: true))
        first.discovery.save(search, name: "Remote iOS")
        first.discovery.hide(offer)
        precondition(first.isApplied(offer) && first.isSaved(offer))
        let second = try load("two")
        precondition(second.discovery.searches.isEmpty && second.discovery.hidden.isEmpty)
        let foreign = second.savedMatch(for: offer)
        precondition(foreign == nil)
        precondition(second.savedJobs.isEmpty && second.versions.isEmpty && second.resume?.data != data)
        let restored = try load("one")
        precondition(restored.discovery.searches.first?.search == search)
        precondition(restored.discovery.hidden[offer.id] != nil && restored.isSaved(offer))
        restored.discovery.restore(offer.id)
        restored.discovery.delete(restored.discovery.searches[0])
        let cleaned = try load("one")
        precondition(cleaned.discovery.hidden.isEmpty && cleaned.discovery.searches.isEmpty)
        let match = restored.savedMatch(for: offer)!
        precondition(match.checks(for: items, revision: "v1")?.first?.quote == check.quote)
        precondition(match.checks(for: items, revision: "v2") == nil)
        precondition(match.checks(for: [CareerProfileItem(id: "skills.0", text: "Kotlin")], revision: "v1") == nil)
        try restored.saveMatch(MatchResponse(checks: [check], revision: "v2", usage: nil), for: offer, items: items)
        try restored.saveMatch(MatchResponse(checks: [], revision: "v3", usage: nil), for: offer, items: items)
        let updatedMatch = try load("one").savedMatch(for: offer)
        precondition(updatedMatch?.revision == "v2")
        let saved = restored.application(for: offer)!
        precondition(saved.stage == .interview && saved.notes == job.notes && saved.appliedAt != nil)
        precondition(saved.reminderDate != nil && saved.submittedResume == data)
        precondition(restored.versions.count == 1 && restored.versions.first?.data == replacement.data)
        let copy = try restored.snapshot()
        let otherDevice = try TeczkaStore(container: TeczkaStore.container(inMemory: true), defaults: defaults, userID: "one")
        _ = try otherDevice.restoreSnapshot(copy)
        precondition(otherDevice.resume?.data == data && otherDevice.application(for: offer)?.notes == "Talk to the team")
        precondition(otherDevice.application(for: offer)?.submittedResume == data)
        precondition(otherDevice.application(for: offer)?.reminderDate == nil)
        precondition(otherDevice.versions.first?.data == replacement.data && otherDevice.savedMatch(for: offer) != nil)
        _ = try otherDevice.restoreSnapshot(copy)
        let roundTrip = try otherDevice.snapshot()
        precondition(roundTrip == copy)
        let base = SyncCheckpoint(version: "v1", data: copy)
        let changed = Data("edited".utf8)
        precondition(SyncCheckpoint.direction(previous: nil, local: changed, remote: copy, version: "v1", empty: false) == .conflict)
        precondition(SyncCheckpoint.direction(previous: nil, local: changed, remote: copy, version: "v1", empty: true) == .download)
        precondition(SyncCheckpoint.direction(previous: base, local: copy, remote: changed, version: "v2", empty: false) == .download)
        precondition(SyncCheckpoint.direction(previous: base, local: changed, remote: copy, version: "v1", empty: false) == .upload)
        precondition(SyncCheckpoint.direction(previous: base, local: changed, remote: copy, version: "v2", empty: false) == .conflict)
        precondition(SyncCheckpoint.direction(previous: base, local: changed, remote: nil, version: nil, empty: false) == .conflict)
        precondition(SyncCheckpoint.direction(previous: base, local: copy, remote: copy, version: "v2", empty: false) == .same)
        try restored.toggleSaved(offer)
        try restored.saveResume(nil)
        let reopened = try load("one")
        precondition(!reopened.isSaved(offer) && reopened.versions.count == 1 && reopened.resume?.data != data)
        precondition(guest.application(for: offer)?.stage == .saved)

        defaults.set(Data("invalid".utf8), forKey: "account.bad.savedJobs")
        defaults.set(data, forKey: "account.bad.baseResume")
        do {
            _ = try load("bad")
            fatalError("Expected decoding to fail")
        } catch is DecodingError {}
        precondition(defaults.data(forKey: "account.bad.baseResume") == data)
        defaults.removeObject(forKey: "account.bad.savedJobs")
        let retried = try load("bad")
        precondition(retried.resume?.data == data)
        let reminder = reopened.application(for: jobs[1])!.reminderID
        let ids = try reopened.eraseAccountData()
        precondition(ids == [reminder])
        let empty = try load("one")
        precondition(empty.isEmpty && empty.discovery.searches.isEmpty)
        let preserved = try load()
        precondition(preserved.isSaved(offer))
        print("Tracker migration, account isolation, snapshots, saved matches and recovery passed.")
    }
}
