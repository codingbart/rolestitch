import Foundation
import SwiftData

enum ApplicationStage: String, CaseIterable {
    case saved = "Saved", applied = "Applied", interview = "Interview", offer = "Offer", rejected = "Rejected"

    var symbol: String {
        switch self {
        case .saved: "bookmark"
        case .applied: "paperplane"
        case .interview: "bubble.left.and.bubble.right"
        case .offer: "checkmark.seal"
        case .rejected: "xmark.circle"
        }
    }
}

@Model
final class CareerProfile {
    @Attribute(.unique) var owner: String
    var resumeData: Data?

    init(owner: String, resumeData: Data?) {
        self.owner = owner
        self.resumeData = resumeData
    }
}

@Model
final class TrackedJob {
    var owner: String
    var offerData: Data
    var savedAt: Date
    var stageName: String
    var appliedAt: Date?
    var notes: String
    var submittedResume: Data?
    var reminderDate: Date?
    var reminderID: String

    var stage: ApplicationStage { ApplicationStage(rawValue: stageName) ?? .saved }

    init(owner: String, offer: JobOffer, savedAt: Date = .now) throws {
        self.owner = owner
        self.offerData = try JSONEncoder().encode(offer)
        self.savedAt = savedAt
        self.stageName = ApplicationStage.saved.rawValue
        self.notes = ""
        self.reminderID = UUID().uuidString
    }
}

@Model
final class TailoredResume {
    var owner: String
    var jobID: String
    var title: String
    var company: String
    var data: Data
    var updatedAt: Date

    init(owner: String, version: ResumeVersion, updatedAt: Date = .now) {
        self.owner = owner
        self.jobID = version.id
        self.title = version.title
        self.company = version.company
        self.data = version.data
        self.updatedAt = updatedAt
    }

    var version: ResumeVersion {
        ResumeVersion(id: jobID, title: title, company: company, data: data)
    }
}
