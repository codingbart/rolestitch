import ClerkKit
import SwiftUI

struct JobMatchCard: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    let offer: JobOffer
    let items: [CareerProfileItem]
    let demo: Bool
    @State private var loading = false
    @State private var failure: String?
    @State private var result: JobsAPI.MatchResponse?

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
                ProgressView("Checking requirements…")
            } else if let result, !result.checks.isEmpty {
                breakdown(result.checks)
            } else {
                if let failure {
                    Text(failure)
                } else if result != nil {
                    Text("No requirements could be verified in this posting.")
                } else {
                    Text(demo ? "Try it with sample data. Add your own profile in My Resume." :
                        "Compare skills, projects and work history with selected job requirements. Contact fields stay on your device.")
                }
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
        .task(id: loading) {
            guard loading else { return }
            defer { loading = false }
            failure = nil
            do {
                result = try await JobsAPI().match(offer, items: items)
            } catch JobsAPI.APIError.signInRequired {
                failure = "Your session couldn’t be verified. Sign out and sign in again."
            } catch {
                if !Task.isCancelled { failure = "Analysis unavailable. Check your connection or try again later." }
            }
        }
    }

    @ViewBuilder
    private func breakdown(_ checks: [JobsAPI.MatchResponse.Check]) -> some View {
        let evidence = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.text) })
        let matched = checks.filter { evidence[$0.evidenceID] != nil }.count
        let ratio = Double(matched) / Double(checks.count)
        Text(ratio, format: .percent.precision(.fractionLength(0)))
            .font(.largeTitle.bold())
        ProgressView(value: ratio)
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
