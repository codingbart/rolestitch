import SwiftUI

struct OffersView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var search = ""
    var savedOnly = false

    private var visibleOffers: [JobOffer] {
        JobOffer.demoOffers.filter { offer in
            (!savedOnly || store.isSaved(offer)) &&
            (search.isEmpty || [offer.title, offer.company, offer.location, offer.arrangement].contains {
                $0.localizedStandardContains(search)
            })
        }
    }

    var body: some View {
        let offers = visibleOffers
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if offers.isEmpty {
                    if !search.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else {
                        ContentUnavailableView(
                            "No saved jobs",
                            systemImage: "bookmark",
                            description: Text("Save a job to find it here later.")
                        )
                    }
                } else {
                    if let featured = offers.first, !savedOnly && search.isEmpty {
                        Text("Sample jobs")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        NavigationLink {
                            OfferDetailView(offer: featured)
                        } label: {
                            FeaturedOffer(offer: featured)
                        }
                        .buttonStyle(.plain)
                    }

                    let remaining = !savedOnly && search.isEmpty ? Array(offers.dropFirst()) : offers
                    if !remaining.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            if !savedOnly && search.isEmpty {
                                Text("More jobs")
                                    .font(.title3.bold())
                                    .accessibilityAddTraits(.isHeader)
                                    .padding(.bottom, 8)
                            }

                            ForEach(remaining) { offer in
                                NavigationLink {
                                    OfferDetailView(offer: offer)
                                } label: {
                                    OfferRow(offer: offer)
                                }
                                .buttonStyle(.plain)
                                if offer.id != remaining.last?.id {
                                    Divider()
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(savedOnly ? "Saved" : "Jobs")
        .searchable(text: $search, prompt: "Job title, company, or city")
    }
}

private struct FeaturedOffer: View {
    let offer: JobOffer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: offer.symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(Palette.lime)
                .frame(width: 44, height: 44)
                .background(Palette.canvas, in: Circle())
                .accessibilityHidden(true)
            Text(offer.title)
                .font(.largeTitle.bold())
            Text(offer.company)
                .font(.headline)
            HStack(alignment: .bottom) {
                Text("\(offer.location) · \(offer.arrangement)")
                    .font(.subheadline)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(Palette.lime, in: FolderShape())
        .foregroundStyle(Palette.canvas)
        .accessibilityElement(children: .combine)
    }
}

private struct OfferRow: View {
    let offer: JobOffer

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: offer.symbol)
                .foregroundStyle(Palette.lime)
                .frame(width: 42, height: 42)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(offer.title).font(.headline)
                Text("\(offer.company) · \(offer.arrangement)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
