import ClerkKit
import SwiftUI

struct JobMatchCard: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    @Environment(TeczkaStore.self) private var store
    let offer: JobOffer
    let items: [CareerProfileItem]
    let demo: Bool
    let revision: String?
    @State private var limited = false
    @State private var loading = false
    @State private var failure: String?
    @State private var saved: SavedMatch?
    @State private var result: MatchResponse?
    @State private var saveFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(demo ? "AI Match · Sample profile" : "AI Match", systemImage: "sparkles")
                .font(.headline)
                .foregroundStyle(Palette.lime)
            if clerk?.user == nil {
                Text("Sign in to compare your profile with this job’s requirements.")
                AccountControl(title: "Sign In for AI Match").buttonStyle(.glass)
            } else if items.isEmpty {
                Text("Add skills, projects or experience in My Resume to check your match.")
            } else if loading {
                WorkingLabel(title: "Checking requirements…")
                SkeletonLines(label: "Checking requirements", widths: [0.3, 1, 0.8])
            } else if let result, !result.checks.isEmpty, revision == nil || result.revision == revision {
                breakdown(result.checks)
                if saveFailed { Text("Couldn’t save this result on your device.") }
                if let usage = result.usage {
                    Text("\(usage.remaining) of \(usage.limit) daily matches left. \(usage.resetText)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if let saved, let checks = saved.checks(for: items, revision: revision), !checks.isEmpty {
                breakdown(checks)
                Label("Saved \(saved.checkedAt.formatted())", systemImage: "clock")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                if let failure {
                    Text(failure)
                } else if result?.checks.isEmpty == true {
                    Text("No requirements could be verified in this posting.")
                } else if saved != nil || result != nil {
                    Text("Your profile or this posting has changed. Check again for an updated match.")
                } else {
                    Text(demo ? "Try it with sample data. Add your own profile in My Resume." :
                        "Profile excerpts and the job posting may be sent to Anthropic for comparison. Separate contact fields stay on your device.")
                }
                if limited { NavigationLink("View Pro plans") { ProView() } }
                Button(failure != nil || result != nil ? "Retry Match" : "Check Match") {
                    loading = true
                }
                .buttonStyle(.glass)
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22))
        .animation(reduceMotion ? nil : .snappy, value: loading)
        .onAppear { saved = store.savedMatch(for: offer) }
        .task(id: loading) {
            guard loading else { return }
            defer { loading = false }
            failure = nil
            limited = false
            do {
                let response = try await JobsAPI().match(offer, items: items)
                try Task.checkCancellation()
                result = response
                do {
                    try store.saveMatch(response, for: offer, items: items)
                    saveFailed = false
                } catch { saveFailed = true }
            } catch JobsAPI.APIError.limit(let usage) {
                limited = true
                failure = "Daily limit of \(usage.limit) matches reached. \(usage.resetText)"
            } catch JobsAPI.APIError.busy {
                failure = "AI is busy. Try again in a moment."
            } catch JobsAPI.APIError.signInRequired {
                failure = "Your session couldn’t be verified. Sign out and sign in again."
            } catch {
                if !Task.isCancelled { failure = "Analysis unavailable. Check your connection or try again later." }
            }
        }
    }

    @ViewBuilder
    private func breakdown(_ checks: [MatchResponse.Check]) -> some View {
        let evidence = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.text) })
        let matched = checks.filter { evidence[$0.evidenceID] != nil }.count
        let ratio = Double(matched) / Double(checks.count)
        MatchScore(ratio: ratio)
        Text("\(matched) of \(checks.count) selected requirements supported by the profile.")
        DisclosureGroup("Review requirements") {
            ForEach(checks, id: \.quote) { check in
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    Text(check.quote).fontWeight(.medium)
                    if let item = evidence[check.evidenceID] {
                        Label(item, systemImage: "checkmark.circle")
                            .foregroundStyle(Palette.lime)
                    } else {
                        Label("No evidence found in profile", systemImage: "questionmark.circle")
                            .foregroundStyle(Palette.coral)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
            }
        }
        Text("AI may miss context. This score measures coverage, not hiring chances.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

/// The headline percentage, filling up from zero when a result arrives.
private struct MatchScore: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0
    let ratio: Double

    var body: some View {
        Text(shown, format: .percent.precision(.fractionLength(0)))
            .font(.largeTitle.bold())
            .contentTransition(.numericText(value: shown))
            .accessibilityLabel(Text(ratio, format: .percent.precision(.fractionLength(0))))
        ProgressView(value: shown)
            .accessibilityHidden(true)
            .task(id: ratio) {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.7)) { shown = ratio }
            }
    }
}
