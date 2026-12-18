import Foundation
import Testing
@testable import Teczka
import PDFKit

struct ResumePDFTests {
    @Test func pdf() throws {
        let source = Data(#"""
        {
          "basics": {
            "name": "Łucja Zielińska", "label": "iOS Engineer",
            "email": "lucja@example.com", "url": "https://example.com",
            "summary": "I build accessible travel apps for iPhone and iPad. I work with product teams to turn complex journeys into simple, reliable tools."
          },
          "work": [
            {"position":"iOS Engineer","name":"Example Transit","startDate":"2023-02","endDate":"2025-11",
             "summary":"Built a journey planner with offline support.",
             "highlights":["Reduced app launch time by 25%.","Introduced VoiceOver tests for the booking flow."]},
            {"position":"Mobile Developer","name":"Example Labs","startDate":"2021-06","endDate":"2023-01",
             "summary":"Developed a SwiftUI companion app for cyclists."}
          ],
          "skills":[{"name":"Mobile","keywords":["Swift","SwiftUI","UIKit","Core Data","XCTest"]}],
          "projects":[{"name":"City Walk","description":"An offline guide to walking routes in Łódź.",
                       "keywords":["MapKit","SwiftData"],"url":"https://example.com/walk"}],
          "education":[{"institution":"Example University","studyType":"BSc","area":"Computer Science"}],
          "languages":[{"language":"Polish","fluency":"Native"}],
          "custom":{"private":"DO_NOT_PRINT"}
        }
        """#.utf8)
        let resume = try ResumeDocument(data: source)
        for style in ResumeTemplate.allCases {
            let bytes = try style.render(resume)
            let pdf = PDFDocument(data: bytes)!
            #expect(pdf.pageCount == 1 && resume.data == source)
            let text = pdf.string ?? ""
            for expected in [resume.name, "Łódź", "lucja@example.com", "VoiceOver", "MapKit",
                             "https://example.com/walk", "Polish", "Example University"] {
                #expect(text.contains(expected), "Missing \(expected)")
            }
            #expect(!text.contains("DO_NOT_PRINT"))
            if let directory = CommandLine.arguments.dropFirst().first {
                try bytes.write(to: URL(fileURLWithPath: directory).appendingPathComponent(style.rawValue + ".pdf"))
            }

            var fields = resume.fields
            fields["work"] = [["position": "Engineer", "summary": String(repeating: "A long sentence about Swift. ", count: 520)
                              + "\nLast line of summary", "highlights": (1...80).map { "Achievement #\($0)." }]]
            let long = try ResumeDocument(data: JSONSerialization.data(withJSONObject: fields))
            let pages = PDFDocument(data: try style.render(long))!
            #expect(pages.pageCount > 2)
            let output = pages.string ?? ""
            #expect(output.contains("Last line of summary") && output.contains("Example University"))
            for index in 1...80 { #expect(output.contains("Achievement #\(index).")) }
            for index in 0..<pages.pageCount {
                let page = pages.page(at: index)!
                #expect(page.numberOfCharacters > 0)
                let bounds = page.bounds(for: .mediaBox).insetBy(dx: 38, dy: 38)
                for character in 0..<page.numberOfCharacters {
                    let rect = page.characterBounds(at: character)
                    if !rect.isEmpty { #expect(bounds.contains(rect), "Outside margins: \(rect)") }
                }
            }
            print("\(style.rawValue) passed, including \(pages.pageCount) pages of overflow.")
        }
    }
}
