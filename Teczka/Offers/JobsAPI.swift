import ClerkKit
import Foundation

struct JobsAPI {
    struct Query: Equatable, Codable {
        let search: String
        let region: String
        let specialties: Set<JobSpecialty>
    }

    struct Feed: Codable {
        let query: Query
        var jobs: [JobOffer]
        let partial: Bool
        let total: Int
        let nextCursor: String?
    }

    func fetchFeed(query: Query, cursor: String?) async throws -> Feed {
        var url = try endpoint(path: ["jobs"])
        var params = [URLQueryItem(name: "region", value: query.region)]
        if !query.search.isEmpty { params.append(URLQueryItem(name: "q", value: query.search)) }
        for specialty in query.specialties.map(\.rawValue).sorted() {
            params.append(URLQueryItem(name: "specialty", value: specialty))
        }
        if let cursor { params.append(URLQueryItem(name: "cursor", value: cursor)) }
        url.append(queryItems: params)
        let response: FeedResponse = try await send(URLRequest(url: url, timeoutInterval: 15))
        return Feed(query: query, jobs: response.jobs.map(\.offer), partial: response.partial,
                    total: response.total, nextCursor: response.nextCursor)
    }

    func fetchDescription(for job: JobOffer) async throws -> JobDescription {
        try await get(path: ["jobs", job.id])
    }

    func selectProfileItems(for job: JobOffer, items: [CareerProfileItem]) async throws -> [String] {
        let response: GenerationResponse = try await analyze("generate-resume", job: job, items: items)
        return response.selectedIDs
    }

    struct MatchResponse: Decodable {
        struct Check: Decodable {
            let quote: String
            let evidenceID: String
        }
        let checks: [Check]
    }

    func match(_ job: JobOffer, items: [CareerProfileItem]) async throws -> MatchResponse {
        try await analyze("match", job: job, items: items)
    }

    private func analyze<Value: Decodable>(_ path: String, job: JobOffer, items: [CareerProfileItem]) async throws -> Value {
        let url = try endpoint(path: [path])
        var request = URLRequest(url: url, timeoutInterval: 125)
        guard ClerkConfiguration.publishableKey != nil,
              let token = try await Clerk.shared.auth.getToken() else {
            throw APIError.signInRequired
        }
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(GenerationRequest(jobID: job.id, items: items))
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
        if (response as? HTTPURLResponse)?.statusCode == 401 { throw APIError.signInRequired }
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw APIError.unavailable
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private struct GenerationRequest: Encodable {
        let jobID: String
        let items: [CareerProfileItem]
    }

    private struct GenerationResponse: Decodable {
        let selectedIDs: [String]
    }

    private var baseURL: URL? {
        let configuredURL = ProcessInfo.processInfo.environment["ROLESTITCH_API_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "RoleStitchJobsAPIURL") as? String
        if let configuredURL,
           let url = URL(string: configuredURL),
           url.scheme == "https",
           url.host() != nil {
            return url
        }

        #if targetEnvironment(simulator) && DEBUG
        return URL(string: "http://localhost:8787")
        #else
        return nil
        #endif
    }

    enum APIError: Error {
        case signInRequired
        case missingServer
        case unavailable
    }

    private struct FeedResponse: Decodable {
        let jobs: [LiveJob]
        let total: Int
        let nextCursor: String?
        let partial: Bool
    }

    struct JobDescription: Decodable {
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

        var offer: JobOffer {
            JobOffer(
                id: id,
                title: title,
                company: company,
                location: location,
                arrangement: "",
                description: "",
                requirements: [],
                symbol: "briefcase",
                originalURL: originalURL.scheme == "https" ? originalURL : nil,
                inPoland: inPoland
            )
        }
    }
}
