import SwiftUI

struct OffersView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var search = ""
    @AppStorage(JobRegion.storageKey) private var region = JobRegion.all
    @State private var specialties: Set<JobSpecialty>
    @State private var pendingCursor: String?
    @State private var refreshing = false
    @State private var feed: JobsAPI.Feed?
    @State private var loadingFailed = false
    @State private var requestID = UUID()
    @State private var pageFailed = false
    @State private var showsSamples = false
    let savedOnly: Bool
    private let specialtyKey: String

    init(savedOnly: Bool = false) {
        self.savedOnly = savedOnly
        let key = savedOnly ? "saved.specialties" : JobSpecialty.storageKey
        specialtyKey = key
        let stored = UserDefaults.standard.stringArray(forKey: key) ?? []
        _specialties = State(initialValue: Set(stored.compactMap(JobSpecialty.init(rawValue:))))
    }

    private var query: JobsAPI.Query? {
        guard !savedOnly && !showsSamples else { return nil }
        return JobsAPI.Query(search: search.trimmingCharacters(in: .whitespacesAndNewlines),
                             region: region.rawValue.lowercased(), specialties: specialties)
    }

    private var localOffers: [JobOffer] {
        let offers = savedOnly ? store.savedJobs : JobOffer.demoOffers
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return offers.filter { offer in
            (specialties.isEmpty || specialties.contains { $0.matches(offer.title) }) &&
            (query.isEmpty || [offer.title, offer.company, offer.location, offer.arrangement].contains {
                $0.localizedStandardContains(query)
            })
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if query != nil {
                    Picker("Location", selection: $region) {
                        ForEach(JobRegion.allCases, id: \.self) { region in
                            Text(region.rawValue).tag(region)
                        }
                    }
                    .pickerStyle(.segmented)

                    specialtyFilters(count: feed?.query == query ? feed?.total : nil)

                    if loadingFailed && feed?.query == query {
                        Label("Couldn’t refresh. Showing previously loaded jobs.", systemImage: "wifi.slash")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if feed?.partial == true {
                        Text("Some job boards are temporarily unavailable.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if query != nil && feed?.query != query {
                    if loadingFailed {
                        ContentUnavailableView {
                            Label("Couldn’t Load Jobs", systemImage: "wifi.slash")
                        } description: {
                            Text("Check your connection and try again.")
                        } actions: {
                            Button("Retry") { Task { await loadJobs() } }
                                .buttonStyle(.bordered)
                            Button("View Sample Jobs") { showsSamples = true }
                        }
                    } else {
                        JobSkeleton(featured: search.isEmpty)
                    }
                } else {
                    let results = query == nil ? localOffers : feed?.jobs ?? []
                    if query == nil && (!savedOnly || !store.savedJobs.isEmpty || hasFilters) {
                        specialtyFilters(count: results.count)
                    }
                    offersList(results)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle(savedOnly ? "Saved" : "Jobs")
        .searchable(text: $search, prompt: "Job title, company, or city")
        .toolbar {
            if !savedOnly {
                ToolbarItem(placement: .topBarLeading) {
                    AccountControl().labelStyle(.titleAndIcon)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Job Source", systemImage: "ellipsis.circle") {
                        Button(showsSamples ? "Show Live Jobs" : "Show Sample Jobs") {
                            showsSamples.toggle()
                        }
                    }
                }
            }
        }
        .onChange(of: specialties) {
            UserDefaults.standard.set(specialties.map(\.rawValue).sorted(), forKey: specialtyKey)
        }
        .task(id: pendingCursor) {
            guard let pendingCursor else { return }
            await loadJobs(cursor: pendingCursor)
            if self.pendingCursor == pendingCursor { self.pendingCursor = nil }
        }
        .task(id: query) {
            pendingCursor = nil
            guard let query, feed?.query != query else { return }
            loadingFailed = false
            pageFailed = false
            if let cached = JobFeedCache.read(for: query) { feed = cached }
            if !query.search.isEmpty {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            }
            await loadJobs()
        }
        .refreshable { await loadJobs() }
    }

    private var hasFilters: Bool {
        !specialties.isEmpty || !search.isEmpty || (!savedOnly && !showsSamples && region != .all)
    }

    private func specialtyFilters(count: Int?) -> some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(JobSpecialty.allCases, id: \.self) { specialty in
                        let selected = specialties.contains(specialty)
                        Button {
                            if selected {
                                specialties.remove(specialty)
                            } else {
                                specialties.insert(specialty)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if selected {
                                    Image(systemName: "checkmark").accessibilityHidden(true)
                                }
                                Text(specialty.rawValue)
                            }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .foregroundStyle(selected ? Palette.canvas : Color.primary)
                            .background(selected ? Palette.lime : Palette.panel, in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()

            HStack {
                if let count {
                    Text(count == 1 ? "1 job" : "\(count) jobs")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Jobs").foregroundStyle(.secondary)
                }
                Spacer()
                if hasFilters {
                    Button("Clear filters") {
                        specialties.removeAll()
                        search = ""
                        if query != nil { region = .all }
                    }
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private func offersList(_ offers: [JobOffer]) -> some View {
        if offers.isEmpty {
            if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView.search(text: search)
            } else if hasFilters {
                ContentUnavailableView(
                    "No Matching Jobs", systemImage: "line.3.horizontal.decrease",
                    description: Text("Try another specialty or clear your filters.")
                )
            } else if savedOnly {
                ContentUnavailableView(
                    "No Saved Jobs", systemImage: "bookmark",
                    description: Text("Save a job to find it here later.")
                )
            } else {
                ContentUnavailableView("No Jobs Found", systemImage: "briefcase")
            }
        } else {
            let showFeatured = !savedOnly && search.isEmpty
            if showFeatured, let featured = offers.first {
                if showsSamples {
                    Text("Sample jobs").font(.subheadline).foregroundStyle(.secondary)
                }
                NavigationLink {
                    OfferDetailView(offer: featured)
                } label: {
                    FeaturedOffer(offer: featured)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("job-\(featured.id)")
            }

            let remaining = showFeatured ? Array(offers.dropFirst()) : offers
            let threshold = remaining.dropLast(5).last?.id
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(remaining) { offer in
                    NavigationLink {
                        OfferDetailView(offer: offer)
                    } label: {
                        OfferRow(offer: offer)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("job-\(offer.id)")
                    .onScrollVisibilityChange(threshold: 0.1) { visible in
                        if visible && offer.id == threshold { prefetch() }
                    }
                    if offer.id != remaining.last?.id { Divider() }
                }
                if query != nil, let cursor = feed?.nextCursor {
                    if pageFailed {
                        Button("Retry Loading More Jobs") {
                            pageFailed = false
                            pendingCursor = cursor
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                    } else {
                        JobSkeleton(featured: false, rows: 2)
                            .padding(.vertical)
                            .id(cursor)
                            .task(id: refreshing) { prefetch() }
                    }
                }
            }
        }
    }

    private func prefetch() {
        guard !refreshing, !pageFailed, pendingCursor == nil, let query,
              let feed, feed.query == query else { return }
        pendingCursor = feed.nextCursor
    }

    private func loadJobs(cursor: String? = nil) async {
        guard let query else { return }
        if let cursor {
            guard !refreshing, feed?.query == query, feed?.nextCursor == cursor else { return }
        } else {
            pendingCursor = nil
            refreshing = true
        }
        let id = UUID()
        requestID = id
        defer { if requestID == id { refreshing = false } }
        if cursor == nil { loadingFailed = false }
        do {
            var page = try await JobsAPI().fetchFeed(query: query, cursor: cursor)
            guard requestID == id, query == self.query, !Task.isCancelled else { return }
            if cursor != nil, let feed, feed.query == query {
                var known = Set(feed.jobs.map(\.id))
                page.jobs = feed.jobs + page.jobs.filter { known.insert($0.id).inserted }
            }
            if cursor == nil { JobFeedCache.save(page) }
            feed = page
            pageFailed = false
        } catch {
            guard requestID == id, query == self.query, !Task.isCancelled else { return }
            if cursor == nil { loadingFailed = true } else { pageFailed = true }
        }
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
                Text(offer.locationDetails)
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
                Text([offer.company, offer.locationDetails].filter { !$0.isEmpty }.joined(separator: " · "))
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
