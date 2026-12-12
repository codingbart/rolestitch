import ClerkKit
import ClerkKitUI
import SwiftUI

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
    @State private var store: TeczkaStore

    init(userID: String?) {
        _store = State(initialValue: TeczkaStore(userID: userID))
    }

    var body: some View {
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
        .environment(store)
    }
}
