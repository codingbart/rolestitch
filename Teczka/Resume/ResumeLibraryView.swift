import SwiftUI
import UniformTypeIdentifiers

struct ResumeLibraryView: View {
    @Environment(TeczkaStore.self) private var store
    @Environment(AutomaticSync.self) private var sync
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(OnboardingView.completedKey) private var onboarded = false
    @State private var editing = false
    @State private var importingPDF = false
    @State private var importing = false
    @State private var exporting = false
    @State private var confirmingRestore = false
    @State private var documentError: String?

    private var personalResume: ResumeDocument? {
        store.usesDemoResume ? nil : store.resume
    }

    var body: some View {
        List {
            Section {
                profileCard
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                NavigationLink { ResumeAuditView() } label: {
                    LabeledContent {
                        if let personalResume { Text("\(ResumeAudit(personalResume).score) / 100") }
                    } label: { Label("Resume Score", systemImage: "checklist") }
                }
            }

            Section("Resume Files") {
                if personalResume != nil {
                    Button("Import PDF", systemImage: "doc.richtext") { importingPDF = true }
                }
                Button("Import JSON Resume", systemImage: "square.and.arrow.down") {
                    importing = true
                }
                if let personalResume {
                    ResumePDFButton(document: personalResume)
                    Button("Export JSON Resume", systemImage: "square.and.arrow.up") {
                        exporting = true
                    }
                    Button("Restore Sample Resume", systemImage: "arrow.counterclockwise") {
                        confirmingRestore = true
                    }
                }
            }

            Section("Account") {
                NavigationLink { ProView() } label: { Label("RoleStitch Pro", systemImage: "sparkles") }
                Button("Review Onboarding", systemImage: "list.bullet.rectangle") { onboarded = false }
                NavigationLink { PrivacyView() } label: { Label("Data & Privacy", systemImage: "hand.raised") }
                if let owner = store.accountID {
                    NavigationLink {
                        CloudSyncView(owner: owner)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Cloud Sync", systemImage: sync.conflict ? "icloud.slash" : "icloud")
                            if sync.enabled {
                                Text(sync.status.isEmpty ? "Automatic sync on" : sync.status)
                                    .font(.caption).foregroundStyle(sync.conflict ? Palette.coral : .secondary)
                            }
                        }
                    }
                } else {
                    AccountControl(title: "Sign In for Cloud Sync")
                }
            }

            Section("Tailored Versions") {
                if store.versions.isEmpty {
                    Text("Saved resumes appear here after you generate one for a job.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.versions) { version in
                    NavigationLink {
                        ResumeVersionView(version: version)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(version.title).font(.headline)
                            Text(version.company).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("My Resume")
        .toolbar { AccountControl() }
        .sheet(isPresented: $importingPDF) { PDFImportView() }
        .sheet(isPresented: $editing) {
            ResumeEditorView(document: personalResume)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                try store.importResume(data: Data(contentsOf: url))
            } catch {
                documentError = error is ResumeDocument.ImportError
                    ? error.localizedDescription
                    : "Choose a valid JSON Resume file."
            }
        }
        .fileExporter(
            isPresented: $exporting,
            document: personalResume.map { ResumeJSONFile(data: $0.data) },
            contentType: .json,
            defaultFilename: "resume"
        ) { result in
            if case .failure = result {
                documentError = "Couldn’t export your resume. Try saving it to a different location."
            }
        }
        .confirmationDialog("Restore Sample Resume?", isPresented: $confirmingRestore, titleVisibility: .visible) {
            Button("Replace My Career Profile", role: .destructive) {
                do { try store.saveResume(nil) }
                catch { documentError = "Couldn’t restore the sample resume." }
            }
        } message: {
            Text("This replaces your career profile with sample data. Your saved resumes stay in the app.")
        }
        .alert("Resume File", isPresented: Binding(
            get: { documentError != nil },
            set: { if !$0 { documentError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(documentError ?? "")
        }
    }

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Career profile", systemImage: "person.text.rectangle.fill")
                .font(.subheadline.weight(.semibold))
            if let resume = personalResume {
                VStack(alignment: .leading, spacing: 4) {
                    Text(resume.name).font(.title.bold())
                    if let headline = resume.headline, !headline.isEmpty {
                        Text(headline).font(.subheadline)
                    }
                }
                HStack(spacing: 16) {
                    metric("Jobs saved", store.savedJobs.count)
                    metric("Applied", store.savedJobs.filter(store.isApplied).count)
                    metric("Resumes", store.versions.count)
                }
                Button("Edit Career Profile", systemImage: "pencil") { editing = true }
                    .buttonStyle(.borderedProminent).tint(Palette.canvas).foregroundStyle(Palette.lime)
            } else {
                Text("One profile, many resumes.").font(.title.bold())
                Text("Add your experience once, then tailor a resume to each job.")
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack { profileActions }
                    VStack(alignment: .leading) { profileActions }
                }
            }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Palette.canvas)
        .padding(20).padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.lime, in: FolderShape())
        .animation(reduceMotion ? nil : .snappy, value: personalResume != nil)
    }

    @ViewBuilder private var profileActions: some View {
        Button("Import PDF", systemImage: "doc.richtext") { importingPDF = true }
            .buttonStyle(.borderedProminent).tint(Palette.canvas).foregroundStyle(Palette.lime)
        Button("Start manually") { editing = true }
            .buttonStyle(.bordered).tint(Palette.canvas).accessibilityLabel("Create Career Profile")
    }

    private func metric(_ label: String, _ count: Int) -> some View {
        VStack(alignment: .leading) {
            Text(count, format: .number).font(.title2.bold()).contentTransition(.numericText())
            Text(label).font(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
