import Foundation
import Testing
@testable import Teczka

@MainActor
struct CandidateToolsTests {
    @Test func scoreIgnoresMissingAndEmptyValues() throws {
        #expect(ResumeAudit(nil).score == 0)
        let empty = try ResumeDocument(data: Data(#"{"basics":{"name":"Sample Candidate","label":" ","email":"@"},"work":[{}],"skills":[{"keywords":["Swift","swift","  "]}]}"#.utf8))
        #expect(ResumeAudit(empty).score == 0)
    }

    @Test func completeProjectProfileDoesNotRequireEmployment() throws {
        let data = Data("""
        {"basics":{"name":"Sample Candidate","email":"example@example.org","label":"Designer",
        "summary":"I create accessible interfaces for learning and practice."},
        "projects":[{"name":"Learning","description":"I designed a tool to help students compare their course options.",
        "keywords":["Sketch","Figma","Research"],"url":"https://example.org"}]}
        """.utf8)
        let profile = try ResumeDocument(data: data)
        #expect(ResumeAudit(profile).score == 100)
        #expect(profile.data == data)
    }

    @Test func requirementsCountPostingsAndRespectWordBoundaries() {
        let reviews = ["SwiftUI, JavaScript and CI/CD", "Swift, Java and CI-CD"].map { text in
            let offer = JobOffer(id: text, title: "Test", company: "Example", location: "", arrangement: "", symbol: "briefcase")
            return JobInsights.Review(offer: offer, gaps: [text, text])
        }
        let topics = RecurringRequirement.summarize(reviews)
        #expect(topics.map(\.name) == ["CI/CD"])
        #expect(topics.first?.jobs.count == 2)
    }

    @Test func answerBoundaries() {
        #expect(MockInterviewView.standard.count == 5)
        #expect(!MockInterviewView.valid(" \n"))
        #expect(MockInterviewView.valid(String(repeating: "🙂", count: 600)))
        #expect(!MockInterviewView.valid(String(repeating: "🙂", count: 601)))
    }

    @Test func followsDoNotOverwriteCustomSearchesOrLeakAcrossAccounts() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let discovery = JobDiscovery(defaults: defaults, owner: "one.")
        discovery.save(JobSearch(text: "Nurse", region: .poland, specialties: [], filters: JobFilters()), name: "Clinic")
        discovery.follow("Clinic")
        discovery.follow("Clinic")
        let restored = JobDiscovery(defaults: defaults, owner: "one.")
        #expect(restored.searches.count == 2)
        let item = try #require(restored.searches.first)
        #expect(item.search.filters.companies == ["Clinic"])
        #expect(item.alertSince == nil)
        #expect(JobDiscovery(defaults: defaults, owner: "two.").searches.isEmpty)
        restored.delete(item)
        #expect(restored.searches.first?.search.text == "Nurse")
    }
}
