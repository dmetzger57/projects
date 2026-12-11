import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import ProjKitCore

struct TextEdit: Identifiable {
    enum Kind { case section(String), note, task(Int), goal(Int), taskNote(task: Int, index: Int?), photoNote(task: Int?, index: Int) }   // index nil = new task note
    let kind: Kind
    let initial: String
    var id: String {
        switch kind {
        case let .section(s): "section-\(s)"
        case .note: "note"
        case let .task(t): "task-\(t)"
        case let .goal(g): "goal-\(g)"
        case let .photoNote(t, i): "photo-\(t.map(String.init) ?? "project")-\(i)"
        case let .taskNote(t, i): "task-\(t)-note-\(i.map(String.init) ?? "new")"
        }
    }
    var title: String {
        switch kind {
        case let .section(s): s
        case .note: "New Note"
        case .task: "Edit Task"
        case .goal: "Edit Goal"
        case .photoNote: "Photo Note"
        case let .taskNote(_, i): i == nil ? "Add Task Note" : "Edit Task Note"
        }
    }
    var hint: String {
        switch kind {
        case .task: "One line (line breaks become spaces). Markdown: **bold**, *italic*."
        case .goal: "One line (line breaks become spaces)."
        case .photoNote: "Shown with the photo. One line; leave it empty for no note."
        case let .taskNote(_, i): "One line, shown under the task. Markdown: **bold**, *italic*."
                                  + (i == nil ? "" : " Clear it to delete the note.")
        default: "Markdown: **bold**, *italic*, `- item` for lists."
        }
    }
}

struct FileSheet: Identifiable {
    enum Mode { case add, edit(Int) }
    let id = UUID()
    let mode: Mode
    var isLink: Bool
    var task: Int? = nil          // set when attaching to a task instead of Project Files
    var name: String = ""
    var target: String = ""
}

/// A receipt waiting for its details: either a fresh scan (`data`, saved as a new file) or an
/// existing file (`reference`, recorded by path and never copied).
struct PendingReceipt: Identifiable {
    let id = UUID()
    var data: Data? = nil
    var reference: String? = nil
    let fileExtension: String
    let suggestedName: String
}

struct ProjectDetailView: View {
    @Environment(AppModel.self) private var model
    @State var folder: String
    /// Scroll to this task (index) when the page opens, and highlight it briefly (from Open Tasks).
    var focusTask: Int? = nil
    @State private var highlighted: Int?

    @State private var edit: TextEdit?
    @State private var newGoal = ""
    @State private var newTask = ""
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #else
    private let sizeClass: UserInterfaceSizeClass? = .regular     // the Mac always gets the wide layout
    #endif
    @State private var editingTask: ProjectTask?
    @State private var photoRequest: PhotoRequest?
    @State private var editTaskText = ""
    @State private var editingGoal: Goal?
    @State private var editGoalText = ""
    @State private var showAddLink = false
    @State private var importing = false
    @State private var importingDocumentsFolder = false   // the single file importer is shared
    @State private var pendingOpen: ProjectFile?           // file to open once the Documents folder is chosen
    @State private var scanning = false
    @State private var pendingReceipt: PendingReceipt?
    @State private var receiptPhoto: PhotoRequest?          // "Choose from Photos" for a receipt
    @State private var preview: URL?
    @State private var fileSheet: FileSheet?
    @State private var importingFiles = false
    @State private var importTask: Int?                    // "Import File…": the task, or nil for Project Files
    @AppStorage("showPaths") private var showPaths = false
    @Environment(\.openURL) private var openURL
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmClose = false
    @State private var deleting: Project?
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClearDone = false
    @AppStorage("showArchivedTasks") private var showArchived = false
    @State private var archiveProject: String?            // Archive filters: nil = all projects
    @State private var archiveSinceDays: Int?             // nil = any time
    @State private var archiveSort: Ops.ArchiveSort = .newest
    @State private var deletingArchived: ProjectTask?
    @State private var movingTask: ProjectTask?           // "Move to Project…"
    @State private var remindingTask: ProjectTask?        // "Add Reminder…" (Apple Reminders)
    @State private var schedulingTask: ProjectTask?       // "Schedule…": the date it goes into Today and Week
    @FocusState private var goalFieldFocused: Bool

    var body: some View {
        if let p = model.project(folder) {
            ScrollViewReader { proxy in
                content(p)
                    // its own background view: a second importer on the same view doesn't present
                    .background {
                        Color.clear.fileImporter(isPresented: $importingFiles, allowedContentTypes: [.item, .folder],
                                                 allowsMultipleSelection: true) { result in
                            let task = importTask
                            importTask = nil
                            switch result {
                            case let .success(urls) where !urls.isEmpty:
                                Task { await model.importFiles(urls, into: p, task: task) }
                            case let .failure(e):
                                model.errorMessage = "Couldn't import: \(e.localizedDescription)"
                            default: break
                            }
                        }
                    }
                    // here, not in projectContent: Today's task rows offer "Add Reminder…" too
                    .sheet(item: $remindingTask) { t in ReminderSheet(task: t, project: p) }
                    .sheet(item: $schedulingTask) { t in ScheduleSheet(task: t, project: p) }
                    .task(id: focusTask) {
                        guard let i = focusTask, p.tasks.indices.contains(i) else { return }
                        try? await Task.sleep(for: .milliseconds(350))     // let the List lay out first
                        withAnimation { proxy.scrollTo("task-\(i)", anchor: .center); highlighted = i }
                        try? await Task.sleep(for: .seconds(2.5))
                        withAnimation(.easeOut(duration: 0.8)) { highlighted = nil }
                    }
            }
        } else {
            ContentUnavailableView("Project not found", systemImage: "questionmark.folder",
                                   description: Text("It may have been renamed or moved on another device."))
        }
    }

    // MARK: content

    @ViewBuilder
    private func content(_ p: Project) -> some View {
        if model.isToday(p) || model.isWeek(p) { todayContent(p) } else if model.isArchive(p) { archiveContent(p) } else { projectContent(p) }
    }

    /// Monday of this week ("Week of November 30").
    private var weekOf: String {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = .current
        let monday = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return "Week of " + monday.formatted(.dateTime.month(.wide).day())
    }

    /// Today and Week: just the task list (copied tasks show where they came from).
    private func todayContent(_ p: Project) -> some View {
        let done = p.taskProgress.done
        let isWeek = model.isWeek(p)
        return List {
            Section {
                Text(isWeek ? weekOf : Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            tasks(p)
            if p.tasks.isEmpty {
                Section {
                    if isWeek {
                        Label("What matters this week. Tasks you add to Today land here too; swipe right on a project’s task (or long-press › Copy to Week) to add one. Done, archived or deleted tasks drop off.",
                              systemImage: "calendar")
                            .font(.callout).foregroundStyle(.secondary)
                    } else {
                        Label("Swipe right on a task in any project (or long-press › Copy to Today) to add it here.",
                              systemImage: "sun.max")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .readableWidth()
        .navigationTitle(isWeek ? "Week" : "Today")
        .refreshable { await model.syncWithICloud() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if isWeek {
                    Menu {
                        Button { sortWeek(.project) } label: { Label("By Project", systemImage: "folder") }
                        Button { sortWeek(.name) } label: { Label("By Name (A–Z)", systemImage: "textformat") }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                    .disabled(p.tasks.count < 2)
                    .help("Sort the list; pinned tasks stay on top")
                } else {
                    Button("Clear Done") { confirmClearDone = true }
                        .disabled(done == 0)
                }
            }
        }
        .confirmationDialog("Remove \(done) done task\(done == 1 ? "" : "s") from Today?", isPresented: $confirmClearDone,
                            titleVisibility: .visible) {
            Button("Clear Done", role: .destructive) { Task { await model.perform { try Ops.clearTodayDone($0) } } }
        } message: {
            Text("Their originals stay in their projects.")
        }
        .sheet(item: $edit) { e in
            TextEditSheet(title: e.title, initial: e.initial, hint: e.hint) { text in await saveTextEdit(e, p, text) }
        }
        .sheet(item: $fileSheet) { s in fileEntrySheet(s, p) }
        .quickLookPreview($preview)
        .alert("Edit Task", isPresented: Binding(get: { editingTask != nil }, set: { if !$0 { editingTask = nil } })) {
            editTaskAlertContent(p)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.folder]) { result in
            guard case let .success(url) = result else { return }
            Task {
                let ok = await model.setDocumentsFolder(url)
                if let f = pendingOpen { pendingOpen = nil; if ok { open(f) } }
            }
        }
        .alert(DocumentsAccess.title, isPresented: Binding(get: { pendingOpen != nil && !importing },
                                                                set: { if !$0 && !importing { pendingOpen = nil } })) {
            Button(DocumentsAccess.button) { importing = true }
            Button("Cancel", role: .cancel) { pendingOpen = nil }
        } message: {
            Text(DocumentsAccess.openMessage(pendingOpen?.name ?? "This file"))
        }
    }

    @ViewBuilder
    private func projectContent(_ p: Project) -> some View {
        let closed = model.isClosed(p)
        List {
            if p.isLegacy {
                Section {
                    Label("This project has no README.md yet. Run `proj migrate` on the Mac.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            } else {
                overview(p, closed: closed)
                if p.isArchived {
                    Section {
                        Label("This project is archived, so it can't be changed or deleted. Choose another status above to edit it again.",
                              systemImage: "lock.fill")
                            .font(.callout).foregroundStyle(.orange)
                    }
                }
                textSection(p, "Description")
                goals(p)
                tasks(p)
                photos(p)
                archivedSection(p)
                notes(p)
                ForEach(ReadmeBody.editableSections.filter { $0 != "Description" }, id: \.self) { name in
                    if name == "Project Files" { projectFiles(p) } else { textSection(p, name) }
                }
                links(p)
                receipts(p)
            }
        }
        .deleteDisabled(p.isArchived)                      // archived: read-only until it gets another status
        .moveDisabled(p.isArchived)
        .readableWidth()
        .navigationTitle(p.title)
        .inlineTitle()
        .refreshable { await model.syncWithICloud() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) { actionsMenu(p, closed: closed) }
        }
        .sheet(item: $edit) { e in
            TextEditSheet(title: e.title, initial: e.initial, hint: e.hint) { text in await saveTextEdit(e, p, text) }
        }
        .photoAdding($photoRequest) { jpeg, note, task in
            await model.perform { try Ops.addPhoto($0, p, data: jpeg, ext: "jpg", note: note, task: task) }
        }
        .sheet(item: $movingTask) { t in MoveTaskSheet(task: t, from: p) }
        #if DEBUG
        .onAppear {   // simulator testing: PROJ_DEBUG_MOVE=<task number> opens "Move to Project…" for it
            if let n = ProcessInfo.processInfo.environment["PROJ_DEBUG_MOVE"].flatMap(Int.init), p.tasks.indices.contains(n - 1) {
                movingTask = p.tasks[n - 1]
            }
        }
        #endif
        .sheet(isPresented: $showAddLink) {
            AddLinkSheet { url, title in await model.perform { try Ops.addLink($0, p, url: url, title: title) } }
        }
        .sheet(item: $pendingReceipt) { r in
            ReceiptDetailsSheet(pending: r) { desc, vendor, amount, date in
                await model.perform {
                    if let ref = r.reference {
                        try Ops.addReceiptReference($0, p, path: ref, amount: amount, vendor: vendor, date: date)
                    } else if let data = r.data {
                        try Ops.addReceipt($0, p, data: data, fileExtension: r.fileExtension, description: desc,
                                           amount: amount, vendor: vendor, date: date)
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: importingDocumentsFolder ? [.folder] : [.pdf, .image]) { result in
            guard case let .success(url) = result else { return }
            if importingDocumentsFolder {
                importingDocumentsFolder = false
                Task {
                    let ok = await model.setDocumentsFolder(url)
                    if let f = pendingOpen { pendingOpen = nil; if ok { open(f) } }
                }
                return
            }
            // The picked file is the source of truth: record where it is, never copy it.
            guard let ws = model.workspace else { return }
            do {
                let ref = try Ops.receiptReference(ws, fileURL: url, documentsRoot: model.documentsRoot)
                model.rememberFile(url, as: ref)          // lets it open later without re-picking
                pendingReceipt = PendingReceipt(reference: ref, fileExtension: url.pathExtension,
                                                suggestedName: url.deletingPathExtension().lastPathComponent)
            } catch {
                model.errorMessage = "Can't use \(url.lastPathComponent) as a receipt: \(error.localizedDescription). "
                    + "Pick a file in iCloud Drive › Documents."
            }
        }
        .alert(DocumentsAccess.title, isPresented: Binding(get: { pendingOpen != nil && !importing },
                                                                set: { if !$0 && !importing { pendingOpen = nil } })) {
            Button(DocumentsAccess.button) { importingDocumentsFolder = true; importing = true }
            Button("Cancel", role: .cancel) { pendingOpen = nil }
        } message: {
            Text(DocumentsAccess.openMessage(pendingOpen?.name ?? "This file"))
        }
        .sheet(item: $fileSheet) { s in fileEntrySheet(s, p) }
        .documentScanner(isPresented: $scanning) { pdf in
            pendingReceipt = PendingReceipt(data: pdf, fileExtension: "pdf", suggestedName: "")
        }
        // A receipt photo has no other original, so it's saved as a new file (like a scan).
        .photoPicking($receiptPhoto) { jpeg, _ in
            pendingReceipt = PendingReceipt(data: jpeg, fileExtension: "jpg", suggestedName: "")
        }
        .quickLookPreview($preview)
        .alert("Rename Project", isPresented: $renaming) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = renameText
                Task {
                    if let q = await model.perform({ try Ops.rename($0, p, to: name) }) { folder = q.folderName }
                }
            }
        } message: {
            Text("Renames the folder and the title.")
        }
        .alert("Edit Task", isPresented: Binding(get: { editingTask != nil },
                                                 set: { if !$0 { editingTask = nil } })) {
            editTaskAlertContent(p)
        }
        .alert("Edit Goal", isPresented: Binding(get: { editingGoal != nil },
                                                 set: { if !$0 { editingGoal = nil } })) {
            TextField("Goal", text: $editGoalText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard let g = editingGoal else { return }
                let text = editGoalText
                Task { await model.perform { try Ops.editGoal($0, p, index: g.index, text: text) } }
            }
        }
        .confirmationDialog("Close “\(p.title)”?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Close Project") { Task { await model.perform { try Ops.close($0, p) } } }
        } message: {
            Text("It moves to “2 - Closed” and keeps its area so it can be reopened.")
        }
        .deleteProjectDialog($deleting) { dismiss() }      // pushed from a list: back to it
    }

    // MARK: shared by the project and Today layouts

    private func saveTextEdit(_ e: TextEdit, _ p: Project, _ text: String) async {
        switch e.kind {
        case let .section(name): await model.perform { try Ops.setSection($0, p, name, text) }
        case .note: await model.perform { try Ops.addNote($0, p, text) }
        case let .task(index): await model.perform { try Ops.editTask($0, p, index: index, text: text) }
        case let .goal(index): await model.perform { try Ops.editGoal($0, p, index: index, text: text) }
        case let .photoNote(task, index): await model.perform { try Ops.editPhotoNote($0, p, index: index, note: text, task: task) }
        case let .taskNote(task, nil): await model.perform { try Ops.addTaskNote($0, p, task: task, text: text) }
        case let .taskNote(task, index?):
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {   // emptied = delete
                await model.perform { try Ops.removeTaskNote($0, p, task: task, index: index) }
            } else {
                await model.perform { try Ops.editTaskNote($0, p, task: task, index: index, text: text) }
            }
        }
    }

    private func fileEntrySheet(_ s: FileSheet, _ p: Project) -> some View {
        FileEntrySheet(sheet: s, documentsRoot: model.documentsRoot) { name, target in
            if let task = s.task {
                return await model.perform { try Ops.addTaskFile($0, p, task: task, target: target, name: name) } != nil
            }
            switch s.mode {
            case .add:
                return await model.perform { try Ops.addFile($0, p, target: target, name: name) } != nil
            case let .edit(i):
                return await model.perform { try Ops.editFile($0, p, index: i, name: name, target: target) } != nil
            }
        }
    }

    @ViewBuilder
    private func editTaskAlertContent(_ p: Project) -> some View {
        TextField("Task", text: $editTaskText)
        Button("Cancel", role: .cancel) {}
        Button("Save") {
            guard let t = editingTask else { return }
            let text = editTaskText
            Task { await model.perform { try Ops.editTask($0, p, index: t.index, text: text) } }
        }
    }

    private func archive(_ p: Project, _ t: ProjectTask) {
        Task { await model.perform { try Ops.archiveTask($0, p, index: t.index) } }
    }

    private func restore(_ t: ProjectTask) {
        Task { await model.perform { try Ops.restoreTask($0, index: t.index) } }
    }

    // MARK: Archive

    /// The project's archived tasks, shown on request below its task list.
    @ViewBuilder
    private func archivedSection(_ p: Project) -> some View {
        let gone = model.archivedTasks(from: p.folderName)
        if !gone.isEmpty {
            Section {
                if showArchived {
                    ForEach(gone, id: \.archivedRowID) { t in
                        archivedRow(t, showProject: false)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button { restore(t) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }
                                    .tint(.green)
                            }
                            .contextMenu {
                                Button { restore(t) } label: { Label("Restore to Tasks", systemImage: "arrow.uturn.backward") }
                            }
                    }
                }
            } header: {
                HStack {
                    Text("Archived Tasks")
                    Spacer()
                    Button(showArchived ? "Hide" : "Show \(gone.count)") {
                        withAnimation { showArchived.toggle() }
                    }
                    .font(.caption.weight(.semibold))
                    .textCase(nil)
                    .accessibilityLabel(showArchived ? "Hide archived tasks" : "Show \(gone.count) archived tasks")
                }
            } footer: {
                if showArchived { Text("Swipe right (or long-press) to move a task back to Tasks.") }
            }
        }
    }

    /// One archived task: done mark, text, where it came from and when, notes and attachments.
    private func archivedRow(_ t: ProjectTask, showProject: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: t.done ? "checkmark.square.fill" : "square")
                .foregroundStyle(.secondary)
                .imageScale(.large)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(markdown(t.text))
                    .strikethrough(t.done)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text([showProject ? (t.archivedFrom ?? "Unknown project") : nil,
                      showProject && t.archivedFrom != nil && model.archivedSource(t) == nil ? "no longer exists" : nil,
                      t.archived.map { "archived " + shortDate($0) }]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(t.notes) { n in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("–").accessibilityHidden(true)
                        Text(markdown(n.text)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.callout).foregroundStyle(.secondary).padding(.leading, 8)
                }
                ForEach(t.files) { f in
                    Button { open(f) } label: {
                        Label(f.name, systemImage: f.isURL ? "link" : "paperclip")
                            .font(.callout).foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.borderless)
                }
                if !t.photos.isEmpty, let a = model.archive {     // view only; restore the task to edit them
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(t.photos) { ph in
                                Button { openPhoto(a, ph) } label: { PhotoThumbnail(url: Ops.photoURL(a, ph), size: 56) }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(ph.note.isEmpty ? "Photo" : "Photo: \(ph.note)")
                            }
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(t.done ? "Done" : "Not done"): \(t.text)")
    }

    private var archiveSinceDate: String? {
        archiveSinceDays.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: .now) }
            .map { ISODate.string($0) }
    }

    private static let sinceOptions: [(Int?, String)] = [(nil, "Any Time"), (7, "Last 7 Days"), (30, "Last 30 Days"),
                                                          (90, "Last 3 Months"), (365, "Last Year")]
    private static func sortName(_ s: Ops.ArchiveSort) -> String {
        switch s {
        case .newest: "Newest"
        case .oldest: "Oldest"
        case .name: "A–Z"
        case .project: "By Project"
        }
    }

    /// The Archive: every archived task with its original project, filtered and sorted.
    private func archiveContent(_ p: Project) -> some View {
        let names = Ops.archiveProjects(p)
        let shown = Ops.filterArchived(p.tasks, project: archiveProject, since: archiveSinceDate, sort: archiveSort)
        let filtered = archiveProject != nil || archiveSinceDays != nil
        let groups: [(String?, [ProjectTask])] = archiveSort == .project
            ? Dictionary(grouping: shown) { $0.archivedFrom ?? "" }
                .sorted { $0.key.lowercased() < $1.key.lowercased() }
                .map { (Optional($0.key), $0.value) }         // grouping keeps each group in `shown` order
            : [(nil, shown)]
        return List {
            Section {
                filterBar(names: names)
            }
            if p.tasks.isEmpty {
                Section {
                    Label("Nothing archived yet. Swipe left on a task in any project (or long-press › Archive) to move it here.",
                          systemImage: "archivebox")
                        .font(.callout).foregroundStyle(.secondary)
                }
            } else if shown.isEmpty {
                Section {
                    Text("No archived tasks match these filters.").foregroundStyle(.secondary)
                    Button("Clear Filters") { archiveProject = nil; archiveSinceDays = nil }
                }
            }
            ForEach(groups, id: \.0) { name, tasks in
                Section {
                    ForEach(tasks) { t in
                        let source = model.archivedSource(t)
                        archivedRow(t, showProject: archiveSort != .project)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                if source != nil {
                                    Button { restore(t) } label: { Label("Restore", systemImage: "arrow.uturn.backward") }
                                        .tint(.green)
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { deletingArchived = t } label: { Label("Delete", systemImage: "trash") }
                            }
                            .contextMenu {
                                if let source {
                                    Button { restore(t) } label: {
                                        Label("Restore to \(source.title)", systemImage: "arrow.uturn.backward")
                                    }
                                    NavigationLink(value: source.folderName) {
                                        Label("Go to \(source.title)", systemImage: "folder")
                                    }
                                }
                                if let from = t.archivedFrom, archiveProject == nil {
                                    Button { archiveProject = from } label: {
                                        Label("Only “\(from)”", systemImage: "line.3.horizontal.decrease.circle")
                                    }
                                }
                                Button(role: .destructive) { deletingArchived = t } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                } header: {
                    if let name { Text(name.isEmpty ? "Unknown project" : name) }
                    else if filtered || shown.count != p.tasks.count { Text("\(shown.count) of \(p.tasks.count)") }
                    else { Text("\(shown.count) archived") }
                }
            }
        }
        .readableWidth()
        .navigationTitle("Archive")
        .refreshable { await model.syncWithICloud() }
        .confirmationDialog("Delete “\(deletingArchived?.text ?? "")” for good?",
                            isPresented: Binding(get: { deletingArchived != nil }, set: { if !$0 { deletingArchived = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let t = deletingArchived else { return }
                Task { await model.perform { try Ops.removeTask($0, p, index: t.index) } }
            }
        }
        .quickLookPreview($preview)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.folder]) { result in
            guard case let .success(url) = result else { return }
            Task {
                let ok = await model.setDocumentsFolder(url)
                if let f = pendingOpen { pendingOpen = nil; if ok { open(f) } }
            }
        }
        .alert(DocumentsAccess.title, isPresented: Binding(get: { pendingOpen != nil && !importing },
                                                                set: { if !$0 && !importing { pendingOpen = nil } })) {
            Button(DocumentsAccess.button) { importing = true }
            Button("Cancel", role: .cancel) { pendingOpen = nil }
        } message: {
            Text(DocumentsAccess.openMessage(pendingOpen?.name ?? "This file"))
        }
    }

    /// Project, date and sort pickers for the Archive.
    private func filterBar(names: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) {
            Menu {
                Picker("Project", selection: $archiveProject) {
                    Text("All Projects").tag(String?.none)
                    ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                }
            } label: {
                filterChip(archiveProject ?? "All Projects", "folder", on: archiveProject != nil)
            }
            .accessibilityLabel("Project: \(archiveProject ?? "All Projects")")
            Menu {
                Picker("Archived", selection: $archiveSinceDays) {
                    ForEach(Self.sinceOptions, id: \.1) { Text($0.1).tag($0.0) }
                }
            } label: {
                filterChip(Self.sinceOptions.first { $0.0 == archiveSinceDays }?.1 ?? "Any Time", "calendar",
                           on: archiveSinceDays != nil)
            }
            .accessibilityLabel("Archived: \(Self.sinceOptions.first { $0.0 == archiveSinceDays }?.1 ?? "Any Time")")
            Menu {
                Picker("Sort", selection: $archiveSort) {
                    ForEach(Ops.ArchiveSort.allCases, id: \.self) { Text(Self.sortName($0)).tag($0) }
                }
            } label: {
                filterChip(Self.sortName(archiveSort), "arrow.up.arrow.down", on: false)
            }
            .accessibilityLabel("Sort: \(Self.sortName(archiveSort))")
        } }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    private func filterChip(_ title: String, _ icon: String, on: Bool) -> some View {
        Label(title, systemImage: icon)
            .labelStyle(ChipLabelStyle())
            .font(.footnote.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(on ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12), in: Capsule())
            .foregroundStyle(on ? Color.accentColor : .primary)
    }

    private func copyToToday(_ p: Project, _ t: ProjectTask) {
        Task { await model.perform { try Ops.copyToToday($0, p, index: t.index) } }
    }

    private func copyToWeek(_ p: Project, _ t: ProjectTask) {
        Task { await model.perform { try Ops.copyToWeek($0, p, index: t.index) } }
    }

    private func pin(_ t: ProjectTask, _ on: Bool) {
        Task { await model.perform { try Ops.pinWeekTask($0, index: t.index, pinned: on) } }
    }

    private func sortWeek(_ by: Ops.WeekSort) {
        Task { await model.perform { try Ops.sortWeek($0, by: by) } }
    }

    private func actionsMenu(_ p: Project, closed: Bool) -> some View {
        Menu {
          if p.isArchived {
            Label("Archived: choose another status to edit it", systemImage: "lock.fill")
          } else {
            Button { renameText = p.title; renaming = true } label: { Label("Rename", systemImage: "pencil") }
                .disabled(p.isLegacy)
            if !p.isLegacy {      // also at the bottom of the page (Receipts), easy to miss there
                Menu { addReceiptButtons } label: { Label("Add Receipt", systemImage: "doc.text") }
                    .disabled(model.receiptsRoot == nil)
            }
            if closed {
                ReopenMenu(project: p)
            } else {
                Button(role: .destructive) { confirmClose = true } label: { Label("Close Project", systemImage: "archivebox") }
                    .disabled(p.isLegacy)
            }
            Divider()
            DeleteProjectButton(project: p, deleting: $deleting)
          }
        } label: {
            Label("Actions", systemImage: "ellipsis.circle")
        }
    }

    // MARK: sections

    private func overview(_ p: Project, closed: Bool) -> some View {
        Section {
            LabeledContent("Area", value: model.displayArea(p))
            if closed {
                LabeledContent("Status") { StatusBadge(status: "closed") }
                if let c = p.closedOn { LabeledContent("Closed", value: longDate(c)) }
            } else {
                Picker("Status", selection: Binding(
                    get: { p.status },
                    set: { new in Task { await model.perform { try Ops.setStatus($0, p, new) } } })) {
                    ForEach(projectStatuses.filter { $0 != "closed" }, id: \.self) { Text(statusLabel($0)).tag($0) }
                }
            }
            if let c = p.created { LabeledContent("Created", value: longDate(c)) }
        }
    }

    private func goals(_ p: Project) -> some View {
        let (done, total) = p.goalProgress
        return Section {
            if total > 0 {
                ProgressView(value: Double(done), total: Double(total))
            }
            ForEach(p.goals, id: \.rowID) { g in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if total > 1 && !p.isArchived { DragHandle() }
                    Button {
                        Task { await model.perform { try Ops.setGoal($0, p, index: g.index, done: !g.done) } }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: g.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(g.done ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.text)
                                    .strikethrough(g.done)
                                    .foregroundStyle(g.done ? .secondary : .primary)
                                if let d = g.doneOn { Text(shortDate(d)).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(p.isArchived)
                    .accessibilityAddTraits(g.done ? .isSelected : [])
                }
                .contextMenu { if !p.isArchived {
                    Button {
                        Task { await model.perform { try Ops.setGoal($0, p, index: g.index, done: !g.done) } }
                    } label: {
                        Label(g.done ? "Mark Not Done" : "Mark Done", systemImage: g.done ? "circle" : "checkmark.circle")
                    }
                    Button { startEditing(g) } label: { Label("Edit Goal", systemImage: "pencil") }
                    MoveMenu(index: g.index, count: total) { moveGoal(p, g.index, to: $0) }
                    Button(role: .destructive) {
                        Task { await model.perform { try Ops.removeGoal($0, p, index: g.index) } }
                    } label: { Label("Delete Goal", systemImage: "trash") }
                } }
            }
            .onDelete { idx in
                // delete from the end so earlier indices stay valid
                let indices = idx.map { p.goals[$0].index }.sorted(by: >)
                Task { await model.perform { ws in for i in indices { try Ops.removeGoal(ws, p, index: i) } } }
            }
            .onMove { source, destination in
                // SwiftUI gives the destination as an offset in the list *before* removal
                guard let from = source.first else { return }
                moveGoal(p, from, to: destination > from ? destination - 1 : destination)
            }
            if !p.isArchived {
            TextField("Add a goal", text: $newGoal)
                .focused($goalFieldFocused)
                .submitLabel(.done)
                .onSubmit {
                    let text = newGoal
                    newGoal = ""
                    Task { await model.perform { try Ops.addGoal($0, p, text) } }
                }
            }
        } header: {
            HStack {
                Text("Goals")
                Spacer()
                if total > 0 { Text("\(done)/\(total)") }
            }
        }
    }

    private func tasks(_ p: Project) -> some View {
        let (done, total) = p.taskProgress
        let isToday = model.isToday(p)
        let isWeek = model.isWeek(p)
        let isList = isToday || isWeek                       // Today/Week: copies, not a project's own tasks
        let inToday = isToday ? [] : model.todayIDs
        let inWeek = isWeek ? [] : model.weekIDs
        let pinned = isWeek ? model.weekPinned : []
        return Section {
            if total > 0 && !isWeek {                       // Week: done tasks leave, so no progress
                ProgressView(value: Double(done), total: Double(total)).tint(.blue)
            }
            ForEach(p.tasks, id: \.rowID) { t in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if total > 1 && !p.isArchived { DragHandle() }
                    Button {
                        Task { await model.perform { try Ops.setTask($0, p, index: t.index, done: !t.done) } }
                    } label: {
                        Image(systemName: t.done ? "checkmark.square.fill" : "square")
                            .foregroundStyle(t.done ? Color.accentColor : .secondary)
                            .imageScale(.large)
                    }
                    .buttonStyle(.plain)
                    .disabled(p.isArchived)
                    .accessibilityLabel(t.done ? "Mark “\(t.text)” not done" : "Mark “\(t.text)” done")
                    VStack(alignment: .leading, spacing: 4) {
                        (t.linkID.map(pinned.contains) ?? false
                            ? Text(Image(systemName: "pin.fill")).foregroundStyle(.orange).font(.caption) + Text(" ") + Text(markdown(t.text))
                            : Text(markdown(t.text)))
                            .strikethrough(t.done)
                            .foregroundStyle(t.done ? .secondary : .primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { if !p.isArchived { startEditing(t) } }
                            .accessibilityHint("Double-tap to edit")
                        if isList, let src = model.taskSource(t.linkID) {
                            Text("from \(src)").font(.caption).foregroundStyle(.secondary)
                        }
                        if !isToday, let id = t.linkID, inToday.contains(id) {
                            Label("In Today", systemImage: "sun.max.fill")
                                .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                                .accessibilityLabel("In Today. Ticking it here or in Today ticks both.")
                        }
                        if !isList, let id = t.linkID, inWeek.contains(id) {
                            Label("In Week", systemImage: "calendar")
                                .font(.caption.weight(.semibold)).foregroundStyle(.purple)
                                .accessibilityLabel("On this week’s list. Ticking it here or there ticks both.")
                        }
                        if !isList, let day = t.scheduled {
                            ScheduledLabel(day: day, added: t.scheduledAdded)
                                .onTapGesture { if !t.done && !p.isArchived { schedulingTask = t } }
                        }
                        if let when = t.reminder {
                            Label("Reminder \(Reminders.label(when))", systemImage: "bell.fill")
                                .font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                                .accessibilityLabel("Apple Reminder scheduled for \(Reminders.label(when))")
                        }
                        ForEach(t.notes) { n in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("–").accessibilityHidden(true)
                                Text(markdown(n.text))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.leading, 8)
                            .contentShape(Rectangle())
                            .onTapGesture { if !p.isArchived { edit = TextEdit(kind: .taskNote(task: t.index, index: n.index), initial: n.text) } }
                            .contextMenu { if !p.isArchived {
                                Button { edit = TextEdit(kind: .taskNote(task: t.index, index: n.index), initial: n.text) } label: {
                                    Label("Edit Note", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    Task { await model.perform { try Ops.removeTaskNote($0, p, task: t.index, index: n.index) } }
                                } label: { Label("Delete Note", systemImage: "trash") }
                            } }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("Note: \(n.text)")
                            .accessibilityHint("Double-tap to edit")
                        }
                        if !t.photos.isEmpty {
                            taskPhotos(p, t)
                        }
                        ForEach(t.files) { f in
                            Button { open(f) } label: {
                                Label(f.name, systemImage: f.isURL ? "link" : "paperclip")
                                    .font(.callout)
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityHint(f.isURL ? "Opens the link" : "Opens the file")
                        }
                    }
                }
                .id("task-\(t.index)")                               // scroll target (Open Tasks › Open)
                .listRowBackground(highlighted == t.index ? Color.accentColor.opacity(0.18) : nil)
                .swipeActions(edge: .leading, allowsFullSwipe: true) { if !p.isArchived {
                    if isWeek {
                        let on = t.linkID.map(pinned.contains) ?? false
                        Button { pin(t, !on) } label: { Label(on ? "Unpin" : "Pin", systemImage: on ? "pin.slash" : "pin") }
                            .tint(.orange)
                    }
                    if !isToday && !(t.linkID.map(inToday.contains) ?? false) {
                        Button { copyToToday(p, t) } label: { Label("Today", systemImage: "sun.max") }
                            .tint(.orange)
                    }
                    if !isWeek && !t.done && !(t.linkID.map(inWeek.contains) ?? false) {
                        Button { copyToWeek(p, t) } label: { Label("Week", systemImage: "calendar") }
                            .tint(.purple)
                    }
                    if !isList {
                        Button { movingTask = t } label: { Label("Move", systemImage: "arrow.right.doc.on.clipboard") }
                            .tint(.teal)
                    }
                    if !isList && !t.done {
                        Button { schedulingTask = t } label: { Label("Schedule", systemImage: "calendar.badge.clock") }
                            .tint(.blue)
                    }
                    Button { remindingTask = t } label: { Label("Remind", systemImage: "bell") }
                        .tint(.purple)
                } }
                .swipeActions(edge: .trailing) { if !p.isArchived {
                    Button(role: .destructive) {
                        Task { await model.perform { try Ops.removeTask($0, p, index: t.index) } }
                    } label: { Label(isList ? "Remove" : "Delete", systemImage: "trash") }
                    if !isList {
                        Button { archive(p, t) } label: { Label("Archive", systemImage: "archivebox") }
                            .tint(.indigo)
                    }
                    Button { startEditing(t) } label: { Label("Edit", systemImage: "pencil") }
                        .tint(.accentColor)
                } }
                .contextMenu { if !p.isArchived {
                    Button { startEditing(t) } label: { Label("Edit", systemImage: "pencil") }
                    if isWeek {
                        if t.linkID.map(pinned.contains) ?? false {
                            Button { pin(t, false) } label: { Label("Unpin", systemImage: "pin.slash") }
                        } else {
                            Button { pin(t, true) } label: { Label("Pin to Top", systemImage: "pin") }
                        }
                    }
                    if !isToday {
                        if t.linkID.map(inToday.contains) ?? false {
                            Label("In Today", systemImage: "sun.max.fill")
                        } else {
                            Button { copyToToday(p, t) } label: { Label("Copy to Today", systemImage: "sun.max") }
                        }
                    }
                    if !isWeek && !t.done {
                        if t.linkID.map(inWeek.contains) ?? false {
                            Label("In Week", systemImage: "calendar")
                        } else {
                            Button { copyToWeek(p, t) } label: { Label("Copy to Week", systemImage: "calendar") }
                        }
                    }
                    if !isList && (!t.done || t.scheduled != nil) {
                        Section("Schedule") {
                            if !t.done {
                                Button { schedulingTask = t } label: {
                                    Label(t.scheduled == nil ? "Schedule…" : "Change Date…", systemImage: "calendar.badge.clock")
                                }
                            }
                            if t.scheduled != nil {
                                Button {
                                    Task { await model.perform { try Ops.setTaskSchedule($0, p, index: t.index, day: nil) } }
                                } label: { Label("Remove Date", systemImage: "calendar.badge.minus") }
                            }
                        }
                    }
                    Section("Reminder") {
                        Button { remindingTask = t } label: { Label("Add Reminder…", systemImage: "bell.badge") }
                        if t.reminder != nil {
                            Button {
                                Task { await model.perform { try Ops.setTaskReminder($0, p, index: t.index, when: nil) } }
                            } label: { Label("Forget Reminder", systemImage: "bell.slash") }
                        }
                    }
                    Section("Notes") {
                        Button { edit = TextEdit(kind: .taskNote(task: t.index, index: nil), initial: "") } label: {
                            Label("Add Note…", systemImage: "note.text.badge.plus")
                        }
                        if !t.notes.isEmpty {
                            Menu {
                                ForEach(t.notes) { n in
                                    Button(role: .destructive) {
                                        Task { await model.perform { try Ops.removeTaskNote($0, p, task: t.index, index: n.index) } }
                                    } label: { Text(n.text) }
                                }
                            } label: { Label("Delete Note", systemImage: "minus.circle") }
                        }
                    }
                    if !isList || !t.photos.isEmpty {
                        Section("Photos") {
                            if !isList {
                                if Camera.isAvailable {
                                    Button { photoRequest = PhotoRequest(task: t.index, source: .camera) } label: {
                                        Label("Take Photo…", systemImage: "camera")
                                    }
                                }
                                Button { photoRequest = PhotoRequest(task: t.index, source: .library) } label: {
                                    Label("Choose Photo…", systemImage: "photo.on.rectangle")
                                }
                            }
                            if !t.photos.isEmpty {      // also on each thumbnail's own long-press menu
                                Menu {
                                    ForEach(t.photos) { ph in
                                        Button(role: .destructive) {
                                            Task { await model.perform { try Ops.removePhoto($0, p, index: ph.index, task: t.index) } }
                                        } label: {
                                            Label(ph.note.isEmpty ? "Photo \(ph.index + 1)" : "Photo \(ph.index + 1): \(ph.note)",
                                                  systemImage: "photo")
                                        }
                                    }
                                } label: { Label("Delete Photo", systemImage: "trash") }
                            }
                        }
                    }
                    Section("Attachments") {
                        Button { fileSheet = FileSheet(mode: .add, isLink: false, task: t.index) } label: {
                            Label("Attach File…", systemImage: "paperclip")
                        }
                        Button { importTask = t.index; importingFiles = true } label: {
                            Label("Import File…", systemImage: "square.and.arrow.down")
                        }
                        Button { fileSheet = FileSheet(mode: .add, isLink: true, task: t.index) } label: {
                            Label("Attach Link…", systemImage: "link.badge.plus")
                        }
                        if !t.files.isEmpty {
                            Menu {
                                ForEach(t.files) { f in
                                    Button(role: .destructive) {
                                        Task { await model.perform { try Ops.removeTaskFile($0, p, task: t.index, index: f.index) } }
                                    } label: { Label(f.name, systemImage: f.isURL ? "link" : "doc") }
                                }
                            } label: { Label("Remove Attachment", systemImage: "minus.circle") }
                        }
                    }
                    MoveMenu(index: t.index, count: total) { move(p, t.index, to: $0) }
                    if !isList {
                        Button { movingTask = t } label: { Label("Move to Project…", systemImage: "arrow.right.doc.on.clipboard") }
                        Button { archive(p, t) } label: { Label("Archive", systemImage: "archivebox") }
                    }
                    Button(role: .destructive) {
                        Task { await model.perform { try Ops.removeTask($0, p, index: t.index) } }
                    } label: { Label("Delete", systemImage: "trash") }
                } }
            }
            .onMove { source, destination in
                // SwiftUI gives the destination as an offset in the list *before* removal
                guard let from = source.first else { return }
                move(p, from, to: destination > from ? destination - 1 : destination)
            }
            if !p.isArchived {
            TextField("Add a task", text: $newTask)
                .submitLabel(.done)
                .onSubmit {
                    let text = newTask
                    newTask = ""
                    guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    Task { await model.perform { try Ops.addTask($0, p, text) } }
                }
            }
        } header: {
            HStack {
                Text(isWeek ? "This Week" : "Tasks")
                Spacer()
                if total > 0 && !isWeek { Text("\(done)/\(total)") }
            }
        }
    }

    private func move(_ p: Project, _ from: Int, to: Int) {
        guard from != to else { return }
        if model.isWeek(p) {                                  // pinned tasks stay on top
            Task { await model.perform { try Ops.moveWeekTask($0, from: from, to: to) } }
        } else {
            Task { await model.perform { try Ops.moveTask($0, p, from: from, to: to) } }
        }
    }

    private func moveGoal(_ p: Project, _ from: Int, to: Int) {
        guard from != to else { return }
        Task { await model.perform { try Ops.moveGoal($0, p, from: from, to: to) } }
    }

    private func startEditing(_ t: ProjectTask) {
        if sizeClass == .regular {
            // iPad: a full-width sheet (alerts are a fixed ~270 pt wide, too narrow for long tasks)
            edit = TextEdit(kind: .task(t.index), initial: t.text)
        } else {
            editTaskText = t.text
            editingTask = t
        }
    }

    private func startEditing(_ g: Goal) {
        if sizeClass == .regular {
            edit = TextEdit(kind: .goal(g.index), initial: g.text)   // iPad/Mac: a full-width sheet, as for tasks
        } else {
            editGoalText = g.text
            editingGoal = g
        }
    }

    private func notes(_ p: Project) -> some View {
        Section("Notes") {
            if !p.isArchived {
                Button { edit = TextEdit(kind: .note, initial: "") } label: {
                    Label("Add Note", systemImage: "square.and.pencil")
                }
            }
            ForEach(p.notes.reversed().filter { !$0.text.isEmpty }) { n in
                VStack(alignment: .leading, spacing: 4) {
                    Text(longDate(n.date)).font(.subheadline.weight(.semibold))
                    Text(markdown(n.text)).textSelection(.enabled)
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func projectFiles(_ p: Project) -> some View {
        Section {
            ForEach(p.files, id: \.rowID) { f in
                Button { open(f) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: f.isURL ? "link" : "doc")
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.name).foregroundStyle(Color.accentColor)
                            if showPaths {
                                Text(displayPath(f)).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    .lineLimit(4).textSelection(.enabled)
                            }
                        }
                    }
                }
                .accessibilityHint(f.isURL ? "Opens the link" : "Opens the file")
                .swipeActions(edge: .trailing) { if !p.isArchived {
                    Button(role: .destructive) {
                        Task { await model.perform { try Ops.removeFile($0, p, index: f.index) } }
                    } label: { Label("Remove", systemImage: "trash") }
                    Button { editFile(f) } label: { Label("Edit", systemImage: "pencil") }.tint(.accentColor)
                } }
                .contextMenu {
                    Button { open(f) } label: { Label("Open", systemImage: f.isURL ? "safari" : "doc.text.magnifyingglass") }
                    if !p.isArchived { Button { editFile(f) } label: { Label("Edit", systemImage: "pencil") } }
                    Button { copyToClipboard(f.target) } label: {
                        Label(f.isURL ? "Copy URL" : "Copy Path", systemImage: "doc.on.doc")
                    }
                    if !p.isArchived {
                        Button(role: .destructive) {
                            Task { await model.perform { try Ops.removeFile($0, p, index: f.index) } }
                        } label: { Label("Remove Link", systemImage: "trash") }
                    }
                }
            }
            let other = p.filesOtherText
            if !other.isEmpty {
                Text(markdown(other)).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if !p.isArchived { Menu {
                Button { fileSheet = FileSheet(mode: .add, isLink: false) } label: { Label("Add File…", systemImage: "doc.badge.plus") }
                Button { importTask = nil; importingFiles = true } label: { Label("Import File…", systemImage: "square.and.arrow.down") }
                Button { fileSheet = FileSheet(mode: .add, isLink: true) } label: { Label("Add Link…", systemImage: "link.badge.plus") }
                Divider()
                Button { edit = TextEdit(kind: .section("Project Files"), initial: p.section("Project Files") ?? "") } label: {
                    Label("Edit as Text", systemImage: "text.alignleft")
                }
            } label: {
                Label("Add File or Link", systemImage: "plus.circle")
            } }
        } header: {
            HStack {
                Text("Project Files")
                Spacer()
                if !p.files.isEmpty {
                    Button(showPaths ? "Hide Paths" : "Show Paths") { showPaths.toggle() }
                        .font(.caption.weight(.semibold))
                        .textCase(nil)
                }
            }
        }
    }

    private func editFile(_ f: ProjectFile) {
        fileSheet = FileSheet(mode: .edit(f.index), isLink: f.isURL, name: f.name, target: f.target)
    }

    private func open(_ f: ProjectFile) {
        if f.isURL {
            if let u = URL(string: f.target) { openURL(u) } else { model.errorMessage = "Not a valid URL: \(f.target)" }
            return
        }
        guard let url = model.fileURL(for: f, in: model.project(folder)?.url) else {
            if model.documentsRoot == nil && !ReadmeBody.isLocalTarget(f.target) {
                pendingOpen = f              // ask for the Documents folder, then open
            } else {
                model.errorMessage = "Can't open \(f.target)"
            }
            return
        }
        #if os(macOS)
        // On the Mac, files open in their usual app (Preview, Pages…) rather than Quick Look.
        if !NSWorkspace.shared.open(url) {
            model.errorMessage = "Couldn't open “\(f.name)”. Check that \(displayPath(f)) exists."
        }
        return
        #endif
        Task {
            if let ready = await model.prepareForViewing(url) {
                preview = ready
            } else {
                model.errorMessage = "Couldn't open “\(f.name)”. Check that \(displayPath(f)) exists, or try again once iCloud has downloaded it."
            }
        }
    }

    /// Full location as the user sees it in the Files app.
    private func displayPath(_ f: ProjectFile) -> String {
        if ReadmeBody.isLocalTarget(f.target) {          // an imported copy, inside the project's folder
            return ([folder] + f.target.dropFirst(2).split(separator: "/").map(String.init)).joined(separator: " › ")
        }
        #if os(macOS)
        return f.isURL ? f.target : "~/" + f.target
        #else
        return f.isURL ? f.target : "iCloud Drive › " + f.target.split(separator: "/").joined(separator: " › ")
        #endif
    }

    private func textSection(_ p: Project, _ name: String) -> some View {
        let text = p.section(name) ?? ""
        return Section {
            if text.isEmpty {
                Text("Nothing yet").foregroundStyle(.secondary).italic()
            } else {
                Text(markdown(text)).textSelection(.enabled)
            }
        } header: {
            HStack {
                Text(name)
                Spacer()
                if !p.isArchived {
                    Button("Edit") { edit = TextEdit(kind: .section(name), initial: text) }
                        .font(.caption.weight(.semibold))
                        .textCase(nil)
                }
            }
        }
    }

    private func links(_ p: Project) -> some View {
        Section("Links") {
            ForEach(p.links, id: \.rowID) { l in
                if let url = URL(string: l.url), ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                    Link(destination: url) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.title)
                            Text(url.host() ?? l.url).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text(l.title)
                }
            }
            .onDelete { idx in
                let indices = idx.map { p.links[$0].index }.sorted(by: >)
                Task { await model.perform { ws in for i in indices { try Ops.removeLink(ws, p, index: i) } } }
            }
            if !p.isArchived { Button { showAddLink = true } label: { Label("Add Link", systemImage: "link.badge.plus") } }
        }
    }

    // MARK: photos

    private func openPhoto(_ p: Project, _ ph: ProjectPhoto) {
        Task { preview = await model.prepareForViewing(Ops.photoURL(p, ph)) }
    }

    @ViewBuilder
    private func photoMenu(_ p: Project, _ ph: ProjectPhoto, task: Int?) -> some View {
      if !p.isArchived {
        Button { edit = TextEdit(kind: .photoNote(task: task, index: ph.index), initial: ph.note) } label: {
            Label(ph.note.isEmpty ? "Add Note" : "Edit Note", systemImage: "pencil")
        }
        Button(role: .destructive) {
            Task { await model.perform { try Ops.removePhoto($0, p, index: ph.index, task: task) } }
        } label: { Label("Delete Photo", systemImage: "trash") }
      }
    }

    /// A task's photos: a row of small thumbnails under it (tap to view, long-press to edit the note or delete).
    private func taskPhotos(_ p: Project, _ t: ProjectTask) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(t.photos) { ph in
                    Button { openPhoto(p, ph) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            PhotoThumbnail(url: Ops.photoURL(p, ph), size: 64)
                            if !ph.note.isEmpty {
                                Text(ph.note).font(.caption2).foregroundStyle(.secondary).lineLimit(1).frame(width: 64, alignment: .leading)
                            }
                        }
                    }
                    .buttonStyle(.borderless)
                    .contextMenu { photoMenu(p, ph, task: t.index) }
                    .accessibilityLabel(ph.note.isEmpty ? "Photo" : "Photo: \(ph.note)")
                }
            }
            .padding(.leading, 8)
        }
    }

    /// The project's own photos (## Photos): a grid of thumbnails with notes.
    private func photos(_ p: Project) -> some View {
        Section {
            if !p.photos.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                    ForEach(p.photos) { ph in
                        Button { openPhoto(p, ph) } label: { PhotoTile(url: Ops.photoURL(p, ph), note: ph.note) }
                            .buttonStyle(.borderless)
                            .contextMenu { photoMenu(p, ph, task: nil) }
                    }
                }
                .padding(.vertical, 4)
            }
            if Camera.isAvailable && !p.isArchived {
                Button { photoRequest = PhotoRequest(task: nil, source: .camera) } label: {
                    Label("Take Photo", systemImage: "camera")
                }
            }
            if !p.isArchived {
                Button { photoRequest = PhotoRequest(task: nil, source: .library) } label: {
                    Label("Choose from Photos", systemImage: "photo.on.rectangle")
                }
            }
        } header: {
            HStack {
                Text("Photos")
                Spacer()
                if !p.photos.isEmpty { Text("\(p.photos.count)") }
            }
        } footer: {
            if !p.photos.isEmpty { Text(p.isArchived ? "Tap a photo to view it." : "Tap a photo to view it; touch and hold to edit its note or delete it.") }
        }
    }

    /// Scan / Choose from Photos / Choose File: in the Receipts section and in the Actions menu.
    @ViewBuilder private var addReceiptButtons: some View {
        if DocumentScanner.isAvailable {
            Button { scanning = true } label: { Label("Scan Document", systemImage: "doc.viewfinder") }
        }
        Button { receiptPhoto = PhotoRequest(task: nil, source: .library) } label: {
            Label("Choose from Photos", systemImage: "photo.on.rectangle")
        }
        Button { importingDocumentsFolder = false; importing = true } label: { Label("Choose File", systemImage: "folder") }
    }

    private func receipts(_ p: Project) -> some View {
        Section {
            ForEach(p.receipts, id: \.rowID) { r in
                Button {
                    guard let url = model.receiptURL(for: r) else {
                        model.errorMessage = r.path.hasPrefix("Documents/")
                            ? "Allow access to your Documents folder in Settings to view \(r.fileName)."
                            : "Choose the Receipts folder in Settings to view receipts."
                        return
                    }
                    Task { preview = await model.prepareForViewing(url) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.fileName).foregroundStyle(.primary)
                        Text([r.date.map(shortDate), r.vendor, r.amount.map(money)]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { idx in
                let indices = idx.map { p.receipts[$0].index }.sorted(by: >)
                Task { await model.perform { ws in for i in indices { try Ops.removeReceipt(ws, p, index: i) } } }
            }
            if !p.isArchived {
                Menu { addReceiptButtons } label: {
                    Label("Add Receipt", systemImage: "plus.circle")
                }
                .disabled(model.receiptsRoot == nil)
            }
            if model.receiptsRoot == nil && !p.isArchived {
                Text("Choose the Receipts folder in Settings to add receipts.").font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            HStack {
                Text("Receipts")
                Spacer()
                if !p.receipts.isEmpty { Text(money(p.totalCost)) }
            }
        } footer: {
            if !p.receipts.isEmpty && !p.isArchived { Text("Swipe to detach. The files themselves are not touched.") }
        }
    }
}

/// Small icon + title, tighter than the default label spacing (Archive filter chips).
struct ChipLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

// The project page is one List holding goals, tasks, files, links and receipts, and each of those
// is identified by its position (0, 1, 2…). The Mac's List reuses rows by id across sections, so
// goal 0 and task 0 got mixed up (tasks showed the goals' text). Rows get ids unique per kind.
private extension Goal { var rowID: String { "goal-\(index)" } }
private extension ProjectTask {
    var rowID: String { "task-\(index)" }
    var archivedRowID: String { "archived-\(index)" }
}
private extension ProjectFile { var rowID: String { "file-\(index)" } }
private extension ProjectLink { var rowID: String { "link-\(index)" } }
private extension Receipt { var rowID: String { "receipt-\(index)" } }
