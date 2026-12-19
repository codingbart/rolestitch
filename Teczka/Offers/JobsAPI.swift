import ClerkKit
import Foundation
import StoreKit

struct JobsAPI {
    struct Query: Equatable, Codable {
        let search: String
        let region: String
        let specialties: Set<JobSpecialty>
        let filters: JobFilters
    }

    struct Feed: Codable {
        let query: Query
        var jobs: [JobOffer]
        let partial: Bool
        let total: Int
        let companies: [String]?
        let nextCursor: String?
    }

    func fetchFeed(query: Query, cursor: String?, after: Date? = nil) async throws -> Feed {
        var url = try endpoint(path: ["jobs"])
        var params = [URLQueryItem(name: "region", value: query.region)]
        if !query.search.isEmpty { params.append(URLQueryItem(name: "q", value: query.search)) }
        for specialty in query.specialties.map(\.rawValue).sorted() {
            params.append(URLQueryItem(name: "specialty", value: specialty))
        }
        let filters = query.filters
        if let level = filters.level { params.append(URLQueryItem(name: "level", value: level.rawValue)) }
        if let mode = filters.mode { params.append(URLQueryItem(name: "mode", value: mode.rawValue)) }
        if let age = filters.age { params.append(URLQueryItem(name: "days", value: String(age.rawValue))) }
        for company in filters.companies.sorted() {
            params.append(URLQueryItem(name: "company", value: company))
        }
        if let after {
            params.append(URLQueryItem(name: "after", value: String(Int(after.timeIntervalSince1970 * 1000))))
        }
        if let cursor { params.append(URLQueryItem(name: "cursor", value: cursor)) }
        url.append(queryItems: params)
        let response: FeedResponse = try await send(URLRequest(url: url, timeoutInterval: 15))
        return Feed(query: query, jobs: response.jobs.map(\.offer), partial: response.partial,
                    total: response.total, companies: response.companies, nextCursor: response.nextCursor)
    }

    func fetchDescription(for job: JobOffer) async throws -> JobDescription {
        try await get(path: ["jobs", job.id])
    }

    func selectProfileItems(for job: JobOffer, items: [CareerProfileItem]) async throws -> GenerationResponse {
        try await analyze("generate-resume", job: job, items: items)
    }

    struct Interview: Decodable {
        struct Item: Decodable { let question: String; let tip: String }
        let questions: [Item]
        let usage: AIUsage
    }

    struct Answer: Encodable {
        let question: String
        let answer: String
    }

    struct Review: Decodable {
        struct Feedback: Decodable {
            let observation: String
            let suggestion: String
        }
        let feedback: [Feedback]
        let usage: AIUsage
    }

    func review(_ job: JobOffer, answers: [Answer]) async throws -> Review {
        let result: Review = try await analyze("interview-review", job: job, items: [], answers: answers)
        guard result.feedback.count == answers.count else { throw APIError.unavailable }
        return result
    }

    func interview(_ job: JobOffer, items: [CareerProfileItem]) async throws -> Interview {
        let session: Interview = try await analyze("interview", job: job, items: items)
        guard session.questions.count == 5 else { throw APIError.unavailable }
        return session
    }

    func match(_ job: JobOffer, items: [CareerProfileItem]) async throws -> MatchResponse {
        try await analyze("match", job: job, items: items)
    }

    private func analyze<Value: Decodable>(_ path: String, job: JobOffer, items: [CareerProfileItem],
                                 answers: [Answer]? = nil) async throws -> Value {
        let custom = job.isPrivate ? PrivatePosting(title: job.title, description: job.privateDescription ?? "") : nil
        let body = try JSONEncoder().encode(GenerationRequest(privateJob: custom, jobID: job.id, items: items, answers: answers))
        return try await aiRequest(path, body: body)
    }

    private func aiRequest<Value: Decodable>(_ path: String, body: Data) async throws -> Value {
        let url = try endpoint(path: [path])
        var request = URLRequest(url: url, timeoutInterval: 125)
        guard ClerkConfiguration.publishableKey != nil,
              let token = try await Clerk.shared.auth.getToken() else {
            throw APIError.signInRequired
        }
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let receipt = await Self.proReceipt() {
            request.setValue(receipt, forHTTPHeaderField: "X-Apple-Transaction")
        }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await send(request)
    }

    private func get<Value: Decodable>(path: [String]) async throws -> Value {
        let request = URLRequest(url: try endpoint(path: path), timeoutInterval: 15)
        return try await send(request)
    }

    private func endpoint(path: [String]) throws -> URL {
        guard var url = baseURL else { throw APIError.missingServer }
        for item in path { url.append(path: item) }
        return url
    }

    private func send<Value: Decodable>(_ request: URLRequest) async throws -> Value {
        let (data, response) = try await URLSession.shared.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 429,
           let issue = try? JSONDecoder().decode(AnalysisError.self, from: data) {
            if issue.error == "usage_limit", let usage = issue.usage { throw APIError.limit(usage) }
            if issue.error == "generation_busy" { throw APIError.busy }
        }
        if (response as? HTTPURLResponse)?.statusCode == 409 { throw APIError.conflict }
        if (response as? HTTPURLResponse)?.statusCode == 401 { throw APIError.signInRequired }
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw APIError.unavailable
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private struct PrivatePosting: Encodable {
        let title: String
        let description: String
    }

    private struct GenerationRequest: Encodable {
        let privateJob: PrivatePosting?
        let jobID: String
        let items: [CareerProfileItem]
        let answers: [Answer]?
    }

    private struct AnalysisError: Decodable {
        let error: String
        let usage: AIUsage?
    }

    struct GenerationResponse: Decodable {
        let usage: AIUsage?
        let selectedIDs: [String]
    }

    var baseURL: URL? {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("RoleStitchLocalAPI") {
            return URL(string: "http://localhost:8787")
        }
        #endif
        let configuredURL = ProcessInfo.processInfo.environment["ROLESTITCH_API_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "RoleStitchJobsAPIURL") as? String
        if let configuredURL,
           let url = URL(string: configuredURL),
           url.scheme == "https",
           url.host() != nil {
            return url
        }

        return URL(string: "https://rolestitch-production.up.railway.app")
    }

    enum APIError: Error {
        case limit(AIUsage)
        case busy
        case conflict
        case signInRequired
        case missingServer
        case unavailable
    }

    private struct FeedResponse: Decodable {
        let jobs: [LiveJob]
        let total: Int
        let companies: [String]?
        let nextCursor: String?
        let partial: Bool
    }

    struct JobDescription: Decodable {
        let revision: String?
        let isActive: Bool?
        let description: String
    }

    private struct LiveJob: Decodable {
        let id: String
        let title: String
        let company: String
        let location: String
        let inPoland: Bool
        let originalURL: URL
        let level: String?
        let mode: String?
        let postedAt: Double?
        let firstSeen: Double?
        let revision: String?

        var offer: JobOffer {
            JobOffer(
                id: id,
                title: title,
                company: company,
                location: location,
                arrangement: mode ?? "",
                symbol: "briefcase",
                originalURL: originalURL.scheme == "https" ? originalURL : nil,
                inPoland: inPoland, level: level, postedAt: postedAt, firstSeen: firstSeen, revision: revision
            )
        }
    }
}

struct CloudCopy: Codable {
    var owner: String?
    var version: String?
    var payload: Data?
    var updatedAt: String?

    enum CodingKeys: CodingKey { case owner, version, payload, updatedAt }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(owner, forKey: .owner)
        try fields.encode(version, forKey: .version)
        try fields.encodeIfPresent(payload, forKey: .payload)
    }
}

extension JobsAPI {
    @MainActor
    func cloud(_ method: String, owner: String, version: String? = nil, data: Data? = nil) async throws -> CloudCopy {
        guard ClerkConfiguration.publishableKey != nil, Clerk.shared.user?.id == owner,
              let token = try await Clerk.shared.auth.getToken(), Clerk.shared.user?.id == owner else {
            throw APIError.signInRequired
        }
        var request = URLRequest(url: try endpoint(path: ["profile"]), cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        if method != "GET" {
            request.httpBody = try JSONEncoder().encode(CloudCopy(owner: owner, version: version, payload: data))
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await send(request)
    }
}

extension JobsAPI {
    func extractResume(_ text: String) async throws -> Data {
        struct Imported: Decodable {
            struct Entry: Codable {
                let name, label, email, phone, url, summary, position, startDate, endDate: String?
                let description, institution, area, studyType: String?
                let keywords, highlights: [String]?
            }
            struct Resume: Codable {
                let basics: Entry
                let work, skills, projects, education: [Entry]
            }
            let resume: Resume
        }
        let result: Imported = try await aiRequest("import-resume", body: JSONEncoder().encode(["text": text]))
        return try JSONEncoder().encode(result.resume)
    }
}

extension JobsAPI {
    @MainActor private static func proReceipt() async -> String? {
        guard let owner = Clerk.shared.user?.id, let receipt = await ProPlan.entitlement(owner) else { return nil }
        guard case .verified(let transaction) = receipt, transaction.environment != .xcode else { return nil }
        return receipt.jwsRepresentation
    }

    @MainActor func subscriptionsAvailable(_ owner: String) async throws -> Bool {
        struct Account: Decodable { let userId: String; let subscriptions: Bool? }
        guard let token = try await Clerk.shared.auth.getToken() else { return false }
        var request = URLRequest(url: try endpoint(path: ["me"]))
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        let account: Account = try await send(request)
        return account.userId == owner && account.subscriptions == true
    }
}
