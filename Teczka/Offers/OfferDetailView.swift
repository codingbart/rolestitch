import SafariServices
import SwiftUI

struct OfferDetailView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var showsOriginal = false
    @State private var liveDescription: JobsAPI.JobDescription?
    @State private var descriptionFailed = false
    @State private var isLoadingDescription = false
    let offer: JobOffer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(offer.company).font(.headline).foregroundStyle(Palette.lime)
                    Text(offer.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    if !offer.locationDetails.isEmpty {
                        Label(offer.locationDetails, systemImage: "location")
                            .foregroundStyle(.secondary)
                    }
                    Text(offer.originalURL == nil ? "Sample job" : (offer.id.hasPrefix("lever:") ? "Source: Lever" : "Source: Greenhouse"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if offer.originalURL != nil {
                    if liveDescription?.isActive == false {
                        Label("Archived job · This posting is no longer listed.", systemImage: "archivebox")
                            .font(.subheadline)
                            .foregroundStyle(Palette.coral)
                    }
                    JobMatchCard(offer: offer, items: store.resume?.careerProfileItems ?? [], demo: store.usesDemoResume)
                        .id(store.resume?.data)
                    liveContent
                } else {
                    Text(offer.description)
                    VStack(alignment: .leading, spacing: 13) {
                        Text("Requirements")
                            .font(.title3.bold())
                            .accessibilityAddTraits(.isHeader)
                        ForEach(offer.requirements, id: \.self) { requirement in
                            Label(requirement, systemImage: "smallcircle.filled.circle")
                                .symbolRenderingMode(.hierarchical)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("Job Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button {
                store.toggleSaved(offer)
            } label: {
                Label(
                    store.isSaved(offer) ? "Remove from saved jobs" : "Save job",
                    systemImage: store.isSaved(offer) ? "bookmark.fill" : "bookmark"
                )
            }
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if offer.originalURL != nil {
                    VStack(spacing: 10) {
                        NavigationLink {
                            ResumeGenerationView(offer: offer)
                        } label: {
                            bottomAction("Generate Resume", symbol: "sparkles")
                        }
                        Button("Open Original Posting", systemImage: "safari") {
                            showsOriginal = true
                        }
                        .buttonStyle(.glass)
                    }
                } else {
                    NavigationLink {
                        ResumeGenerationView(offer: offer)
                    } label: {
                        bottomAction("Generate Resume", symbol: "sparkles")
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(Palette.canvas)
        }
        .task {
            if offer.originalURL != nil && liveDescription == nil { await loadDescription() }
        }
        .fullScreenCover(isPresented: $showsOriginal) {
            if let url = offer.originalURL {
                JobBrowser(url: url).ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private var liveContent: some View {
        if descriptionFailed {
            VStack(alignment: .leading, spacing: 10) {
                Text("Couldn’t load the job description.")
                    .foregroundStyle(.secondary)
                Button("Retry") { Task { await loadDescription() } }
                    .buttonStyle(.bordered)
            }
        } else if let liveDescription {
            if liveDescription.description.isEmpty {
                Text("Read the full details in the original posting.")
                    .foregroundStyle(.secondary)
            } else {
                Text(liveDescription.description)
                    .textSelection(.enabled)
            }
        } else {
            ProgressView("Loading job description…")
        }
    }

    private func bottomAction(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .foregroundStyle(Palette.canvas)
            .background(Palette.lime, in: Capsule())
    }

    private func loadDescription() async {
        guard !isLoadingDescription else { return }
        isLoadingDescription = true
        descriptionFailed = false
        defer { isLoadingDescription = false }

        do {
            liveDescription = try await JobsAPI().fetchDescription(for: offer)
        } catch {
            if !Task.isCancelled { descriptionFailed = true }
        }
    }
}

private struct JobBrowser: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: { dismiss() })
    }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        private let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            onFinish()
        }
    }
}
