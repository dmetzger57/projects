import SwiftUI
import ProjKitCore

/// Wording for asking to allow access to the Documents folder (Settings, onboarding, opening a file).
@MainActor enum DocumentsAccess {
    static let title = "Allow Access to Your Documents Folder"
    static let button = "Allow Access"
    #if os(macOS)
    static let howTo: LocalizedStringKey = "In the panel, select **Documents** and click **Open**."
    #else
    static let howTo: LocalizedStringKey = "In the picker, select **iCloud Drive › Documents** and tap **Open**."
    #endif
    static func openMessage(_ name: String) -> String {
        "“\(name)” is in your Documents folder. Allow access to your Documents folder to open it and other Project Files. You can also allow access in Settings."
    }
    /// The folder as people know it: their home folder's Documents on the Mac, iCloud Drive's on iPhone/iPad.
    #if os(macOS)
    static let place = NSUserName() + "/Documents"
    #else
    static let place = "iCloud Drive › Documents"
    #endif
    #if os(macOS)
    static let separator = "/"
    #else
    static let separator = " › "
    #endif
    static let reminder = "Allow access to your Documents folder in Settings so Project Files and receipts open."
}

struct SettingsView: View {
    enum Target { case projects, receipts, documents }
    #if os(macOS)
    static let foldersFooter: LocalizedStringKey = "Proj uses Documents › Projects and › Receipts and opens Project Files from Documents. It edits the files in place; changes appear in `proj` and the web UI too."
    #else
    static let foldersFooter: LocalizedStringKey = "Proj uses Documents › Projects and › Receipts and opens Project Files from Documents. It edits the files in place; changes appear in `proj` on the Mac."
    #endif
    @Environment(AppModel.self) private var model
    /// Which folder the picker is choosing. Kept apart from `showPicker`: the picker clears its
    /// presentation binding before calling back, so the target must survive that.
    @State private var pickTarget: Target?
    @State private var showPicker = false
    @State private var receiptsOptions = false
    @State private var projectsOptions = false
    @State private var otherLocations = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { pick(.documents) } label: {
                        HStack {
                            if model.documentsRoot == nil {
                                Text("Allow Access to \(DocumentsAccess.place)")
                                Spacer()
                                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                            } else {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Access to \(DocumentsAccess.place)").foregroundStyle(.primary)
                                    if model.projectsFromDocuments {
                                        Text("Projects are stored in \(DocumentsAccess.place)\(DocumentsAccess.separator)Projects")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Label("Allowed", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                } header: {
                    Text("Folders")
                } footer: {
                    Text(Self.foldersFooter)
                }
                Section {
                    DisclosureGroup("Other Locations", isExpanded: $otherLocations) {
                    Button { projectsOptions = true } label: {
                        folderLabel("Projects", model.projectsRoot.map { displayPath($0) + (model.projectsFromDocuments ? " (in Documents)" : "") })
                    }
                    .confirmationDialog("Where are your projects?", isPresented: $projectsOptions, titleVisibility: .visible) {
                        if model.canUseDocumentsProjects {
                            Button("Documents › Projects") { Task { await model.useDocumentsProjects() } }
                        }
                        Button("Choose a Folder…") { pick(.projects) }
                    } message: {
                        Text(model.documentsRoot == nil
                             ? "Allow access to your Documents folder above to keep projects in Documents › Projects."
                             : "Documents › Projects is created if it doesn't exist yet. The folder used now isn't changed or deleted.")
                    }
                    Button { receiptsOptions = true } label: {
                        folderLabel("Receipts", model.receiptsInside ? "Inside Projects › \(internalReceiptsDirName)"
                                    : model.receiptsRoot.map { displayPath($0) + (model.receiptsFromDocuments ? " (in Documents)" : "") })
                    }
                    .confirmationDialog("Where should receipts be saved?", isPresented: $receiptsOptions, titleVisibility: .visible) {
                        if model.canUseDocumentsReceipts {
                            Button("Documents › Receipts") { Task { await model.useDocumentsReceipts() } }
                        }
                        Button("Choose a Folder…") { pick(.receipts) }
                        Button("Inside Projects (\(internalReceiptsDirName))") { Task { await model.useReceiptsInside() } }
                    } message: {
                        Text("On the Mac, receipts usually live in iCloud Drive › Documents › Receipts.")
                    }
                    }
                } footer: {
                    Text("Only needed when your Projects or Receipts folder isn't in Documents, such as a Projects folder shared with you.")
                }
                .onAppear { otherLocations = model.usesOtherLocations }
                Section("Status") {
                    LabeledContent("Projects", value: "\(model.projects.count)")
                    LabeledContent("Ideas", value: "\(model.ideas.count)")
                    if let d = model.lastLoaded {
                        LabeledContent("Refreshed", value: d.formatted(date: .omitted, time: .shortened))
                    }
                    Button("Refresh Now") { Task { await model.reload() } }
                }
                Section("About") {
                    LabeledContent("Version", value: Self.version)
                    LabeledContent("Build", value: Self.build)
                    Link(destination: About.repoURL) {
                        LabeledContent("Source Code", value: "GitHub")
                    }
                    NavigationLink("License & Acknowledgements") { AboutLicenseView() }
                }
                Section {
                    Text("Receipts saved by the app don't get the Finder tag “receipt”. Run `proj lint --fix` on the Mac to add it.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: { Text("Note") }
            }
            .readableWidth()
            .navigationTitle("Settings")
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.folder]) { result in
                let target = pickTarget
                pickTarget = nil
                let url: URL
                switch result {
                case let .success(u): url = u
                case let .failure(e):
                    model.errorMessage = "Couldn't open that folder: \(e.localizedDescription)"
                    return
                }
                guard let target else { return }
                Task {
                    switch target {
                    case .projects: await model.setProjectsFolder(url)
                    case .receipts: await model.setReceiptsFolder(url)
                    case .documents: await model.setDocumentsFolder(url)
                    }
                }
            }
        }
    }

    /// Marketing version (VERSION in the repo) and build number (the commit count for `make install`,
    /// date-based for TestFlight).
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }

    private func pick(_ target: Target) {
        pickTarget = target
        showPicker = true
    }

    private func folderLabel(_ label: String, _ location: String?, missing: String = "Not chosen",
                             action: String = "Change") -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(.primary)
                Text(location ?? missing)
                    .font(.caption)
                    .foregroundStyle(location == nil ? .red : .secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer()
            Text(action).font(.callout)
        }
    }

    private func displayPath(_ url: URL) -> String {
        let parts = url.pathComponents
        if let i = parts.lastIndex(of: "com~apple~CloudDocs") {
            return (["iCloud Drive"] + parts[(i + 1)...]).joined(separator: " › ")
        }
        return parts.suffix(3).joined(separator: " › ")
    }
}
