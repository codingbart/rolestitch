import SwiftUI
import PDFKit
import ClerkKit

struct PDFImportView: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    @Environment(TeczkaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var limited = false
    @State private var choosing = false
    @State private var text = ""
    @State private var busy = false
    @State private var issue = ""
    @State private var draft: ResumeDocument?
    @State private var editing = false
    @State private var replacement: ResumeDocument?
    @State private var confirming = false
    @State private var request: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Choose PDF", systemImage: "doc") { choosing = true }.disabled(busy)
                    if !text.isEmpty {
                        TextEditor(text: $text).frame(minHeight: 180).disabled(busy)
                            .onChange(of: text) { draft = nil }
                        Text("\(text.utf16.count) / 24,000").font(.caption)
                    }
                } footer: {
                    Text("Review and redact the text before sending it to Anthropic. It may include your contact details. Only text-based PDFs are supported.")
                }
                if clerk?.user == nil {
                    AccountControl(title: "Sign In to Import")
                } else if busy {
                    ProgressView("Reading your resume…")
                } else if draft != nil {
                    Button("Review Imported Profile", systemImage: "pencil") { editing = true }
                } else {
                    Button("Send to AI and Review", systemImage: "sparkles", action: extract)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.utf16.count > 24000)
                }
                if limited { NavigationLink("View Pro plans") { ProView() } }
                if !issue.isEmpty { Text(issue).foregroundStyle(Palette.coral) }
            }
            .navigationTitle("Import PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.pdf]) { result in
                guard case .success(let url) = result else { return }
                busy = true
                issue = ""
                text = ""
                request = Task {
                    defer { busy = false }
                    let source = await Task.detached {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                              size <= 15000000, let pdf = PDFDocument(url: url), !pdf.isLocked,
                              pdf.pageCount <= 30 else { return "" }
                        return pdf.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    }.value
                    if source.isEmpty { issue = "Choose an unlocked PDF with selectable text, up to 30 pages and 15 MB." }
                    text = source
                }
            }
            .sheet(isPresented: $editing, onDismiss: {
                if replacement != nil { confirming = true }
            }) {
                if let draft {
                    ResumeEditorView(document: draft) { value in
                        self.draft = value
                        replacement = value
                    }
                }
            }
            .alert("Save this career profile?", isPresented: $confirming) {
                Button("Cancel", role: .cancel) { replacement = nil }
                Button("Save Profile") {
                    guard let replacement else { return }
                    do { try store.saveResume(replacement); dismiss() }
                    catch { issue = "Couldn’t save the profile." }
                }
            } message: { Text("This replaces your current profile. Your tailored resumes will stay on this device.") }
        }
        .onDisappear { request?.cancel() }
    }

    private func extract() {
        busy = true
        issue = ""
        request = Task {
            defer { busy = false }
            do {
                let data = try await JobsAPI().extractResume(text)
                try Task.checkCancellation()
                draft = try ResumeDocument(data: data)
                editing = true
            } catch JobsAPI.APIError.limit(let usage) {
                limited = true
                issue = "Monthly import limit reached. \(usage.resetText)"
            } catch { issue = "Couldn’t import this resume. Check the text and try again." }
        }
    }
}
