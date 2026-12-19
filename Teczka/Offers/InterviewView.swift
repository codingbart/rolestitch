import SwiftUI

struct InterviewView: View {
    @Environment(TeczkaStore.self) private var store
    let offer: JobOffer
    @State private var session: JobsAPI.Interview?
    @State private var generating = false
    @State private var error = ""
    @State private var limited = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        List {
            Section {
                Text(offer.title).font(.title2.bold())
                Text(offer.company).foregroundStyle(Palette.lime)
            }
            if !generating {
                Section {
                    NavigationLink {
                        MockInterviewView(offer: offer, questions: session?.questions ?? MockInterviewView.standard)
                    } label: {
                        Label("Start Mock Interview", systemImage: "person.bubble")
                    }
                } footer: {
                    Text(session == nil
                         ? "Practice five standard questions for free. Sign in with a career profile to generate tailored questions."
                         : "Practice with your five tailored questions.")
                }
            }
            if let session {
                Section {
                    ForEach(session.questions.indices, id: \.self) { i in
                        let item = session.questions[i]
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Question \(i + 1)").font(.caption.bold()).foregroundStyle(Palette.lime)
                            Text(item.question).font(.headline).textSelection(.enabled)
                            DisclosureGroup("How to prepare") {
                                Text(item.tip).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }.padding(.vertical, 8)
                    }
                } footer: {
                    Text("\(session.usage.remaining) sessions left this month. \(session.usage.resetText)")
                }
            } else if store.accountID == nil {
                AccountControl(title: "Sign In for Interview Prep")
            } else if store.usesDemoResume || store.resume?.careerProfileItems.isEmpty != false {
                Text("Add your experience in My Resume to practice with this job.")
            } else if generating {
                Section {
                    WorkingLabel(title: "Preparing questions…")
                    ForEach(0..<3, id: \.self) { _ in
                        SkeletonLines(label: "", widths: [0.25, 1, 0.7]).padding(.vertical, 8)
                    }
                    .accessibilityHidden(true)
                }
            } else {
                Section {
                    Text("Practice five questions based on the job and your experience. Profile excerpts and the posting may be sent to Anthropic.")
                    Button("Prepare questions", systemImage: "sparkles") { generating = true }
                    if !error.isEmpty { Text(error).foregroundStyle(.secondary) }
                    if limited { NavigationLink("View Pro plans") { ProView() } }
                } footer: { Text("One session is used when the questions are ready. Keep this screen open to review them.") }
            }
        }
        .roleStitchList()
        .animation(reduceMotion ? nil : .snappy, value: generating)
        .navigationTitle("Interview Prep")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: generating) {
            guard generating, let profile = store.resume else { return }
            defer { generating = false }
            do {
                session = try await JobsAPI().interview(offer, items: profile.careerProfileItems)
            } catch JobsAPI.APIError.limit(let usage) {
                limited = true
                error = "Monthly limit reached. \(usage.resetText)"
            } catch JobsAPI.APIError.busy {
                error = "AI is busy. Please try again shortly."
            } catch { self.error = "Couldn’t prepare questions. Check your connection and try again." }
        }
    }
}
