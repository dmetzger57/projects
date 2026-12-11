import Foundation
import Observation
import ProjKitCore

/// App state. Folder access comes from user-picked folders (Files app → iCloud Drive),
/// remembered as bookmarks — no iCloud entitlement needed, so it works with a free Apple ID.
@MainActor @Observable
final class AppModel {
    /// The projects folder: one chosen on its own (e.g. a folder shared with you), else Documents › Projects.
    private(set) var projectsRoot: URL?
    /// A projects folder chosen on its own; nil means "Projects inside the Documents folder".
    private var pickedProjectsRoot: URL?
    private var pickedReceiptsRoot: URL?
    /// Documents › Receipts, when access to Documents was allowed and that folder exists.
    private var documentsReceiptsRoot: URL?
    /// iCloud Drive › Documents. Allowing access to it once gives Projects and Receipts inside it, and lets
    /// Project Files links ("Documents/…") open.
    private(set) var documentsRoot: URL?
    /// "Not Now" on the reminder to allow access to Documents (until the app is next launched).
    var documentsReminderDismissed = false
    /// Keep receipts in `3 - Receipts` inside the projects folder (for people without ~/Documents/Receipts).
    private(set) var receiptsInside = false
    private(set) var needsSetup = false
    private(set) var projects: [Project] = []
    private(set) var today: Project?
    private(set) var week: Project?
    private(set) var archive: Project?
    private(set) var ideas: [String] = []
    /// Manual project order per area and collapsed rows (`0 - Overview.md`).
    private(set) var overview = Overview()
    private(set) var areas: [String] = []
    private(set) var isLoading = false
    private(set) var lastLoaded: Date?
    /// File operations still running (closing the app waits for them; see ICloudSync.swift).
    private(set) var writesInFlight = 0
    /// The iCloud sync on open, while it fetches newer versions (nil otherwise).
    var syncStatus: SyncStatus?
    var errorMessage: String?
    /// The project last deleted here: lists showing it go back to the overview.
    private(set) var deletedFolder: String?

    private static let projectsKey = "projectsBookmark"
    private static let receiptsKey = "receiptsBookmark"
    private static let documentsKey = "documentsBookmark"
    private static let fileBookmarksKey = "fileBookmarks"     // [Project Files target: bookmark]
    private static let receiptsInsideKey = "receiptsInside"

    var receiptsRoot: URL? {
        receiptsInside ? projectsRoot?.appendingPathComponent(internalReceiptsDirName)
                       : pickedReceiptsRoot ?? documentsReceiptsRoot
    }

    /// The projects folder is Documents › Projects (none was chosen on its own).
    var projectsFromDocuments: Bool { pickedProjectsRoot == nil && projectsRoot != nil }
    /// Receipts go to Documents › Receipts (no folder was chosen on its own).
    var receiptsFromDocuments: Bool { !receiptsInside && pickedReceiptsRoot == nil && documentsReceiptsRoot != nil }
    /// Projects or receipts aren't simply in Documents (or aren't found): Settings shows Other Locations open.
    var usesOtherLocations: Bool { !projectsFromDocuments || !(receiptsFromDocuments || receiptsInside) }
    /// Documents › Receipts exists but another receipts location is in use.
    var canUseDocumentsReceipts: Bool { documentsReceiptsRoot != nil && !receiptsFromDocuments }

    var workspace: Workspace? { projectsRoot.map { Workspace(root: $0, receiptsRoot: receiptsRoot) } }

    init() {
        pickedProjectsRoot = Self.restore(Self.projectsKey)
        pickedReceiptsRoot = Self.restore(Self.receiptsKey)
        documentsRoot = Self.restore(Self.documentsKey)
        if let d = documentsRoot, !Self.isDocumentsFolder(d) {
            // An earlier build accepted a folder inside Documents (e.g. Documents/Misc); every
            // "Documents/…" path then resolved to the wrong place. Forget it so the app asks again.
            documentsRoot = nil
            UserDefaults.standard.removeObject(forKey: Self.documentsKey)
        }
        receiptsInside = UserDefaults.standard.bool(forKey: Self.receiptsInsideKey)
        #if DEBUG
        // Simulator testing: PROJ_DEBUG_ROOT=<projects folder> skips the folder picker.
        if let r = ProcessInfo.processInfo.environment["PROJ_DEBUG_ROOT"] { pickedProjectsRoot = URL(fileURLWithPath: r) }
        #endif
        resolveFolders()
    }

    // MARK: folders

    #if os(macOS)
    private static let createOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
    private static let resolveOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
    #else
    private static let createOptions: URL.BookmarkCreationOptions = []
    private static let resolveOptions: URL.BookmarkResolutionOptions = []
    #endif

    private static func restore(_ key: String) -> URL? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: resolveOptions, relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        _ = url.startAccessingSecurityScopedResource()   // held for the app's lifetime
        if stale, let fresh = try? url.bookmarkData(options: createOptions, includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: key)
        }
        return url
    }

    private func remember(_ url: URL, key: String) throws -> URL {
        _ = url.startAccessingSecurityScopedResource()
        let data = try url.bookmarkData(options: Self.createOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: key)
        return url
    }

    func setProjectsFolder(_ url: URL) async {
        do {
            pickedProjectsRoot = try remember(url, key: Self.projectsKey)
            resolveFolders()
            await reload()
        } catch {
            errorMessage = "Couldn't remember that folder: \(error.localizedDescription)"
        }
    }

    /// Project Files paths start with "Documents/", so the folder must be iCloud Drive › Documents itself.
    static func isDocumentsFolder(_ url: URL) -> Bool { url.standardizedFileURL.lastPathComponent == "Documents" }

    /// Allows access to the Documents folder. Without a projects folder of its own, the app then uses
    /// Documents › Projects (created if missing: an empty one goes to setup) and Documents › Receipts.
    @discardableResult
    func setDocumentsFolder(_ url: URL) async -> Bool {
        guard Self.isDocumentsFolder(url) else {
            errorMessage = "Choose your Documents folder itself (iCloud Drive › Documents), not “\(url.lastPathComponent)”."
            return false
        }
        do {
            documentsRoot = try remember(url, key: Self.documentsKey)
        } catch {
            errorMessage = "Couldn't remember that folder: \(error.localizedDescription)"
            return false
        }
        let projects = url.appendingPathComponent(Self.projectsDirName)
        if pickedProjectsRoot == nil && !Self.isDirectory(projects) {
            do {
                try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
            } catch {
                errorMessage = "Couldn't create Documents › Projects: \(error.localizedDescription)"
            }
        }
        resolveFolders()
        await reload()
        return true
    }

    /// Use Documents › Projects instead of a projects folder chosen on its own (e.g. one on another cloud
    /// service): forgets that folder and creates Documents › Projects if missing (an empty one goes to setup).
    /// The other folder itself isn't touched.
    func useDocumentsProjects() async {
        guard let docs = documentsRoot else {
            errorMessage = "Allow access to your Documents folder first."
            return
        }
        let projects = docs.appendingPathComponent(Self.projectsDirName)
        if !Self.isDirectory(projects) {
            do {
                try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
            } catch {
                errorMessage = "Couldn't create Documents › Projects: \(error.localizedDescription)"
                return
            }
        }
        pickedProjectsRoot = nil
        UserDefaults.standard.removeObject(forKey: Self.projectsKey)
        resolveFolders()
        await reload()
    }

    /// Documents access is allowed but another projects folder is in use.
    var canUseDocumentsProjects: Bool { documentsRoot != nil && !projectsFromDocuments }

    /// Use Documents › Receipts again instead of a folder chosen on its own or `3 - Receipts`.
    func useDocumentsReceipts() async {
        pickedReceiptsRoot = nil
        UserDefaults.standard.removeObject(forKey: Self.receiptsKey)
        setReceiptsInside(false)
        await reload()
    }

    private static let projectsDirName = "Projects"
    private static let receiptsDirName = "Receipts"

    private static func isDirectory(_ url: URL) -> Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
    }

    /// Works out the folders from what was chosen: a folder chosen on its own wins over the one inside Documents.
    private func resolveFolders() {
        // A folder chosen on its own that is just the one inside Documents isn't a separate choice: forget it.
        if let d = documentsRoot {
            let same = { (a: URL, name: String) in
                a.standardizedFileURL.resolvingSymlinksInPath().path
                    == d.appendingPathComponent(name).standardizedFileURL.resolvingSymlinksInPath().path
            }
            if let p = pickedProjectsRoot, same(p, Self.projectsDirName) {
                pickedProjectsRoot = nil
                UserDefaults.standard.removeObject(forKey: Self.projectsKey)
            }
            if let r = pickedReceiptsRoot, same(r, Self.receiptsDirName) {
                pickedReceiptsRoot = nil
                UserDefaults.standard.removeObject(forKey: Self.receiptsKey)
            }
        }
        let fromDocuments = { (name: String) in
            self.documentsRoot.map { $0.appendingPathComponent(name) }.flatMap { Self.isDirectory($0) ? $0 : nil }
        }
        projectsRoot = pickedProjectsRoot ?? fromDocuments(Self.projectsDirName)
        documentsReceiptsRoot = fromDocuments(Self.receiptsDirName)
    }

    // MARK: project files

    /// Remembers access to a file picked with Browse, so it opens even without the Documents folder chosen.
    func rememberFile(_ url: URL, as target: String) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: Self.createOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        var all = UserDefaults.standard.dictionary(forKey: Self.fileBookmarksKey) as? [String: Data] ?? [:]
        all[target] = data
        UserDefaults.standard.set(all, forKey: Self.fileBookmarksKey)
    }

    /// Where a Project Files entry lives on this device: an imported copy inside `project` (the folder of its
    /// README), else a remembered bookmark, else inside the Documents folder.
    func fileURL(for f: ProjectFile, in project: URL?) -> URL? {
        guard !f.isURL else { return nil }
        if ReadmeBody.isLocalTarget(f.target) { return Ops.fileURL(f, project: project, documentsRoot: nil) }
        return bookmarkedFile(f.target) ?? Ops.fileURL(f, documentsRoot: documentsRoot)
    }

    /// Copies picked files and folders into the project's Documents folder and links them (Project Files,
    /// or the task's attachments). Picked items are only readable while their security scope is open.
    func importFiles(_ urls: [URL], into p: Project, task: Int?) async {
        await perform { ws in
            let scoped = urls.map { $0.startAccessingSecurityScopedResource() }
            defer { for (u, s) in zip(urls, scoped) where s { u.stopAccessingSecurityScopedResource() } }
            try Ops.importFiles(ws, p, urls, task: task)
        }
    }

    /// Where a receipt lives on this phone: a remembered bookmark, else the Documents or Receipts folder.
    func receiptURL(for r: Receipt) -> URL? {
        guard let ws = workspace else { return nil }
        return bookmarkedFile(r.path) ?? Ops.receiptURL(ws, r, documentsRoot: documentsRoot)
    }

    private func bookmarkedFile(_ target: String) -> URL? {
        guard let data = (UserDefaults.standard.dictionary(forKey: Self.fileBookmarksKey) as? [String: Data])?[target]
        else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: Self.resolveOptions, relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        _ = url.startAccessingSecurityScopedResource()   // held while the app runs
        if stale { rememberFile(url, as: target) }
        return url
    }

    func setReceiptsFolder(_ url: URL) async {
        do {
            pickedReceiptsRoot = try remember(url, key: Self.receiptsKey)
            setReceiptsInside(false)
            await reload()
        } catch {
            errorMessage = "Couldn't remember that folder: \(error.localizedDescription)"
        }
    }

    func setReceiptsInside(_ on: Bool) {
        receiptsInside = on
        UserDefaults.standard.set(on, forKey: Self.receiptsInsideKey)
    }

    /// Use `3 - Receipts` inside the projects folder (created if missing).
    func useReceiptsInside() async {
        setReceiptsInside(true)
        await perform { ws in
            if !ws.fs.isDirectory(ws.internalReceiptsDir) { try ws.fs.createDirectory(ws.internalReceiptsDir) }
        }
    }

    /// Turns the chosen (empty) folder into a projects workspace.
    func setUpWorkspace(areas: [String], receiptsInside inside: Bool) async {
        if inside { setReceiptsInside(true) }
        await perform { try Ops.setUpWorkspace($0, areas: areas, receiptsInside: inside) }
    }

    func newArea(_ name: String) async {
        await perform { try Ops.newArea($0, name) }
    }

    // MARK: loading

    /// The day scheduled tasks were last delivered into Today and Week (`Ops.deliverScheduled`): once a day
    /// on reload (launch, back to the app, after a sync), and each time Today or Week is shown.
    private var deliveredOn: String?

    func reload() async {
        guard let ws = workspace else { return }
        isLoading = true
        defer { isLoading = false }
        let day = ISODate.string()
        let deliver = deliveredOn != day && !needsSetup
        let result = await Task.detached(priority: .userInitiated) { () -> ([Project], [String], [String], Bool, Project?, Project?, Project?, Overview) in
            if deliver { _ = try? Ops.deliverScheduled(ws, today: day) }
            return (ws.projects(), Ops.ideas(ws), ws.areas(), ws.needsSetup, ws.today(), ws.week(), ws.archive(), ws.overview())
        }.value
        if deliver { deliveredOn = day }
        (projects, ideas, areas, needsSetup, today, week, archive, overview) = result
        lastLoaded = Date()
    }

    func project(_ folder: String) -> Project? {
        switch folder {
        case todayDirName: today
        case weekDirName: week
        case archiveDirName: archive
        default: projects.first { $0.folderName == folder }
        }
    }

    func isToday(_ p: Project) -> Bool { p.folderName == todayDirName && today?.url == p.url }
    func isWeek(_ p: Project) -> Bool { p.folderName == weekDirName && week?.url == p.url }
    func isArchive(_ p: Project) -> Bool { p.folderName == archiveDirName && archive?.url == p.url }

    /// Archived tasks that came from the project in `folder`, newest first.
    func archivedTasks(from folder: String) -> [ProjectTask] {
        Ops.filterArchived(archive?.tasks ?? [], project: folder)
    }

    /// The project an archived task came from, if it still exists.
    func archivedSource(_ t: ProjectTask) -> Project? {
        guard let from = t.archivedFrom?.lowercased() else { return nil }
        return projects.first { $0.folderName.lowercased() == from }
    }

    /// Link ids of the tasks in Today (a project task with one of these is "in Today").
    var todayIDs: Set<String> { Set(today?.tasks.compactMap(\.linkID) ?? []) }

    /// Link ids of the tasks on the Week list, and of the pinned ones.
    var weekIDs: Set<String> { Set(week?.tasks.compactMap(\.linkID) ?? []) }
    var weekPinned: Set<String> { Set(Ops.weekPinned(week)) }

    /// Name of the project (not Today) whose task carries `id`; "<project> (archived)" once archived.
    func taskSource(_ id: String?) -> String? {
        guard let id else { return nil }
        if let p = projects.first(where: { $0.tasks.contains { $0.linkID == id } }) { return p.title }
        if let t = archive?.tasks.first(where: { $0.linkID == id }) { return "\(t.archivedFrom ?? "Archive") (archived)" }
        return nil
    }

    /// Collapses (or expands) every area on the Projects overview: all areas, not just those shown.
    func setAllAreasCollapsed(_ on: Bool) {
        Task { await perform { ws in try Ops.setCollapsed(ws, areas: ws.overviewAreas(), on) } }
    }

    /// Runs one file operation off the main thread, then reloads. Returns its result or nil on error.
    @discardableResult
    func perform<T: Sendable>(_ action: @escaping @Sendable (Workspace) throws -> T) async -> T? {
        guard let ws = workspace else { return nil }
        writesInFlight += 1
        let r = await Task.detached(priority: .userInitiated) { Result { try action(ws) } }.value
        writesInFlight -= 1
        await reload()
        switch r {
        case let .success(v): return v
        case let .failure(e):
            errorMessage = e.localizedDescription
            return nil
        }
    }

    /// Moves a project's folder to the Trash (see Ops.deleteProject). True when it worked.
    @discardableResult
    func deleteProject(_ p: Project) async -> Bool {
        guard await perform({ try Ops.deleteProject($0, p) }) != nil else { return false }
        deletedFolder = p.folderName
        return true
    }

    /// Downloads an iCloud file and hands Quick Look a local copy of its bytes.
    /// A file the phone hasn't synced yet (e.g. just added on the Mac) has no local data; a bare
    /// coordinated read "succeeds" on it and Quick Look then shows an empty "data" page. So: ask
    /// iCloud for it, copy it inside a coordinated read, and retry for a while until it arrives.
    func prepareForViewing(_ url: URL) async -> URL? {
        let copy = await Task.detached(priority: .userInitiated) { () -> URL? in
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent("Preview", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            for attempt in 0..<20 {                          // up to ~10 s for iCloud to deliver it
                if attempt > 0 { try? await Task.sleep(for: .milliseconds(500)) }
                try? fm.startDownloadingUbiquitousItem(at: url)
                // Listing the folder makes iCloud materialize entries the phone hasn't seen yet.
                _ = try? fm.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
                var err: NSError?
                var result: URL?
                NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &err) { real in
                    guard let data = try? Data(contentsOf: real), !data.isEmpty || Self.isEmptyFile(real) else { return }
                    try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    let dest = dir.appendingPathComponent(url.lastPathComponent)
                    if (try? data.write(to: dest)) != nil { result = dest }
                }
                if let result { return result }
            }
            return nil
        }.value
        if copy == nil {
            errorMessage = "Couldn't open “\(url.lastPathComponent)”. It may not have downloaded from iCloud yet — try again in a moment."
        }
        return copy
    }

    private nonisolated static func isEmptyFile(_ url: URL) -> Bool {
        ((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? -1) == 0
    }

    var isConfigured: Bool { projectsRoot != nil }
    /// Remind to allow access to Documents in Settings (set up, no access yet, not put off).
    var showDocumentsReminder: Bool { isConfigured && !needsSetup && documentsRoot == nil && !documentsReminderDismissed }

    func displayArea(_ p: Project) -> String { workspace?.displayArea(p) ?? (p.area ?? "—") }
    func isClosed(_ p: Project) -> Bool { workspace?.isInClosed(p) ?? false }
    /// Open tasks per area, for the area headers' "Personal (7)" (closed projects don't count).
    var areaOpenCounts: [String: Int] {
        Ops.areaOpenCounts(Ops.openTasks(projects: projects, areas: areas, overview: overview,
                                         area: displayArea, isClosed: isClosed))
    }
}
