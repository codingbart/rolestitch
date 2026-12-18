import BackgroundTasks
import SwiftUI
import UserNotifications

@MainActor
enum SearchAlerts {
    nonisolated static let identifier = "pl.teczka.app.search"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date.now.addingTimeInterval(3600)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { print("Background search refresh unavailable") }
    }

    static func run() async {
        let defaults = UserDefaults.standard
        guard let user = defaults.string(forKey: "alerts.active"),
              let container = try? TeczkaStore.container(),
              let store = try? TeczkaStore(container: container, userID: user.isEmpty ? nil : user) else { return }
        let searches = store.discovery.searches.filter { $0.alertSince != nil }
        guard !searches.isEmpty else { return }
        schedule()
        for item in searches {
            guard !Task.isCancelled, let since = item.alertSince else { continue }
            let search = item.search
            let query = JobsAPI.Query(search: search.text, region: search.region.rawValue.lowercased(),
                                      specialties: search.specialties, filters: search.filters)
            let started = Date.now
            do {
                var cursor: String?
                var found = false
                repeat {
                    let page = try await JobsAPI().fetchFeed(query: query, cursor: cursor, after: since)
                    found = page.jobs.contains { job in
                        (job.firstSeen ?? 0) > since.timeIntervalSince1970 * 1000 &&
                        store.discovery.hidden[job.id] == nil && (!search.filters.hideApplied || !store.isApplied(job))
                    }
                    cursor = page.nextCursor
                } while !found && cursor != nil && !Task.isCancelled
                guard !Task.isCancelled, defaults.string(forKey: "alerts.active") == user else { return }
                let current = JobDiscovery(defaults: defaults, owner: user.isEmpty ? "" : "account.\(user).")
                guard current.searches.first(where: { $0.id == item.id })?.alertSince == since else { continue }
                if found {
                    let content = UNMutableNotificationContent()
                    content.title = "New jobs for your search"
                    content.body = "Open Filters and choose “\(item.name)” to review new openings."
                    content.sound = .default
                    try await UNUserNotificationCenter.current().add(
                        UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: nil))
                }
                current.setAlert(item.id, since: started)
            } catch { continue }
        }
    }
}

struct SearchAlarm: View {
    @Environment(TeczkaStore.self) private var store
    let item: SavedSearch
    @State private var denied = false
    var body: some View {
        Button {
            Task {
                let center = UNUserNotificationCenter.current()
                if item.alertSince != nil {
                    store.discovery.setAlert(item.id, since: nil)
                    center.removeDeliveredNotifications(withIdentifiers: [item.id.uuidString])
                } else if (try? await center.requestAuthorization(options: [.alert, .sound])) == true {
                    store.discovery.setAlert(item.id, since: .now)
                    SearchAlerts.schedule()
                } else { denied = true }
            }
        } label: {
            Label(item.alertSince == nil ? "Enable job alerts" : "Disable job alerts",
                  systemImage: item.alertSince == nil ? "bell" : "bell.fill")
                .labelStyle(.iconOnly).frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .alert("Allow notifications in Settings to get job alerts.", isPresented: $denied) {
            Button("OK", role: .cancel) {}
        }
    }
}
