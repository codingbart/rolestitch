import SwiftUI

@main
struct TeczkaApp: App {
    @State private var store = TeczkaStore()

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Jobs", systemImage: "briefcase") {
                    NavigationStack {
                        OffersView()
                    }
                }
                Tab("Saved", systemImage: "bookmark") {
                    NavigationStack {
                        OffersView(savedOnly: true)
                    }
                }
                Tab("My Resume", systemImage: "person.text.rectangle") {
                    NavigationStack {
                        ResumeLibraryView()
                    }
                }
            }
            .environment(store)
            .tint(Palette.lime)
            .preferredColorScheme(.dark)
        }
    }
}
