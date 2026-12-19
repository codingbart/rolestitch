import WidgetKit
import ClerkKit
import ClerkKitUI
import SwiftUI
import SwiftData
import BackgroundTasks

@main
struct TeczkaApp: App {
    private let clerk: Clerk?

    init() {
        if let key = ClerkConfiguration.publishableKey {
            Clerk.configure(publishableKey: key)
            clerk = Clerk.shared
        } else {
            clerk = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            AccountRoot()
                .environment(clerk)
                .environment(\.clerkTheme, .roleStitch)
                .task { await ProPlan.listen() }
                .tint(Palette.lime)
                .preferredColorScheme(.dark)
        }
        .backgroundTask(.appRefresh(SearchAlerts.identifier)) { await SearchAlerts.run() }
    }
}

private struct AccountRoot: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    var body: some View {
        RoleStitchTabs(userID: clerk?.user?.id)
            .id(clerk?.user?.id)
    }
}

private struct RoleStitchTabs: View {
    @Environment(\.scenePhase) private var scenePhase
    let userID: String?
    @AppStorage(OnboardingView.completedKey) private var onboarded = false
    @State private var store: TeczkaStore?
    @State private var sync: AutomaticSync?
    @AppStorage(TrackerSnapshot.preference) private var showCounts = false
    @State private var selectedTab = 0
    @State private var sharedJob: SharedJob?
    @State private var failed = false

    var body: some View {
        Group {
            if let store, let sync {
                Group {
                    if onboarded { tabs } else { OnboardingView() }
                }
                .environment(store)
                .environment(sync)
                .onChange(of: store.changes) { sync.schedule(store) }
                .onChange(of: store.changes, initial: true) { publishWidget(store) }
                .onChange(of: showCounts) { publishWidget(store) }
                .onChange(of: scenePhase, initial: true) {
                    if scenePhase == .active {
                        UserDefaults.standard.set(userID ?? "", forKey: "alerts.active")
                        store.discovery.reloadSearches()
                        sync.schedule(store)
                    } else if scenePhase == .background && store.discovery.searches.contains(where: { $0.alertSince != nil }) {
                        SearchAlerts.schedule()
                    }
                }
                .animation(.default, value: onboarded)
            } else if failed {
                ContentUnavailableView {
                    Label("Couldn’t Open Your Data", systemImage: "externaldrive.badge.exclamationmark")
                } actions: {
                    Button("Retry", action: load)
                }
            } else {
                ProgressView().task { load() }
            }
        }
        .onOpenURL { url in
            if url.scheme == "rolestitch", url.host() == "saved" { selectedTab = 1 }
        }
    }

    private func publishWidget(_ store: TeczkaStore) {
        let snapshot = showCounts ? TrackerSnapshot(
            tracked: store.savedJobs.count,
            submitted: store.savedJobs.filter(store.isApplied).count,
            interviewing: store.savedJobs.filter { store.application(for: $0)?.stage == .interview }.count
        ) : nil
        do {
            try TrackerSnapshot.update(snapshot)
            WidgetCenter.shared.reloadTimelines(ofKind: TrackerSnapshot.kind)
        } catch {
            if showCounts { showCounts = false }
        }
    }

    private func load() {
        do {
            sync = AutomaticSync(owner: userID)
            store = try TeczkaStore(container: TeczkaStore.container(), userID: userID)
        } catch {
            failed = true
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab("Jobs", systemImage: "briefcase", value: 0) {
                NavigationStack { OffersView { selectedTab = 1 } }
            }
            Tab("Saved", systemImage: "bookmark", value: 1) {
                NavigationStack { OffersView(savedOnly: true) }
            }
            Tab("My Resume", systemImage: "person.text.rectangle", value: 2) {
                NavigationStack { ResumeLibraryView() }
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active && sharedJob == nil { sharedJob = ShareInbox.shared?.next() }
        }
        .sheet(item: $sharedJob, onDismiss: { sharedJob = ShareInbox.shared?.next() }) { draft in
            AddJobView(shared: draft) { job in
                try? ShareInbox.shared?.remove(draft)
                if job != nil { selectedTab = 1 }
            }
        }
    }
}
