import Foundation

struct RecurringRequirement: Identifiable {
    let name: String
    let jobs: [JobOffer]
    var id: String { name }

    // Count each posting once. A keyword in a quote is a topic to review, not proof of a missing skill.
    private static let topics = [
        "Swift", "SwiftUI", "UIKit", "iOS", "Android", "Kotlin", "Java", "JavaScript", "TypeScript",
        "React", "Python", "SQL", "PostgreSQL", "AWS", "Azure", "Docker", "Kubernetes", "CI/CD",
        "Git", "Figma", "Excel", "Power BI", "Tableau", "SAP", "CRM", "Salesforce", "SEO",
        "Google Analytics", "Accounting", "Payroll", "Budgeting", "Forecasting", "Sales", "Customer service",
        "Project management", "Leadership", "Communication", "Teamwork", "Negotiation", "Public speaking",
        "Patient care", "First aid", "CPR", "Inventory", "Procurement", "Supply chain", "AutoCAD",
        "Food safety", "Teaching", "English", "Polish", "German", "French", "Spanish"
    ]

    private static func normalized(_ text: String) -> String {
        " " + text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
    }

    static func summarize(_ reviews: [JobInsights.Review]) -> [Self] {
        let terms = topics.map { ($0, normalized($0)) }
        var mentions: [String: [JobOffer]] = [:]
        for review in reviews {
            let quotes = review.gaps.map(normalized)
            for (name, term) in terms where quotes.contains(where: { $0.contains(term) }) {
                mentions[name, default: []].append(review.offer)
            }
        }
        return mentions.compactMap { name, jobs in
            jobs.count < 2 ? nil : Self(name: name, jobs: jobs)
        }.sorted { lhs, rhs in
            lhs.jobs.count == rhs.jobs.count ? lhs.name < rhs.name : lhs.jobs.count > rhs.jobs.count
        }
    }
}
