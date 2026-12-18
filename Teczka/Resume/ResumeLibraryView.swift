import SwiftUI
import UniformTypeIdentifiers

struct ResumeLibraryView: View {
    @Environment(TeczkaStore.self) private var store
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
                if let resume = personalResume {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(resume.name).font(.headline)
                        if let headline = resume.headline {
                            Text(headline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 5)
                }
                Button {
                    editing = true
                } label: {
                    if personalResume == nil {
                        Label("Create Career Profile", systemImage: "plus.circle")
                    } else {
                        Label("Edit Career Profile", systemImage: "pencil")
                    }
                }
            } header: {
                Text("Career Profile")
            } footer: {
                if personalResume == nil {
                    Text("Add your experience once, then generate a resume for each job.")
                }
            }

            Section("Resume Files") {
                Button("Import PDF", systemImage: "doc.richtext") { importingPDF = true }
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
                NavigationLink("RoleStitch Pro") { ProView() }
                Button("Review Onboarding", systemImage: "list.bullet.rectangle") { onboarded = false }
                NavigationLink("Data & Privacy") { PrivacyView() }
                if let owner = store.accountID {
                    NavigationLink("Cloud Sync") { CloudSyncView(owner: owner) }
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
}
