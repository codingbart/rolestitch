import SwiftUI
import UserNotifications

struct CloudSyncView: View {
    @Environment(TeczkaStore.self) private var store
    let owner: String
    @State private var remote: CloudCopy?
    @State private var busy = false
    @State private var message = ""
    @State private var action: Action?

    private enum Action: String, Identifiable {
        case upload = "Use This Device", download = "Use Cloud Copy", delete = "Delete Cloud Copy"
        var id: String { rawValue }
    }

    var body: some View {
        List {
            Section {
                Text("Sync your career profile, applications, notes, attached resumes and AI matches between devices. Reminders stay on each device.")
                Text("Sync is manual. Upload on one device, then use the cloud copy on another.")
                if let payload = remote?.payload, let snapshot = try? JSONDecoder().decode(CandidateSnapshot.self, from: payload) {
                    LabeledContent("Cloud applications", value: String(snapshot.applications.count))
                    LabeledContent("Cloud resumes", value: String(snapshot.versions.count))
                    if let stamp = remote?.updatedAt, let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(stamp) {
                        LabeledContent("Last upload", value: date.formatted())
                    }
                } else if remote != nil { Text("No cloud copy yet.") }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                if busy { ProgressView() }
            }
            Section {
                Button("Refresh") { Task { await run(nil) } }
                if let remote {
                    Button("Upload this device") { action = .upload }
                    if remote.version != nil {
                        Button("Download cloud copy") { action = .download }
                        Button("Delete cloud copy", role: .destructive) { action = .delete }
                    }
                }
            }
        }
        .disabled(busy)
        .navigationTitle("Cloud Sync")
        .task { await run(nil) }
        .alert(item: $action) { choice in
            let detail = switch choice {
            case .upload: "This sends your data, including contact details, to your account and replaces its cloud copy."
            case .download: "This replaces local data for this account, including changes you haven’t uploaded."
            case .delete: "Your local data will remain on this device."
            }
            return Alert(title: Text(choice.rawValue), message: Text(detail),
                         primaryButton: .destructive(Text(choice.rawValue)) { Task { await run(choice) } },
                         secondaryButton: .cancel())
        }
    }

    private func run(_ choice: Action?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let api = JobsAPI()
            switch choice {
            case .upload:
                _ = try await api.cloud("PUT", owner: owner, version: remote?.version, data: store.snapshot())
            case .delete:
                _ = try await api.cloud("DELETE", owner: owner, version: remote?.version)
            case .download:
                guard let payload = remote?.payload else { return }
                let removed = try store.restoreSnapshot(payload)
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: removed)
                message = "Cloud copy restored."
                return
            case nil: break
            }
            remote = try await api.cloud("GET", owner: owner)
            message = choice == nil ? "" : "Cloud copy updated."
        } catch JobsAPI.APIError.conflict {
            remote = nil
            message = "Another device changed the cloud copy. Refresh before choosing a version."
        } catch {
            message = "Couldn’t sync. Check your connection and account, then retry."
        }
    }
}
