import SwiftUI

struct MockInterviewView: View {
    static let standard: [JobsAPI.Interview.Item] = [
        .init(question: "What attracted you to this role?", tip: "Connect a responsibility to a past experience."),
        .init(question: "Which achievement best shows you are ready for this job?", tip: "Explain your own contribution and its impact."),
        .init(question: "How have you handled a disagreement at work?", tip: "Describe how you listened and what changed."),
        .init(question: "What would you do if two important deadlines conflicted?", tip: "Talk through priorities and who you would involve."),
        .init(question: "What would you aim to learn in your first month?", tip: "Identify a gap and a practical way to close it.")
    ]

    @Environment(TeczkaStore.self) private var store
    let offer: JobOffer
    let questions: [JobsAPI.Interview.Item]
    @State private var index = 0
    @State private var answers: [String]
    @State private var review: JobsAPI.Review?
    @State private var submitting = false
    @State private var limited = false
    @State private var message = ""
    @State private var confirm = false
    @FocusState private var writing: Bool

    init(offer: JobOffer, questions: [JobsAPI.Interview.Item]) {
        self.offer = offer
        self.questions = questions
        _answers = State(initialValue: Array(repeating: "", count: questions.count))
    }

    static func valid(_ answer: String) -> Bool {
        !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && answer.utf16.count <= 1200
    }

    var body: some View {
        List {
            if index < questions.count {
                Section {
                    ProgressView(value: Double(index + 1), total: Double(questions.count))
                    Text(questions[index].question).font(.title3.bold())
                    TextField("Your answer", text: $answers[index], axis: .vertical)
                        .lineLimit(5...12).focused($writing)
                    DisclosureGroup("Hint") { Text(questions[index].tip).foregroundStyle(.secondary) }
                } header: {
                    Text("Question \(index + 1) of \(questions.count)")
                } footer: {
                    Text("\(answers[index].utf16.count) / 1200 · Answers are cleared when you leave this screen.")
                        .foregroundStyle(answers[index].utf16.count > 1200 ? Palette.coral : Color.secondary)
                }

                Section {
                    Button(index + 1 == questions.count ? "Review answers" : "Next question") {
                        writing = false
                        index += 1
                    }.disabled(!Self.valid(answers[index]))
                    if index > 0 {
                        Button("Previous question") { writing = false; index -= 1 }
                    }
                }
            } else {
                if let review {
                    Section {
                        Text("Feedback ready").font(.headline)
                        Text("\(review.usage.remaining) reviews left this month. \(review.usage.resetText)")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        if submitting {
                            WorkingLabel(title: "Reviewing answers…")
                        } else if store.accountID == nil {
                            Text("Sign in before starting a new session to get AI feedback.")
                        } else if limited {
                            NavigationLink("View Pro plans") { ProView() }
                        } else {
                            Button("Get AI Feedback", systemImage: "sparkles") { confirm = true }
                        }
                        if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                    } footer: {
                        Text("Answers are cleared when you leave this screen.")
                    }
                }
                ForEach(questions.indices, id: \.self) { i in
                    Section("Question \(i + 1)") {
                        Text(questions[i].question).bold()
                        Text(answers[i]).textSelection(.enabled)
                        if let review {
                            Text(review.feedback[i].observation)
                            Label(review.feedback[i].suggestion, systemImage: "lightbulb")
                                .foregroundStyle(Palette.lime)
                        } else if !submitting {
                            Button("Edit answer") { index = i }
                        }
                    }
                }
            }
        }
        .roleStitchList()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Mock Interview")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Send answers for review?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Send for review") { submitting = true }
        } message: {
            Text("All five questions and answers plus job details may be sent to Anthropic. Remove sensitive information first. This uses one answer review.")
        }
        .task(id: submitting) {
            guard submitting else { return }
            defer { submitting = false }
            message = ""
            let pairs = zip(questions, answers).map { JobsAPI.Answer(question: $0.question, answer: $1) }
            do {
                review = try await JobsAPI().review(offer, answers: pairs)
            } catch JobsAPI.APIError.limit(let usage) {
                limited = true
                message = "Monthly review limit reached. \(usage.resetText)"
            } catch JobsAPI.APIError.busy {
                message = "AI is busy. Please try again shortly."
            } catch {
                message = "Couldn’t review answers. Check your connection and try again."
            }
        }
    }
}
