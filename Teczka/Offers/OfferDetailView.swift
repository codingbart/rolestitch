import SafariServices
import SwiftUI
import UserNotifications

struct OfferDetailView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var showsOriginal = false
    @State private var liveDescription: JobsAPI.JobDescription?
    @State private var descriptionFailed = false
    @State private var isLoadingDescription = false
    @State private var editingApplication = false
    @State private var confirmingRemoval = false
    @State private var saveFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                    if let stamp = offer.postedAt {
                        let date = Date(timeIntervalSince1970: stamp / 1000)
                        Text("Posted \(date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text("Source: \(offer.sourceName)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let job = store.application(for: offer) {
                    Button { editingApplication = true } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Application").font(.subheadline).foregroundStyle(.secondary)
                                Label(job.stage.rawValue, systemImage: job.stage.symbol)
                                    .font(.headline).foregroundStyle(Palette.lime)
                                if let date = job.appliedAt {
                                    Text("Applied \(date.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.footnote)
                                }
                                if let date = job.reminderDate, date > .now {
                                    Label(date.formatted(date: .abbreviated, time: .shortened), systemImage: "bell").font(.footnote)
                                }
                                if !job.notes.isEmpty {
                                    Text(job.notes).lineLimit(2).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "square.and.pencil").foregroundStyle(Palette.lime)
                        }
                        .padding(18)
                        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22))
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $editingApplication) { ApplicationEditor(offer: offer, job: job) }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                if liveDescription?.isActive == false {
                    Label("Archived job · This posting is no longer listed.", systemImage: "archivebox")
                        .font(.subheadline)
                        .foregroundStyle(Palette.coral)
                }
                JobMatchCard(offer: offer, items: store.resume?.careerProfileItems ?? [], demo: store.usesDemoResume,
                             revision: liveDescription?.revision)
                    .id(store.resume?.data)
                NavigationLink {
                    InterviewView(offer: offer)
                } label: {
                    Label("Interview Prep", systemImage: "bubble.left.and.bubble.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                liveContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
            .animation(reduceMotion ? nil : .snappy, value: store.isSaved(offer))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: liveDescription?.revision)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: descriptionFailed)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("Job Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button {
                if store.isSaved(offer) { confirmingRemoval = true }
                else { toggleSaved() }
            } label: {
                Label(
                    store.isSaved(offer) ? "Remove from saved jobs" : "Save job",
                    systemImage: store.isSaved(offer) ? "bookmark.fill" : "bookmark"
                )
            }
        }
        .confirmationDialog("Remove this application?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Remove from Saved", role: .destructive, action: toggleSaved)
        } message: {
            Text("This deletes the application, notes, attached copy and reminder. Resumes in My Resume are kept.")
        }
        .alert("Couldn’t Update Saved Jobs", isPresented: $saveFailed) { Button("OK", role: .cancel) {} }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                NavigationLink {
                    ResumeGenerationView(offer: offer)
                } label: {
                    Label("Generate Resume", systemImage: "sparkles")
                }
                .buttonStyle(.primaryAction)
                if offer.originalURL != nil {
                    Button("Open Original Posting", systemImage: "safari") {
                        showsOriginal = true
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(Palette.canvas)
        }
        .task {
            if liveDescription == nil { await loadDescription() }
        }
        .fullScreenCover(isPresented: $showsOriginal) {
            if let url = offer.originalURL {
                JobBrowser(url: url).ignoresSafeArea()
            }
        }
    }

    private func toggleSaved() {
        let reminderID = store.application(for: offer)?.reminderID
        do {
            try store.toggleSaved(offer)
            if let reminderID {
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
            }
        } catch { saveFailed = true }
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
                    .transition(.opacity)
            }
        } else {
            SkeletonLines(label: "Loading job description", widths: [0.4, 1, 0.94, 0.98, 0.9, 0.72, 1, 0.96, 0.55])
        }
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
