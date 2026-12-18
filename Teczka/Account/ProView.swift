import SwiftUI
import StoreKit
import CryptoKit
import ClerkKit

enum ProPlan {
    static let id = "pl.teczka.app.pro.monthly"

    static func token(_ owner: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("RoleStitch:" + owner).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 15) | 0x40
        bytes[8] = (bytes[8] & 63) | 0x80
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }

    static func entitlement(_ owner: String) async -> VerificationResult<StoreKit.Transaction>? {
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == id,
               transaction.appAccountToken == token(owner), transaction.revocationDate == nil,
               let expiration = transaction.expirationDate, expiration > .now { return result }
        }
        return nil
    }

    static func listen() async {
        for await result in StoreKit.Transaction.updates {
            if case .verified(let transaction) = result, transaction.productID == id {
                await transaction.finish()
            }
        }
    }
}

struct ProView: View {
    @Environment(TeczkaStore.self) private var store
    @State private var product: Product?
    @State private var active = false
    @State private var ready = false
    @State private var busy = false
    @State private var message = ""
    @State private var manage = false

    var body: some View {
        List {
            Section {
                Label("More room for your job search", systemImage: "sparkles")
                    .font(.headline).foregroundStyle(Palette.lime)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow { Text("AI tools"); Text("Free"); Text("Pro").foregroundStyle(Palette.lime) }.bold()
                    GridRow { Text("Matches / day"); Text("5"); Text("50") }
                    ForEach(["Tailored resumes", "PDF imports", "Interview sessions"], id: \.self) { label in
                        GridRow { Text(label + " / month"); Text("3"); Text("30") }
                    }
                }.font(.subheadline)
            } footer: { Text("Each tool has its own allowance. Browsing, tracking and PDF export stay free.") }
            Section {
                if let owner = store.accountID {
                    if active {
                        Label("Pro active", systemImage: "checkmark.seal")
                        Button("Manage subscription") { manage = true }
                    } else if ready, let product {
                        Button("Subscribe · \(product.displayPrice) per month") {
                            Task { await purchase(product, owner: owner) }
                        }
                        Text("Automatically renews monthly until canceled in your Apple Account settings.")
                            .font(.footnote)
                    } else if !busy {
                        Text("Subscriptions are not available yet. You can continue on Free.")
                    }
                    Button("Restore purchases") { Task { await refresh(owner, restore: true) } }
                } else { AccountControl(title: "Sign In for Pro") }
                if busy { ProgressView() }
                if !message.isEmpty { Text(message).font(.footnote) }
            }
            Section {
                NavigationLink("Data & Privacy") { PrivacyView() }
                Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }
        }
        .disabled(busy)
        .navigationTitle("RoleStitch Pro")
        .manageSubscriptionsSheet(isPresented: $manage)
        .task { if let owner = store.accountID { await refresh(owner, restore: false) } }
    }

    private func refresh(_ owner: String, restore: Bool) async {
        busy = true
        defer { busy = false }
        do {
            if restore { try await AppStore.sync() }
            active = await ProPlan.entitlement(owner) != nil
            if restore { message = active ? "Subscription restored." : "No active purchase for this account." }
            product = try await Product.products(for: [ProPlan.id]).first
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("RoleStitchStoreTest") { ready = true; return }
            #endif
            if product != nil { ready = try await JobsAPI().subscriptionsAvailable(owner) }
        } catch { message = "Couldn’t check your subscription. Please try again." }
    }

    private func purchase(_ product: Product, owner: String) async {
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase(options: [.appAccountToken(ProPlan.token(owner))]) {
            case .success(.verified(let transaction)):
                await transaction.finish()
                active = await ProPlan.entitlement(owner) != nil
                if !active { message = "This purchase may belong to another account." }
            case .pending: message = "Waiting for purchase approval."
            case .userCancelled: break
            default: message = "Couldn’t verify this purchase."
            }
        } catch { message = "Purchase failed. Try again later." }
    }
}

struct PrivacyView: View {
    var body: some View {
        List {
            Text("Clerk manages sign-in. Your profile, notes and saved matches stay on this device unless you upload a cloud copy to Supabase. You can delete that copy in Cloud Sync.")
            Text("AI tools send selected profile excerpts and job details to the server and potentially Anthropic. PDF import sends all the text you approve, including contact details. Review it before sending.")
            Text("The server stores usage counters by account. Apple handles billing. We verify subscription status against a token tied to your account.")
            Text("Job searches send your query and filters to the server. Alerts can repeat saved searches in the background. Hidden jobs and application status stay on your device unless included in a cloud copy.")
        }.navigationTitle("Data & Privacy")
    }
}
