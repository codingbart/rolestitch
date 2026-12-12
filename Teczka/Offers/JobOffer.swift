import Foundation

struct JobOffer: Codable, Identifiable {
    let id: String
    let title: String
    let company: String
    let location: String
    let arrangement: String
    let description: String
    let requirements: [String]
    let symbol: String
    var demoSelection: [String]? = nil
    var originalURL: URL? = nil
    var inPoland = false

    var locationDetails: String {
        [location, arrangement].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension JobOffer {
    static let demoOffers: [Self] = [
        .init(
            id: "ios",
            title: "Junior iOS Developer",
            company: "Studio Północ",
            location: "Warsaw",
            arrangement: "Hybrid",
            description: "Join a team building a mobile travel planner. You’ll create SwiftUI screens and connect them to an API.",
            requirements: ["Swift and SwiftUI", "REST API integration", "Familiarity with Git"],
            symbol: "iphone",
            demoSelection: ["projects.0", "skills.0.keywords.1", "skills.0.keywords.2"]
        ),
        .init(
            id: "mobile",
            title: "Mobile Software Engineer",
            company: "Drugi Brzeg",
            location: "Poland",
            arrangement: "Remote",
            description: "Build features for a class booking app and improve how it handles unreliable connections.",
            requirements: ["Mobile app development", "Network error handling", "App testing"],
            symbol: "rectangle.on.rectangle"
        ),
        .init(
            id: "frontend",
            title: "Frontend Developer",
            company: "Papier Digital",
            location: "Kraków",
            arrangement: "Hybrid",
            description: "Build a booking management interface alongside a designer and the backend team.",
            requirements: ["TypeScript", "Interface accessibility", "REST API integration"],
            symbol: "curlybraces"
        ),
        .init(
            id: "qa",
            title: "Junior QA Engineer",
            company: "Szlak Labs",
            location: "Poland",
            arrangement: "Remote",
            description: "Plan and run tests for checkout flows on iOS and Android.",
            requirements: ["Manual testing", "Documenting regressions", "Familiarity with bug tracking tools"],
            symbol: "checkmark.shield"
        )
    ]
}
