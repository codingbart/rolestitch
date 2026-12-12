import SwiftUI
import UniformTypeIdentifiers

struct ResumeVersionView: View {
    @State private var exporting = false
    @State private var exportFailed = false
    let version: ResumeVersion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let resume = try? ResumeDocument(data: version.data) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(version.title).font(.title.bold())
                        Text(version.company).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(resume.name).font(.headline)
                        if let summary = resume.summary {
                            Text(summary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))

                    Button("Export JSON Resume", systemImage: "square.and.arrow.up") {
                        exporting = true
                    }
                    .buttonStyle(.glass)
                } else {
                    ContentUnavailableView("Couldn’t Read Resume", systemImage: "doc.text")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("Resume Version")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $exporting,
            document: ResumeJSONFile(data: version.data),
            contentType: .json,
            defaultFilename: "resume"
        ) { result in
            if case .failure = result {
                exportFailed = true
            }
        }
        .alert("Couldn’t Export Resume", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        }
    }
}
