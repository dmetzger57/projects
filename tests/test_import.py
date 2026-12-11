"""Import: copies of files and folders in the project's own Documents/ folder, linked as './Documents/…'.
Same steps in ios/ProjKit/Sources/Checks/main.swift ("import")."""
import datetime as dt
from pathlib import Path

import pytest

from projkit import ops
from projkit.lint import lint_workspace
from projkit.project import Project
from projkit.workspace import Workspace


@pytest.fixture
def ws(tmp_path: Path) -> Workspace:
    root = tmp_path / "Projects"
    for d in ("1 - Template", "2 - Closed", "House"):
        (root / d).mkdir(parents=True)
    w = Workspace(root, tmp_path / "Receipts")
    for name in ("Roof", "Shed"):
        p = ops.new_project(w, name, "House")
        (p.dir / "Documents").mkdir(exist_ok=True)
    ops.add_task(get(w, "Roof"), "Get quotes")
    return w


@pytest.fixture
def src(tmp_path: Path) -> Path:
    """A folder to import: Quotes/{b.pdf, a.pdf, .DS_Store, Old/c.txt, .git/x}, plus a loose file."""
    d = tmp_path / "in" / "Quotes"
    (d / "Old").mkdir(parents=True)
    (d / ".git").mkdir()
    (d / "b.pdf").write_bytes(b"B")
    (d / "a.pdf").write_bytes(b"A")
    (d / ".DS_Store").write_bytes(b"x")
    (d / "Old" / "c.txt").write_text("C")
    (d / ".git" / "x").write_text("x")
    (tmp_path / "in" / "plan v1.2.pdf").write_bytes(b"P")
    return tmp_path / "in"


def get(ws, name) -> Project:
    return ws.find(name)[0]


def test_local_targets():
    assert ops.check_file_target("./Documents/a b.pdf") == "./Documents/a b.pdf"
    assert ops.check_file_target("./Documents/Q/a.pdf/") == "./Documents/Q/a.pdf"
    for bad in ("./Documents/", "./Documents/../x", "./Documents/a//b", "./Documents/./a", "./Photos/a.jpg", "./a"):
        with pytest.raises(ops.OpError):
            ops.check_file_target(bad)
    assert ops.default_file_name("./Documents/Q/a b.pdf") == "a b"
    assert ops.format_file_line(None, "./Documents/a.pdf") == "- [a](<./Documents/a.pdf>)"


def test_unique_import_name():
    taken = {"quote.pdf", "quote 2.pdf", "plans"}
    assert ops.unique_import_name("Quote.pdf", taken) == "Quote 3.pdf"
    assert ops.unique_import_name("new.pdf", taken) == "new.pdf"
    assert ops.unique_import_name("Plans", taken, is_dir=True) == "Plans 2"
    assert ops.unique_import_name("plans", {"plans"}) == "plans 2"            # no extension
    assert ops.unique_import_name("v1.2", {"v1.2"}, is_dir=True) == "v1.2 2"  # folders keep dots


def test_import_file_and_folder(ws, src):
    added = ops.import_files(get(ws, "Roof"), [src / "plan v1.2.pdf", src / "Quotes"])
    assert [f["target"] for f in added] == ["./Documents/plan v1.2.pdf", "./Documents/Quotes/a.pdf",
                                            "./Documents/Quotes/b.pdf", "./Documents/Quotes/Old/c.txt"]
    p = get(ws, "Roof")
    assert "\n## Project Files\n- [plan v1.2](<./Documents/plan v1.2.pdf>)\n- [a](<./Documents/Quotes/a.pdf>)\n" in p.body
    docs = p.dir / "Documents"
    assert (docs / "Quotes" / "Old" / "c.txt").read_text() == "C" and (docs / "plan v1.2.pdf").read_bytes() == b"P"
    assert not (docs / "Quotes" / ".DS_Store").exists() and not (docs / "Quotes" / ".git").exists()
    assert (src / "Quotes" / "a.pdf").exists()                                    # copied, not moved
    assert ops.resolve_file("./Documents/Quotes/a.pdf", base=p.dir) == (docs / "Quotes" / "a.pdf").resolve()
    with pytest.raises(ops.OpError):
        ops.resolve_file("./Documents/Quotes/a.pdf")                              # needs the project folder
    assert not [i for i in lint_workspace(ws) if i.code == "L014"]
    again = ops.import_files(get(ws, "Roof"), [src / "plan v1.2.pdf", src / "Quotes"])   # names taken
    assert [f["target"] for f in again][:2] == ["./Documents/plan v1.2 2.pdf", "./Documents/Quotes 2/a.pdf"]


def test_import_to_task_and_remove_keeps_copy(ws, src):
    added = ops.import_files(get(ws, "Roof"), [src / "Quotes" / "a.pdf"], task="1")
    assert added == [{"name": "a", "target": "./Documents/a.pdf", "kind": "file"}]
    p = get(ws, "Roof")
    assert "- [ ] Get quotes\n  - [a](<./Documents/a.pdf>)\n" in p.body
    ops.remove_task_file(p, "1", "1")
    assert (p.dir / "Documents" / "a.pdf").exists()                               # removing a link keeps the copy


def test_import_refuses_nothing_and_archived(ws, src, tmp_path):
    (tmp_path / "empty").mkdir()
    with pytest.raises(ops.OpError):
        ops.import_files(get(ws, "Roof"), [tmp_path / "empty"])
    with pytest.raises(ops.OpError):
        ops.import_files(get(ws, "Roof"), [tmp_path / "missing.pdf"])
    ops.set_status(get(ws, "Roof"), "archived", ws)
    with pytest.raises(ops.OpError):
        ops.import_files(get(ws, "Roof"), [src / "plan v1.2.pdf"])
    assert not (get(ws, "Roof").dir / "Documents" / "plan v1.2.pdf").exists()


def test_imported_files_move_with_their_task(ws, src):
    ops.import_files(get(ws, "Roof"), [src / "Quotes"], task="1")
    ops.import_files(get(ws, "Roof"), [src / "plan v1.2.pdf"], task="1")
    ops.add_file(get(ws, "Roof"), "./Documents/plan v1.2.pdf")                    # also linked by the project
    roof_docs = get(ws, "Roof").dir / "Documents"
    ops.archive_task(ws, get(ws, "Roof"), "1", dt.date(2026, 12, 11))
    a_docs = ws.archive().dir / "Documents"
    assert (a_docs / "Quotes" / "Old" / "c.txt").exists() and not (roof_docs / "Quotes").exists()
    assert (a_docs / "plan v1.2.pdf").exists() and (roof_docs / "plan v1.2.pdf").exists()   # still linked: copied
    ops.restore_task(ws, "1")                          # plan v1.2.pdf is the same file: no conflict
    assert (roof_docs / "Quotes" / "a.pdf").exists() and not (a_docs / "Quotes").exists()
    assert not (a_docs / "plan v1.2.pdf").exists()
    ops.move_task_to(ws, get(ws, "Roof"), "1", get(ws, "Shed"))
    shed_docs = get(ws, "Shed").dir / "Documents"
    assert (shed_docs / "Quotes" / "b.pdf").read_bytes() == b"B" and not (roof_docs / "Quotes").exists()
    assert ops.resolve_file("./Documents/Quotes/b.pdf", base=get(ws, "Shed").dir).exists()


def test_move_refuses_when_a_different_file_is_there(ws, src):
    ops.import_files(get(ws, "Roof"), [src / "Quotes" / "a.pdf"], task="1")
    ops.import_files(get(ws, "Shed"), [src / "Quotes" / "a.pdf"])
    (get(ws, "Shed").dir / "Documents" / "a.pdf").write_bytes(b"changed")
    with pytest.raises(ops.OpError):
        ops.move_task_to(ws, get(ws, "Roof"), "1", get(ws, "Shed"))
    assert get(ws, "Roof").tasks[0]["files"][0]["target"] == "./Documents/a.pdf"


def test_cli_file_import(ws, src):
    from typer.testing import CliRunner
    from projkit.cli import app as cli
    common = ["--root", str(ws.root), "--receipts", str(ws.receipts_root)]
    r = CliRunner().invoke(cli, ["file", "import", "Roof", str(src / "Quotes"), str(src / "plan v1.2.pdf")] + common)
    assert r.exit_code == 0, r.output
    assert "4 files copied" in r.output
    r = CliRunner().invoke(cli, ["file", "import", "Roof", str(src / "plan v1.2.pdf"), "--task", "1"] + common)
    assert r.exit_code == 0 and get(ws, "Roof").tasks[0]["files"][0]["target"] == "./Documents/plan v1.2 2.pdf"
    r = CliRunner().invoke(cli, ["file", "ls", "Roof", "--paths"] + common)
    assert str(get(ws, "Roof").dir / "Documents" / "Quotes" / "a.pdf") in r.output.replace("\n", "")
