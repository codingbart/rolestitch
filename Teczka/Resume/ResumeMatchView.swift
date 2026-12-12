import SwiftUI

struct ResumeMatchView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var openedVersion: ResumeVersion?
    @State private var savingFailed = false
    let offer: JobOffer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(offer.title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                if let suggestion = store.suggestion(for: offer) {
                    suggestionSection(suggestion)
                } else {
                    ContentUnavailableView(
                        "No sample suggestions",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("Try the Junior iOS Developer job with the sample resume to see an example.")
                    )
                }

                if let version = store.version(for: offer) {
                    Button("Open Saved Version", systemImage: "doc.text") {
                        openedVersion = version
                    }
                    .buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("Tailor Resume")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedVersion) { version in
            ResumeVersionView(version: version)
        }
        .alert("Couldn’t Save Resume", isPresented: $savingFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func suggestionSection(_ suggestion: ResumeSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Sample suggestion", systemImage: "sparkles")
                .font(.subheadline)
                .foregroundStyle(Palette.lime)

            Text(suggestion.requirement)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 8) {
                Text("Before").font(.subheadline.bold()).foregroundStyle(.secondary)
                Text(suggestion.original)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("After").font(.subheadline.bold()).foregroundStyle(Palette.lime)
                Text(suggestion.proposed)
            }
            Text("City Walk, listed in the base resume, demonstrates REST API experience.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button("Apply and Save Version", systemImage: "checkmark") {
                do {
                    openedVersion = try store.applySuggestion(for: offer)
                } catch {
                    savingFailed = true
                }
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Palette.canvas)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
    }
}
