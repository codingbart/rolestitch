import ClerkKit
import SwiftUI

struct ResumeGenerationView: View {
    @Environment(Clerk.self) private var clerk: Clerk?
    @Environment(TeczkaStore.self) private var store
    @State private var draft: ResumeDocument?
    @State private var request: Task<Void, Never>?
    @State private var usage: AIUsage?
    @State private var status: GenerationStatus?
    @State private var savingFailed = false
    @State private var confirmReplace = false
    @State private var editingDraft = false
    @State private var openedVersion: ResumeVersion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let offer: JobOffer

    private enum GenerationStatus {
        case signInRequired
        case busy
        case limit
        case noMatch
        case failed
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(offer.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                if let draft {
                    Text("Resume Preview")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if let usage {
                        Text("\(usage.remaining) of \(usage.limit) monthly resumes left. \(usage.resetText)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    ResumePreview(document: draft)
                        .transition(.opacity.combined(with: .offset(y: 12)))
                    Button {
                        if store.version(for: offer) == nil {
                            saveVersion()
                        } else {
                            confirmReplace = true
                        }
                    } label: {
                        Label("Save Resume", systemImage: "checkmark")
                    }
                    .buttonStyle(.primaryAction)
                    HStack(spacing: 12) {
                        ResumePDFButton(document: draft)
                        Button("Edit Preview", systemImage: "pencil") {
                            editingDraft = true
                        }
                    }
                    .buttonStyle(.glass)
                } else if request != nil {
                    VStack(alignment: .leading, spacing: 18) {
                        WorkingLabel(title: "Building your resume…")
                        SkeletonLines(label: "Building your resume", widths: [0.55, 0.35])
                        SkeletonLines(label: "", widths: [1, 0.94, 0.98, 0.72]).accessibilityHidden(true)
                        SkeletonLines(label: "", widths: [0.4, 1, 0.9, 0.6]).accessibilityHidden(true)
                    }
                    .padding(20)
                    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
                    .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 16) { generationControls }
                        .transition(.opacity)
                }

                if let version = store.version(for: offer) {
                    Button("Open Saved Resume", systemImage: "doc.text") {
                        openedVersion = version
                    }
                    .buttonStyle(.glass)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(22)
            .animation(reduceMotion ? nil : .snappy, value: request != nil)
            .animation(reduceMotion ? nil : .snappy, value: draft?.data)
        }
        .background(Palette.canvas.ignoresSafeArea())
        .navigationTitle("Generate Resume")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedVersion) { version in
            ResumeVersionView(version: version)
        }
        .sheet(isPresented: $editingDraft) {
            if let draft {
                ResumeEditorView(document: draft) { updated in
                    self.draft = updated
                }
            }
        }
        .onDisappear {
            request?.cancel()
            request = nil
        }
        .confirmationDialog("Replace Saved Resume?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Replace Saved Resume", role: .destructive, action: saveVersion)
        } message: {
            Text("The new resume will replace the previous version for this job.")
        }
        .alert("Couldn’t Save Resume", isPresented: $savingFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var generationControls: some View {
        if clerk?.user == nil {
            Text("Sign in to generate a tailored resume for this job.")
                .foregroundStyle(.secondary)
            AccountControl().buttonStyle(.glass)
        } else if let resume = store.resume, !store.usesDemoResume, !resume.careerProfileItems.isEmpty {
            switch status {
            case .signInRequired:
                Text("Your session couldn’t be verified. Sign out and sign in again.")
                    .foregroundStyle(.secondary)
            case .busy:
                Text("AI is busy. Try again in a moment.").foregroundStyle(.secondary)
            case .limit:
                NavigationLink("View Pro plans") { ProView() }
                if let usage {
                    Text("Monthly limit of \(usage.limit) resumes reached. \(usage.resetText)")
                        .foregroundStyle(.secondary)
                }
            case .noMatch:
                Text("No matching profile items found. Add relevant achievements, skills or projects to your Career Profile and try again.")
                    .foregroundStyle(.secondary)
            case .failed:
                Text("Couldn’t generate a resume. Check your connection and try again.")
                    .foregroundStyle(.secondary)
            case nil:
                Text("Profile excerpts and the job posting may be sent to Anthropic to select relevant experience. Separate contact fields stay on your device.")
                    .foregroundStyle(.secondary)
            }

            Button {
                generate(from: resume)
            } label: {
                Label(status == .failed ? "Try Again" : "Generate Resume", systemImage: "sparkles")
            }
            .buttonStyle(.primaryAction)
            .accessibilityIdentifier("generate-resume-confirm")
        } else {
            Text("Add work experience, skills or projects in My Resume to generate a resume for this job.")
                .foregroundStyle(.secondary)
        }
    }

    private func generate(from resume: ResumeDocument) {
        status = nil
        request = Task {
            do {
                let response = try await JobsAPI().selectProfileItems(for: offer, items: resume.careerProfileItems)
                let selectedIDs = response.selectedIDs
                usage = response.usage
                guard !Task.isCancelled else { return }
                if selectedIDs.isEmpty {
                    status = .noMatch
                } else {
                    draft = try resume.tailoredResume(selectedIDs: selectedIDs)
                }
            } catch JobsAPI.APIError.limit(let quota) {
                usage = quota
                status = .limit
            } catch JobsAPI.APIError.busy {
                status = .busy
            } catch JobsAPI.APIError.signInRequired {
                status = .signInRequired
            } catch {
                guard !Task.isCancelled else { return }
                status = .failed
            }
            request = nil
        }
    }

    private func saveVersion() {
        guard let draft else { return }
        do {
            openedVersion = try store.saveVersion(draft, for: offer)
        } catch {
            savingFailed = true
        }
    }
}
