import SwiftUI

struct JobInsights {
    struct Review: Identifiable {
        let offer: JobOffer
        let gaps: [String]
        var id: String { offer.id }
    }

    var stages: [ApplicationStage: [JobOffer]] = [:]
    var reviews: [Review] = []
    var submitted = 0

    @MainActor init(store: TeczkaStore) {
        let items = store.usesDemoResume ? [] : store.resume?.careerProfileItems ?? []
        let ids = Set(items.map(\.id))
        for job in store.savedJobs {
            guard let application = store.application(for: job) else { continue }
            stages[application.stage, default: []].append(job)
            if store.isApplied(job) { submitted += 1 }
            guard !items.isEmpty,
                  let checks = store.savedMatch(for: job)?.checks(for: items, revision: job.revision),
                  !checks.isEmpty else { continue }
            let gaps = checks.filter { !ids.contains($0.evidenceID) }.map(\.quote)
            reviews.append(Review(offer: job, gaps: gaps))
        }
    }
}

struct JobInsightsView: View {
    @Environment(TeczkaStore.self) private var store

    var body: some View {
        Group {
            if store.savedJobs.isEmpty {
                ContentUnavailableView("No Saved Jobs", systemImage: "chart.bar.xaxis",
                    description: Text("Save jobs to see your application stages and profile gaps."))
            } else {
                report
            }
        }
        .navigationTitle("Insights")
    }

    private var report: some View {
        let insights = JobInsights(store: store)
        let gaps = insights.reviews.filter { !$0.gaps.isEmpty }
        let topics = RecurringRequirement.summarize(gaps)
        return List {
            Section {
                LabeledContent("Jobs saved", value: store.savedJobs.count.formatted())
                LabeledContent("Applications sent", value: insights.submitted.formatted())
            } footer: {
                Text("Includes all tracked jobs. An application counts if it has an application date or has moved beyond Saved.")
            }

            Section("Current stage") {
                ForEach(ApplicationStage.allCases, id: \.self) { stage in
                    let jobs = insights.stages[stage] ?? []
                    NavigationLink {
                        List(jobs) { job in
                            NavigationLink { OfferDetailView(offer: job) } label: {
                                VStack(alignment: .leading) {
                                    Text(job.title).font(.headline)
                                    Text(job.company).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .navigationTitle(stage.rawValue)
                    } label: {
                        HStack {
                            Label(stage.rawValue, systemImage: stage.symbol)
                            Spacer()
                            Text(jobs.count.formatted()).monospacedDigit()
                        }
                    }
                    .disabled(jobs.isEmpty)
                }
            }

            if !topics.isEmpty {
                Section {
                    ForEach(topics) { topic in
                        DisclosureGroup {
                            ForEach(topic.jobs) { offer in
                                NavigationLink(offer.title + " · " + offer.company) { OfferDetailView(offer: offer) }
                            }
                        } label: {
                            LabeledContent(topic.name, value: "\(topic.jobs.count) of \(insights.reviews.count) jobs")
                        }
                    }
                } header: {
                    Text("Recurring topics")
                } footer: {
                    Text("Selected keywords in requirements without supporting evidence across at least two saved jobs. Review the quotes before updating your profile.")
                }
            }

            Section {
                if insights.reviews.isEmpty {
                    Text("Run AI Match on a saved job with your own profile to see which requirements need more evidence.")
                        .foregroundStyle(.secondary)
                } else {
                    LabeledContent("Jobs reviewed", value: insights.reviews.count.formatted())
                    if gaps.isEmpty {
                        Text("Your profile supports all reviewed requirements.")
                    }
                    ForEach(gaps) { review in
                        DisclosureGroup {
                            ForEach(review.gaps.indices, id: \.self) { index in
                                Text(review.gaps[index]).font(.subheadline)
                            }
                            NavigationLink("View job") { OfferDetailView(offer: review.offer) }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(review.offer.title).font(.headline)
                                Text(review.offer.company).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Gaps in your profile")
            } footer: {
                Text("Only saved matches for your current profile are included. Missing evidence can mean a skill is missing from your resume even if you have it.")
            }
        }
    }
}
