import Foundation
import SwiftData

@Model
final class CachedJobPage {
    var payload: Data
    var fetchedAt: Date

    init(payload: Data) {
        self.payload = payload
        fetchedAt = .now
    }
}

@MainActor
enum JobFeedCache {
    private static let container = try? ModelContainer(
        for: CachedJobPage.self,
        configurations: ModelConfiguration("JobFeedCache", cloudKitDatabase: .none)
    )

    // Keep only the latest first page. Search terms never go to disk.
    static func read(for query: JobsAPI.Query) -> JobsAPI.Feed? {
        guard query.search.isEmpty, let context = container?.mainContext,
              let page = try? context.fetch(FetchDescriptor<CachedJobPage>()).first,
              page.fetchedAt > Date.now.addingTimeInterval(-86400),
              let feed = try? JSONDecoder().decode(JobsAPI.Feed.self, from: page.payload),
              feed.query == query else { return nil }
        return feed
    }

    static func save(_ feed: JobsAPI.Feed) {
        guard feed.query.search.isEmpty, let context = container?.mainContext else { return }
        do {
            let data = try JSONEncoder().encode(feed)
            if let page = try context.fetch(FetchDescriptor<CachedJobPage>()).first {
                page.payload = data
                page.fetchedAt = .now
            } else {
                context.insert(CachedJobPage(payload: data))
            }
            try context.save()
        } catch {
            context.rollback()
        }
    }
}
