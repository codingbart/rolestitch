import Foundation

enum JobRegion: String, CaseIterable, Codable {
    case all = "All"
    case poland = "Poland"
    case international = "International"

    static let storageKey = "jobs.region"
}
