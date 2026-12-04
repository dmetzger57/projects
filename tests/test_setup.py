"""First run: setting up an empty or missing projects folder, areas, and no side effects before setup.
Same steps as ios/ProjKit/Sources/Checks/main.swift ("setup: empty folder becomes a workspace; areas")."""
import datetime as dt
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from typer.testing import CliRunner

from projkit import ops
from projkit.cli import app
from projkit.web.app import create_app
from projkit.workspace import INTERNAL_RECEIPTS_DIR, Workspace

HX = {"HX-Request": "true"}


def test_setup_empty_folder_and_areas(tmp_path: Path, monkeypatch):
    monkeypatch.setattr(ops, "tag_file", lambda p, tag="receipt": None)
    ws = Workspace(tmp_path, tmp_path / INTERNAL_RECEIPTS_DIR)
    assert ws.needs_setup
    ops.set_up_workspace(ws, ["Home", "Personal", " ", "home"], receipts_inside=True)
    assert not ws.needs_setup
    assert ws.areas() == ["Home", "Personal"]               # reserved "3 - Receipts" is not an area
    assert ws.internal_receipts_dir.is_dir()
    assert ws.template().title == "Project"
    assert ops.ideas(ws) == []
    ops.set_up_workspace(ws, ["Work"], receipts_inside=False)   # idempotent, adds new areas
    assert ws.areas() == ["Home", "Personal", "Work"]
    p = ops.new_project(ws, "Garden", "Home")
    assert p.section("Description") == ""
    ops.save_receipt(ws, p, b"%PDF", "pdf", "Seeds", amount=4, date=dt.date(2026, 11, 3))
    assert ws.find("Garden")[0].receipts[0]["path"] == "2026/2026-11-03 Seeds.pdf"
    threw = 0
    for bad in ["home", "4 - Stuff", "a/b", ""]:
        try:
            ops.new_area(ws, bad)
        except ops.OpError:
            threw += 1
    assert threw == 4, "bad area names rejected"


def test_template_text_matches_swift():
    swift = (Path(__file__).parent.parent / "ios/ProjKit/Sources/ProjKitCore/Ops.swift").read_text()
    block = swift.split('static let templateReadme = """\n', 1)[1].split('\n    """', 1)[0]
    assert "\n".join(l[4:] for l in block.splitlines()) + "\n" == ops.TEMPLATE_README


def test_missing_folder_is_not_created_by_reads(tmp_path: Path):
    ws = Workspace(tmp_path / "Projects", tmp_path / "Receipts")
    assert ws.needs_setup
    for fn in (ops.today_list, ops.week_list, ops.ensure_archive):
        with pytest.raises(ops.OpError, match="proj init"):
            fn(ws)
    with pytest.raises(ops.OpError, match="proj init"):
        ops.add_idea(ws, "Greenhouse")                       # was a FileNotFoundError traceback
    with pytest.raises(ops.OpError):
        ops.new_area(ws, "Home")
    assert not ws.root.exists()
    ops.set_up_workspace(ws, ["Home"])                       # creates the folder itself
    assert ws.areas() == ["Home"]


def test_cli_init_and_area(tmp_path: Path, monkeypatch):
    root = tmp_path / "Projects"
    monkeypatch.setenv("PROJ_RECEIPTS", str(tmp_path / "Receipts"))
    cli = CliRunner()
    r = cli.invoke(app, ["ls", "--root", str(root)])
    assert r.exit_code == 1 and "proj init" in r.output and not root.exists()
    r = cli.invoke(app, ["init", "--root", str(root)])
    assert r.exit_code == 0, r.output
    ws = Workspace(root, tmp_path / "Receipts")
    assert ws.areas() == ["Home", "Personal", "Work"] and ws.template_dir.is_dir()
    assert cli.invoke(app, ["area", "add", "Garden", "--root", str(root)]).exit_code == 0
    r = cli.invoke(app, ["area", "add", "garden", "--root", str(root)])
    assert r.exit_code == 1 and "already exists" in r.output
    assert cli.invoke(app, ["init", "-a", "Travel", "--receipts-inside", "--root", str(root)]).exit_code == 0
    assert "Travel" in ws.areas() and ws.internal_receipts_dir.is_dir()
    r = cli.invoke(app, ["new", "Fence", "--area", "Home", "--root", str(root)])
    assert r.exit_code == 0 and ws.find("Fence")


def test_web_setup_page_and_add_area(tmp_path: Path):
    ws = Workspace(tmp_path / "Projects", tmp_path / "Receipts")
    c = TestClient(create_app(ws))
    for url in ("/", "/today", "/week", "/new", "/ideas"):
        r = c.get(url, follow_redirects=False)
        assert r.status_code == 303 and r.headers["location"] == "/setup", url
    assert c.get("/setup").status_code == 200 and not ws.root.exists()
    r = c.post("/setup", data={"areas": "Home\nGarden", "receipts_inside": "1"}, headers=HX)
    assert r.status_code == 204 and r.headers["HX-Redirect"] == "/"
    assert ws.areas() == ["Garden", "Home"] and ws.receipts_root == ws.internal_receipts_dir
    page = c.get("/").text
    assert "Add area" in page and "Garden" in page
    assert c.post("/area/new", data={"name": "Work"}, headers=HX).status_code == 204
    assert c.post("/area/new", data={"name": "work"}, headers=HX).status_code == 400
    assert ws.areas() == ["Garden", "Home", "Work"]
    assert c.get("/setup", follow_redirects=False).status_code == 303
