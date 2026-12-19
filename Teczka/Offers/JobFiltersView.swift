import SwiftUI

struct JobFiltersView: View {
    @Environment(TeczkaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var draft: JobSearch
    let companies: [String]?
    let apply: (JobSearch) -> Void
    @State private var naming = false
    @State private var name = ""

    private var discovery: JobDiscovery { store.discovery }

    var body: some View {
        NavigationStack {
            Form {
                if !discovery.searches.isEmpty {
                    Section("Saved searches") {
                        ForEach(discovery.searches) { item in
                            HStack {
                                Button { finish(item.search) } label: {
                                    Label(item.name, systemImage: item.followedCompany == nil ? "bookmark" : "building.2")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.borderless)
                                SearchAlarm(item: item)
                            }
                            .swipeActions {
                                Button("Delete", role: .destructive) { discovery.delete(item) }
                            }
                        }
                    }
                }
                Section("Job preferences") {
                    Group {
                        Picker("Experience", selection: $draft.filters.level) {
                            Text("Any").tag(nil as JobFilters.Level?)
                            ForEach(JobFilters.Level.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Work mode", selection: $draft.filters.mode) {
                            Text("Any").tag(nil as JobFilters.Mode?)
                            ForEach(JobFilters.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Date posted", selection: $draft.filters.age) {
                            Text("Any time").tag(nil as JobFilters.Age?)
                            ForEach(JobFilters.Age.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        NavigationLink {
                            List {
                                ForEach(Set(companies ?? []).union(draft.filters.companies).sorted(), id: \.self) { company in
                                    Button {
                                        if !draft.filters.companies.insert(company).inserted {
                                            draft.filters.companies.remove(company)
                                        }
                                    } label: {
                                        HStack {
                                            Text(company).foregroundStyle(.primary)
                                            Spacer()
                                            if draft.filters.companies.contains(company) { Image(systemName: "checkmark") }
                                        }
                                    }
                                    .accessibilityAddTraits(draft.filters.companies.contains(company) ? .isSelected : [])
                                }
                            }
                            .navigationTitle("Companies")
                        } label: {
                            LabeledContent("Companies", value: draft.filters.companies.isEmpty ? "All" : draft.filters.companies.sorted().joined(separator: ", "))
                        }
                        .disabled((companies ?? []).isEmpty && draft.filters.companies.isEmpty)
                    }
                    .disabled(companies == nil)
                    if companies == nil {
                        Text("Advanced filters require an updated job feed.").font(.footnote).foregroundStyle(.secondary)
                    }
                    Toggle("Hide applied jobs", isOn: $draft.filters.hideApplied)
                }
                Section {
                    Button("Save search", systemImage: "bookmark") {
                        name = ([draft.text] + draft.specialties.map(\.rawValue).sorted()
                                + [draft.filters.level?.rawValue, draft.filters.mode?.rawValue].compactMap { $0 })
                            .filter { !$0.isEmpty }.joined(separator: " ")
                        naming = true
                    }
                    if !discovery.hidden.isEmpty {
                        NavigationLink {
                            List(discovery.hidden.values.sorted { $0.title < $1.title }) { job in
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(job.title)
                                        Text(job.company).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Unhide") { discovery.restore(job.id) }.buttonStyle(.borderless)
                                }
                            }
                            .navigationTitle("Hidden Jobs")
                            .overlay {
                                if discovery.hidden.isEmpty { ContentUnavailableView("No Hidden Jobs", systemImage: "eye") }
                            }
                        } label: {
                            LabeledContent("Hidden jobs", value: String(discovery.hidden.count))
                        }
                    }
                } footer: {
                    Text("Saved searches include keywords, region, specialties and filters. Touch and hold a job to hide it.")
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Apply") { finish(draft) } }
            }
            .alert("Save Search", isPresented: $naming) {
                TextField("Search name", text: $name)
                Button("Save") {
                    discovery.save(draft, name: name)
                    finish(draft)
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func finish(_ search: JobSearch) {
        apply(search)
        dismiss()
    }
}
