import SwiftUI

struct AddJobView: View {
    @Environment(TeczkaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    @State private var draft: PrivateJobDraft
    @State private var failed = false
    private let existing: JobOffer?
    private let shared: SharedJob?
    private let done: (JobOffer?) -> Void

    init(shared: SharedJob? = nil, existing: JobOffer? = nil, done: @escaping (JobOffer?) -> Void = { _ in }) {
        self.shared = shared
        self.existing = existing
        self.done = done
        _draft = State(initialValue: PrivateJobDraft(shared: shared, existing: existing))
    }

    private var duplicate: JobOffer? {
        guard let url = draft.url else { return nil }
        return store.savedJobs.first { $0.originalURL == url && $0.id != existing?.id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://…", text: $draft.link, axis: .vertical)
                        .focused($editing)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if let board = draft.board { Label(board, systemImage: "link").foregroundStyle(Palette.lime) }
                } header: { Text("Job link") } footer: {
                    Text("We save the link without fetching the page. Remove any personal tracking codes first.")
                }
                Section("Job details") {
                    TextField("Job title", text: $draft.title)
                    TextField("Company", text: $draft.company)
                    TextField("Location or work mode", text: $draft.location)
                }
                Section {
                    TextField("Describe the role and requirements in your own words", text: $draft.summary, axis: .vertical)
                        .lineLimit(4...12).focused($editing)
                    Text("\(draft.summary.utf16.count) / 6,200").font(.caption).foregroundStyle(.secondary)
                } header: { Text(draft.board == nil ? "Description for AI" : "Your own summary for AI") } footer: {
                    Text(draft.board == nil
                         ? "Use your own notes or text you have permission to share. AI tools send the title and description with profile excerpts when you run them."
                         : "Write your own summary. Do not copy the listing. Only your title, summary and profile excerpts are used for AI when you request it.")
                }
                Section {
                    Label(store.accountID == nil ? "Saved to this device as a guest" : "Saved to your current profile",
                          systemImage: "lock")
                    if let duplicate {
                        Text("Already saved as “\(duplicate.title)”. Edit the existing job in Saved.")
                            .foregroundStyle(Palette.coral)
                    } else if let problem = draft.problem { Text(problem).foregroundStyle(.secondary) }
                } footer: {
                    Text("Private to you. Cloud Sync includes this job when you upload your profile.")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(existing == nil ? "Add Job" : "Edit Job")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    if editing {
                        Spacer()
                        Button("Done") { editing = false }
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(shared == nil ? "Cancel" : "Discard") { done(nil); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            let offer = try draft.makeOffer(id: existing?.id ?? "private:" + UUID().uuidString)
                            if let existing { try store.updatePrivateJob(offer, replacing: existing) }
                            else { try store.toggleSaved(offer) }
                            done(offer)
                            dismiss()
                        } catch { failed = true }
                    }
                    .disabled(draft.problem != nil || duplicate != nil)
                }
            }
            .interactiveDismissDisabled(shared != nil)
            .alert("Couldn’t save this job. Reopen it and try again.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}
