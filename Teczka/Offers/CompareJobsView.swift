import SwiftUI

struct CompareJobsView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var left: String
    @State private var right: String

    init(first: JobOffer, second: JobOffer) {
        _left = State(initialValue: first.id)
        _right = State(initialValue: second.id)
    }

    var body: some View {
        List {
            if let a = store.savedJobs.first(where: { $0.id == left }),
               let b = store.savedJobs.first(where: { $0.id == right }) {
                Section("Choose two saved jobs") {
                    selector("A", selection: $left, excluding: right)
                    selector("B", selection: $right, excluding: left)
                }
                Section("Comparison") {
                    row("Company", a.company, b.company)
                    row("Role", a.title, b.title)
                    row("Location", a.location, b.location)
                    row("Work mode", a.arrangement, b.arrangement)
                    row("Experience", a.level, b.level)
                    row("Source", a.sourceName, b.sourceName)
                    row("Stage", store.application(for: a)?.stage.rawValue, store.application(for: b)?.stage.rawValue)
                    let hash = SavedMatch.fingerprint(store.resume?.careerProfileItems ?? [])
                    row("Saved AI Match", score(a, hash), score(b, hash))
                }
                Section {
                    NavigationLink("A · " + a.title) { OfferDetailView(offer: a) }
                    NavigationLink("B · " + b.title) { OfferDetailView(offer: b) }
                } footer: {
                    Text("Based on saved listings and existing matches. Open a job for its latest details.")
                }
            } else {
                ContentUnavailableView("Selection Changed", systemImage: "bookmark",
                    description: Text("Return to Saved and choose two jobs again."))
            }
        }
        .roleStitchList()
        .navigationTitle("Compare Jobs")
    }

    private func selector(_ name: String, selection: Binding<String>, excluding other: String) -> some View {
        Picker(name, selection: selection) {
            ForEach(store.savedJobs.filter { $0.id != other }) { job in
                Text([job.company, job.title].filter { !$0.isEmpty }.joined(separator: " · ")).tag(job.id)
            }
        }.pickerStyle(.navigationLink)
    }

    private func score(_ offer: JobOffer, _ hash: Data) -> String {
        store.matchScore(for: offer, profileHash: hash).map { "\($0)%" } ?? "No match saved"
    }

    private func row(_ title: String, _ a: String?, _ b: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 16) {
                ForEach(0..<2, id: \.self) { i in
                    let value = (i == 0 ? a : b) ?? ""
                    Text(value.isEmpty ? "Unknown" : value)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("\(i == 0 ? "A" : "B"), \(title), \(value.isEmpty ? "Unknown" : value)")
                }
            }
        }.padding(.vertical, 4)
    }
}
