import SwiftUI

struct OffersView: View {
    @Environment(TeczkaStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("jobs.forYou") private var forYou = false
    @State private var filters = JobFilters()
    @State private var returningFromBackground = false
    @State private var addingJob = false
    @State private var showingFilters = false
    @State private var lastHidden: HiddenJob?
    @State private var stage: ApplicationStage?
    @State private var search = ""
    @AppStorage(JobRegion.storageKey) private var region = JobRegion.all
    @State private var specialties: Set<JobSpecialty>
    @State private var pendingCursor: String?
    @State private var refreshing = false
    @State private var feed: JobsAPI.Feed?
    @State private var loadingFailed = false
    @State private var requestID = UUID()
    @State private var pageFailed = false
    let savedOnly: Bool
    private let specialtyKey: String

    private let onAdded: () -> Void
    init(savedOnly: Bool = false, onAdded: @escaping () -> Void = {}) {
        self.onAdded = onAdded
        self.savedOnly = savedOnly
        if !savedOnly {
            let mode = UserDefaults.standard.string(forKey: "jobs.mode").flatMap(JobFilters.Mode.init)
            let level = UserDefaults.standard.string(forKey: "jobs.level").flatMap(JobFilters.Level.init)
            _filters = State(initialValue: JobFilters(level: level, mode: mode))
        }
        let key = savedOnly ? "saved.specialties" : JobSpecialty.storageKey
        specialtyKey = key
        let stored = UserDefaults.standard.stringArray(forKey: key) ?? []
        _specialties = State(initialValue: Set(stored.compactMap(JobSpecialty.init(rawValue:))))
    }

    private var query: JobsAPI.Query? {
        guard !savedOnly else { return nil }
        return JobsAPI.Query(search: search.trimmingCharacters(in: .whitespacesAndNewlines),
                             region: region.rawValue.lowercased(), specialties: specialties, filters: filters)
    }

    private var filteredSavedJobs: [JobOffer] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.savedJobs.filter { offer in
            (stage == nil || store.application(for: offer)?.stage == stage) &&
            (specialties.isEmpty || specialties.contains { $0.matches(offer.title) }) &&
            (query.isEmpty || [offer.title, offer.company, offer.location, offer.arrangement].contains {
                $0.localizedStandardContains(query)
            })
        }
    }

    private var recommendations: JobRecommendations {
        JobRecommendations(profile: store.usesDemoResume ? nil : store.resume, saved: store.savedJobs)
    }

    private var visibleJobs: [JobOffer] {
        (feed?.jobs ?? []).filter { isVisible($0) }
    }

    private func isVisible(_ offer: JobOffer) -> Bool {
        store.discovery.hidden[offer.id] == nil && (!filters.hideApplied || !store.isApplied(offer))
    }

    private var jobCount: Int? {
        guard let feed, feed.query == query else { return nil }
        if filters.hideApplied || !store.discovery.hidden.isEmpty {
            return feed.nextCursor == nil ? visibleJobs.count : nil
        }
        return feed.total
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

                    specialtyFilters(count: jobCount)
                    if forYou {
                        Text(recommendations.hasSignals
                             ? "Each batch is sorted on device using your profile and saved jobs."
                             : "Save a job or add your profile to personalize this feed. Showing latest jobs for now.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }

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
                        }
                    } else {
                        JobSkeleton(featured: search.isEmpty)
                    }
                } else {
                    let results = savedOnly ? filteredSavedJobs : visibleJobs
                    if savedOnly && (!store.savedJobs.isEmpty || hasFilters) {
                        if let first = store.savedJobs.first, let second = store.savedJobs.dropFirst().first {
                            NavigationLink {
                                CompareJobsView(first: first, second: second)
                            } label: {
                                Label("Compare Saved Jobs", systemImage: "rectangle.split.2x1")
                            }.buttonStyle(.glass)
                        }
                        specialtyFilters(count: results.count)
                    }
                    if !savedOnly && results.isEmpty && feed?.nextCursor != nil {
                        pagination
                    } else {
                        offersList(results)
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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Job", systemImage: "plus") { addingJob = true }
            }
            if savedOnly {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { JobInsightsView() } label: {
                        Label("Insights", systemImage: "chart.bar.xaxis")
                    }
                }
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    AccountControl().labelStyle(.titleAndIcon)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Filters", systemImage: "slider.horizontal.3") { showingFilters = true }
                        .tint(filters == JobFilters() ? .primary : Palette.lime)
                }
            }
        }
        .sheet(isPresented: $addingJob) {
            AddJobView { offer in
                guard offer != nil else { return }
                if savedOnly {
                    stage = nil
                    specialties = []
                    search = ""
                }
                onAdded()
            }
        }
        .sheet(isPresented: $showingFilters) {
            JobFiltersView(draft: JobSearch(text: search, region: region, specialties: specialties, filters: filters),
                           companies: feed?.companies) { selection in
                search = selection.text
                region = selection.region
                specialties = selection.specialties
                filters = selection.filters
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let lastHidden {
                HStack {
                    Label("Job hidden", systemImage: "eye.slash")
                    Spacer()
                    Button("Undo") {
                        store.discovery.restore(lastHidden.id)
                        self.lastHidden = nil
                    }
                }
                .padding().background(.regularMaterial, in: Capsule()).padding(.horizontal)
                .task(id: lastHidden.id) {
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                    self.lastHidden = nil
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard !savedOnly else { return }
            if phase == .background { returningFromBackground = true }
            if phase == .active && returningFromBackground {
                returningFromBackground = false
                store.discovery.beginVisit()
                Task { await loadJobs() }
            }
        }
        .onChange(of: filters) {
            if !savedOnly {
                UserDefaults.standard.set(filters.mode?.rawValue, forKey: "jobs.mode")
                UserDefaults.standard.set(filters.level?.rawValue, forKey: "jobs.level")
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
        filters != JobFilters() || stage != nil || !specialties.isEmpty || !search.isEmpty || (!savedOnly && region != .all)
    }

    private func specialtyFilters(count: Int?) -> some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(JobSpecialty.technologyRoles, id: \.self) { role in
                            Button {
                                JobSpecialty.toggle(role, in: &specialties)
                            } label: {
                                if specialties.contains(role) {
                                    Label(role.rawValue, systemImage: "checkmark")
                                } else {
                                    Text(role.rawValue)
                                }
                            }
                        }
                    } label: {
                        Label("Tech roles", systemImage: "chevron.down")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Palette.panel, in: Capsule())
                            .frame(minHeight: 44)
                    }
                    ForEach(JobSpecialty.allCases.filter { specialties.contains($0) } +
                            JobSpecialty.fields.filter { !specialties.contains($0) }, id: \.self) { specialty in
                        let selected = specialties.contains(specialty)
                        Button {
                            JobSpecialty.toggle(specialty, in: &specialties)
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
                if savedOnly {
                    Menu {
                        Picker("Application status", selection: $stage) {
                            Text("All statuses").tag(nil as ApplicationStage?)
                            ForEach(ApplicationStage.allCases, id: \.self) { value in
                                Label(value.rawValue, systemImage: value.symbol).tag(value)
                            }
                        }
                    } label: {
                        Label(stage?.rawValue ?? "All statuses", systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
                if !savedOnly {
                    Menu {
                        Picker("Sort jobs", selection: $forYou) {
                            Text("Latest").tag(false)
                            Text("For You").tag(true)
                        }
                    } label: {
                        Label(forYou ? "For You" : "Latest", systemImage: "arrow.up.arrow.down")
                    }
                }
                if let count {
                    Text(count == 1 ? "1 job" : "\(count) jobs")
                        .foregroundStyle(.secondary)
                } else if let feed, feed.query == query, !savedOnly {
                    Text("\(visibleJobs.count) shown").foregroundStyle(.secondary)
                } else {
                    Text("Jobs").foregroundStyle(.secondary)
                }
                Spacer()
                if hasFilters {
                    Button("Clear filters") {
                        filters = JobFilters()
                        stage = nil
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
                    description: Text("Bookmark a job to track its status, attach your resume and add notes.")
                )
            } else {
                ContentUnavailableView("No Jobs Found", systemImage: "briefcase")
            }
        } else {
            let hash = SavedMatch.fingerprint(store.resume?.careerProfileItems ?? [])
            let ranked = !savedOnly && forYou
                ? recommendations.ranked(feed?.jobs ?? []).filter { isVisible($0.offer) }
                : offers.map { JobRecommendations.Result(offer: $0, reason: nil) }
            let showFeatured = !savedOnly && search.isEmpty
            if showFeatured, let first = ranked.first {
                let featured = first.offer
                NavigationLink {
                    OfferDetailView(offer: featured)
                } label: {
                    FeaturedOffer(offer: featured, reason: first.reason, isNew: store.discovery.isNew(featured), score: store.matchScore(for: featured, profileHash: hash))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("job-\(featured.id)")
                .contextMenu { hideAction(featured) }
            }

            let remaining = showFeatured ? Array(ranked.dropFirst()) : ranked
            let threshold = remaining.dropLast(5).last?.id
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(remaining) { result in
                    let offer = result.offer
                    NavigationLink {
                        OfferDetailView(offer: offer)
                    } label: {
                        OfferRow(job: savedOnly ? store.application(for: offer) : nil, offer: offer, reason: result.reason,
                                 isNew: !savedOnly && store.discovery.isNew(offer),
                                 score: store.matchScore(for: offer, profileHash: hash))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("job-\(offer.id)")
                    .contextMenu { if !savedOnly { hideAction(offer) } }
                    .onScrollVisibilityChange(threshold: 0.1) { visible in
                        if visible && offer.id == threshold { prefetch() }
                    }
                    if offer.id != remaining.last?.id { Divider() }
                }
                pagination
            }
        }
    }

    private func hideAction(_ offer: JobOffer) -> some View {
        Button("Hide job", systemImage: "eye.slash") {
            store.discovery.hide(offer)
            lastHidden = store.discovery.hidden[offer.id]
        }
    }

    @ViewBuilder
    private var pagination: some View {
        if query != nil, let cursor = feed?.nextCursor {
            if pageFailed {
                Button("Retry Loading More Jobs") {
                    pageFailed = false
                    pendingCursor = cursor
                }
                .frame(maxWidth: .infinity).padding()
            } else {
                JobSkeleton(featured: false, rows: 2)
                    .padding(.vertical).id(cursor)
                    .task(id: refreshing) { prefetch() }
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
            if cursor == nil {
                JobFeedCache.save(page)
                store.discovery.recordVisit()
            }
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
    let reason: String?
    let isNew: Bool
    let score: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: offer.symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(Palette.lime)
                .frame(width: 44, height: 44)
                .background(Palette.canvas, in: Circle())
                .accessibilityHidden(true)
            JobBadges(isNew: isNew, score: score, featured: true)
            if let reason { Text(reason).font(.caption.bold()) }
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
    let job: TrackedJob?
    let offer: JobOffer
    let reason: String?
    let isNew: Bool
    let score: Int?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: offer.symbol)
                .foregroundStyle(Palette.lime)
                .frame(width: 42, height: 42)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                if let job {
                    HStack {
                        Label(job.stage.rawValue, systemImage: job.stage.symbol)
                            .foregroundStyle(job.stage == .rejected ? Palette.coral : Palette.lime)
                        if let date = job.appliedAt {
                            Text(date, style: .date).foregroundStyle(.secondary)
                        }
                        if let date = job.reminderDate, date > .now {
                            Image(systemName: "bell.fill").accessibilityLabel("Reminder scheduled")
                        }
                    }
                    .font(.caption.weight(.semibold))
                }
                JobBadges(isNew: isNew, score: score, featured: false)
                if let reason { Text(reason).font(.caption.bold()).foregroundStyle(Palette.lime) }
                Text(offer.title).font(.headline)
                if offer.isPrivate, offer.title == "Saved job link", let url = offer.originalURL {
                    Text(url.lastPathComponent).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                }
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

private struct JobBadges: View {
    let isNew: Bool
    let score: Int?
    let featured: Bool

    var body: some View {
        if isNew || score != nil {
            HStack(spacing: 8) {
                if isNew {
                    Text("New")
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .foregroundStyle(featured ? Palette.lime : Palette.canvas)
                        .background(featured ? Palette.canvas : Palette.lime, in: Capsule())
                }
                if let score {
                    Label("\(score)% Match", systemImage: "sparkles")
                        .foregroundStyle(featured ? Palette.canvas : (score >= 70 ? Palette.lime : Palette.coral))
                }
            }
            .font(.caption.bold())
        }
    }
}
