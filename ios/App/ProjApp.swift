import SwiftUI
import ProjKitCore

@main
struct ProjApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task {
                    #if os(macOS)
                    appDelegate.model = model                  // Quit waits for a save in progress
                    #endif
                    await model.syncWithICloud()
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    // pick up edits made on the Mac (or other devices) when returning to the app
                    case .active: Task { await model.syncWithICloud() }
                    #if os(iOS)
                    case .background: model.appWillClose()     // finish saving before iOS suspends the app
                    #endif
                    default: break
                    }
                }
                #if os(macOS)
                .frame(minWidth: 760, minHeight: 480)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await model.syncWithICloud() }      // back from Terminal, Finder or the web UI
                }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Proj") { About.showPanel() }
            }
            CommandGroup(after: .toolbar) {
                Button("Refresh") { Task { await model.syncWithICloud() } }
                    .keyboardShortcut("r")
            }
        }
        #endif

        #if os(macOS)
        Settings {
            SettingsView()
                .environment(model)
                .frame(width: 560, height: 520)
        }
        #endif
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @State private var tab: String = {
        #if DEBUG
        // Simulator testing: PROJ_DEBUG_TAB=week|tasks|projects|ideas|archive|settings picks the starting tab;
        // PROJ_DEBUG_OPEN (open a project) implies the Projects tab.
        let env = ProcessInfo.processInfo.environment
        if let t = env["PROJ_DEBUG_TAB"], !t.isEmpty { return t }
        if let f = env["PROJ_DEBUG_OPEN"], !f.isEmpty { return "projects" }
        #endif
        return "today"
    }()

    var body: some View {
        @Bindable var model = model
        Group {
            if model.isConfigured && model.needsSetup {
                SetupView()
            } else if model.isConfigured {
                TabView(selection: $tab) {
                    TodayView()
                        .tabItem { Label("Today", systemImage: "sun.max") }
                        .tag("today")
                    WeekView()
                        .tabItem { Label("Week", systemImage: "calendar") }
                        .tag("week")
                    ProjectsView()
                        .tabItem { Label("Projects", systemImage: "folder") }
                        .tag("projects")
                    OpenTasksView()
                        .tabItem { Label("Open Tasks", systemImage: "checklist") }
                        .tag("tasks")
                    IdeasView()
                        .tabItem { Label("Ideas", systemImage: "lightbulb") }
                        .tag("ideas")
                    ArchiveView()
                        .tabItem { Label("Archive", systemImage: "archivebox") }
                        .tag("archive")
                    #if os(iOS)
                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape") }
                        .tag("settings")
                    #endif
                }
                #if os(macOS)
                .tabViewStyle(.sidebarAdaptable)      // a sidebar on the Mac; Settings is in the app menu (⌘,)
                #endif
            } else {
                OnboardingView()
            }
        }
        .overlay(alignment: .bottom) {
            if let s = model.syncStatus {
                Label(s.text, systemImage: s.isFinished ? "exclamationmark.icloud" : "icloud.and.arrow.down")
                    .font(.footnote)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 64)                 // above the tab bar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.default, value: model.syncStatus)
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.showDocumentsReminder { documentsReminder }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.errorMessage != nil },
                                                             set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    /// Reminds to allow access to the Documents folder in Settings (until allowed, or "Not Now" this launch).
    private var documentsReminder: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.badge.questionmark").foregroundStyle(.orange)
            Text(DocumentsAccess.reminder).font(.callout)
            Spacer(minLength: 0)
            Button("Not Now") { model.documentsReminderDismissed = true }
            Button("Open Settings") {
                #if os(macOS)
                openSettings()
                #else
                tab = "settings"
                #endif
            }
            .buttonStyle(.borderedProminent)
        }
        .controlSize(.small)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }
}

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var picking = false

    @State private var pickingProjects = false

    static let intro: LocalizedStringKey = "To get started, allow access to your Documents folder. Proj keeps your projects in **Documents › Projects** (and creates it if it's new to you), saves receipts in **Documents › Receipts**, and opens the files your projects link to."
    #if os(macOS)
    static let footnote: LocalizedStringKey = "Proj edits the README.md files in place, so changes show up in `proj` and the web UI too."
    #else
    static let footnote: LocalizedStringKey = "Proj edits the README.md files in place, so changes show up in `proj` on your Mac."
    #endif

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "folder.badge.gearshape")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Proj").font(.largeTitle.bold())
            Text(Self.intro)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Text(DocumentsAccess.howTo)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                picking = true
            } label: {
                Text(DocumentsAccess.title).frame(maxWidth: 320)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button("Use a Shared or Different Projects Folder…") { pickingProjects = true }
                .buttonStyle(.borderless)
            Spacer()
            Text(Self.footnote)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            if case let .success(url) = result { Task { await model.setDocumentsFolder(url) } }
        }
        // Two importers on one view don't both work; the second sits on a background view.
        .background {
            Color.clear.fileImporter(isPresented: $pickingProjects, allowedContentTypes: [.folder]) { result in
                if case let .success(url) = result { Task { await model.setProjectsFolder(url) } }
            }
        }
    }
}
