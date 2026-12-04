import SwiftUI
import ProjKitCore

struct SettingsView: View {
    enum Target { case projects, receipts, documents }
    #if os(macOS)
    static let foldersFooter: LocalizedStringKey = "Choose Documents › Projects and › Receipts, and your Documents folder itself so Project Files links can be opened. Proj edits the files in place; changes appear in `proj` and the web UI too."
    #else
    static let foldersFooter: LocalizedStringKey = "Pick iCloud Drive › Documents › Projects and › Receipts, and iCloud Drive › Documents itself so Project Files links can be opened. Proj edits the files in place; changes appear in `proj` on the Mac. To share projects with family, share the Projects folder in iCloud Drive and have them choose it here."
    #endif
    @Environment(AppModel.self) private var model
    /// Which folder the picker is choosing. Kept apart from `showPicker`: the picker clears its
    /// presentation binding before calling back, so the target must survive that.
    @State private var pickTarget: Target?
    @State private var showPicker = false
    @State private var receiptsOptions = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    folderRow("Projects", model.projectsRoot, target: .projects)
                    folderRow("Documents (for Project Files)", model.documentsRoot, target: .documents)
                    Button { receiptsOptions = true } label: {
                        folderLabel("Receipts", model.receiptsInside ? "Inside Projects › \(internalReceiptsDirName)"
                                                                     : model.receiptsRoot.map(displayPath))
                    }
                    .confirmationDialog("Where should receipts be saved?", isPresented: $receiptsOptions, titleVisibility: .visible) {
                        Button("Choose a Folder…") { pick(.receipts) }
                        Button("Inside Projects (\(internalReceiptsDirName))") { Task { await model.useReceiptsInside() } }
                    } message: {
                        Text("On the Mac, receipts usually live in iCloud Drive › Documents › Receipts.")
                    }
                } header: {
                    Text("Folders")
                } footer: {
                    Text(Self.foldersFooter)
                }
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

    private func folderRow(_ label: String, _ url: URL?, target: Target) -> some View {
        Button { pick(target) } label: { folderLabel(label, url.map(displayPath)) }
    }

    private func pick(_ target: Target) {
        pickTarget = target
        showPicker = true
    }

    private func folderLabel(_ label: String, _ location: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(.primary)
                Text(location ?? "Not chosen")
                    .font(.caption)
                    .foregroundStyle(location == nil ? .red : .secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer()
            Text("Change").font(.callout)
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
