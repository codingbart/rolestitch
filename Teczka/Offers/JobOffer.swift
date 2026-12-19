import Foundation

struct JobOffer: Codable, Identifiable {
    let id: String
    let title: String
    let company: String
    let location: String
    let arrangement: String
    let symbol: String
    var originalURL: URL? = nil
    var inPoland = false
    var level: String?
    var postedAt: Double?
    var firstSeen: Double?
    var revision: String?
    var privateDescription: String?
    var isPrivate: Bool { id.hasPrefix("private:") }
    var supportsAI: Bool { !isPrivate || privateDescription?.isEmpty == false }

    var sourceName: String {
        switch id.split(separator: ":").first {
        case "private": SharedJob.board(originalURL) ?? originalURL?.host() ?? "Added by you"
        case "smart": "SmartRecruiters"
        case "ashby": "Ashby"
        case "lever": "Lever"
        default: "Greenhouse"
        }
    }

    var locationDetails: String {
        if !arrangement.isEmpty && location.localizedCaseInsensitiveContains(arrangement) { return location }
        return [location, arrangement].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
