import SwiftUI
import UniformTypeIdentifiers

struct ResumeLibraryView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var importing = false
    @State private var confirmingRestore = false
    @State private var documentError: String?

    private var personalResume: ResumeDocument? {
        store.usesDemoResume ? nil : store.resume
    }

    var body: some View {
        List {
            Section("Base Resume") {
                if let resume = store.resume {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(resume.name).font(.headline)
                        if let headline = resume.headline {
                            Text(headline).foregroundStyle(.secondary)
                        }
                        if store.usesDemoResume {
                            Text("Sample resume").font(.footnote).foregroundStyle(Palette.lime)
                        }
                    }
                    .padding(.vertical, 5)
                }
            }

            Section("Resume Files") {
                Button("Import JSON Resume", systemImage: "square.and.arrow.down") {
                    importing = true
                }
                if personalResume != nil {
                    Button("Restore Sample Resume", systemImage: "arrow.counterclockwise") {
                        confirmingRestore = true
                    }
                }
            }

            Section("Tailored Versions") {
                if store.versions.isEmpty {
                    Text("Saved versions appear here after you tailor a resume to a job.")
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
        .confirmationDialog("Restore Sample Resume?", isPresented: $confirmingRestore, titleVisibility: .visible) {
            Button("Replace My Base Resume", role: .destructive) {
                store.restoreDemoResume()
            }
        } message: {
            Text("This replaces your base resume with sample data. Your tailored versions stay in the app.")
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
