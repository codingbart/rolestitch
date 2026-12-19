import ClerkKit
import SwiftUI

struct OnboardingView: View {
    static let completedKey = "onboarding.completed"

    @Environment(Clerk.self) private var clerk: Clerk?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Self.completedKey) private var completed = false
    @SceneStorage("onboarding.step") private var step = Step.welcome
    @Environment(TeczkaStore.self) private var store
    @State private var mode: JobFilters.Mode?
    @State private var level: JobFilters.Level?
    @State private var profileSheet: ProfileSheet?

    private enum ProfileSheet: String, Identifiable {
        case signIn, importPDF, edit
        var id: String { rawValue }
    }

    @State private var forward = true
    @State private var specialties: Set<JobSpecialty>
    @State private var region: JobRegion
    @ScaledMetric(relativeTo: .headline) private var optionWidth = 150
    @AccessibilityFocusState private var titleFocused: Bool

    private enum Step: Int, CaseIterable {
        case welcome, specialties, region, profile
    }

    init() {
        // Start from filters picked before onboarding existed.
        let defaults = UserDefaults.standard
        let stored = defaults.stringArray(forKey: JobSpecialty.storageKey) ?? []
        _mode = State(initialValue: defaults.string(forKey: "jobs.mode").flatMap(JobFilters.Mode.init))
        _level = State(initialValue: defaults.string(forKey: "jobs.level").flatMap(JobFilters.Level.init))
        _specialties = State(initialValue: Set(stored.compactMap(JobSpecialty.init(rawValue:))))
        _region = State(initialValue: defaults.string(forKey: JobRegion.storageKey)
            .flatMap(JobRegion.init(rawValue:)) ?? .all)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                Group {
                    switch step {
                    case .welcome: welcome
                    case .specialties: specialtyPicker
                    case .region: regionPicker
                    case .profile: profilePicker
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(step)
            .transition(reduceMotion ? .opacity : .push(from: forward ? .trailing : .leading))
        }
        .onAppear {
            let defaults = UserDefaults.standard
            if step == .profile {
                specialties = Set((defaults.stringArray(forKey: "onboarding.draft.roles") ?? []).compactMap(JobSpecialty.init))
                region = defaults.string(forKey: "onboarding.draft.region").flatMap(JobRegion.init) ?? .all
                mode = defaults.string(forKey: "onboarding.draft.mode").flatMap(JobFilters.Mode.init)
                level = defaults.string(forKey: "onboarding.draft.level").flatMap(JobFilters.Level.init)
            }
        }
        .sheet(item: $profileSheet) { sheet in
            switch sheet {
            case .signIn: SignInSheet()
            case .importPDF: PDFImportView()
            case .edit: ResumeEditorView(document: store.usesDemoResume ? nil : store.resume)
            }
        }
        .safeAreaInset(edge: .bottom) { actions }
        // The bottom button outlives each step, so VoiceOver would stay on it.
        .onChange(of: step) { titleFocused = true }
        .background(Palette.canvas.ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 12) {
            if step != .welcome {
                Button {
                    move(to: step.rawValue - 1)
                } label: {
                    Label("Back", systemImage: "chevron.left")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? Palette.lime : Color.white.opacity(0.3))
                        .frame(width: item == step ? 28 : 12, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
            Spacer()
            Button {
                finish(saving: false)
            } label: {
                Text("Skip")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
                .accessibilityHint("Opens the job list without changing filters.")
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
        .padding(.horizontal, 22)
        .frame(minHeight: 52)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 28) {
            Image("RoleStitchMark")
                .resizable()
                .scaledToFit()
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityHidden(true)

            title("Find the role.\nStitch the resume.",
                  subtitle: "Explore jobs across industries and tailor your resume to each opening.")

            VStack(alignment: .leading, spacing: 18) {
                feature("briefcase", "Live job listings",
                        "Openings from Poland and abroad in one feed.")
                feature("sparkles", "AI Match",
                        "See which requirements your profile supports, with the evidence.")
                feature("person.text.rectangle", "A resume per job",
                        "Generate a tailored version and export it as PDF or JSON Resume.")
            }
        }
    }

    private var specialtyPicker: some View {
        VStack(alignment: .leading, spacing: 24) {
            title("What do you do?",
                  subtitle: "Choose one or more fields, or leave them empty to see all jobs.")
            choices(JobSpecialty.fields)
            VStack(alignment: .leading, spacing: 8) {
                Text("Tech roles").font(.title2.bold())
                Text("Choose specific roles to narrow IT & Technology.")
                    .foregroundStyle(.secondary)
            }
            choices(JobSpecialty.technologyRoles)
        }
    }

    private func choices(_ choices: [JobSpecialty]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: optionWidth), spacing: 10)], spacing: 10) {
            ForEach(choices, id: \.self) { specialty in
                let selected = specialties.contains(specialty)
                Button {
                    JobSpecialty.toggle(specialty, in: &specialties)
                } label: {
                    option(selected: selected, multiple: true) {
                        Text(specialty.rawValue).font(.headline)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var regionPicker: some View {
        VStack(alignment: .leading, spacing: 24) {
            title("Where do you want to work?",
                  subtitle: "You can change this anytime above the job list.")

            VStack(spacing: 10) {
                ForEach(JobRegion.allCases, id: \.self) { item in
                    let selected = region == item
                    Button {
                        region = item
                    } label: {
                        option(selected: selected, multiple: false) {
                            Image(systemName: item.symbol)
                                .font(.title3)
                                .frame(width: 30)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.rawValue).font(.headline)
                                Text(item.summary)
                                    .font(.subheadline)
                                    .opacity(0.75)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            VStack(alignment: .leading) {
                Text("Work mode").font(.headline)
                Picker("Work mode", selection: $mode) {
                    Text("Any").tag(nil as JobFilters.Mode?)
                    ForEach(JobFilters.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                Text("Experience").font(.headline).padding(.top)
                Picker("Experience", selection: $level) {
                    Text("Any").tag(nil as JobFilters.Level?)
                    ForEach(JobFilters.Level.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
            }
        }
    }

    private var profilePicker: some View {
        VStack(alignment: .leading, spacing: 20) {
            title("Build your profile", subtitle: "Add your experience now or come back to My Resume later.")
            if !store.usesDemoResume, let resume = store.resume {
                Label(resume.name, systemImage: "checkmark.circle.fill").foregroundStyle(Palette.lime)
            }
            if clerk != nil && clerk?.user == nil {
                VStack(alignment: .leading, spacing: 12) {
                    Label("AI tools need an account", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(Palette.lime)
                    Text("Sign in now or later to use AI Match and tailored resumes. Browsing jobs works without an account.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Sign In", systemImage: "person.crop.circle") {
                        profileSheet = .signIn
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22))
            }
            Button("Import PDF", systemImage: "doc.richtext") { profileSheet = .importPDF }.buttonStyle(.glass)
            Button("Enter manually", systemImage: "pencil") { profileSheet = .edit }.buttonStyle(.glass)
            if clerk?.user == nil {
                Text("Guest profiles stay on this device and are separate from signed-in accounts.")
                    .foregroundStyle(.secondary).font(.footnote)
            }
        }
    }

    private var actions: some View {
        Button {
            if step == .profile {
                finish(saving: true)
            } else {
                move(to: step.rawValue + 1)
            }
        } label: {
            Text(step == .welcome ? "Get Started" : step == .profile ? "Show Jobs" : "Continue")
                .font(.headline)
                .foregroundStyle(Palette.canvas)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Palette.lime, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Palette.canvas)
    }

    private func title(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            Text(subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .foregroundStyle(Palette.lime)
                .frame(width: 42, height: 42)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func option(
        selected: Bool, multiple: Bool, @ViewBuilder content: () -> some View
    ) -> some View {
        HStack(spacing: 12) {
            content()
            Spacer(minLength: 4)
            Image(systemName: selected
                ? (multiple ? "checkmark.circle.fill" : "largecircle.fill.circle")
                : "circle")
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .foregroundStyle(selected ? Palette.canvas : Color.primary)
        .background(selected ? Palette.lime : Palette.panel, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }

    private func move(to index: Int) {
        guard let next = Step(rawValue: index) else { return }
        if next == .profile {
            let defaults = UserDefaults.standard
            defaults.set(specialties.map(\.rawValue), forKey: "onboarding.draft.roles")
            defaults.set(region.rawValue, forKey: "onboarding.draft.region")
            defaults.set(mode?.rawValue, forKey: "onboarding.draft.mode")
            defaults.set(level?.rawValue, forKey: "onboarding.draft.level")
        }
        forward = next.rawValue > step.rawValue
        // Let the outgoing step pick up the new direction before it is removed.
        Task { withAnimation(.snappy) { step = next } }
    }

    private func finish(saving: Bool) {
        if saving {
            let defaults = UserDefaults.standard
            defaults.set(specialties.map(\.rawValue).sorted(), forKey: JobSpecialty.storageKey)
            defaults.set(mode?.rawValue, forKey: "jobs.mode")
            defaults.set(level?.rawValue, forKey: "jobs.level")
            defaults.set(region.rawValue, forKey: JobRegion.storageKey)
        }
        step = .welcome
        completed = true
    }
}

private extension JobRegion {
    var symbol: String {
        switch self {
        case .all: "globe"
        case .poland: "mappin.and.ellipse"
        case .international: "airplane"
        }
    }

    var summary: String {
        switch self {
        case .all: "Roles in Poland and abroad"
        case .poland: "Roles based in Poland"
        case .international: "Roles outside Poland"
        }
    }
}
