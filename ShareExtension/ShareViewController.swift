import UIKit
import UniformTypeIdentifiers
import SwiftUI

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        let host = UIHostingController(rootView: ShareJobView(providers: providers) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

private struct ShareJobView: View {
    let providers: [NSItemProvider]
    let finish: () -> Void
    @State private var job: SharedJob?
    @State private var error = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                if let job {
                    Label(job.link.isEmpty ? "Shared text" : SharedJob.board(URL(string: job.link)) ?? "Job link",
                          systemImage: "bookmark").font(.title2.bold())
                    Text(job.link.isEmpty ? job.text : job.link).lineLimit(5)
                    Text("Open RoleStitch to review this draft and choose whether to save it to your current profile. No page content is fetched.")
                        .foregroundStyle(.secondary)
                    Button("Send to RoleStitch") {
                        do {
                            guard let inbox = ShareInbox.shared else { throw CocoaError(.fileNoSuchFile) }
                            try inbox.enqueue(job)
                            finish()
                        } catch { self.error = "Couldn’t save the draft. Paste it in Saved → Add Job instead." }
                    }.buttonStyle(.borderedProminent).foregroundStyle(.black)
                } else if error.isEmpty { ProgressView() }
                if !error.isEmpty { Text(error) }
                Spacer()
            }
            .padding(24)
            .navigationTitle("RoleStitch")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: finish) } }
        }
        .preferredColorScheme(.dark)
        .tint(Color(red: 0.87, green: 0.96, blue: 0.42))
        .task { await readShare() }
    }

    private func readShare() async {
        for type in [UTType.url, .plainText] {
            for provider in providers where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                let value: String? = await withCheckedContinuation { continuation in
                    provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                        if let url = item as? URL { continuation.resume(returning: url.absoluteString) }
                        else if let text = item as? String { continuation.resume(returning: text) }
                        else if let data = item as? Data, data.count <= 30000 {
                            continuation.resume(returning: String(data: data, encoding: .utf8))
                        } else { continuation.resume(returning: nil) }
                    }
                }
                guard let value else { continue }
                if type == .url {
                    guard let link = SharedJob.webURL(value) else {
                        error = "Choose a public HTTPS link without login details."
                        return
                    }
                    job = SharedJob(link: link.absoluteString)
                    return
                }
                if let draft = SharedJob.fromText(value) {
                    job = draft
                    return
                }
            }
        }
        error = "Share one HTTPS link or up to 6,200 characters of text."
    }
}
