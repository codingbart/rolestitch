import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct ResumePDFButton: View {
    let document: ResumeDocument
    @State private var presented = false

    var body: some View {
        Button("Export PDF", systemImage: "doc.richtext") { presented = true }
            .sheet(isPresented: $presented) {
                ResumePDFExport(document: document)
            }
    }
}

private struct ResumePDFExport: View {
    @Environment(\.dismiss) private var dismiss
    let document: ResumeDocument
    @State private var template = ResumeTemplate.classic
    @State private var file: ResumePDFFile?
    @State private var preview: PDFDocument?
    @State private var exporting = false
    @State private var renderFailed = false
    @State private var exportFailed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Template", selection: $template) {
                    ForEach(ResumeTemplate.allCases, id: \.self) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                if renderFailed {
                    ContentUnavailableView("Couldn’t Create PDF", systemImage: "doc.badge.ellipsis",
                                           description: Text("Check your resume and try again."))
                } else if let preview {
                    PDFPreview(document: preview)
                    Text(preview.pageCount == 1 ? "A4 · 1 page" : "A4 · \(preview.pageCount) pages")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    ProgressView("Preparing PDF…").frame(maxHeight: .infinity)
                }
                Button {
                    exporting = true
                } label: {
                    Label("Save PDF", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity).foregroundStyle(Palette.canvas)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(file == nil)
                .padding(.horizontal)
            }
            .padding(.vertical)
            .background(Palette.canvas)
            .navigationTitle("Export PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .task(id: template) {
                file = nil
                preview = nil
                renderFailed = false
                let source = document.data
                let style = template
                do {
                    let bytes = try await Task.detached(priority: .userInitiated) {
                        try style.render(ResumeDocument(data: source))
                    }.value
                    guard !Task.isCancelled else { return }
                    guard let pdf = PDFDocument(data: bytes), pdf.pageCount > 0 else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    preview = pdf
                    file = ResumePDFFile(data: bytes)
                } catch {
                    if !Task.isCancelled { renderFailed = true }
                }
            }
            .fileExporter(isPresented: $exporting, document: file, contentType: .pdf,
                          defaultFilename: "Resume - " + document.name.replacingOccurrences(of: "/", with: "-")) { result in
                if case .failure = result { exportFailed = true }
            }
            .alert("Couldn’t Save PDF", isPresented: $exportFailed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Try saving to another location.") }
        }
    }
}

private struct PDFPreview: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.backgroundColor = .clear
        view.displayMode = .singlePageContinuous
        view.autoScales = true
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}

private struct ResumePDFFile: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
