import ClerkKit
import SwiftUI
import UserNotifications

@MainActor @Observable
final class AutomaticSync {
    private let key: String
    private let owner: String?
    private let api = JobsAPI()
    private var pending: Task<Void, Never>?
    private var repeatAfterSync = false
    var busy = false
    var status = ""
    var conflict = false
    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: key)
            if !enabled { pending?.cancel(); status = ""; conflict = false }
        }
    }

    init(owner: String?) {
        self.owner = owner
        key = "sync." + (api.baseURL?.absoluteString ?? "") + "." + (owner ?? "guest")
        enabled = owner != nil && UserDefaults.standard.bool(forKey: key)
    }

    private var checkpoint: SyncCheckpoint? {
        get { UserDefaults.standard.data(forKey: key + ".base").flatMap { try? JSONDecoder().decode(SyncCheckpoint.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: key + ".base") }
    }

    func remember(_ version: String?, data: Data) {
        if let version { checkpoint = SyncCheckpoint(version: version, data: data) }
        conflict = false
        status = "Up to date"
    }

    func forget() {
        enabled = false
        checkpoint = nil
    }

    func schedule(_ store: TeczkaStore) {
        guard enabled, !conflict else { return }
        if busy { repeatAfterSync = true; return }
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
            await self?.run(store)
        }
    }

    func run(_ store: TeczkaStore) async {
        guard enabled, !busy, let owner, owner == store.accountID else { return }
        busy = true
        status = "Syncing…"
        defer {
            busy = false
            if repeatAfterSync { repeatAfterSync = false; schedule(store) }
        }
        do {
            let remote = try await api.cloud("GET", owner: owner)
            guard enabled, Clerk.shared.user?.id == owner else { return }
            let data = try store.snapshot()
            if let checkpoint, checkpoint.version == remote.version, checkpoint.digest == SyncCheckpoint(version: checkpoint.version, data: data).digest {
                status = "Up to date"
                return
            }
            switch SyncCheckpoint.direction(previous: checkpoint, local: data, remote: remote.payload,
                                             version: remote.version, empty: store.isEmpty) {
            case .same:
                remember(remote.version, data: data)
            case .upload:
                let result = try await api.cloud("PUT", owner: owner, version: remote.version, data: data)
                remember(result.version, data: data)
            case .download:
                guard let payload = remote.payload else { return }
                let removed = try store.restoreSnapshot(payload)
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: removed)
                remember(remote.version, data: try store.snapshot())
            case .conflict: throw JobsAPI.APIError.conflict
            }
        } catch JobsAPI.APIError.conflict {
            conflict = true
            status = "Sync paused. Choose which copy to keep."
        } catch {
            status = "Sync failed. Your changes are still on this device."
        }
    }
}
