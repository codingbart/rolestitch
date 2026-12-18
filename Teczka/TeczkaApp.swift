import ClerkKit
import ClerkKitUI
import SwiftUI
import SwiftData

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
                .tint(Palette.lime)
                .preferredColorScheme(.dark)
        }
    }
}

private struct AccountRoot: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    @AppStorage(OnboardingView.completedKey) private var onboarded = false

    var body: some View {
        ZStack {
            if onboarded {
                RoleStitchTabs(userID: clerk?.user?.id)
                    .id(clerk?.user?.id)
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.default, value: onboarded)
    }
}

private struct RoleStitchTabs: View {
    let userID: String?
    @State private var store: TeczkaStore?
    @State private var failed = false

    var body: some View {
        Group {
            if let store {
                tabs.environment(store)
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
    }

    private func load() {
        do {
            store = try TeczkaStore(container: TeczkaStore.container(), userID: userID)
        } catch {
            failed = true
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Jobs", systemImage: "briefcase") {
                NavigationStack { OffersView() }
            }
            Tab("Saved", systemImage: "bookmark") {
                NavigationStack { OffersView(savedOnly: true) }
            }
            Tab("My Resume", systemImage: "person.text.rectangle") {
                NavigationStack { ResumeLibraryView() }
            }
        }
    }
}
