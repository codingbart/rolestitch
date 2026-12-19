import ClerkKit
import ClerkKitUI
import SwiftUI
import UserNotifications

struct PrivacyView: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    @Environment(TeczkaStore.self) private var store
    @Environment(AutomaticSync.self) private var sync
    @AppStorage(TrackerSnapshot.preference) private var showCounts = false
    @State private var confirm = false
    @State private var deleting = false
    @State private var failure = ""

    var body: some View {
        List {
            Section("Account and storage") {
                Text("Clerk manages sign-in. Your career profile, saved jobs, notes, resumes and AI matches stay on this device unless you upload a copy or enable automatic sync with Supabase.")
                Text("Cloud Sync lets you delete the cloud copy and keep your local data. Search alerts and interview reminders stay on this device.")
            }
            Section {
                Toggle("Show widget counts", isOn: $showCounts)
            } footer: {
                Text("Shows counts for the active account or guest on this device. The widget can stay visible until iOS refreshes it.")
            }
            Section("AI and billing") {
                Text("AI tools send profile excerpts and job details to the server and may send them to Anthropic. Mock interview answers stay in memory until you leave the practice screen. Requesting feedback sends the questions, answers and job details for AI review. PDF import sends all the text you approve, including any contact details.")
                Text("The server counts AI requests by account until the allowance resets. Apple handles billing. A token linked to your account verifies your subscription.")
            }
            Section("Job searches") {
                Text("Shared drafts stay on this device until saved or discarded. A saved private job can sync with your account. AI tools use the title and description you provide. RoleStitch does not fetch the linked page.")
                Text("Searches send your query and filters to the server. Alerts can repeat saved searches in the background. Opening a posting takes you to its original website.")
            }
            if let user = clerk?.user, user.id == store.accountID {
                Section {
                    if user.deleteSelfEnabled {
                        Button("Delete Account", role: .destructive) { confirm = true }
                            .disabled(deleting || sync.busy)
                    } else {
                        Text("Account deletion is currently unavailable for this sign-in provider.")
                    }
                    if deleting { ProgressView("Deleting account…") }
                    if !failure.isEmpty { Text(failure).foregroundStyle(Palette.coral) }
                } footer: {
                    Text("Deleting your account does not cancel an Apple subscription. Cancel it in your Apple Account settings. Local copies on other devices and exported files remain there.")
                }
            }
        }
        .roleStitchList()
        .navigationTitle("Data & Privacy")
        .confirmationDialog("Permanently delete your account?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete Account and Data", role: .destructive) { Task { await deleteAccount() } }
        } message: {
            Text("After verification we delete your cloud copy first, then your Clerk account and this device’s account data. If account deletion fails, the cloud copy may already be gone. This cannot be undone.")
        }
    }

    private func deleteAccount() async {
        guard let clerk, let user = clerk.user, user.id == store.accountID,
              user.deleteSelfEnabled, !deleting, !sync.busy else { return }
        deleting = true
        failure = ""
        sync.busy = true
        defer { deleting = false; sync.busy = false }
        do {
            try await clerk.reverify(.strict)
            guard clerk.user?.id == user.id else { return }
            sync.forget()
            let api = JobsAPI()
            let remote = try await api.cloud("GET", owner: user.id)
            if let version = remote.version {
                _ = try await api.cloud("DELETE", owner: user.id, version: version)
            }
            guard clerk.user?.id == user.id else { return }
            let accountStore = store
            _ = try await clerk.reverify { try await user.delete() }
            let ids = try accountStore.eraseAccountData()
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: ids)
            center.removeDeliveredNotifications(withIdentifiers: ids)
        } catch {
            failure = "Deletion didn’t finish. Check your account and Cloud Sync before trying again."
        }
    }
}
