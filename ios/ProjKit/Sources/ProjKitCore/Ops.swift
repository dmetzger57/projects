import Foundation

/// Mutating operations — a port of projkit/ops.py. Each call re-reads the README,
/// applies one change and writes it back, so concurrent edits from the Mac are not lost
/// (beyond the single key being changed).
public enum Ops {
    static let badName = try! NSRegularExpression(pattern: #"[/:\x00]"#)

    static func checkName(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = NSRange(name.startIndex..., in: name)
        if name.isEmpty || name.hasPrefix(".") || badName.firstMatch(in: name, range: r) != nil {
            throw OpError("invalid name: \(raw)")
        }
        return name
    }

    static func fresh(_ ws: Workspace, _ p: Project) throws -> Project {
        let q = ws.load(p.url)
        guard q.document != nil else { throw OpError(q.parseError ?? "'\(p.folderName)' has no README.md") }
        return q
    }

    /// Archived projects are read-only until they get another status: every op that changes a project checks
    /// first (`Workspace.save` refuses too). Mirrors projkit `check_editable`.
    public static func checkEditable(_ ws: Workspace, _ p: Project) throws {
        let q = ws.load(p.url)
        if q.isArchived { throw OpError(archivedMessage(q)) }
    }

    /// A Today or Week copy can't be ticked while its original is in an archived project.
    static func checkLinkEditable(_ ws: Workspace, id: String) throws {
        if let q = ws.projects().first(where: { $0.isArchived && $0.tasks.contains { $0.linkID == id } }) {
            throw OpError(archivedMessage(q))
        }
    }

    static func editList(_ ws: Workspace, _ p: Project, _ key: String,
                         _ change: (inout [YAMLValue]) throws -> Void) throws {
        var q = try fresh(ws, p)
        guard q.document!.frontMatter.isEditable(key) else {
            throw OpError("'\(key)' uses YAML this app can't edit safely — edit it on the Mac")
        }
        var list = q.document!.frontMatter[key]?.list ?? []
        try change(&list)
        q.document!.frontMatter.set(key, .list(list))
        try ws.save(q)
    }

    static func setKeys(_ ws: Workspace, _ p: Project, _ values: [(String, YAMLValue)]) throws -> Project {
        var q = try fresh(ws, p)
        for (k, v) in values { q.document!.frontMatter.set(k, v) }
        try ws.save(q)
        return q
    }

    static func editBody(_ ws: Workspace, _ p: Project, _ change: (String) throws -> String) throws {
        var q = try fresh(ws, p)
        q.document!.body = try change(q.document!.body)
        try ws.save(q)
    }

    // MARK: workspace setup / areas

    /// README for `1 - Template` in a freshly set-up workspace (same shape the Mac tool migrates to).
    static let templateReadme = """
    ---
    format: 1
    title: Project
    area: Area
    status: active
    created:
    closed:
    tags: []
    goals: []
    links: []
    receipts: []
    ---

    ## Description

    ## Project Files

    ## Notes

    """

    /// Creates an area folder (names starting "<digits> - " are reserved for system folders).
    @discardableResult
    public static func newArea(_ ws: Workspace, _ rawName: String) throws -> URL {
        let name = try checkName(rawName)
        guard !Workspace.isReserved(name) else { throw OpError("area names can't start with a number and \" - \"") }
        if ws.areas().contains(where: { $0.lowercased() == name.lowercased() }) {
            throw OpError("area '\(name)' already exists")
        }
        let dir = ws.root.appendingPathComponent(name)
        try ws.fs.createDirectory(dir)
        return dir
    }

    /// Makes an empty (or partial) folder into a projects workspace. Idempotent: existing
    /// items are left alone. With `receiptsInside`, creates `3 - Receipts` for receipts.
    public static func setUpWorkspace(_ ws: Workspace, areas: [String], receiptsInside: Bool) throws {
        let tpl = ws.templateDir
        for d in [tpl, tpl.appendingPathComponent("Documents"), tpl.appendingPathComponent("Receipts"), ws.closedDir]
        where !ws.fs.exists(d) {
            try ws.fs.createDirectory(d)
        }
        let readme = tpl.appendingPathComponent(readmeName)
        if !ws.fs.exists(readme) { try ws.fs.writeText(templateReadme, to: readme) }
        if !ws.fs.exists(ws.backlogURL) { try ws.fs.writeText("# Idea Backlog\n\n", to: ws.backlogURL) }
        if receiptsInside, !ws.fs.exists(ws.internalReceiptsDir) { try ws.fs.createDirectory(ws.internalReceiptsDir) }
        var seen = Set(ws.areas().map { $0.lowercased() })
        for a in areas.map({ $0.trimmingCharacters(in: .whitespaces) }) where !a.isEmpty && seen.insert(a.lowercased()).inserted {
            try newArea(ws, a)
        }
    }

    // MARK: lifecycle

    @discardableResult
    public static func newProject(_ ws: Workspace, title rawTitle: String, area rawArea: String,
                                  status: String = "active") throws -> Project {
        let title = try checkName(rawTitle), area = try checkName(rawArea)
        guard projectStatuses.contains(status), status != "closed" else { throw OpError("invalid status for a new project: \(status)") }
        let areaDir = ws.root.appendingPathComponent(area)
        guard ws.fs.isDirectory(areaDir) else { throw OpError("area '\(area)' does not exist") }
        if let clash = ws.projectDirs().first(where: { $0.lastPathComponent.lowercased() == title.lowercased() }) {
            throw OpError("a project named '\(title)' already exists in '\(clash.deletingLastPathComponent().lastPathComponent)'")
        }
        let dir = areaDir.appendingPathComponent(title)
        guard !ws.fs.exists(dir) else { throw OpError("'\(title)' already exists") }

        try ws.fs.createDirectory(dir)
        do {
            let tpl = ws.template()
            if let tpl {
                for c in try ws.fs.children(of: tpl.url) where c.lastPathComponent != readmeName && c.pathExtension != "pages" {
                    try ws.fs.copy(c, to: dir.appendingPathComponent(c.lastPathComponent))
                }
            }
            for req in ["Documents", "Receipts"] where !ws.fs.exists(dir.appendingPathComponent(req)) {
                try ws.fs.createDirectory(dir.appendingPathComponent(req))
            }
            var fm = FrontMatter()
            fm.set("format", .scalar(String(formatVersion), quoted: false))
            fm.set("title", .string(title))
            fm.set("area", .string(area))
            fm.set("status", .string(status))
            fm.set("created", .date(ISODate.string()))
            fm.set("closed", .null)
            for k in ["tags", "goals", "links", "receipts"] { fm.set(k, .list([])) }
            var body = ReadmeBody.templateBody(tpl?.document?.body)
            body = ReadmeBody.addNote(body, text: "Project created", date: ISODate.string())
            let p = Project(url: dir, document: ProjectDocument(frontMatter: fm, body: body))
            try ws.save(p)
            return p
        } catch {
            try? ws.fs.removeItem(dir)
            throw error
        }
    }

    @discardableResult
    public static func rename(_ ws: Workspace, _ p: Project, to rawTitle: String) throws -> Project {
        try checkEditable(ws, p)
        let title = try checkName(rawTitle)
        let dst = p.url.deletingLastPathComponent().appendingPathComponent(title)
        let caseOnly = dst.lastPathComponent.lowercased() == p.folderName.lowercased()
        if !caseOnly, ws.projectDirs().contains(where: { $0.lastPathComponent.lowercased() == title.lowercased() }) {
            throw OpError("a project named '\(title)' already exists")
        }
        _ = try setKeys(ws, p, [("title", .string(title))])
        if caseOnly {
            let tmp = p.url.deletingLastPathComponent().appendingPathComponent(".\(p.folderName).renaming")
            try ws.fs.move(p.url, to: tmp)
            try ws.fs.move(tmp, to: dst)
        } else {
            try ws.fs.move(p.url, to: dst)
        }
        try retargetArchived(ws, from: p.folderName, to: title)
        try retargetOverview(ws, from: p.folderName, to: title)
        return ws.load(dst)
    }

    public static func setStatus(_ ws: Workspace, _ p: Project, _ status: String) throws {
        guard projectStatuses.contains(status), status != "closed" else {
            throw OpError(status == "closed" ? "use Close to close a project" : "bad status \(status)")
        }
        guard try fresh(ws, p).status != status else { return }
        _ = try setKeys(ws, p, [("status", .string(status))])
        if status == archivedStatus { try pruneWeek(ws) }   // its tasks leave the Week list, as on close
    }

    @discardableResult
    public static func close(_ ws: Workspace, _ p: Project) throws -> Project {
        try checkEditable(ws, p)
        guard !ws.isInClosed(p) else { throw OpError("project is already closed") }
        let dst = ws.closedDir.appendingPathComponent(p.folderName)
        guard !ws.fs.exists(dst) else { throw OpError("'\(p.folderName)' already exists in Closed") }
        if !ws.fs.isDirectory(ws.closedDir) { try ws.fs.createDirectory(ws.closedDir) }
        var q = try fresh(ws, p)
        let area = q.area ?? ws.locationArea(q) ?? ""
        q.document!.frontMatter.set("area", .string(area))
        q.document!.frontMatter.set("status", .string("closed"))
        q.document!.frontMatter.set("closed", .date(ISODate.string()))
        q.document!.body = ReadmeBody.addNote(q.document!.body, text: "Project closed", date: ISODate.string())
        try ws.save(q)
        try ws.fs.move(p.url, to: dst)
        try pruneWeek(ws)                    // its tasks leave the Week list
        return ws.load(dst)
    }

    @discardableResult
    public static func reopen(_ ws: Workspace, _ p: Project, area: String? = nil) throws -> Project {
        guard ws.isInClosed(p) else { throw OpError("project is not closed") }
        let a = try checkName(area ?? p.area ?? "")
        let areaDir = ws.root.appendingPathComponent(a)
        guard ws.fs.isDirectory(areaDir) else { throw OpError("area '\(a)' does not exist") }
        let dst = areaDir.appendingPathComponent(p.folderName)
        guard !ws.fs.exists(dst) else { throw OpError("'\(p.folderName)' already exists in \(a)") }
        var q = try fresh(ws, p)
        q.document!.frontMatter.set("area", .string(a))
        q.document!.frontMatter.set("status", .string("active"))
        q.document!.frontMatter.set("closed", .null)
        q.document!.body = ReadmeBody.addNote(q.document!.body, text: "Project reopened", date: ISODate.string())
        try ws.save(q)
        try ws.fs.move(p.url, to: dst)
        return ws.load(dst)
    }

    /// Moves a project's folder to the Trash (open or closed), takes its tasks' copies off Today and Week and
    /// drops it from the overview's manual order. Archived tasks keep their history.
    /// Mirrors projkit/ops.py delete_project; `trash` stands in for the Trash in tests.
    public static func deleteProject(_ ws: Workspace, _ p: Project, trash: ((URL) throws -> Void)? = nil) throws {
        let dir = p.url.standardizedFileURL
        guard ws.projectDirs().contains(where: { $0.standardizedFileURL == dir }) else {
            throw OpError("only projects can be deleted")     // not Today, Week, the Archive, the Template, an area…
        }
        try checkEditable(ws, p)
        let ids = Set(p.tasks.compactMap(\.linkID))
        try (trash ?? ws.fs.trashItem)(p.url)
        try dropFromToday(ws, ids: ids)
        try dropFromWeek(ws, ids: ids)
        try forgetInOverview(ws, p.folderName)
    }

    // MARK: notes / sections

    public static func addNote(_ ws: Workspace, _ p: Project, _ text: String, date: String = ISODate.string()) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try editBody(ws, p) { ReadmeBody.addNote($0, text: text, date: date) }
    }

    public static func setSection(_ ws: Workspace, _ p: Project, _ heading: String, _ text: String) throws {
        try editBody(ws, p) { try ReadmeBody.setSection($0, heading: heading, text: text) }
    }

    // MARK: tasks (## Tasks checklist in the body)

    /// Adds an open task above the done ones. One added to Today gets a link id and goes on the Week
    /// list too; one added to Week gets an id (so it can be pinned). Mirrors projkit `add_task(…, ws)`.
    public static func addTask(_ ws: Workspace, _ p: Project, _ text: String) throws {
        let id = ws.isToday(p) || ws.isWeek(p) ? newTaskID() : nil
        try editBody(ws, p) { body in try settleLast(try ReadmeBody.addTask(body, text: text, linkID: id)) }
        if let id, ws.isToday(p), let t = try fresh(ws, p).tasks.first(where: { $0.linkID == id }) {
            try addToWeek(ws, text: t.text, id: id)
        }
    }

    /// Ticks or unticks a task, and every linked copy (Today <-> its project). A ticked task moves
    /// to the bottom of the list, an unticked one back above the done ones.
    public static func setTask(_ ws: Workspace, _ p: Project, index: Int, done: Bool) throws {
        try checkEditable(ws, p)
        let t = try fresh(ws, p).tasks
        let id = t.indices.contains(index) ? t[index].linkID : nil
        if let id { try checkLinkEditable(ws, id: id) }
        try editBody(ws, p) { try ReadmeBody.settleTask(try ReadmeBody.setTask($0, index: index, done: done), index: index).body }
        if done { try completeIfAllDone(ws, p) }
        if let id { try syncTaskDone(ws, id: id, done: done, skip: p.url) }
        if done { try pruneWeek(ws) }        // done tasks leave the Week list
    }

    /// Once every task is ticked, the project becomes "completed-on-hold". Today, the Archive and
    /// closed projects are left alone. Returns whether it changed. Mirrors projkit `_complete_if_all_done`.
    @discardableResult
    static func completeIfAllDone(_ ws: Workspace, _ p: Project) throws -> Bool {
        let q = try fresh(ws, p)
        guard !ws.isList(q), !["closed", completedOnHold].contains(q.status),
              !q.tasks.isEmpty, q.tasks.allSatisfy(\.done) else { return false }
        _ = try setKeys(ws, q, [("status", .string(completedOnHold))])
        return true
    }

    /// Settles the last task (just added) into place: above the done tasks when it is open.
    static func settleLast(_ body: String) throws -> String {
        try ReadmeBody.settleTask(body, index: ReadmeBody.tasks(body).count - 1).body
    }

    // MARK: Today list — mirrors projkit/ops.py (ensure_today, copy_to_today, sync_task_done, …)

    static let todayReadme = "---\nformat: 1\ntitle: Today\narea: Today\nstatus: active\n---\n\n## Tasks\n"

    public static func newTaskID() -> String {
        let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
        return String((0..<8).map { _ in alphabet.randomElement()! })
    }

    @discardableResult
    public static func ensureToday(_ ws: Workspace) throws -> Project {
        if let t = ws.today() { return t }
        if !ws.fs.isDirectory(ws.todayDir) { try ws.fs.createDirectory(ws.todayDir) }
        let readme = ws.todayDir.appendingPathComponent(readmeName)
        if !ws.fs.exists(readme) { try ws.fs.writeText(todayReadme, to: readme) }
        return ws.load(ws.todayDir)
    }

    /// Everything a task link can point into: all projects (closed too) plus Today, Week and the Archive.
    static func linkedProjects(_ ws: Workspace) -> [Project] {
        (ws.projects() + [ws.today(), ws.week(), ws.archive()].compactMap { $0 }).filter { $0.document != nil }
    }

    static func syncTaskDone(_ ws: Workspace, id: String, done: Bool, skip: URL?) throws {
        for q in linkedProjects(ws) where q.url.standardizedFileURL != skip?.standardizedFileURL {
            guard q.tasks.contains(where: { $0.linkID == id && $0.done != done }) else { continue }
            try editBody(ws, q) { body in
                var b = body                  // positions shift as tasks settle: look again after each one
                while let i = ReadmeBody.tasks(b).firstIndex(where: { $0.linkID == id && $0.done != done }) {
                    b = try ReadmeBody.settleTask(try ReadmeBody.setTask(b, index: i, done: done), index: i).body
                }
                return b
            }
            if done { try completeIfAllDone(ws, q) }
        }
    }

    /// Copies a project's task into Today, linked so done state stays in step.
    /// Returns false when it was already there.
    @discardableResult
    public static func copyToToday(_ ws: Workspace, _ p: Project, index: Int) throws -> Bool {
        guard !ws.isToday(p) else { throw OpError("that task is already in Today") }
        try checkEditable(ws, p)
        let tasks = try fresh(ws, p).tasks
        guard tasks.indices.contains(index) else { throw OpError("no task #\(index + 1)") }
        let t = tasks[index]
        let id = t.linkID ?? newTaskID()
        if t.linkID == nil { try editBody(ws, p) { try ReadmeBody.setTaskID($0, index: index, id: id) } }
        let today = try ensureToday(ws)
        if today.tasks.contains(where: { $0.linkID == id }) { return false }
        try editBody(ws, today) { body in
            var b = try ReadmeBody.addTask(body, text: t.text, linkID: id)
            if t.done { b = try ReadmeBody.setTask(b, index: ReadmeBody.tasks(b).count - 1, done: true) }
            return try settleLast(b)
        }
        if !t.done { try addToWeek(ws, text: t.text, id: id) }   // what's on for today is on for this week
        return true
    }

    /// Removes ticked-off tasks from Today (their originals are untouched). Returns how many.
    @discardableResult
    public static func clearTodayDone(_ ws: Workspace) throws -> Int {
        guard let today = ws.today() else { return 0 }
        let done = today.tasks.filter(\.done).map(\.index)
        guard !done.isEmpty else { return 0 }
        try editBody(ws, today) { body in try done.reversed().reduce(body) { try ReadmeBody.removeTask($0, index: $1) } }
        return done.count
    }

    // MARK: Week list — mirrors projkit/ops.py (ensure_week, copy_to_week, prune_week, pin_week_task, …)
    // Works like Today, plus: whatever goes into Today goes here too; a task leaves Week once it's done,
    // archived, deleted from its project or its project is closed; tasks can be pinned to the top
    // (`pinned:` link ids in the front matter, always quoted, in the same order as the tasks).

    static let weekReadme = "---\nformat: 1\ntitle: Week\narea: Week\nstatus: active\n---\n\n## Tasks\n"

    public enum WeekSort: String, CaseIterable, Sendable { case project, name }

    @discardableResult
    public static func ensureWeek(_ ws: Workspace) throws -> Project {
        if let w = ws.week() { return w }
        if !ws.fs.isDirectory(ws.weekDir) { try ws.fs.createDirectory(ws.weekDir) }
        let readme = ws.weekDir.appendingPathComponent(readmeName)
        if !ws.fs.exists(readme) { try ws.fs.writeText(weekReadme, to: readme) }
        return ws.load(ws.weekDir)
    }

    /// Link ids of the pinned Week tasks.
    public static func weekPinned(_ w: Project?) -> [String] {
        w?.document?.frontMatter["pinned"]?.list?.compactMap(\.string) ?? []
    }

    static func pinnedValue(_ ids: [String]) -> YAMLValue { .list(ids.map { .scalar($0, quoted: true) }) }

    /// `pins` that are on the list, in task order.
    static func pinnedInOrder(_ w: Project, _ pins: [String]) -> [String] {
        let set = Set(pins)
        return w.tasks.compactMap(\.linkID).filter(set.contains)
    }

    static func addToWeek(_ ws: Workspace, text: String, id: String) throws {
        let w = try ensureWeek(ws)
        guard !w.tasks.contains(where: { $0.linkID == id }) else { return }
        try editBody(ws, w) { try settleLast(try ReadmeBody.addTask($0, text: text, linkID: id)) }
    }

    /// Copies a task (of a project, or of Today) onto the Week list, linked so done state stays in step.
    /// Returns false when it was already there.
    @discardableResult
    public static func copyToWeek(_ ws: Workspace, _ p: Project, index: Int) throws -> Bool {
        guard !ws.isWeek(p), !ws.isArchive(p) else { throw OpError("only tasks of a project or of Today can go on the Week list") }
        try checkEditable(ws, p)
        let tasks = try fresh(ws, p).tasks
        guard tasks.indices.contains(index) else { throw OpError("no task #\(index + 1)") }
        let t = tasks[index]
        guard !t.done else { throw OpError("“\(t.text)” is already done") }
        let id = t.linkID ?? newTaskID()
        if t.linkID == nil { try editBody(ws, p) { try ReadmeBody.setTaskID($0, index: index, id: id) } }
        if ws.week()?.tasks.contains(where: { $0.linkID == id }) == true { return false }
        try addToWeek(ws, text: t.text, id: id)
        return true
    }

    static func dropFromWeek(_ ws: Workspace, ids: Set<String>) throws {
        guard let w = ws.week(), w.document != nil, !ids.isEmpty else { return }
        try removeWeekTasks(ws, w, w.tasks.filter { $0.linkID.map(ids.contains) ?? false }.map(\.index))
    }

    @discardableResult
    static func removeWeekTasks(_ ws: Workspace, _ w: Project, _ drop: [Int]) throws -> Int {
        let left = Set(w.tasks.filter { !drop.contains($0.index) }.compactMap(\.linkID))
        let pins = weekPinned(w)
        let kept = pins.filter(left.contains)
        guard !drop.isEmpty || kept != pins else { return 0 }
        var q = try fresh(ws, w)
        q.document!.body = try drop.sorted().reversed().reduce(q.document!.body) { try ReadmeBody.removeTask($0, index: $1) }
        if kept != pins { q.document!.frontMatter.set("pinned", pinnedValue(kept)) }
        try ws.save(q)
        return drop.count
    }

    /// Takes finished tasks off the Week list: done ones, and copies whose original is done, archived
    /// or in a closed or archived project. Returns how many.
    @discardableResult
    public static func pruneWeek(_ ws: Workspace) throws -> Int {
        guard let w = ws.week(), w.document != nil else { return 0 }
        var ended = Set<String>()
        for q in ws.projects() + [ws.today(), ws.archive()].compactMap({ $0 }) where q.document != nil {
            let gone = ws.isArchive(q) || q.status == "closed" || q.isArchived || ws.isInClosed(q)
            for t in q.tasks { if let id = t.linkID, gone || t.done { ended.insert(id) } }
        }
        return try removeWeekTasks(ws, w, w.tasks.filter { $0.done || ($0.linkID.map(ended.contains) ?? false) }.map(\.index))
    }

    /// Puts the tasks (with their detail lines) in `order` (old indexes, new order first).
    static func reorderTasks(_ body: String, _ order: [Int]) throws -> String {
        var b = body
        var cur = Array(0..<order.count)
        for (k, want) in order.enumerated() {
            let j = cur.firstIndex(of: want)!
            if j != k {
                b = try ReadmeBody.moveTask(b, index: j, to: k)
                cur.insert(cur.remove(at: j), at: k)
            }
        }
        return b
    }

    /// Pins a Week task to the very top (or unpins it: it goes just below the pinned ones).
    public static func pinWeekTask(_ ws: Workspace, index: Int, pinned: Bool = true) throws {
        var w = try fresh(ws, try ensureWeek(ws))
        guard w.tasks.indices.contains(index) else { throw OpError("no task #\(index + 1)") }
        var body = w.document!.body
        let id = w.tasks[index].linkID ?? newTaskID()
        if w.tasks[index].linkID == nil { body = try ReadmeBody.setTaskID(body, index: index, id: id) }
        let others = pinnedInOrder(w, weekPinned(w)).filter { $0 != id }
        body = try ReadmeBody.moveTask(body, index: index, to: pinned ? 0 : others.count)
        w.document!.body = body
        w.document!.frontMatter.set("pinned", pinnedValue(pinned ? [id] + others : others))
        try ws.save(w)
    }

    /// Moves a Week task to index `to`, kept within its group: pinned tasks stay on top.
    public static func moveWeekTask(_ ws: Workspace, from: Int, to: Int) throws {
        var w = try fresh(ws, try ensureWeek(ws))
        guard w.tasks.indices.contains(from) else { throw OpError("no task #\(from + 1)") }
        let pins = pinnedInOrder(w, weekPinned(w))
        let isPinned = w.tasks[from].linkID.map(pins.contains) ?? false
        let (lo, hi) = isPinned ? (0, pins.count - 1) : (pins.count, w.tasks.count - 1)
        w.document!.body = try ReadmeBody.moveTask(w.document!.body, index: from, to: max(lo, min(to, hi)))
        if isPinned { w.document!.frontMatter.set("pinned", pinnedValue(pinnedInOrder(w, pins))) }
        try ws.save(w)
    }

    /// Link id -> where it came from, as Today and Week show it ("<project>", "<project> (archived)").
    /// Mirrors projkit `today_sources` labels.
    public static func taskSourceLabels(_ ws: Workspace) -> [String: String] {
        var out: [String: String] = [:]
        for q in ws.projects() where q.document != nil {
            for t in q.tasks { if let id = t.linkID, out[id] == nil { out[id] = q.title } }
        }
        for t in ws.archive()?.tasks ?? [] {
            if let id = t.linkID, out[id] == nil { out[id] = "\(t.archivedFrom ?? "Archive") (archived)" }
        }
        return out
    }

    /// Sorts the Week tasks below the pinned ones: by project (then the list's order; tasks of no
    /// project last) or by name. Pinned tasks keep their places.
    public static func sortWeek(_ ws: Workspace, by: WeekSort) throws {
        let w = try fresh(ws, try ensureWeek(ws))
        let pins = Set(weekPinned(w))
        let src = taskSourceLabels(ws)
        func isPinned(_ t: ProjectTask) -> Bool { t.linkID.map(pins.contains) ?? false }
        func less(_ a: ProjectTask, _ b: ProjectTask) -> Bool {
            switch by {
            case .name:
                let (x, y) = (a.text.lowercased(), b.text.lowercased())
                return x != y ? x < y : a.index < b.index
            case .project:
                let (x, y) = (a.linkID.flatMap { src[$0] } ?? "", b.linkID.flatMap { src[$0] } ?? "")
                if x.isEmpty != y.isEmpty { return !x.isEmpty }
                let (cx, cy) = (x.lowercased(), y.lowercased())
                return cx != cy ? cx < cy : a.index < b.index
            }
        }
        let order = w.tasks.filter(isPinned).map(\.index) + w.tasks.filter { !isPinned($0) }.sorted(by: less).map(\.index)
        let body = try reorderTasks(w.document!.body, order)
        if body != w.document!.body { try editBody(ws, w) { _ in body } }
    }

    // MARK: Archive — mirrors projkit/ops.py (archive_task, restore_task, filter_archived, …)

    static let archiveReadme = "---\nformat: 1\ntitle: Archive\narea: Archive\nstatus: active\n---\n\n## Tasks\n"

    public enum ArchiveSort: String, CaseIterable, Sendable { case newest, oldest, name, project }

    @discardableResult
    public static func ensureArchive(_ ws: Workspace) throws -> Project {
        if let a = ws.archive() { return a }
        if !ws.fs.isDirectory(ws.archiveDir) { try ws.fs.createDirectory(ws.archiveDir) }
        let readme = ws.archiveDir.appendingPathComponent(readmeName)
        if !ws.fs.exists(readme) { try ws.fs.writeText(archiveReadme, to: readme) }
        return ws.load(ws.archiveDir)
    }

    /// Moves a task (with its notes and attachments) from its project to the Archive, recording the
    /// project and the date. Its Today link id is kept.
    public static func archiveTask(_ ws: Workspace, _ p: Project, index: Int, date: String = ISODate.string()) throws {
        guard !ws.isList(p) else { throw OpError("only tasks in a project can be archived") }
        try checkEditable(ws, p)
        let q = try fresh(ws, p)
        let block = try ReadmeBody.taskBlock(q.document!.body, index: index)
        let a = try ensureArchive(ws)
        let photos = q.tasks.indices.contains(index) ? q.tasks[index].photos : []
        try checkPhotoMove(ws, photos, from: q.url, to: a.url)
        let docs = taskDocs(q.tasks.indices.contains(index) ? q.tasks[index] : nil)
        try checkDocMove(ws, docs, from: q.url, to: a.url)
        try editBody(ws, a) { body in
            let b = ReadmeBody.addTaskBlock(body, block)
            return try ReadmeBody.setTaskArchived(b, index: ReadmeBody.tasks(b).count - 1, date: date, from: p.folderName)
        }                                    // written before the original is removed: never lost
        try movePhotos(ws, photos, from: q.url, to: a.url)
        let rest = try ReadmeBody.removeTask(q.document!.body, index: index)
        try moveDocs(ws, docs, from: q.url, to: a.url, stillUsed: ReadmeBody.localDocRefs(rest))
        try editBody(ws, q) { try ReadmeBody.removeTask($0, index: index) }
        try pruneWeek(ws)                    // an archived task leaves the Week list
    }

    /// Archived tasks, optionally only from `project` (folder name, case-insensitive) or archived on or
    /// after `since` ("YYYY-MM-DD"), sorted newest first, oldest first, by name or by project.
    public static func filterArchived(_ tasks: [ProjectTask], project: String? = nil, since: String? = nil,
                                      sort: ArchiveSort = .newest) -> [ProjectTask] {
        let out = tasks.filter { t in
            (project == nil || (t.archivedFrom ?? "").lowercased() == project!.lowercased())
                && (since == nil || (t.archived ?? "") >= since!)
        }
        func newer(_ a: ProjectTask, _ b: ProjectTask) -> Bool {
            let (x, y) = (a.archived ?? "", b.archived ?? "")
            return x != y ? x > y : a.index > b.index
        }
        switch sort {
        case .newest: return out.sorted(by: newer)
        case .oldest: return out.sorted { newer($1, $0) }
        case .name:
            return out.sorted {
                let (x, y) = ($0.text.lowercased(), $1.text.lowercased())
                return x != y ? x < y : $0.index < $1.index
            }
        case .project:
            return out.sorted {
                let (x, y) = (($0.archivedFrom ?? "").lowercased(), ($1.archivedFrom ?? "").lowercased())
                return x != y ? x < y : newer($0, $1)
            }
        }
    }

    /// Original project names found in the Archive, A-Z.
    public static func archiveProjects(_ archive: Project?) -> [String] {
        Set(archive?.tasks.compactMap(\.archivedFrom) ?? []).sorted { $0.lowercased() < $1.lowercased() }
    }

    /// Moves an archived task back to its project's task list (above the done tasks when open). Returns that project.
    @discardableResult
    public static func restoreTask(_ ws: Workspace, index: Int) throws -> Project {
        guard let a = ws.archive() else { throw OpError("the Archive is empty") }
        let tasks = try fresh(ws, a).tasks
        guard tasks.indices.contains(index) else { throw OpError("no task #\(index + 1)") }
        let from = tasks[index].archivedFrom ?? ""
        guard let p = ws.projects().first(where: { !from.isEmpty && $0.folderName.lowercased() == from.lowercased() }) else {
            throw OpError("project '\(from)' no longer exists")
        }
        try checkEditable(ws, p)
        let block = try ReadmeBody.taskBlock(try fresh(ws, a).document!.body, index: index)
        let photos = tasks[index].photos
        try checkPhotoMove(ws, photos, from: a.url, to: p.url)
        let docs = taskDocs(tasks[index])
        try checkDocMove(ws, docs, from: a.url, to: p.url)
        try editBody(ws, p) { body in
            let b = ReadmeBody.addTaskBlock(body, block)
            return try settleLast(try ReadmeBody.setTaskArchived(b, index: ReadmeBody.tasks(b).count - 1, date: nil, from: nil))
        }
        try movePhotos(ws, photos, from: a.url, to: p.url)
        let rest = try ReadmeBody.removeTask(try fresh(ws, a).document!.body, index: index)
        try moveDocs(ws, docs, from: a.url, to: p.url, stillUsed: ReadmeBody.localDocRefs(rest))
        try editBody(ws, a) { try ReadmeBody.removeTask($0, index: index) }
        return ws.load(p.url)
    }

    /// Moves a task (with its notes, attachments and photo files) to another project's task list (above
    /// its done tasks when open). Its Today link id is kept, so a copy in Today keeps syncing. Mirrors projkit `move_task_to`.
    public static func moveTaskTo(_ ws: Workspace, _ p: Project, index: Int, to dest: Project) throws {
        guard ![p, dest].contains(where: { ws.isList($0) }) else {
            throw OpError("tasks can only be moved between projects")
        }
        guard p.url.standardizedFileURL != dest.url.standardizedFileURL else {
            throw OpError("the task is already in that project")
        }
        try checkEditable(ws, p)
        try checkEditable(ws, dest)
        let q = try fresh(ws, p)
        let d = try fresh(ws, dest)
        let block = try ReadmeBody.taskBlock(q.document!.body, index: index)
        let photos = q.tasks.indices.contains(index) ? q.tasks[index].photos : []
        try checkPhotoMove(ws, photos, from: q.url, to: d.url)
        let docs = taskDocs(q.tasks.indices.contains(index) ? q.tasks[index] : nil)
        try checkDocMove(ws, docs, from: q.url, to: d.url)
        try editBody(ws, d) { try settleLast(ReadmeBody.addTaskBlock($0, block)) }   // written before the original is removed
        try movePhotos(ws, photos, from: q.url, to: d.url)
        let rest = try ReadmeBody.removeTask(q.document!.body, index: index)
        try moveDocs(ws, docs, from: q.url, to: d.url, stillUsed: ReadmeBody.localDocRefs(rest))
        try editBody(ws, q) { try ReadmeBody.removeTask($0, index: index) }
    }

    /// After a project rename, points its archived tasks at the new name.
    static func retargetArchived(_ ws: Workspace, from old: String, to new: String) throws {
        guard let a = ws.archive(), a.document != nil else { return }
        let hits = a.tasks.filter { $0.archivedFrom?.lowercased() == old.lowercased() }
        guard !hits.isEmpty else { return }
        try editBody(ws, a) { body in
            try hits.reduce(body) { try ReadmeBody.setTaskArchived($0, index: $1.index, date: $1.archived, from: new) }
        }
    }

    public static func editTask(_ ws: Workspace, _ p: Project, index: Int, text: String) throws {
        try editBody(ws, p) { try ReadmeBody.editTask($0, index: index, text: text) }
    }

    /// Records that an Apple Reminder was scheduled for a task (the app creates it with EventKit).
    /// Mirrors projkit `ops.set_task_reminder`.
    public static func setTaskReminder(_ ws: Workspace, _ p: Project, index: Int, when: String?) throws {
        try editBody(ws, p) { try ReadmeBody.setTaskReminder($0, index: index, when: when) }
    }

    // MARK: Scheduled tasks — mirrors projkit/ops.py (schedule_label, set_task_schedule, deliver_scheduled)

    /// "Today", "Tomorrow", "Fri, Dec 5" (with the year when it isn't this year). Mirrors projkit `schedule_label`.
    public static func scheduleLabel(_ day: String, today: String = ISODate.string()) -> String {
        guard let d = ISODate.date(day), let t = ISODate.date(today) else { return day }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        if day == today { return "Today" }
        if let next = cal.date(byAdding: .day, value: 1, to: t), ISODate.string(next) == day { return "Tomorrow" }
        let f = DateFormatter()
        f.calendar = cal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = cal.component(.year, from: d) == cal.component(.year, from: t) ? "EEE, MMM d" : "EEE, MMM d, yyyy"
        return f.string(from: d)
    }

    /// Schedules a project's task for `day` ("YYYY-MM-DD", today or later), or with nil removes its date.
    /// Either way its copies leave Today and Week (it's not for today any more); a task scheduled for today
    /// goes straight back onto both (`deliverScheduled`). Setting the date a task already has changes
    /// nothing. Mirrors projkit `ops.set_task_schedule`.
    public static func setTaskSchedule(_ ws: Workspace, _ p: Project, index: Int, day: String?,
                                       today: String = ISODate.string()) throws {
        guard !ws.isList(p) else { throw OpError("only a project's tasks can be scheduled") }
        let tasks = try fresh(ws, p).tasks
        guard tasks.indices.contains(index) else { throw OpError("no task #\(index + 1)") }
        let t = tasks[index]
        if let day {
            guard ISODate.date(day) != nil else { throw OpError("scheduled date must be a date YYYY-MM-DD, not '\(day)'") }
            guard day >= today else { throw OpError("\(day) has passed: schedule a task for today or later") }
            guard !t.done else { throw OpError("“\(t.text)” is already done") }
            if day == t.scheduled { return }
        } else if t.scheduled == nil {
            return
        }
        try editBody(ws, p) { try ReadmeBody.setTaskScheduled($0, index: index, day: day) }
        if let id = t.linkID {
            try dropFromToday(ws, ids: [id])
            try dropFromWeek(ws, ids: [id])
        }
        if let day, day <= today { try deliverScheduled(ws, today: today) }
    }

    /// Copies every open task whose scheduled date has come into Today (and so Week), once: its marker
    /// then reads "added", so removing it from Today doesn't bring it back. Closed projects are skipped.
    /// Front ends call this whenever Today or Week is shown. Returns how many tasks were added.
    /// Mirrors projkit `ops.deliver_scheduled`.
    @discardableResult
    public static func deliverScheduled(_ ws: Workspace, today: String = ISODate.string()) throws -> Int {
        var added = 0
        for p in ws.projects(includeClosed: false) where p.document != nil && p.status != "closed" && !p.isArchived && !ws.isInClosed(p) {
            let due = p.tasks.filter { t in
                guard let d = t.scheduled else { return false }
                return !t.scheduledAdded && !t.done && d <= today
            }
            for t in due {
                try copyToToday(ws, p, index: t.index)       // gives the task a link id (saved) if it had none
                guard let x = try fresh(ws, p).tasks.first(where: { $0.index == t.index }), let id = x.linkID else { continue }
                try addToWeek(ws, text: x.text, id: id)       // also when it was in Today already
                try editBody(ws, p) { try ReadmeBody.setTaskScheduled($0, index: t.index, day: t.scheduled, added: true) }
                added += 1
            }
        }
        return added
    }

    /// Removes Today's copies of the tasks with these link ids.
    static func dropFromToday(_ ws: Workspace, ids: Set<String>) throws {
        guard let t = ws.today(), t.document != nil, !ids.isEmpty else { return }
        let drop = t.tasks.filter { $0.linkID.map(ids.contains) ?? false }.map(\.index)
        guard !drop.isEmpty else { return }
        try editBody(ws, t) { body in try drop.reversed().reduce(body) { try ReadmeBody.removeTask($0, index: $1) } }
    }

    public static func moveTask(_ ws: Workspace, _ p: Project, from: Int, to: Int) throws {
        try editBody(ws, p) { try ReadmeBody.moveTask($0, index: from, to: to) }
    }

    /// Deletes a task with its notes and attachment links; its photo files are deleted too. A project
    /// task's copy on the Week list goes too.
    public static func removeTask(_ ws: Workspace, _ p: Project, index: Int) throws {
        let q = try fresh(ws, p)
        let photos = q.tasks.indices.contains(index) ? q.tasks[index].photos.map(\.path) : []
        let id = q.tasks.indices.contains(index) ? q.tasks[index].linkID : nil
        try editBody(ws, q) { try ReadmeBody.removeTask($0, index: index) }
        try deleteUnreferencedPhotos(ws, q, photos)
        if let id, !ws.isList(q) { try dropFromWeek(ws, ids: [id]) }
    }

    // MARK: photos (files in the project's Photos/ folder; Proj creates them, so removing deletes the file)

    public static let photoExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "gif", "webp"]

    /// "2026-11-06 101230-k3x9.jpg": sortable, and unique enough to move between projects and the Archive.
    public static func newPhotoName(ext: String = "jpg", date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HHmmss"
        let alphabet = Array("abcdefghijkmnpqrstuvwxyz23456789")
        let suffix = String((0..<4).map { _ in alphabet.randomElement()! })
        return "\(f.string(from: date))-\(suffix).\(ext.lowercased())"
    }

    /// Where a photo's file is (paths are relative to the project folder).
    public static func photoURL(_ p: Project, _ photo: ProjectPhoto) -> URL {
        p.url.appendingPathComponent(photoDirName).appendingPathComponent(photo.fileName)
    }

    /// Saves image data into the project's Photos/ folder and adds it to the project, or to task `task`.
    @discardableResult
    public static func addPhoto(_ ws: Workspace, _ p: Project, data: Data, ext: String = "jpg", note: String?,
                                task: Int? = nil) throws -> ProjectPhoto {
        try checkEditable(ws, p)
        let e = ext.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard photoExtensions.contains(e) else { throw OpError("not a photo type Proj knows: \(ext)") }
        guard !data.isEmpty else { throw OpError("the photo is empty") }
        let q = try fresh(ws, p)
        if let task, !q.tasks.indices.contains(task) { throw OpError("no task #\(task + 1)") }
        let dir = q.url.appendingPathComponent(photoDirName)
        if !ws.fs.isDirectory(dir) { try ws.fs.createDirectory(dir) }
        let name = newPhotoName(ext: e)
        let path = "\(photoDirName)/\(name)"
        try ws.fs.writeData(data, to: dir.appendingPathComponent(name))
        do {
            try editBody(ws, q) { body in
                if let task { return try ReadmeBody.addTaskPhoto(body, task: task, note: note, path: path) }
                return try ReadmeBody.addPhoto(body, note: note, path: path)
            }
        } catch {
            try? ws.fs.removeItem(dir.appendingPathComponent(name))
            throw error
        }
        let r = ws.load(q.url)
        return (task.map { r.tasks[$0].photos } ?? r.photos).last!
    }

    public static func editPhotoNote(_ ws: Workspace, _ p: Project, index: Int, note: String?, task: Int? = nil) throws {
        try editBody(ws, p) { body in
            if let task { return try ReadmeBody.editTaskPhoto(body, task: task, index: index, note: note) }
            return try ReadmeBody.editPhoto(body, index: index, note: note)
        }
    }

    /// Removes a photo and deletes its file (unless another entry still shows it).
    public static func removePhoto(_ ws: Workspace, _ p: Project, index: Int, task: Int? = nil) throws {
        let q = try fresh(ws, p)
        let list = task.map { q.tasks.indices.contains($0) ? q.tasks[$0].photos : [] } ?? q.photos
        guard list.indices.contains(index) else { throw OpError("no photo #\(index + 1)") }
        try editBody(ws, q) { body in
            if let task { return try ReadmeBody.removeTaskPhoto(body, task: task, index: index) }
            return try ReadmeBody.removePhoto(body, index: index)
        }
        try deleteUnreferencedPhotos(ws, q, [list[index].path])
    }

    static func deleteUnreferencedPhotos(_ ws: Workspace, _ p: Project, _ paths: [String]) throws {
        guard !paths.isEmpty else { return }
        let keep = ReadmeBody.referencedPhotos(try fresh(ws, p).document!.body)
        for path in paths where !keep.contains(path) {
            let f = p.url.appendingPathComponent(path)
            if ws.fs.exists(f) { try ws.fs.removeItem(f) }
        }
    }

    static func checkPhotoMove(_ ws: Workspace, _ photos: [ProjectPhoto], from src: URL, to dst: URL) throws {
        for ph in photos where ws.fs.exists(dst.appendingPathComponent(ph.path)) && ws.fs.exists(src.appendingPathComponent(ph.path)) {
            throw OpError("\(dst.lastPathComponent)/\(ph.path) already exists")
        }
    }

    /// Moves a task's photo files along with the task (to or from the Archive).
    static func movePhotos(_ ws: Workspace, _ photos: [ProjectPhoto], from src: URL, to dst: URL) throws {
        guard !photos.isEmpty else { return }
        let dir = dst.appendingPathComponent(photoDirName)
        if !ws.fs.isDirectory(dir) { try ws.fs.createDirectory(dir) }
        for ph in photos {
            let s = src.appendingPathComponent(ph.path)
            if ws.fs.exists(s) { try ws.fs.move(s, to: dst.appendingPathComponent(ph.path)) }
        }
    }

    // MARK: project files

    public static func addFile(_ ws: Workspace, _ p: Project, target: String, name: String?) throws {
        try editBody(ws, p) { try ReadmeBody.addFile($0, name: name, target: target) }
    }

    public static func editFile(_ ws: Workspace, _ p: Project, index: Int, name: String?, target: String?) throws {
        try editBody(ws, p) { try ReadmeBody.editFile($0, index: index, name: name, target: target) }
    }

    public static func removeFile(_ ws: Workspace, _ p: Project, index: Int) throws {
        try editBody(ws, p) { try ReadmeBody.removeFile($0, index: index) }
    }

    // MARK: task attachments (linked by path or URL, never copied)

    public static func addTaskFile(_ ws: Workspace, _ p: Project, task: Int, target: String, name: String?) throws {
        try editBody(ws, p) { try ReadmeBody.addTaskFile($0, task: task, name: name, target: target) }
    }

    public static func editTaskFile(_ ws: Workspace, _ p: Project, task: Int, index: Int, name: String?, target: String?) throws {
        try editBody(ws, p) { try ReadmeBody.editTaskFile($0, task: task, index: index, name: name, target: target) }
    }

    public static func removeTaskFile(_ ws: Workspace, _ p: Project, task: Int, index: Int) throws {
        try editBody(ws, p) { try ReadmeBody.removeTaskFile($0, task: task, index: index) }
    }

    // MARK: task notes

    public static func addTaskNote(_ ws: Workspace, _ p: Project, task: Int, text: String) throws {
        try editBody(ws, p) { try ReadmeBody.addTaskNote($0, task: task, text: text) }
    }

    public static func editTaskNote(_ ws: Workspace, _ p: Project, task: Int, index: Int, text: String) throws {
        try editBody(ws, p) { try ReadmeBody.editTaskNote($0, task: task, index: index, text: text) }
    }

    public static func removeTaskNote(_ ws: Workspace, _ p: Project, task: Int, index: Int) throws {
        try editBody(ws, p) { try ReadmeBody.removeTaskNote($0, task: task, index: index) }
    }

    /// Location of a "Documents/…" entry inside the user-picked Documents folder, or of a "./Documents/…"
    /// entry inside `project` (the folder of its README). Nil for URLs or anything escaping those folders.
    public static func fileURL(_ f: ProjectFile, project: URL? = nil, documentsRoot: URL?) -> URL? {
        guard !f.isURL, let t = try? ReadmeBody.checkFileTarget(f.target) else { return nil }
        if ReadmeBody.isLocalTarget(t) {
            guard let docs = project?.appendingPathComponent(docsDirName).standardizedFileURL else { return nil }
            let u = docs.appendingPathComponent(String(t.dropFirst(ReadmeBody.localDocs.count))).standardizedFileURL
            return u.path.hasPrefix(docs.path + "/") ? u : nil
        }
        guard let root = documentsRoot?.standardizedFileURL else { return nil }
        let u = root.appendingPathComponent(String(t.dropFirst("Documents/".count))).standardizedFileURL
        return u.path.hasPrefix(root.path + "/") ? u : nil
    }

    // MARK: import (copies in the project's own Documents/ folder; removing a link keeps the copy)

    public static let docsDirName = "Documents"

    /// Every visible file in `folder` with its path relative to it: entries A-Z (ignoring case), a folder's
    /// files where the folder sorts.
    static func visibleFiles(_ ws: Workspace, _ folder: URL, prefix: String = "") throws -> [(URL, String)] {
        let kids = try ws.fs.children(of: folder)
            .sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
        var out: [(URL, String)] = []
        for c in kids {
            let name = c.lastPathComponent
            if ws.fs.isDirectory(c) { out += try visibleFiles(ws, c, prefix: "\(prefix)\(name)/") }
            else { out.append((c, prefix + name)) }
        }
        return out
    }

    /// Copies files and folders into the project's Documents/ folder and links each copied file
    /// ("./Documents/…"), in Project Files or under `task`. A folder keeps its structure; hidden files are
    /// skipped; a name already in Documents/ gets " 2", " 3"…. Returns the new entries. Mirrors projkit `import_files`.
    @discardableResult
    public static func importFiles(_ ws: Workspace, _ p: Project, _ sources: [URL], task: Int? = nil) throws -> [ProjectFile] {
        try checkEditable(ws, p)
        let q = try fresh(ws, p)
        if let task, !q.tasks.indices.contains(task) { throw OpError("no task #\(task + 1)") }
        let docs = q.url.appendingPathComponent(docsDirName)
        var taken = Set((ws.fs.isDirectory(docs) ? try ws.fs.children(of: docs) : []).map { $0.lastPathComponent.lowercased() })
        var plan: [(URL, String)] = []
        for src in sources where !src.lastPathComponent.hasPrefix(".") {
            let top: String
            if ws.fs.isDirectory(src) {
                top = ReadmeBody.uniqueImportName(src.lastPathComponent, taken: taken, isDirectory: true)
                plan += try visibleFiles(ws, src).map { ($0.0, "\(top)/\($0.1)") }
            } else if ws.fs.exists(src) {
                top = ReadmeBody.uniqueImportName(src.lastPathComponent, taken: taken)
                plan.append((src, top))
            } else {
                throw OpError("not found: \(src.path)")
            }
            taken.insert(top.lowercased())
        }
        guard !plan.isEmpty else { throw OpError("nothing to import: no files found") }
        var copied: [URL] = []
        do {
            for (f, rel) in plan {
                let dst = docs.appendingPathComponent(rel)
                try makeDirectories(ws, dst.deletingLastPathComponent())
                try ws.fs.copy(f, to: dst)
                copied.append(dst)
            }
            try editBody(ws, q) { body in
                try plan.reduce(body) { b, item in
                    let target = ReadmeBody.localDocs + item.1
                    if let task { return try ReadmeBody.addTaskFile(b, task: task, name: nil, target: target) }
                    return try ReadmeBody.addFile(b, name: nil, target: target)
                }
            }
        } catch {
            for d in copied { try? ws.fs.removeItem(d) }
            throw error
        }
        let r = ws.load(q.url)
        return Array((task.map { r.tasks[$0].files } ?? r.files).suffix(plan.count))
    }

    /// Creates `dir` and any missing parents.
    static func makeDirectories(_ ws: Workspace, _ dir: URL) throws {
        if ws.fs.isDirectory(dir) { return }
        try makeDirectories(ws, dir.deletingLastPathComponent())
        try ws.fs.createDirectory(dir)
    }

    static func taskDocs(_ t: ProjectTask?) -> [String] {
        (t?.files ?? []).filter { ReadmeBody.isLocalTarget($0.target) }.map { String($0.target.dropFirst(ReadmeBody.localDocs.count)) }
    }

    static func sameFile(_ ws: Workspace, _ a: URL, _ b: URL) -> Bool {
        guard let x = try? ws.fs.readData(a), let y = try? ws.fs.readData(b) else { return false }
        return x == y
    }

    /// Refuses when a different file already has the path at the destination (the same file is fine).
    static func checkDocMove(_ ws: Workspace, _ docs: [String], from src: URL, to dst: URL) throws {
        for d in docs {
            let s = src.appendingPathComponent(docsDirName).appendingPathComponent(d)
            let t = dst.appendingPathComponent(docsDirName).appendingPathComponent(d)
            if ws.fs.exists(t), ws.fs.exists(s), !sameFile(ws, s, t) {
                throw OpError("\(dst.lastPathComponent)/\(docsDirName)/\(d) already exists")
            }
        }
    }

    /// Moves a task's imported files along with the task, keeping their paths; a file another link left
    /// behind still uses is copied instead, and one already at the destination isn't copied again.
    /// Folders left with nothing visible are removed. Mirrors projkit `_move_docs`.
    static func moveDocs(_ ws: Workspace, _ docs: [String], from src: URL, to dst: URL, stillUsed: Set<String>) throws {
        let root = src.appendingPathComponent(docsDirName).standardizedFileURL
        for d in docs {
            let s = src.appendingPathComponent(docsDirName).appendingPathComponent(d)
            let t = dst.appendingPathComponent(docsDirName).appendingPathComponent(d)
            guard ws.fs.exists(s), !ws.fs.isDirectory(s) else { continue }
            if stillUsed.contains(d) {
                if !ws.fs.exists(t) {
                    try makeDirectories(ws, t.deletingLastPathComponent())
                    try ws.fs.copy(s, to: t)
                }
                continue
            }
            if ws.fs.exists(t) {
                try ws.fs.removeItem(s)              // the same file is already there (checked before)
            } else {
                try makeDirectories(ws, t.deletingLastPathComponent())
                try ws.fs.move(s, to: t)
            }
            var folder = s.deletingLastPathComponent().standardizedFileURL
            while folder.path != root.path, folder.path.hasPrefix(root.path + "/"), ws.fs.isDirectory(folder),
                  (try? ws.fs.children(of: folder))?.isEmpty == true {
                try ws.fs.removeItem(folder)
                folder = folder.deletingLastPathComponent().standardizedFileURL
            }
        }
    }

    // MARK: goals

    public static func addGoal(_ ws: Workspace, _ p: Project, _ text: String) throws {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        try editList(ws, p, "goals") { $0.append(.map(YAMLMap([("text", .string(t)), ("done", .bool(false))]))) }
    }

    public static func setGoal(_ ws: Workspace, _ p: Project, index: Int, done: Bool) throws {
        try editList(ws, p, "goals") { goals in
            guard goals.indices.contains(index) else { throw OpError("no goal #\(index + 1)") }
            var m = goals[index].map ?? YAMLMap([("text", goals[index])])
            m["done"] = .bool(done)
            m["done_on"] = done ? .date(ISODate.string()) : nil
            goals[index] = .map(m)
        }
    }

    /// Replaces the goal's text (one line), keeping its done mark and done_on. Same as ops.edit_goal.
    public static func editGoal(_ ws: Workspace, _ p: Project, index: Int, text: String) throws {
        let t = text.replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
            .joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { throw OpError("goal text is empty") }
        try editList(ws, p, "goals") { goals in
            guard goals.indices.contains(index) else { throw OpError("no goal #\(index + 1)") }
            var m = goals[index].map ?? YAMLMap([("text", goals[index])])
            m["text"] = .string(t)
            goals[index] = .map(m)
        }
    }

    /// Moves goal `from` so it ends up at position `to` (both 0-based, in the list as it is now).
    public static func moveGoal(_ ws: Workspace, _ p: Project, from: Int, to: Int) throws {
        try editList(ws, p, "goals") { goals in
            guard goals.indices.contains(from) else { throw OpError("no goal #\(from + 1)") }
            guard goals.indices.contains(to) else { throw OpError("no goal #\(to + 1)") }
            goals.insert(goals.remove(at: from), at: to)
        }
    }

    public static func removeGoal(_ ws: Workspace, _ p: Project, index: Int) throws {
        try editList(ws, p, "goals") { goals in
            guard goals.indices.contains(index) else { throw OpError("no goal #\(index + 1)") }
            goals.remove(at: index)
        }
    }

    // MARK: links

    public static func addLink(_ ws: Workspace, _ p: Project, url: String, title: String?) throws {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard u.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*://"#, options: .regularExpression) != nil else {
            throw OpError("not a URL: \(u)")
        }
        let t = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        try editList(ws, p, "links") {
            $0.append(.map(YAMLMap([("title", .string(t?.isEmpty == false ? t! : u)), ("url", .string(u))])))
        }
    }

    public static func removeLink(_ ws: Workspace, _ p: Project, index: Int) throws {
        try editList(ws, p, "links") { links in
            guard links.indices.contains(index) else { throw OpError("no link #\(index + 1)") }
            links.remove(at: index)
        }
    }

    // MARK: receipts

    public static func receiptFileName(description: String, date: String, ext: String) -> String {
        var desc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        desc = badName.stringByReplacingMatches(in: desc, range: NSRange(desc.startIndex..., in: desc), withTemplate: "-")
        if desc.range(of: #"^\d{4}-\d{2}-\d{2} "#, options: .regularExpression) != nil { desc = String(desc.dropFirst(11)) }
        if desc.isEmpty { desc = "Receipt" }
        let e = ext.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return "\(date) \(desc)" + (e.isEmpty ? "" : ".\(e)")
    }

    /// Saves a newly scanned document (it has no other original) as
    /// <receipts>/<year>/<date> <description>.<ext> and references it.
    /// Existing files are never copied: use `addReceiptReference` for those.
    /// (Finder tag `receipt` can't be set on iOS; `proj lint --fix` on the Mac adds it.)
    @discardableResult
    public static func addReceipt(_ ws: Workspace, _ p: Project, data: Data, fileExtension: String,
                                  description: String, amount: Double?, vendor: String?,
                                  date: String = ISODate.string()) throws -> String {
        try checkEditable(ws, p)
        guard let root = ws.receiptsRoot else { throw OpError("choose the Receipts folder in Settings first") }
        guard ISODate.isValid(date) else { throw OpError("bad date: \(date)") }
        let yearDir = root.appendingPathComponent(String(date.prefix(4)))
        let name = receiptFileName(description: description.isEmpty ? (vendor ?? "") : description,
                                   date: date, ext: fileExtension)
        let target = yearDir.appendingPathComponent(name)
        let rel = "\(date.prefix(4))/\(name)"
        guard !ws.fs.exists(target) else { throw OpError("receipt already exists: \(rel)") }
        if p.receipts.contains(where: { $0.path == rel }) { throw OpError("receipt already attached: \(rel)") }
        if !ws.fs.isDirectory(yearDir) { try ws.fs.createDirectory(yearDir) }
        try ws.fs.writeData(data, to: target)
        try appendReceipt(ws, p, path: rel, amount: amount, vendor: vendor, date: date)
        return rel
    }

    /// How an existing file is referenced as a receipt: relative to the receipts root when it lives
    /// there, otherwise "Documents/…" (same form as Project Files).
    public static func receiptReference(_ ws: Workspace, fileURL: URL, documentsRoot: URL?) throws -> String {
        func clean(_ u: URL) -> String {
            let p = u.standardizedFileURL.resolvingSymlinksInPath().path
            return p.hasPrefix("/private/") ? String(p.dropFirst("/private".count)) : p
        }
        let path = clean(fileURL)
        if let root = ws.receiptsRoot.map(clean), path.hasPrefix(root + "/") {
            return String(path.dropFirst(root.count + 1))
        }
        return try ReadmeBody.normalizeFilePath(path, documentsRoot: documentsRoot.map { URL(fileURLWithPath: clean($0)) })
    }

    /// References an existing file as a receipt by its path. The file is the single source of
    /// truth: it is never copied or moved.
    public static func addReceiptReference(_ ws: Workspace, _ p: Project, path rel: String, amount: Double?,
                                           vendor: String?, date: String = ISODate.string()) throws {
        try checkEditable(ws, p)
        guard ISODate.isValid(date) else { throw OpError("bad date: \(date)") }
        if p.receipts.contains(where: { $0.path == rel }) { throw OpError("receipt already attached: \(rel)") }
        try appendReceipt(ws, p, path: rel, amount: amount, vendor: vendor, date: date)
    }

    static func appendReceipt(_ ws: Workspace, _ p: Project, path rel: String, amount: Double?,
                              vendor: String?, date: String) throws {
        let v = vendor?.trimmingCharacters(in: .whitespacesAndNewlines)
        try editList(ws, p, "receipts") {
            $0.append(.map(YAMLMap([("path", .string(rel)),
                                    ("amount", amount.map { .number($0) } ?? .null),
                                    ("vendor", v?.isEmpty == false ? .string(v!) : .null),
                                    ("date", .date(date))])))
        }
    }

    /// Detach a receipt (the file itself is not touched).
    public static func removeReceipt(_ ws: Workspace, _ p: Project, index: Int) throws {
        try editList(ws, p, "receipts") { r in
            guard r.indices.contains(index) else { throw OpError("no receipt #\(index + 1)") }
            r.remove(at: index)
        }
    }

    /// Location of a receipt: "Documents/…" inside the user-picked Documents folder, anything
    /// else inside the receipts root (nil if it would escape them).
    public static func receiptURL(_ ws: Workspace, _ r: Receipt, documentsRoot: URL? = nil) -> URL? {
        if r.path.hasPrefix("Documents/") {
            return fileURL(ProjectFile(index: r.index, name: r.fileName, target: r.path), documentsRoot: documentsRoot)
        }
        guard let root = ws.receiptsRoot else { return nil }
        let u = root.appendingPathComponent(r.path).standardizedFileURL
        return u.path.hasPrefix(root.standardizedFileURL.path + "/") ? u : nil
    }

    // MARK: idea backlog

    public static func ideas(_ ws: Workspace) -> [String] {
        guard let text = try? ws.fs.readText(ws.backlogURL) else { return [] }
        return text.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
            .map { String($0.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
    }

    static func writeIdeas(_ ws: Workspace, _ items: [String]) throws {
        let existing = (try? ws.fs.readText(ws.backlogURL)) ?? ""
        var head = existing.components(separatedBy: "\n").prefix { !$0.hasPrefix("- ") }.joined(separator: "\n")
        while head.hasSuffix("\n") || head.hasSuffix(" ") { head.removeLast() }
        if head.isEmpty { head = "# Idea Backlog" }
        try ws.fs.writeText(head + "\n\n" + items.map { "- \($0)\n" }.joined(), to: ws.backlogURL)
    }

    public static func addIdea(_ ws: Workspace, _ text: String) throws {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: " ")
        guard !t.isEmpty else { return }
        try writeIdeas(ws, ideas(ws) + [t])
    }

    @discardableResult
    public static func removeIdea(_ ws: Workspace, index: Int) throws -> String {
        var items = ideas(ws)
        guard items.indices.contains(index) else { throw OpError("no idea #\(index + 1)") }
        let t = items.remove(at: index)
        try writeIdeas(ws, items)
        return t
    }

    @discardableResult
    public static func promoteIdea(_ ws: Workspace, index: Int, area: String, title: String? = nil) throws -> Project {
        let items = ideas(ws)
        guard items.indices.contains(index) else { throw OpError("no idea #\(index + 1)") }
        let idea = items[index]
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = try newProject(ws, title: name?.isEmpty == false ? name! : idea, area: area)
        try addNote(ws, p, "Promoted from idea backlog: \(idea)")
        try removeIdea(ws, index: index)
        return ws.load(p.url)
    }
}
