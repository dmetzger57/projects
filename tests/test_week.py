"""Week list: Today's tasks land here too, finished ones drop off, pinned ones stay on top.
The same steps are in ios/ProjKit/Sources/Checks/main.swift ("week: …")."""
import pytest

from projkit import ops
from projkit.lint import lint_workspace
from projkit.project import Project
from projkit.workspace import Workspace


@pytest.fixture
def ws(tmp_path, monkeypatch):
    root = tmp_path / "Projects"
    (root / "House").mkdir(parents=True)
    (root / "1 - Template").mkdir()
    monkeypatch.setattr(ops, "tag_file", lambda p, tag="receipt": None)
    return Workspace(root, tmp_path / "Receipts")


def texts(ws):
    return [t["text"] for t in ws.week().tasks]


def test_today_feeds_week_and_finished_tasks_drop_off(ws):
    p = ops.new_project(ws, "Roof", "House")
    for t in ("Get quotes", "Hire roofer", "Buy tarp", "Sweep"):
        ops.add_task(p, t)
    ops.copy_to_today(ws, Project.load(p.dir), "Get quotes")       # from a project, via Today
    ops.add_task(ops.ensure_today(ws), "Call bank", ws)              # straight into Today
    assert texts(ws) == ["Get quotes", "Call bank"]
    today = {t["text"]: t["id"] for t in ws.today().tasks}
    assert [t["id"] for t in ws.week().tasks] == [today["Get quotes"], today["Call bank"]]
    assert ops.copy_to_week(ws, Project.load(p.dir), "Get quotes")[1] is False   # no duplicates
    ops.copy_to_week(ws, Project.load(p.dir), "Hire roofer")        # straight from a project
    ops.copy_to_week(ws, Project.load(p.dir), "Buy tarp")
    ops.add_task(ws.week(), "Plan the week", ws)                     # straight into Week: gets an id
    assert texts(ws) == ["Get quotes", "Call bank", "Hire roofer", "Buy tarp", "Plan the week"]
    assert ws.week().tasks[-1]["id"] and ops.week_ids(ws) >= set(today.values())
    with pytest.raises(ops.OpError):
        ops.copy_to_week(ws, ws.week(), "1")

    ops.set_task(ws.today(), "Get quotes", True, ws)                 # done in Today: off the Week list
    assert texts(ws) == ["Call bank", "Hire roofer", "Buy tarp", "Plan the week"]
    assert Project.load(p.dir).tasks[-1]["done"] is True             # and done in its project
    ops.set_task(ws.week(), "Hire roofer", True, ws)                 # done in Week: off it, done in Roof
    assert texts(ws) == ["Call bank", "Buy tarp", "Plan the week"]
    assert [t["done"] for t in Project.load(p.dir).tasks if t["text"] == "Hire roofer"] == [True]
    ops.remove_task(Project.load(p.dir), "Buy tarp", ws)             # deleted from its project
    assert texts(ws) == ["Call bank", "Plan the week"]
    ops.remove_task(ws.today(), "Call bank", ws)                     # off Today: still this week's
    assert texts(ws) == ["Call bank", "Plan the week"]

    ops.copy_to_week(ws, Project.load(p.dir), "Sweep")
    ops.archive_task(ws, Project.load(p.dir), "Sweep")               # archived: off the list
    assert texts(ws) == ["Call bank", "Plan the week"]

    q = ops.new_project(ws, "Shed", "House")
    ops.add_task(q, "Fix door")
    ops.copy_to_week(ws, Project.load(q.dir), "Fix door")
    ops.close(ws, Project.load(q.dir))                               # project closed: off the list
    assert texts(ws) == ["Call bank", "Plan the week"]

    with pytest.raises(ops.OpError):                                 # done tasks don't go on it
        ops.copy_to_week(ws, Project.load(p.dir), "Hire roofer")
    assert not [i for i in lint_workspace(ws) if i.severity == "error"]
    assert "0 - Week" not in ws.areas() and all(not ws.is_week(x) for x in ws.projects())


def test_prune_catches_changes_made_elsewhere(ws):
    p = ops.new_project(ws, "Roof", "House")
    ops.add_task(p, "Get quotes")
    ops.copy_to_week(ws, Project.load(p.dir), "1")
    q = Project.load(p.dir)
    q.body = ops.body_set_task(q.body, 0, True)                      # ticked by hand, no sync
    q.save()
    assert texts(ws) == ["Get quotes"]
    assert [t["text"] for t in ops.week_list(ws).tasks] == []


PINNED = ("---\nformat: 1\ntitle: Week\narea: Week\nstatus: active\npinned:\n  - \"cc33cc33\"\n---\n\n## Tasks\n"
          "- [ ] C <!-- task:cc33cc33 -->\n- [ ] A <!-- task:aa11aa11 -->\n- [ ] B <!-- task:bb22bb22 -->\n")


def test_pin_sort_move_byte_exact(ws):
    w = ops.ensure_week(ws)
    for t in ("Banana", "apple", "Cherry"):
        ops.add_task(w, t, ws)
        w = ws.week()
    ids = {t["text"]: t["id"] for t in w.tasks}
    ops.pin_week_task(ws, "Cherry")                                  # pinned: to the very top
    assert texts(ws) == ["Cherry", "Banana", "apple"] and ops.week_pinned(ws.week()) == [ids["Cherry"]]
    ops.sort_week(ws, "name")                                        # pinned ones keep their place
    assert texts(ws) == ["Cherry", "apple", "Banana"]
    ops.move_week_task(ws, "Banana", 1)                              # can't go above a pinned task
    assert texts(ws) == ["Cherry", "Banana", "apple"]
    ops.pin_week_task(ws, "apple")
    assert texts(ws) == ["apple", "Cherry", "Banana"]
    assert ops.week_pinned(ws.week()) == [ids["apple"], ids["Cherry"]]
    ops.move_week_task(ws, "Banana", 1)                              # still not above the pinned
    assert texts(ws) == ["apple", "Cherry", "Banana"]
    ops.move_week_task(ws, "Cherry", 1)                              # pinned ones reorder among themselves
    assert texts(ws) == ["Cherry", "apple", "Banana"]
    assert ops.week_pinned(ws.week()) == [ids["Cherry"], ids["apple"]]
    ops.pin_week_task(ws, "Cherry", False)                           # unpinned: just below the pinned
    assert texts(ws) == ["apple", "Cherry", "Banana"] and ops.week_pinned(ws.week()) == [ids["apple"]]
    ops.set_task(ws.week(), "apple", True, ws)                       # done: off the list and unpinned
    assert texts(ws) == ["Cherry", "Banana"] and ops.week_pinned(ws.week()) == []
    assert (ws.week_dir / "README.md").read_text().count("pinned: []") == 1

    (ws.week_dir / "README.md").write_text(PINNED.replace("pinned:\n  - \"cc33cc33\"\n", ""))
    ops.pin_week_task(ws, "C")                                       # same bytes as Swift writes
    assert (ws.week_dir / "README.md").read_text() == PINNED


def test_sort_by_project(ws):
    a = ops.new_project(ws, "Zebra", "House")
    b = ops.new_project(ws, "Attic", "House")
    ops.add_task(a, "Z1")
    ops.add_task(b, "A1")
    ops.add_task(ops.ensure_week(ws), "Loose", ws)
    ops.copy_to_week(ws, Project.load(a.dir), "Z1")
    ops.copy_to_week(ws, Project.load(b.dir), "A1")
    ops.sort_week(ws, "project")                                     # A–Z by project, no project last
    assert texts(ws) == ["A1", "Z1", "Loose"]
    with pytest.raises(ops.OpError):
        ops.sort_week(ws, "date")


def test_web_week_page(ws):
    from fastapi.testclient import TestClient
    from projkit.web.app import create_app
    p = ops.new_project(ws, "Roof", "House")
    ops.add_task(p, "Get quotes")
    ops.add_task(p, "Buy tarp")
    c, hx = TestClient(create_app(ws)), {"HX-Request": "true"}
    assert "📅 In Week" in c.post("/p/Roof/tasks/1/today", headers=hx).text      # via Today
    c.post("/p/Roof/tasks/2/week", headers=hx)                                     # 📅 on a project task
    c.post("/p/0 - Today/tasks", data={"text": "Call bank"}, headers=hx)           # added to Today
    page = c.get("/week").text
    nav = [page.index(f'href="{u}" class=') for u in ("/today", "/week", "/", "/tasks", "/ideas", "/archive")]
    assert nav == sorted(nav) and "This week’s tasks" in page and "from Roof" in page
    assert texts(ws) == ["Get quotes", "Buy tarp", "Call bank"]
    assert "pinned" in c.post("/week/3/pin", data={"on": 1}, headers=hx).text
    c.post("/week/sort", data={"by": "name"}, headers=hx)
    assert texts(ws) == ["Call bank", "Buy tarp", "Get quotes"]
    c.post("/p/0 - Week/tasks/1/move", data={"to": 3}, headers=hx)                 # pinned: stays on top
    assert texts(ws) == ["Call bank", "Buy tarp", "Get quotes"]
    c.post("/p/0 - Week/tasks/2/toggle", headers=hx)                               # done: off the list
    assert texts(ws) == ["Call bank", "Get quotes"]
    c.post("/p/Roof/tasks/1/delete", headers=hx)                                   # deleted in its project
    assert texts(ws) == ["Call bank"]
