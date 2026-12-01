"""Scheduled tasks: a task carries the date it's to be done; when that date comes it lands in Today and Week.
The same steps (and literals) are in ios/ProjKit/Sources/Checks/main.swift ("schedule: …")."""
import datetime as dt

import pytest
from fastapi.testclient import TestClient
from typer.testing import CliRunner

from projkit import ops
from projkit.project import Project, split_scheduled
from projkit.web.app import create_app
from projkit.workspace import Workspace

HX = {"HX-Request": "true"}
BODY = "\n## Tasks\n- [ ] Mow the lawn <!-- task:ab12cd34 -->\n  - Front and back\n- [x] Buy seed\n"
D = dt.date(2026, 12, 1)


def test_marker_parse_and_byte_exact_ops():
    assert split_scheduled("Mow <!-- scheduled:2026-12-05 -->") == ("Mow", "2026-12-05", False)
    assert split_scheduled("Mow <!-- scheduled:2026-12-05 added -->") == ("Mow", "2026-12-05", True)
    assert split_scheduled("Plain") == ("Plain", None, False)
    b = ops.body_set_task_scheduled(BODY, 0, "2026-12-05")
    assert b == ("\n## Tasks\n- [ ] Mow the lawn <!-- scheduled:2026-12-05 --> <!-- task:ab12cd34 -->\n"
                 "  - Front and back\n- [x] Buy seed\n")
    t = Project(dir=None, body=b).tasks
    assert [(x["text"], x["scheduled"], x["scheduled_added"], x["id"]) for x in t] == [
        ("Mow the lawn", "2026-12-05", False, "ab12cd34"), ("Buy seed", None, False, None)]
    b = ops.body_set_task_reminder(b, 0, "2026-12-05T09:00")           # reminder goes after it
    assert "- [ ] Mow the lawn <!-- scheduled:2026-12-05 --> <!-- reminder:2026-12-05T09:00 --> <!-- task:ab12cd34 -->\n" in b
    b = ops.body_edit_task(b, 0, "Mow the lawns")                       # edit keeps both
    assert "- [ ] Mow the lawns <!-- scheduled:2026-12-05 --> <!-- reminder:2026-12-05T09:00 --> <!-- task:ab12cd34 -->\n" in b
    b = ops.body_set_task_scheduled(b, 0, "2026-12-05", added=True)
    assert "- [ ] Mow the lawns <!-- scheduled:2026-12-05 added --> <!-- reminder:2026-12-05T09:00 --> <!-- task:ab12cd34 -->\n" in b
    b = ops.body_set_task_archived(b, 0, "2026-12-06", "House")
    assert ("- [ ] Mow the lawns <!-- scheduled:2026-12-05 added --> <!-- reminder:2026-12-05T09:00 -->"
            " <!-- archived:2026-12-06 from:House --> <!-- task:ab12cd34 -->\n") in b
    assert Project(dir=None, body=b).tasks[0]["scheduled"] == "2026-12-05"
    b = ops.body_set_task_archived(b, 0, None, None)
    b = ops.body_set_task_reminder(b, 0, None)
    b = ops.body_set_task_scheduled(b, 0, None)                         # clear, keeping the id
    assert b.startswith("\n## Tasks\n- [ ] Mow the lawns <!-- task:ab12cd34 -->\n  - Front and back\n")
    with pytest.raises(ops.OpError):
        ops.body_set_task_scheduled(BODY, 0, "tomorrow")


def test_schedule_label():
    assert ops.schedule_label("2026-12-01", D) == "Today"
    assert ops.schedule_label("2026-12-02", D) == "Tomorrow"
    assert ops.schedule_label("2026-12-05", D) == "Sat, Dec 5"
    assert ops.schedule_label("2027-01-04", D) == "Mon, Jan 4, 2027"


@pytest.fixture
def ws(tmp_path, monkeypatch):
    root = tmp_path / "Projects"
    (root / "House").mkdir(parents=True)
    (root / "1 - Template").mkdir()
    monkeypatch.setattr(ops, "tag_file", lambda p, tag="receipt": None)
    return Workspace(root, tmp_path / "Receipts")


def texts(p):
    return [t["text"] for t in p.tasks] if p else []


def test_schedule_deliver_and_remove(ws):
    p = ops.new_project(ws, "Garden", "House")
    for t in ("Mow", "Weed", "Plant bulbs", "Rake"):
        ops.add_task(p, t)
    with pytest.raises(ops.OpError):
        ops.set_task_schedule(ws, Project.load(p.dir), "Mow", "2026-11-30", today=D)   # in the past
    with pytest.raises(ops.OpError):
        ops.set_task_schedule(ws, Project.load(p.dir), "Mow", "2026-02-30", today=D)   # no such date
    ops.add_task(ops.ensure_today(ws), "Call bank", ws)
    with pytest.raises(ops.OpError):                                                # only a project's tasks
        ops.set_task_schedule(ws, ws.today(), "1", "2026-12-05", today=D)
    ops.remove_task(ws.today(), "1", ws)
    ops.remove_task(ws.week(), "1", ws)

    t = ops.set_task_schedule(ws, Project.load(p.dir), "Mow", "2026-12-03", today=D)
    assert (t["scheduled"], t["scheduled_added"]) == ("2026-12-03", False)
    ops.set_task_schedule(ws, Project.load(p.dir), "Weed", "2026-12-05", today=D)
    assert ops.deliver_scheduled(ws, D) == 0 and texts(ws.today()) == []           # not yet

    assert ops.deliver_scheduled(ws, dt.date(2026, 12, 3)) == 1                     # Mow's day
    assert texts(ws.today()) == ["Mow"] and texts(ws.week()) == ["Mow"]
    mow = Project.load(p.dir).tasks[0]
    assert mow["scheduled_added"] and mow["id"] == ws.today().tasks[0]["id"] == ws.week().tasks[0]["id"]
    assert ops.deliver_scheduled(ws, dt.date(2026, 12, 3)) == 0                     # once only
    ops.remove_task(ws.today(), "Mow", ws)                                          # taken off Today: stays off
    assert ops.deliver_scheduled(ws, dt.date(2026, 12, 4)) == 0 and texts(ws.today()) == []

    assert ops.deliver_scheduled(ws, dt.date(2026, 12, 9)) == 1                     # Weed, days late
    assert texts(ws.today()) == ["Weed"] and texts(ws.week()) == ["Mow", "Weed"]
    t = ops.set_task_schedule(ws, Project.load(p.dir), "Weed", None, today=D)        # date removed: off both
    assert t["scheduled"] is None and texts(ws.today()) == [] and texts(ws.week()) == ["Mow"]

    t = ops.set_task_schedule(ws, Project.load(p.dir), "Plant", "2026-12-01", today=D)   # today: straight in
    assert t["scheduled_added"] and texts(ws.today()) == ["Plant bulbs"] and "Plant bulbs" in texts(ws.week())
    ops.set_task_schedule(ws, Project.load(p.dir), "Plant", "2026-12-08", today=D)       # moved later: off both
    assert texts(ws.today()) == [] and "Plant bulbs" not in texts(ws.week())
    assert Project.load(p.dir).tasks[2]["scheduled"] == "2026-12-08"

    ops.set_task(Project.load(p.dir), "Rake", True, ws)                              # done tasks can't be scheduled
    with pytest.raises(ops.OpError):
        ops.set_task_schedule(ws, Project.load(p.dir), "Rake", "2026-12-05", today=D)
    ops.set_task(Project.load(p.dir), "Plant", True, ws)                             # nor delivered
    assert ops.deliver_scheduled(ws, dt.date(2026, 12, 9)) == 0

    q = ops.new_project(ws, "Shed", "House")
    ops.add_task(q, "Paint")
    ops.set_task_schedule(ws, Project.load(q.dir), "Paint", "2026-12-02", today=D)
    ops.close(ws, Project.load(q.dir))                                               # closed projects are skipped
    assert ops.deliver_scheduled(ws, dt.date(2026, 12, 9)) == 0


def test_web_and_cli(ws, monkeypatch):
    p = ops.new_project(ws, "Garden", "House")
    ops.add_task(p, "Mow")
    ops.add_task(p, "Weed")
    tomorrow = (dt.date.today() + dt.timedelta(days=1)).isoformat()
    c = TestClient(create_app(ws))
    r = c.get(f"/p/Garden/tasks?schedule=1")
    assert r.status_code == 200 and 'type="date"' in r.text
    r = c.post("/p/Garden/tasks/1/schedule", data={"day": tomorrow}, headers=HX)
    assert r.status_code == 200 and "Scheduled Tomorrow" in r.text
    assert Project.load(p.dir).tasks[0]["scheduled"] == tomorrow
    r = c.post("/p/Garden/tasks/2/schedule", data={"day": dt.date.today().isoformat()}, headers=HX)
    assert r.status_code == 200 and texts(ws.today()) == ["Weed"]
    r = c.post("/p/Garden/tasks/2/schedule/clear", headers=HX)
    assert r.status_code == 200 and texts(ws.today()) == [] and texts(ws.week()) == []
    r = c.post("/p/Garden/tasks/1/schedule", data={"day": "2000-01-01"}, headers=HX)
    assert r.status_code == 400

    from projkit.cli import app
    run = CliRunner()
    r = run.invoke(app, ["task", "schedule", "Garden", "Weed", "today", "--root", str(ws.root)])
    assert r.exit_code == 0 and "scheduled" in r.output, r.output
    assert texts(ws.today()) == ["Weed"]
    r = run.invoke(app, ["task", "ls", "Garden", "--root", str(ws.root)])
    assert "Tomorrow" in r.output and "Today" in r.output, r.output
    r = run.invoke(app, ["task", "schedule", "Garden", "Weed", "--clear", "--root", str(ws.root)])
    assert r.exit_code == 0 and texts(ws.today()) == [], r.output
    r = run.invoke(app, ["tasks", "schedule", "1", "+3", "--root", str(ws.root)])
    assert r.exit_code == 0, r.output
    assert Project.load(p.dir).tasks[0]["scheduled"] == (dt.date.today() + dt.timedelta(days=3)).isoformat()


def test_web_open_tasks(ws):
    p = ops.new_project(ws, "Garden", "House")
    ops.add_task(p, "Mow")
    c = TestClient(create_app(ws))
    r = c.get("/tasks/list?form=schedule&pick=Garden:1")
    assert r.status_code == 200 and 'name="day"' in r.text
    r = c.post("/tasks/schedule", data={"pick": "Garden:1", "day": dt.date.today().isoformat()}, headers=HX)
    assert r.status_code == 200 and "Scheduled Today" in r.text and texts(ws.today()) == ["Mow"]
    r = c.post("/tasks/schedule/clear", data={"pick": "Garden:1"}, headers=HX)
    assert r.status_code == 200 and texts(ws.today()) == [] and Project.load(p.dir).tasks[0]["scheduled"] is None
