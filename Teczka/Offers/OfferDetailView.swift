import SwiftUI

struct OfferDetailView: View {
    @Environment(TeczkaStore.self) private var store
    let offer: JobOffer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(offer.company).font(.headline).foregroundStyle(Palette.lime)
                    Text(offer.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Label("\(offer.location) · \(offer.arrangement)", systemImage: "location")
                        .foregroundStyle(.secondary)
                    Text("Sample job")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Text(offer.description)
                    .font(.body)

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
            NavigationLink {
                ResumeMatchView(offer: offer)
            } label: {
                Label("Tailor Resume", systemImage: "sparkles")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .foregroundStyle(Palette.canvas)
                    .background(Palette.lime, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(Palette.canvas)
        }
    }
}
