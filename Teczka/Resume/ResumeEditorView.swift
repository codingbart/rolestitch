import SwiftUI

struct ResumeEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(TeczkaStore.self) private var store
    @State private var draft: ResumeDraft
    @State private var savingFailed = false
    private let isEditing: Bool
    private let onSave: ((ResumeDocument) -> Void)?

    init(document: ResumeDocument?, onSave: ((ResumeDocument) -> Void)? = nil) {
        _draft = State(initialValue: ResumeDraft(document: document))
        isEditing = document != nil
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ResumeFieldInput(field: ResumeDraft.fullName, entry: $draft.basics)
                    ForEach(ResumeDraft.contactFields) { field in
                        ResumeFieldInput(field: field, entry: $draft.basics)
                    }
                } header: {
                    Text("Personal Details")
                } footer: {
                    Text("Only your full name is required. Add the details you want to share.")
                }

                ForEach(ResumeSection.allCases) { section in
                    ResumeEntriesSection(section: section, entries: Binding(
                        get: { draft.entries[section, default: []] },
                        set: { draft.entries[section] = $0 }
                    ))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas.ignoresSafeArea())
            .navigationTitle(onSave != nil ? "Edit Resume" : (isEditing ? "Edit Career Profile" : "Create Career Profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: saveResume)
                        .disabled(!draft.hasName)
                        .accessibilityLabel("Save Resume")
                }
            }
            .alert("Couldn’t Save Resume", isPresented: $savingFailed) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func saveResume() {
        do {
            let document = try draft.makeDocument()
            if let onSave {
                onSave(document)
            } else {
                try store.saveResume(document)
            }
            dismiss()
        } catch {
            savingFailed = true
        }
    }
}

private struct ResumeEntriesSection: View {
    let section: ResumeSection
    @Binding var entries: [ResumeEntry]
    @State private var expandedEntries: Set<UUID> = []

    var body: some View {
        Section(section.title) {
            ForEach($entries) { $entry in
                let id = entry.id
                let title = section.fields.first.map { entry[$0] } ?? ""
                DisclosureGroup(title.isEmpty ? "New \(section.itemName)" : title, isExpanded: Binding(
                    get: { expandedEntries.contains(id) },
                    set: { expanded in
                        if expanded {
                            expandedEntries.insert(id)
                        } else {
                            expandedEntries.remove(id)
                        }
                    }
                )) {
                    ForEach(section.fields) { field in
                        ResumeFieldInput(field: field, entry: $entry)
                    }
                    Button("Remove \(section.itemName)", systemImage: "trash", role: .destructive) {
                        entries.removeAll { $0.id == id }
                        expandedEntries.remove(id)
                    }
                }
            }

            Button("Add \(section.itemName)", systemImage: "plus") {
                let entry = ResumeEntry()
                entries.append(entry)
                expandedEntries.insert(entry.id)
            }
        }
    }
}

private struct ResumeFieldInput: View {
    let field: ResumeField
    @Binding var entry: ResumeEntry

    private var value: Binding<String> {
        Binding(get: { entry[field] }, set: { entry[field] = $0 })
    }

    var body: some View {
        switch field.kind {
        case .text:
            TextField(field.label, text: value)
        case .email:
            TextField(field.label, text: value)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case .phone:
            TextField(field.label, text: value)
                .keyboardType(.phonePad)
        case .url:
            TextField(field.label, text: value)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case .date:
            VStack(alignment: .leading, spacing: 4) {
                Text(field.label).font(.subheadline)
                TextField(field.label, text: value, prompt: Text("YYYY or YYYY-MM"))
                    .keyboardType(.numbersAndPunctuation)
            }
        case .keywords:
            TextField(field.label, text: value, prompt: Text("Separate with commas"), axis: .vertical)
        case .highlights:
            TextField(field.label, text: value, prompt: Text("One achievement per line"), axis: .vertical)
                .lineLimit(2...5)
        case .multiline:
            TextField(field.label, text: value, axis: .vertical)
                .lineLimit(2...5)
        }
    }
}
