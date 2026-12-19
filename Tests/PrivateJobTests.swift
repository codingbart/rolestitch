import Foundation
import Testing
@testable import Teczka

struct PrivateJobTests {
    @Test func links() throws {
        for domain in ["justjoin.it", "www.rocketjobs.pl"] {
            let url = "https://" + domain + "/job-offer/fixture"
            let share = try #require(SharedJob.fromText("Page title\n" + url))
            #expect(share.text.isEmpty)
            #expect(SharedJob.webURL(url + "?utm_source=test#ref")?.absoluteString == url)
            let draft = PrivateJobDraft(shared: share)
            #expect(draft.board != nil)
            let job = try draft.makeOffer()
            #expect(job.originalURL?.absoluteString == url)
            #expect(!job.supportsAI)
        }
        #expect(SharedJob.board(URL(string: "https://justjoin.it.example.org")) == nil)
        for link in ["file:///etc", "http://example.org", "https://foo:secret@example.com", "https://", "javascript:alert(0)"] {
            #expect(SharedJob.webURL(link) == nil)
        }
        #expect(PrivateJobDraft().problem != nil)
        #expect(SharedJob.fromText(String(repeating: "a", count: 6201)) == nil)
    }

    @Test func queue() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let inbox = ShareInbox(directory: directory)
        let first = SharedJob(link: "https://example.com/")
        let second = SharedJob(text: "Swift developer")
        try inbox.enqueue(first)
        try inbox.enqueue(second)
        let draft = try #require(inbox.next())
        try inbox.remove(draft)
        let remaining = try #require(inbox.next())
        #expect(draft != remaining)
        #expect([first, second].contains(remaining))
        try inbox.remove(remaining)
        #expect(inbox.next() == nil)
    }

    @Test @MainActor func privateJobRoundTrip() throws {
        let container = try TeczkaStore.container(inMemory: true)
        let store = try TeczkaStore(container: container, userID: "test-private")
        var draft = PrivateJobDraft()
        draft.title = "iOS / Swift"
        draft.summary = "SwiftUI\nKraków"
        let job = try draft.makeOffer()
        #expect(job.revision == "8452b3cd280c4d2504dc9528ef7de65f041222fdd9857478830a150f26425764")
        #expect(job.supportsAI && job.originalURL == nil)
        try store.toggleSaved(job)
        let record = try #require(store.application(for: job))
        record.notes = "Keep these notes"
        record.stageName = ApplicationStage.interview.rawValue
        try store.persist()
        draft.summary = "SwiftUI and UIKit"
        let updated = try draft.makeOffer(id: job.id)
        try store.updatePrivateJob(updated, replacing: job)
        #expect(job.revision != updated.revision)
        let copy = try store.snapshot()
        let other = try TeczkaStore(container: container, userID: "other-private")
        #expect(other.savedJobs.isEmpty)
        let restored = try TeczkaStore(container: TeczkaStore.container(inMemory: true), userID: "test-private")
        _ = try restored.restoreSnapshot(copy)
        #expect(restored.savedJobs.first?.privateDescription == draft.summary)
        #expect(restored.application(for: updated)?.notes == "Keep these notes")
        #expect(restored.application(for: updated)?.stage == .interview)
    }
}
