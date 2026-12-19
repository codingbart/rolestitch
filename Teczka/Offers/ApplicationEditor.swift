import SwiftUI
import UserNotifications

struct ApplicationEditor: View {
    @Environment(TeczkaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let offer: JobOffer
    let job: TrackedJob
    @State private var stage: ApplicationStage
    @State private var appliedAt: Date?
    @State private var notes: String
    @State private var snapshot: Data?
    @State private var reminder: Date?
    @State private var showCalendar = false
    @State private var saving = false
    @State private var failure: String?

    init(offer: JobOffer, job: TrackedJob) {
        self.offer = offer
        self.job = job
        _stage = State(initialValue: job.stage)
        _appliedAt = State(initialValue: job.appliedAt)
        _notes = State(initialValue: job.notes)
        _snapshot = State(initialValue: job.submittedResume)
        _reminder = State(initialValue: job.reminderDate.flatMap { $0 > .now ? $0 : nil })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Status", selection: $stage) {
                        ForEach(ApplicationStage.allCases, id: \.self) { value in
                            Label(value.rawValue, systemImage: value.symbol).tag(value)
                        }
                    }
                    .onChange(of: stage) {
                        if stage == .applied && appliedAt == nil { appliedAt = .now }
                    }
                    if let appliedAt {
                        DatePicker("Applied on", selection: Binding(get: { appliedAt }, set: { self.appliedAt = $0 }),
                                   in: ...Date.now, displayedComponents: .date)
                        Button("Clear date") { self.appliedAt = nil }
                    } else {
                        Button("Add application date", systemImage: "calendar") { appliedAt = .now }
                    }
                } header: {
                    Text("\(offer.title) · \(offer.company)")
                }

                Section("Submitted resume") {
                    if let snapshot {
                        NavigationLink("View attached resume") {
                            ResumeVersionView(version: ResumeVersion(id: offer.id, title: offer.title,
                                                                     company: offer.company, data: snapshot))
                        }
                        Button("Detach resume", role: .destructive) { self.snapshot = nil }
                    } else {
                        if let version = store.version(for: offer) {
                            Button("Attach tailored resume") { snapshot = version.data }
                        }
                        if !store.usesDemoResume, let resume = store.resume {
                            Button("Attach career profile") { snapshot = resume.data }
                        } else if store.version(for: offer) == nil {
                            Text("Save a tailored resume for this job or add your career profile to attach a copy.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Notes") {
                    TextField("Contacts, feedback or next steps", text: $notes, axis: .vertical)
                        .lineLimit(3...10)
                }

                Section {
                    Toggle("Interview reminder", isOn: Binding(
                        get: { reminder != nil },
                        set: { reminder = $0 ? Date.now.addingTimeInterval(3600) : nil }
                    ))
                    if let reminder {
                        DatePicker("Notify me", selection: Binding(get: { reminder }, set: { self.reminder = $0 }),
                                   in: Date.now...)
                    }
                } footer: {
                    if reminder != nil { Text("RoleStitch will notify you on this device at the selected time.") }
                }
                Section {
                    Button("Add Interview to Calendar", systemImage: "calendar.badge.plus") { showCalendar = true }
                } footer: {
                    Text("Review the interview time in Calendar. Events are saved separately from your reminder and application.")
                }
            }
            .sheet(isPresented: $showCalendar) {
                InterviewCalendar(offer: offer, start: .now.addingTimeInterval(3600))
            }
            .navigationTitle("Application")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") {
                    saving = true
                    Task { await save() }
                } }
            }
            .disabled(saving)
            .interactiveDismissDisabled(saving)
            .alert("Couldn’t Save Application", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } }
            )) { Button("OK", role: .cancel) {} } message: { Text(failure ?? "") }
        }
    }

    private func save() async {
        defer { saving = false }
        let center = UNUserNotificationCenter.current()
        guard store.application(for: offer) === job else {
            failure = "This application changed on another device. Reopen it before saving."
            return
        }
        let oldID = job.reminderID
        let changed = reminder != job.reminderDate
        let newID = changed ? UUID().uuidString : oldID
        if changed, let reminder {
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    failure = "Allow notifications in Settings or turn off the reminder."
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "Interview reminder"
                content.body = "Open Saved in RoleStitch to review your application."
                content.sound = .default
                let interval = reminder.timeIntervalSinceNow
                guard interval > 0 else {
                    failure = "Choose a future reminder time."
                    return
                }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                try await center.add(UNNotificationRequest(identifier: newID, content: content, trigger: trigger))
            } catch {
                failure = "Couldn’t schedule the reminder. Try again or turn it off."
                return
            }
        }
        guard store.application(for: offer) === job else {
            if changed { center.removePendingNotificationRequests(withIdentifiers: [newID]) }
            failure = "This application changed on another device. Reopen it before saving."
            return
        }
        job.stageName = stage.rawValue
        job.appliedAt = appliedAt
        job.notes = notes
        job.submittedResume = snapshot
        job.reminderDate = reminder
        job.reminderID = newID
        do {
            try store.persist()
            if changed { center.removePendingNotificationRequests(withIdentifiers: [oldID]) }
            dismiss()
        } catch {
            if changed { center.removePendingNotificationRequests(withIdentifiers: [newID]) }
            failure = "Couldn’t save your changes. Try again."
        }
    }
}
