import Foundation
import Testing
@testable import Teczka

@MainActor
struct JobRecommendationsTests {
    private func job(_ title: String, company: String = "Sample") -> JobOffer {
        JobOffer(id: "test:" + title, title: title, company: company, location: "Warsaw",
                 arrangement: "Hybrid", symbol: "briefcase")
    }

    private let profile = Data(#"{"basics":{"name":"Sample Candidate","label":"iOS Developer"},"skills":[{"name":"Mobile","keywords":["Swift","C++"]}]}"#.utf8)

    @Test func ranksEachBatchStably() throws {
        let ranker = JobRecommendations(profile: try ResumeDocument(data: profile), saved: [])
        let jobs = [job("Designer"), job("Swift Developer"), job("Swiftness"), job("C++ Developer"), job("iOS Engineer")]
        let results = ranker.ranked(jobs, batchSize: 3)
        #expect(results.map(\.offer.title) == ["Swift Developer", "Designer", "Swiftness", "iOS Engineer", "C++ Developer"])
        #expect(results.first?.reason == "Matches your skills")
        #expect(results[2].reason == nil)
        #expect(results.last?.reason != nil)
    }

    @Test func coldStartAndBookmarks() {
        let jobs = [job("Chef"), job("Nurse", company: "Clinic"), job("Math Teacher")]
        let cold = JobRecommendations(profile: nil, saved: [])
        #expect(!cold.hasSignals)
        #expect(cold.ranked(jobs).map(\.id) == jobs.map(\.id))
        let ranker = JobRecommendations(profile: nil, saved: [job("Science Teacher", company: "Clinic")])
        #expect(ranker.ranked(jobs).map(\.id) == [jobs[2].id, jobs[1].id, jobs[0].id])
    }

    @Test func insightsRespectOwnerAndProfile() throws {
        let container = try TeczkaStore.container(inMemory: true)
        let store = try TeczkaStore(container: container, userID: "test-a")
        try store.importResume(data: profile)
        let offer = job("iOS Developer")
        try store.toggleSaved(offer)
        let items = try #require(store.resume?.careerProfileItems)
        let checks = [MatchResponse.Check(quote: "Swift", evidenceID: items[0].id),
                      MatchResponse.Check(quote: "Testing", evidenceID: "")]
        try store.saveMatch(MatchResponse(checks: checks, revision: nil, usage: nil), for: offer, items: items)
        #expect(JobInsights(store: store).submitted == 0)
        store.application(for: offer)?.stageName = ApplicationStage.interview.rawValue
        let insights = JobInsights(store: store)
        #expect(insights.submitted == 1)
        #expect(insights.stages[.interview]?.count == 1)
        #expect(insights.reviews.first?.gaps == ["Testing"])
        let other = try TeczkaStore(container: container, userID: "test-b")
        #expect(JobInsights(store: other).stages.isEmpty)
        try store.importResume(data: Data(#"{"basics":{"name":"Sample Candidate"},"skills":[{"name":"Testing"}]}"#.utf8))
        #expect(JobInsights(store: store).reviews.isEmpty)
    }
}
