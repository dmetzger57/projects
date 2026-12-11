import datetime as dt
from pathlib import Path

import pytest

from projkit import migrate as mg
from projkit import ops
from projkit.lint import lint_workspace
from projkit.project import Project
from projkit.workspace import Workspace

FIX = Path(__file__).parent / "fixtures"
TODAY = dt.date.today().isoformat()


@pytest.fixture
def ws(tmp_path: Path, monkeypatch) -> Workspace:
    root, rec = tmp_path / "Projects", tmp_path / "Receipts"
    (root / "1 - Template" / "Documents").mkdir(parents=True)
    (root / "1 - Template" / "Receipts").mkdir()
    (root / "1 - Template" / "README.md").write_text(
        "---\ntitle: Project\narea: Area\nstatus: active\ngoals:\n  - text: Provide a standardized project record\n---\n"
        "\n## Description\nTBD\n\n## Project Files\n\n## Notes\n### 2026-11-02\n- Initial template format\n")
    (root / "2 - Closed").mkdir()
    (root / "House").mkdir()
    (root / "Personal").mkdir()
    rec.mkdir()
    monkeypatch.setattr(ops, "tag_file", lambda p, tag="receipt": None)
    return Workspace(root, rec)


def test_new_project_is_lint_clean(ws):
    p = ops.new_project(ws, "Roof Repair", "House")
    assert (p.dir / "Documents").is_dir() and (p.dir / "Receipts").is_dir()
    assert p.goals == [] and p.created == dt.date.today()
    assert "Initial template format" not in p.body
    assert p.notes[-1].text == "- Project created"
    errors = [i for i in lint_workspace(ws) if i.severity == "error"]
    assert errors == []


def test_new_project_rejects_bad_input(ws):
    with pytest.raises(ops.OpError):
        ops.new_project(ws, "x", "Nope")
    with pytest.raises(ops.OpError):
        ops.new_project(ws, "a/b", "House")
    ops.new_project(ws, "Dup", "House")
    with pytest.raises(ops.OpError):
        ops.new_project(ws, "Dup", "Personal")


def test_notes_append_to_same_day_and_new_day(ws):
    p = ops.new_project(ws, "N", "House")
    ops.add_note(p, "second")
    ops.add_note(p, "older", date=dt.date(2020, 1, 1))
    p = Project.load(p.dir)
    assert [n.date.isoformat() for n in p.notes] == [TODAY, "2020-01-01"]
    assert p.notes[0].text == "- Project created\n- second"


def test_note_creates_notes_section(ws):
    p = ops.new_project(ws, "N", "House")
    p.body = "\n## Description\nhello\n"
    ops.add_note(p, "multi\nline")
    p = Project.load(p.dir)
    assert p.notes[0].text == "- multi\n  line"
    assert p.section("Description") == "hello"


def test_goals(ws):
    p = ops.new_project(ws, "G", "House")
    ops.add_goal(p, "Buy shingles")
    ops.add_goal(p, "Hire roofer")
    ops.set_goal(p, "roofer", True)
    p = Project.load(p.dir)
    assert p.goal_progress == (1, 2)
    assert p.goals[1]["done_on"] == dt.date.today()
    ops.set_goal(p, "2", False)
    assert "done_on" not in Project.load(p.dir).goals[1]
    with pytest.raises(ops.OpError):
        ops.set_goal(p, "9", True)


def test_edit_goal_keeps_done(ws):
    # same steps as "ops: edit a goal" in ios/ProjKit/Sources/Checks/main.swift
    p = ops.new_project(ws, "E", "House")
    ops.add_goal(p, "Get quotes")
    ops.set_goal(p, "1", True)
    ops.edit_goal(p, "quotes", "  Get three\nquotes ")
    g = Project.load(p.dir).goals[0]
    assert g["text"] == "Get three quotes" and g["done"] is True and g["done_on"] == dt.date.today()
    ops.edit_goal(Project.load(p.dir), "1", "true")          # stays a string, not a bool
    assert Project.load(p.dir).goals[0]["text"] == "true"
    for ref, text in (("1", "  "), ("9", "x")):
        with pytest.raises(ops.OpError):
            ops.edit_goal(Project.load(p.dir), ref, text)


def test_close_and_reopen_keep_area(ws):
    p = ops.new_project(ws, "C", "Personal")
    p = ops.close(ws, p)
    assert p.dir.parent == ws.closed_dir and p.status == "closed" and p.area == "Personal"
    assert [i for i in lint_workspace(ws) if i.severity == "error"] == []
    p = ops.reopen(ws, p)
    assert p.dir.parent.name == "Personal" and p.status == "active" and p.meta["closed"] is None


def test_rename(ws):
    p = ops.rename(ws, ops.new_project(ws, "Old Name", "House"), "New Name")
    assert p.dir.name == "New Name" and p.title == "New Name"
    assert not (ws.root / "House" / "Old Name").exists()


def _files_under(d):
    return sorted(str(x.relative_to(d)) for x in d.rglob("*") if x.is_file())


def test_receipt_in_receipts_root_referenced_not_copied(ws):
    src = ws.receipts_root / "2026" / "scan.PDF"
    src.parent.mkdir(parents=True)
    src.write_bytes(b"%PDF")
    before = _files_under(ws.receipts_root)
    p = ops.new_project(ws, "R", "House")
    e = ops.add_receipt(ws, p, src, amount=12.5, vendor="Lowes", date=dt.date(2026, 10, 9))
    assert e["path"] == "2026/scan.PDF"
    assert _files_under(ws.receipts_root) == before            # nothing copied
    assert ops.receipt_target(ws, e["path"]) == src.resolve()
    assert Project.load(p.dir).total_cost == 12.5
    with pytest.raises(ops.OpError):  # same file again
        ops.add_receipt(ws, p, src)
    assert [i for i in lint_workspace(ws) if i.code == "L008"] == []


def test_receipt_elsewhere_in_documents_referenced_by_path(ws, tmp_path, monkeypatch):
    monkeypatch.setattr(Path, "home", lambda: tmp_path)
    src = tmp_path / "Documents" / "Finance" / "Lowes invoice.pdf"
    src.parent.mkdir(parents=True)
    src.write_bytes(b"%PDF")
    before = _files_under(ws.receipts_root)
    p = ops.new_project(ws, "R", "House")
    e = ops.add_receipt(ws, p, src, amount=3.0)
    assert e["path"] == "Documents/Finance/Lowes invoice.pdf"
    assert _files_under(ws.receipts_root) == before and src.exists()
    assert ops.receipt_target(ws, e["path"]) == src.resolve()
    assert [i for i in lint_workspace(ws) if i.code == "L008"] == []
    outside = tmp_path / "Desktop" / "x.pdf"
    outside.parent.mkdir()
    outside.write_bytes(b"%PDF")
    with pytest.raises(ops.OpError):  # not reachable from other devices
        ops.add_receipt(ws, p, outside)


def test_new_receipt_is_filed_by_year_and_referenced(ws, tmp_path):
    # same steps as "ops: receipts are filed by year and referenced" in ios/ProjKit Checks
    p = ops.new_project(ws, "R", "House")
    e = ops.save_receipt(ws, p, b"%PDF", "PDF", "Shingles/roof", 12.5, "Lowes", dt.date(2026, 10, 9))
    assert e["path"] == "2026/2026-10-09 Shingles-roof.pdf"
    q = Project.load(p.dir)
    assert q.total_cost == 12.5 and q.receipts[0]["vendor"] == "Lowes"
    assert ops.receipt_target(ws, e["path"]).read_bytes() == b"%PDF"
    with pytest.raises(ops.OpError):  # same name again: never overwrite
        ops.save_receipt(ws, q, b"%PDF", "pdf", "Shingles/roof", None, None, dt.date(2026, 10, 9))
    ops.remove_receipt(q, 0)
    assert Project.load(p.dir).receipts == []
    # an image from Photos: copied in, named after the vendor when there's no description
    img = tmp_path / "IMG_0042.HEIC"
    img.write_bytes(b"heic")
    e = ops.save_receipt_file(ws, Project.load(p.dir), img, "", 4.0, "Home Depot", dt.date(2026, 11, 1))
    assert e["path"] == "2026/2026-11-01 Home Depot.heic" and img.exists()
    assert ops.receipt_file_name("", dt.date(2026, 1, 2), "") == "2026-01-02 Receipt"
    assert ops.receipt_file_name("2026-01-02 Lowes", dt.date(2026, 1, 2), ".JPG") == "2026-01-02 Lowes.jpg"
    with pytest.raises(ops.OpError):
        (tmp_path / "notes.txt").write_text("x")
        ops.save_receipt_file(ws, p, tmp_path / "notes.txt")
    assert [i for i in lint_workspace(ws) if i.severity == "error"] == []


def test_ideas_roundtrip_and_promote(ws):
    ops.add_idea(ws, "Backyard Sequoia tree")
    ops.add_idea(ws, "Solar panels")
    assert ops.ideas(ws) == ["Backyard Sequoia tree", "Solar panels"]
    p = ops.promote_idea(ws, "sequoia", "House")
    assert p.dir.name == "Backyard Sequoia tree"
    assert ops.ideas(ws) == ["Solar panels"]
    assert ops.backlog_path(ws).read_text().startswith("# Idea Backlog\n\n- Solar panels")


# ---- migration parser (fixtures are real Pages → Word exports) -------------
def test_migrate_parses_struck_goals_and_nested_lists():
    parsed = mg.parse(mg.read_docx(FIX / "notes_project.docx"))
    res = mg.build(parsed, "Projects Note Taking and Archiving", "Digital Infrastructure", [], None)
    assert [(g["text"], g["done"]) for g in res.meta["goals"]] == [
        ("Define storage location for project files", True),
        ("Define meta files documenting a project", True),
        ("Migrate existing projects to new workflow", False)]
    assert res.meta["created"] == dt.date(2026, 11, 2)
    assert "- Readme.pages\n  - Project description and notes" in res.body
    assert "### 2026-11-02\n- I will use iCloud" in res.body
    assert "TBD" not in res.body


def test_migrate_title_mismatch_and_pdf_link_recovery():
    parsed = mg.parse(mg.read_docx(FIX / "webcheck.docx"))
    assert parsed.readme_title == "Web-Check Service"
    res = mg.build(parsed, "Web-Check Tool", "Digital Infrastructure", ["https://example.com/wc"], None)
    assert res.meta["title"] == "Web-Check Tool"
    assert res.meta["links"][0]["url"] == "https://example.com/wc"
    assert res.meta["links"][0]["title"].startswith("Web-Check puts")
    assert any("Web-Check Service" in r for r in res.report)
    assert res.body.startswith("\n## Description\nImplement a Web-Check service")


def test_backlog_and_blocked_statuses(ws):
    p = ops.new_project(ws, "Roof Repair", "House", status="backlog")
    assert Project.load(p.dir).status == "backlog"
    ops.set_status(p, "blocked")
    assert Project.load(p.dir).status == "blocked"
    assert not [i for i in lint_workspace(ws) if i.code == "L009"]
    with pytest.raises(ops.OpError):
        ops.set_status(p, "stuck")


def test_delete_project(ws, tmp_path):
    # same steps as "deleting a project" in ios/ProjKit/Sources/Checks/main.swift
    trash = tmp_path / "Trash"
    trash.mkdir()
    bin_it = lambda d: d.rename(trash / d.name)
    p = ops.new_project(ws, "Roof", "House")
    ops.new_project(ws, "Fence", "House")
    for t in ("Get quotes", "Hire roofer"):
        ops.add_task(p, t)
    ops.copy_to_today(ws, Project.load(p.dir), "Get quotes")       # goes on the Week list too
    ops.add_task(ops.ensure_today(ws), "Call bank", ws)
    ops.move_project(ws, ws.find("Roof")[0], to=1)                  # a manual order naming it
    ops.archive_task(ws, Project.load(p.dir), "Hire roofer")
    ops.delete_project(ws, Project.load(p.dir), trash=bin_it)
    assert not p.dir.exists() and (trash / "Roof" / "README.md").is_file()
    assert [t["text"] for t in ws.today().tasks] == ["Call bank"]
    assert [t["text"] for t in ws.week().tasks] == ["Call bank"]
    assert [n.lower() for names in ops.overview(ws).order.values() for n in names] == ["fence"]
    assert [t["text"] for t in ws.archive().tasks] == ["Hire roofer"]   # history stays
    c = ops.close(ws, ops.new_project(ws, "Shed", "House"))           # closed ones can go too
    ops.delete_project(ws, c, trash=bin_it)
    assert not c.dir.exists() and (trash / "Shed").is_dir()
    for q in (ws.today(), ws.template()):                             # only projects
        with pytest.raises(ops.OpError):
            ops.delete_project(ws, q, trash=bin_it)


def test_archived_project_is_read_only(ws, tmp_path):
    # same steps as "an archived project is read-only" in ios/ProjKit/Sources/Checks/main.swift
    from projkit.project import ProjectError, status_label
    bin_it = lambda d: d.rename(tmp_path / d.name)
    p = ops.new_project(ws, "Roof", "House")
    fence = ops.new_project(ws, "Fence", "House")
    for t in ("Get quotes", "Hire roofer"):
        ops.add_task(p, t)
    ops.add_task(fence, "Paint")
    ops.copy_to_today(ws, Project.load(p.dir), "Get quotes")       # on Today and Week
    tomorrow = dt.date.today() + dt.timedelta(days=1)
    ops.set_task_schedule(ws, Project.load(p.dir), "Hire roofer", tomorrow.isoformat())
    ops.set_status(Project.load(p.dir), "archived", ws)
    p = Project.load(p.dir)
    assert p.status == "archived" and p.archived and status_label("archived") == "Archived"
    assert [t["text"] for t in ws.week().tasks] == []                 # its tasks leave Week, as on close
    assert [t["text"] for t in ws.today().tasks] == ["Get quotes"]    # Today keeps its copy
    before = p.readme.read_text()
    refused = [
        lambda: ops.add_task(p, "Order shingles"), lambda: ops.set_task(p, "Get quotes", True, ws),
        lambda: ops.edit_task(p, "Get quotes", "Get 3 quotes"), lambda: ops.add_note(p, "Called"),
        lambda: ops.add_goal(p, "Dry attic"), lambda: ops.rename(ws, p, "New Roof"), lambda: ops.close(ws, p),
        lambda: ops.delete_project(ws, p, trash=bin_it), lambda: ops.archive_task(ws, p, "Get quotes"),
        lambda: ops.copy_to_today(ws, p, "Hire roofer"), lambda: ops.copy_to_week(ws, p, "Hire roofer"),
        lambda: ops.move_task_to(ws, p, "Get quotes", Project.load(fence.dir)),
        lambda: ops.move_task_to(ws, Project.load(fence.dir), "Paint", p),
        lambda: ops.add_photo(p, b"jpeg", ".jpg"), lambda: ops.save_receipt(ws, p, b"pdf", ".pdf", "Shingles"),
        lambda: ops.set_task(ws.today(), "Get quotes", True, ws),     # its copy in Today can't be ticked
    ]
    for op in refused:
        with pytest.raises(ProjectError, match="is archived"):    # OpError, or the save's refusal
            op()
    assert p.readme.read_text() == before and p.dir.is_dir() and not (p.dir / "Photos").exists()
    assert [t["done"] for t in ws.today().tasks] == [False]
    assert [t["text"] for t in Project.load(fence.dir).tasks] == ["Paint"]
    p.meta["title"] = "Sneaky"                                        # saving refuses too
    with pytest.raises(ProjectError, match="is archived"):
        p.save()
    assert ops.deliver_scheduled(ws, tomorrow) == 0                   # scheduled tasks wait
    assert "Roof" not in [g["project"].title for g in ops.open_tasks(ws)]
    ops.set_status(Project.load(p.dir), "archived", ws)               # setting it again changes nothing
    assert p.readme.read_text() == before
    ops.set_status(Project.load(p.dir), "active", ws)                 # another status unlocks it
    ops.set_task(ws.today(), "Get quotes", True, ws)
    ops.add_task(Project.load(p.dir), "Order shingles")
    assert [(t["text"], t["done"]) for t in Project.load(p.dir).tasks] == [
        ("Hire roofer", False), ("Order shingles", False), ("Get quotes", True)]
