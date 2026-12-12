import Foundation

enum JobRegion: String, CaseIterable {
    case all = "All"
    case poland = "Poland"
    case international = "International"

    static let storageKey = "jobs.region"
}
