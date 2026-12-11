"""Mutating operations on projects. Shared by the CLI and the web UI."""
from __future__ import annotations

import datetime as dt
import itertools
import plistlib
import re
import shutil
import subprocess
from dataclasses import dataclass, field
from pathlib import Path

from ruamel.yaml.comments import CommentedMap, CommentedSeq
from ruamel.yaml.scalarstring import DoubleQuotedScalarString

from .project import (ARCHIVED, archived_message, FILE_RE, split_task_text, split_archived, split_reminder, split_scheduled, FORMAT_VERSION, ProjectError, README, STATUSES, COMPLETED_ON_HOLD, URL_SCHEME_RE, Project, file_line_indices,
                      parse_file_line, section_bounds, task_blocks, task_file_indices, task_line_indices,
                      task_note_indices, PHOTO_DIR, parse_photo_line, photo_line_indices, task_photo_indices)
from .workspace import ARCHIVE_DIR, BACKLOG_STEM, OVERVIEW_STEM, TODAY_DIR, WEEK_DIR, Workspace

RECEIPT_TAG = "receipt"
_BAD_NAME = re.compile(r'[/:\x00]')


class OpError(ProjectError):
    pass


def _today() -> dt.date:
    return dt.date.today()


def _check_name(name: str) -> str:
    name = name.strip()
    if not name or name.startswith(".") or _BAD_NAME.search(name):
        raise OpError(f"invalid name: {name!r}")
    return name


def require_root(ws: Workspace) -> None:
    """Refuses to write into a projects folder that doesn't exist (instead of quietly creating it,
    e.g. at a mistyped --root)."""
    if not ws.root.is_dir():
        raise OpError(f"projects folder not found: {ws.root} (create it with `proj init`)")


# ---- workspace setup -----------------------------------------------------------
# Mirrors ProjKit `Ops.newArea` / `Ops.setUpWorkspace` (same template text, byte for byte).
TEMPLATE_README = """---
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


def new_area(ws: Workspace, name: str) -> Path:
    """Creates an area folder (names starting "<digits> - " are reserved for system folders)."""
    name = _check_name(name)
    if Workspace.is_reserved(name):
        raise OpError('area names can\'t start with a number and " - "')
    require_root(ws)
    if any(a.lower() == name.lower() for a in ws.areas()):
        raise OpError(f"area '{name}' already exists")
    d = ws.root / name
    d.mkdir()
    return d


def set_up_workspace(ws: Workspace, areas: list[str], receipts_inside: bool = False) -> None:
    """Makes an empty (or partial, or missing) folder into a projects workspace. Idempotent: existing
    items are left alone. With `receipts_inside`, creates `3 - Receipts` for receipts."""
    ws.root.mkdir(parents=True, exist_ok=True)
    tpl = ws.template_dir
    for d in (tpl, tpl / "Documents", tpl / "Receipts", ws.closed_dir):
        d.mkdir(exist_ok=True)
    readme = tpl / README
    if not readme.exists():
        readme.write_text(TEMPLATE_README, encoding="utf-8")
    backlog = ws.root / f"{BACKLOG_STEM}.md"
    if not backlog.exists():
        backlog.write_text("# Idea Backlog\n\n", encoding="utf-8")
    if receipts_inside:
        ws.internal_receipts_dir.mkdir(exist_ok=True)
    seen = {a.lower() for a in ws.areas()}
    for a in (x.strip() for x in areas):
        if a and a.lower() not in seen:
            seen.add(a.lower())
            new_area(ws, a)


def check_editable(p: Project) -> None:
    """Archived projects are read-only until they get another status: every op that changes a project
    checks first (its save refuses too). Mirrors ProjKit `Ops.checkEditable`."""
    if p.archived:
        raise OpError(archived_message(p))


def _check_link_editable(ws: Workspace, task_id: str) -> None:
    """A Today or Week copy can't be ticked while its original is in an archived project."""
    for q in ws.projects():
        if q.archived and not q.parse_error and any(t["id"] == task_id for t in q.tasks):
            raise OpError(archived_message(q))


def _seq(p: Project, key: str) -> CommentedSeq:
    if not isinstance(p.meta.get(key), list):
        p.meta[key] = CommentedSeq()
    return p.meta[key]


# ---- project lifecycle -----------------------------------------------------
def new_project(ws: Workspace, title: str, area: str, status: str = "active") -> Project:
    title, area = _check_name(title), _check_name(area)
    if status not in STATUSES or status == "closed":
        raise OpError(f"invalid status for a new project: {status}")
    area_dir = ws.root / area
    if not area_dir.is_dir():
        raise OpError(f"area '{area}' does not exist (existing: {', '.join(ws.areas())})")
    d = area_dir / title
    # names are unique across areas: '2 - Closed' is flat and lookups are by name
    clash = [p for p in ws.projects() if p.folder_name.lower() == title.lower()]
    if d.exists() or clash:
        where = clash[0].dir.parent.name if clash else area
        raise OpError(f"a project named '{title}' already exists in '{where}'")

    tpl = ws.template()
    d.mkdir()
    try:
        # copy template folder structure / extra files (not its README or legacy pages)
        if tpl is not None:
            for c in tpl.dir.iterdir():
                if c.name.startswith(".") or c.name == README or c.suffix == ".pages":
                    continue
                (shutil.copytree if c.is_dir() else shutil.copy2)(c, d / c.name)
        for req in ("Documents", "Receipts"):
            (d / req).mkdir(exist_ok=True)

        meta = CommentedMap()
        meta["format"] = FORMAT_VERSION
        meta["title"] = title
        meta["area"] = area
        meta["status"] = status
        meta["created"] = _today()
        meta["closed"] = None
        meta["tags"] = CommentedSeq()
        meta["goals"] = CommentedSeq()
        meta["links"] = CommentedSeq()
        meta["receipts"] = CommentedSeq()
        p = Project(dir=d, meta=meta, body=_template_body(tpl))
        add_note(p, "Project created", save=False)
        p.save()
        return p
    except BaseException:
        shutil.rmtree(d, ignore_errors=True)
        raise


def _template_body(tpl: Project | None) -> str:
    """Template section headings with placeholders, Notes emptied."""
    if tpl is None or tpl.legacy or tpl.parse_error:
        return "\n## Description\n\n## Project Files\n\n## Notes\n"
    out, skip = [], False
    for ln in tpl.body.splitlines():
        if ln.startswith("## "):
            skip = ln[3:].strip().lower() == "notes"
            out.append(ln)
            continue
        if not skip:
            out.append(ln)
    return "\n".join(out).rstrip() + "\n"


def rename(ws: Workspace, p: Project, new_title: str) -> Project:
    check_editable(p)
    new_title = _check_name(new_title)
    dst = p.dir.with_name(new_title)
    if dst.exists() and not dst.samefile(p.dir):
        raise OpError(f"'{dst}' already exists")
    old = p.dir.name
    p.meta["title"] = new_title
    p.save()
    tmp = p.dir.with_name(f".{p.dir.name}.renaming")
    p.dir.rename(tmp)
    tmp.rename(dst)
    retarget_archived(ws, old, new_title)
    retarget_overview(ws, old, new_title)
    return Project.load(dst)


def set_status(p: Project, status: str, ws: Workspace | None = None) -> None:
    """Any status but closed (use close/reopen). The only change an archived project takes; archiving
    one takes its tasks off the Week list (with `ws`), as closing does."""
    if status not in STATUSES or status == "closed":
        raise OpError("use close/reopen to change closed state" if status == "closed" else f"bad status {status}")
    if status == p.status:
        return
    p.meta["status"] = status
    p.save()
    if ws is not None and status == ARCHIVED:
        prune_week(ws)


def close(ws: Workspace, p: Project) -> Project:
    check_editable(p)
    if ws.is_in_closed(p):
        raise OpError("project is already closed")
    dst = ws.closed_dir / p.dir.name
    if dst.exists():
        raise OpError(f"'{dst}' already exists")
    ws.closed_dir.mkdir(exist_ok=True)
    p.meta["area"] = p.area or ws.location_area(p)
    p.meta["status"] = "closed"
    p.meta["closed"] = _today()
    add_note(p, "Project closed", save=False)
    p.save()
    p.dir.rename(dst)
    prune_week(ws)                           # its tasks leave the Week list
    return Project.load(dst)


def reopen(ws: Workspace, p: Project, area: str | None = None) -> Project:
    if not ws.is_in_closed(p):
        raise OpError("project is not closed")
    area = _check_name(area or p.area or "")
    area_dir = ws.root / area
    if not area_dir.is_dir():
        raise OpError(f"area '{area}' does not exist")
    dst = area_dir / p.dir.name
    if dst.exists():
        raise OpError(f"'{dst}' already exists")
    p.meta["area"] = area
    p.meta["status"] = "active"
    p.meta["closed"] = None
    add_note(p, "Project reopened", save=False)
    p.save()
    p.dir.rename(dst)
    return Project.load(dst)


def move_to_trash(path: Path) -> None:
    """Moves a file or folder to the Trash (iCloud Drive's Recently Deleted for iCloud folders)."""
    tool = Path("/usr/bin/trash")                    # macOS 14+: the Finder's own trashing, Put Back included
    if tool.exists():
        r = subprocess.run([str(tool), str(path)], capture_output=True, text=True)
        if r.returncode != 0 or path.exists():
            raise OpError(f"couldn't move '{path.name}' to the Trash: {(r.stderr or r.stdout).strip() or 'unknown error'}")
        return
    trash = Path.home() / ".Trash"
    if not trash.is_dir():
        raise OpError("there is no Trash on this computer; delete the folder by hand")
    dst = trash / path.name
    n = 2
    while dst.exists():
        dst = trash / f"{path.name} {n}"
        n += 1
    shutil.move(str(path), dst)


def delete_project(ws: Workspace, p: Project, trash=None) -> None:
    """Moves a project's folder to the Trash (open or closed), takes its tasks' copies off Today and Week and
    drops it from the overview's manual order. Archived tasks keep their history. Mirrors Ops.deleteProject."""
    if p.dir.resolve() not in {q.dir.resolve() for q in ws.projects()}:
        raise OpError("only projects can be deleted")       # not Today, Week, the Archive, the Template, an area…
    check_editable(p)
    ids = set() if p.legacy or p.parse_error else {t["id"] for t in p.tasks if t["id"]}
    (trash or move_to_trash)(p.dir)
    _drop_from_today(ws, ids)
    _drop_from_week(ws, ids)
    forget_in_overview(ws, p.dir.name)


def forget_in_overview(ws: Workspace, name: str) -> None:
    """Takes a deleted project out of the overview's manual order."""
    if not overview_path(ws).exists():
        return
    ov = overview(ws)
    order = {a: [n for n in names if n.lower() != name.lower()] for a, names in ov.order.items()}
    if order != ov.order:
        ov.order = {a: names for a, names in order.items() if names}
        _write_overview(ws, ov)


# ---- notes -----------------------------------------------------------------
def add_note(p: Project, text: str, date: dt.date | None = None, save: bool = True) -> None:
    """Append `- text` under `### date` in `## Notes` (creating either if needed)."""
    date = date or _today()
    head = f"### {date.isoformat()}"
    bullet = "\n".join(("- " if i == 0 else "  ") + ln for i, ln in enumerate(text.strip().splitlines()))
    lines = p.body.rstrip("\n").splitlines()

    notes_i = next((i for i, l in enumerate(lines) if l.strip().lower() == "## notes"), None)
    if notes_i is None:
        lines += ["", "## Notes"]
        notes_i = len(lines) - 1
    end = next((i for i in range(notes_i + 1, len(lines)) if lines[i].startswith("## ")), len(lines))
    head_i = next((i for i in range(notes_i + 1, end) if lines[i].strip() == head), None)
    if head_i is None:
        # insert new date heading at the end of the Notes section
        while end > notes_i + 1 and not lines[end - 1].strip():
            end -= 1
        block = ([""] if end > notes_i + 1 else []) + [head, bullet]
        lines[end:end] = block
    else:
        sub_end = next((i for i in range(head_i + 1, end) if lines[i].startswith("#")), end)
        while sub_end > head_i + 1 and not lines[sub_end - 1].strip():
            sub_end -= 1
        lines[sub_end:sub_end] = [bullet]
    p.body = "\n".join(lines) + "\n"
    if save:
        p.save()


# ---- goals -----------------------------------------------------------------
def _goal_index(p: Project, ref: str) -> int:
    goals = p.goals
    if ref.isdigit():
        i = int(ref) - 1
        if 0 <= i < len(goals):
            return i
        raise OpError(f"no goal #{ref} (project has {len(goals)})")
    hits = [i for i, g in enumerate(goals) if ref.lower() in str(g.get("text", "")).lower()]
    if len(hits) != 1:
        raise OpError(f"goal reference '{ref}' matches {len(hits)} goals")
    return hits[0]


def add_goal(p: Project, text: str) -> None:
    _seq(p, "goals").append(CommentedMap(text=text.strip(), done=False))
    p.save()


def set_goal(p: Project, ref: str, done: bool) -> dict:
    g = p.meta["goals"][_goal_index(p, ref)]
    g["done"] = done
    if done:
        g["done_on"] = _today()
    elif "done_on" in g:
        del g["done_on"]
    p.save()
    return g


def edit_goal(p: Project, ref: str, text: str) -> dict:
    """Replaces the goal's text (one line), keeping its done mark and done_on."""
    t = " ".join(text.replace("\r", "\n").split("\n")).strip()
    if not t:
        raise OpError("goal text is empty")
    g = p.meta["goals"][_goal_index(p, ref)]
    g["text"] = t
    p.save()
    return g


def remove_goal(p: Project, ref: str) -> dict:
    g = p.meta["goals"].pop(_goal_index(p, ref))
    p.save()
    return g


# ---- links -----------------------------------------------------------------
def add_link(p: Project, url: str, title: str | None = None) -> None:
    if not re.match(r"^[a-z][a-z0-9+.-]*://", url, re.I):
        raise OpError(f"not a URL: {url}")
    _seq(p, "links").append(CommentedMap(title=title or url, url=url))
    p.save()


def remove_link(p: Project, index: int) -> dict:
    links = _seq(p, "links")
    if not 0 <= index < len(links):
        raise OpError(f"no link #{index + 1}")
    l = links.pop(index)
    p.save()
    return l


# ---- body sections ---------------------------------------------------------
EDITABLE_SECTIONS = ("Description", "Project Files")


def set_section(p: Project, heading: str, text: str) -> None:
    """Replace the content of `## heading` (created before Notes if missing)."""
    if heading not in EDITABLE_SECTIONS:
        raise OpError(f"section '{heading}' is not editable")
    text = text.replace("\r\n", "\n").strip()
    if any(ln.startswith("## ") for ln in text.splitlines()):
        raise OpError("section text may not contain '## ' headings")
    lines = p.body.rstrip("\n").splitlines()
    start = next((i for i, l in enumerate(lines) if l.startswith("## ") and l[3:].strip().lower() == heading.lower()), None)
    new = [f"## {heading}"] + (text.splitlines() if text else []) + [""]
    if start is None:
        notes = next((i for i, l in enumerate(lines) if l.strip().lower() == "## notes"), len(lines))
        if notes and lines[notes - 1].strip():
            new.insert(0, "")
        lines[notes:notes] = new
    else:
        end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")), len(lines))
        lines[start:end] = new if end < len(lines) else new[:-1]
    p.body = "\n".join(lines).rstrip("\n") + "\n"
    if not p.body.startswith("\n"):
        p.body = "\n" + p.body
    p.save()


# ---- tasks (## Tasks section, GitHub task-list syntax) --------------------
# Kept byte-identical with ios/ProjKit ReadmeBody task functions; both test suites
# assert the same expected output.

def _clean_task(text: str) -> str:
    t = " ".join(text.replace("\r", "\n").split("\n")).strip()
    if not t:
        raise OpError("task text is empty")
    return t


def _task_suffix(task_id: str | None) -> str:
    return f" <!-- task:{task_id} -->" if task_id else ""


def body_add_task(body: str, text: str, task_id: str | None = None) -> str:
    return body_add_task_block(body, [f"- [ ] {_clean_task(text)}{_task_suffix(task_id)}"])


def body_add_task_block(body: str, block: list[str]) -> str:
    """Adds a task line (block[0]) with its detail lines after the last task."""
    lines = body.rstrip("\n").split("\n")
    bullet = block[0]
    b = section_bounds(lines, "Tasks")
    if b is None:
        notes = next((i for i, l in enumerate(lines) if l.strip().lower() == "## notes"), len(lines))
        new = ["## Tasks", *block] + ([""] if notes < len(lines) else [])
        if notes > 0 and lines[notes - 1].strip():
            new.insert(0, "")
        lines[notes:notes] = new
    else:
        blocks = task_blocks(lines)
        if blocks:
            pos = blocks[-1][1]          # after the last task's detail lines (attachments stay with it)
        else:
            pos = b[1]
            while pos > b[0] + 1 and not lines[pos - 1].strip():
                pos -= 1
        lines[pos:pos] = block
    return "\n".join(lines) + "\n"


def _task_blocks(lines: list[str]) -> list[tuple[int, int]]:
    return task_blocks(lines)


def _task_line(body: str, index: int) -> tuple[list[str], int]:
    lines = body.rstrip("\n").split("\n")
    idx = task_line_indices(lines)
    if not 0 <= index < len(idx):
        raise OpError(f"no task #{index + 1}")
    return lines, idx[index]


def body_set_task(body: str, index: int, done: bool) -> str:
    lines, i = _task_line(body, index)
    lines[i] = "- [" + ("x" if done else " ") + "]" + lines[i][5:]
    return "\n".join(lines) + "\n"


def body_edit_task(body: str, index: int, text: str) -> str:
    """Replaces the task's text, keeping its done mark, scheduled date, reminder, archive marker and Today link id."""
    lines, i = _task_line(body, index)
    visible, tid = split_task_text(lines[i][6:])
    rest, date, source = split_archived(visible)
    rest, reminder = split_reminder(rest)
    _, day, added = split_scheduled(rest)
    lines[i] = (lines[i][:6] + _clean_task(text) + _scheduled_suffix(day, added) + _reminder_suffix(reminder)
                + _archived_suffix(date, source) + _task_suffix(tid))
    return "\n".join(lines) + "\n"


def body_remove_task(body: str, index: int) -> str:
    """Removes the task line and its indented detail lines."""
    lines = body.rstrip("\n").split("\n")
    blocks = _task_blocks(lines)
    if not 0 <= index < len(blocks):
        raise OpError(f"no task #{index + 1}")
    start, end = blocks[index]
    del lines[start:end]
    return "\n".join(lines) + "\n"


def body_task_block(body: str, index: int) -> list[str]:
    """The task line and its indented detail lines."""
    lines = body.rstrip("\n").split("\n")
    blocks = _task_blocks(lines)
    if not 0 <= index < len(blocks):
        raise OpError(f"no task #{index + 1}")
    start, end = blocks[index]
    return lines[start:end]


def _archived_suffix(date: str | None, source: str | None) -> str:
    return f" <!-- archived:{date} from:{source} -->" if date and source else ""


def body_set_task_archived(body: str, index: int, date: str | None, source: str | None) -> str:
    """Sets (or with date None, clears) the archive marker of task `index`, keeping its link id."""
    if source is not None and ("-->" in source or "\n" in source or not source.strip()):
        raise OpError(f"can't record '{source}' as a task's project")
    lines, i = _task_line(body, index)
    visible, tid = split_task_text(lines[i][6:])
    text = split_archived(visible)[0]
    lines[i] = lines[i][:6] + text + _archived_suffix(date, source and source.strip()) + _task_suffix(tid)
    return "\n".join(lines) + "\n"


def _reminder_suffix(when: str | None) -> str:
    return f" <!-- reminder:{when} -->" if when else ""


def body_set_task_reminder(body: str, index: int, when: str | None) -> str:
    """Records (or with None, clears) the Apple Reminder scheduled for task `index` ("YYYY-MM-DDTHH:MM"),
    keeping its archive marker and link id."""
    if when is not None and not re.fullmatch(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}", when):
        raise OpError(f"reminder time must be YYYY-MM-DDTHH:MM, not '{when}'")
    lines, i = _task_line(body, index)
    visible, tid = split_task_text(lines[i][6:])
    rest, date, source = split_archived(visible)
    text = split_reminder(rest)[0]
    lines[i] = lines[i][:6] + text + _reminder_suffix(when) + _archived_suffix(date, source) + _task_suffix(tid)
    return "\n".join(lines) + "\n"


def _scheduled_suffix(day: str | None, added: bool = False) -> str:
    return f" <!-- scheduled:{day}{' added' if added else ''} -->" if day else ""


def body_set_task_scheduled(body: str, index: int, day: str | None, added: bool = False) -> str:
    """Sets (or with None, clears) the date task `index` is scheduled for ("YYYY-MM-DD"), and whether it was
    already added to Today; keeps its reminder, archive marker and link id."""
    if day is not None and not re.fullmatch(r"\d{4}-\d{2}-\d{2}", day):
        raise OpError(f"scheduled date must be YYYY-MM-DD, not '{day}'")
    lines, i = _task_line(body, index)
    visible, tid = split_task_text(lines[i][6:])
    rest, date, source = split_archived(visible)
    rest, reminder = split_reminder(rest)
    text = split_scheduled(rest)[0]
    lines[i] = (lines[i][:6] + text + _scheduled_suffix(day, added) + _reminder_suffix(reminder)
                + _archived_suffix(date, source) + _task_suffix(tid))
    return "\n".join(lines) + "\n"


def body_move_task(body: str, index: int, to: int) -> str:
    """Moves task `index` (with its detail lines) so it becomes task number `to` (0-based)."""
    lines = body.rstrip("\n").split("\n")
    blocks = _task_blocks(lines)
    if not 0 <= index < len(blocks):
        raise OpError(f"no task #{index + 1}")
    to = max(0, min(to, len(blocks) - 1))
    if to == index:
        return "\n".join(lines) + "\n"
    start, end = blocks[index]
    moved = lines[start:end]
    del lines[start:end]
    rest = _task_blocks(lines)
    pos = rest[to][0] if to < len(rest) else rest[-1][1]
    lines[pos:pos] = moved
    return "\n".join(lines) + "\n"


def body_settle_task(body: str, index: int) -> tuple[str, int]:
    """Keeps done tasks below open ones: a done task moves to the bottom, an open one to just
    above the first done task. Returns the new body and the task's new index."""
    lines = body.rstrip("\n").split("\n")
    blocks = _task_blocks(lines)
    if not 0 <= index < len(blocks):
        raise OpError(f"no task #{index + 1}")
    done = [lines[start][3:4] in ("x", "X") for start, _ in blocks]
    if done[index]:
        to = len(blocks) - 1
    else:
        others = done[:index] + done[index + 1:]
        to = next((k for k, d in enumerate(others) if d), len(others))
    return body_move_task(body, index, to), to


def _task_ids_done(body: str) -> list[tuple[str | None, bool]]:
    """(link id, done) of each task, read straight from the body."""
    lines = body.rstrip("\n").split("\n")
    return [(split_task_text(lines[start][6:])[1], lines[start][3:4] in ("x", "X"))
            for start, _ in _task_blocks(lines)]


def _task_count(body: str) -> int:
    return len(_task_blocks(body.rstrip("\n").split("\n")))


def _task_index(p: Project, ref: str) -> int:
    tasks = p.tasks
    if ref.isdigit():
        i = int(ref) - 1
        if 0 <= i < len(tasks):
            return i
        raise OpError(f"no task #{ref} (project has {len(tasks)})")
    hits = [i for i, t in enumerate(tasks) if ref.lower() in t["text"].lower()]
    if len(hits) != 1:
        raise OpError(f"task reference '{ref}' matches {len(hits)} tasks")
    return hits[0]


def add_task(p: Project, text: str, ws: Workspace | None = None) -> None:
    """Adds an open task above the done ones. With `ws`, a task added to Today gets a link id and goes
    on the Week list too, and one added to Week gets an id (so it can be pinned)."""
    tid = new_task_id() if ws is not None and (ws.is_today(p) or ws.is_week(p)) else None
    body = body_add_task(p.body, text, tid)
    p.body, _ = body_settle_task(body, _task_count(body) - 1)
    p.save()
    if tid and ws.is_today(p):
        _add_to_week(ws, _clean_task(text), tid)


def set_task(p: Project, ref: str, done: bool, ws: Workspace | None = None) -> dict:
    """Ticks or unticks a task; with `ws`, also every linked copy (Today <-> its project).
    A ticked task moves to the bottom of the list, an unticked one back above the done ones."""
    check_editable(p)
    i = _task_index(p, ref)
    if ws is not None and p.tasks[i]["id"]:
        _check_link_editable(ws, p.tasks[i]["id"])
    p.body, i = body_settle_task(body_set_task(p.body, i, done), i)
    if done:
        _complete_if_all_done(p, ws)
    p.save()
    t = p.tasks[i]
    if ws is not None and t["id"]:
        sync_task_done(ws, t["id"], done, skip=p.dir)
    if ws is not None and done:
        prune_week(ws)                       # done tasks leave the Week list
    return t


def _complete_if_all_done(p: Project, ws: Workspace | None) -> bool:
    """Once every task is ticked, the project becomes "completed-on-hold" (not saved here). Today, the
    Archive and closed projects are left alone. Mirrors ProjKit `Ops.completeIfAllDone`."""
    if ws is not None and ws.is_list(p):
        return False
    if p.dir.name in (TODAY_DIR, WEEK_DIR, ARCHIVE_DIR) or p.status in ("closed", COMPLETED_ON_HOLD):
        return False
    tasks = p.tasks
    if not tasks or not all(t["done"] for t in tasks):
        return False
    p.meta["status"] = COMPLETED_ON_HOLD
    return True


def edit_task(p: Project, ref: str, text: str) -> dict:
    i = _task_index(p, ref)
    p.body = body_edit_task(p.body, i, text)
    p.save()
    return p.tasks[i]


def set_task_reminder(p: Project, ref: str, when: str | None) -> dict:
    """Records that an Apple Reminder was scheduled for a task (see `reminders.create_reminder`)."""
    i = _task_index(p, ref)
    p.body = body_set_task_reminder(p.body, i, when)
    p.save()
    return p.tasks[i]


def schedule_label(day: str, today: dt.date | None = None) -> str:
    """"Today", "Tomorrow", "Fri, Dec 5" (with the year when it isn't this year). Mirrors ProjKit `scheduleLabel`."""
    d = dt.date.fromisoformat(day)
    today = today or _today()
    if d == today:
        return "Today"
    if d == today + dt.timedelta(days=1):
        return "Tomorrow"
    s = f"{d:%a}, {d:%b} {d.day}"
    return s if d.year == today.year else f"{s}, {d.year}"


def _check_schedule_date(day: str, today: dt.date) -> str:
    try:
        d = dt.date.fromisoformat(day) if re.fullmatch(r"\d{4}-\d{2}-\d{2}", day) else None
    except ValueError:
        d = None
    if d is None:
        raise OpError(f"scheduled date must be a date YYYY-MM-DD, not '{day}'")
    if d < today:
        raise OpError(f"{day} has passed: schedule a task for today or later")
    return day


def set_task_schedule(ws: Workspace, p: Project, ref: str, day: str | None,
                      today: dt.date | None = None) -> dict:
    """Schedules a project's task for `day` ("YYYY-MM-DD", today or later), or with None removes its date.
    Either way its copies leave Today and Week (it's not for today any more); a task scheduled for today
    goes straight back onto both (`deliver_scheduled`). Setting the date a task already has changes
    nothing. Mirrors ProjKit `Ops.setTaskSchedule`."""
    if ws.is_list(p) or ws.is_archive(p):
        raise OpError("only a project's tasks can be scheduled")
    today = today or _today()
    i = _task_index(p, ref)
    t = p.tasks[i]
    if day is not None:
        _check_schedule_date(day, today)
        if t["done"]:
            raise OpError(f"“{t['text']}” is already done")
        if day == t["scheduled"]:
            return t
    elif t["scheduled"] is None:
        return t
    p.body = body_set_task_scheduled(p.body, i, day)
    p.save()
    if t["id"]:
        _drop_from_today(ws, {t["id"]})
        _drop_from_week(ws, {t["id"]})
    if day is not None and day <= today.isoformat():
        deliver_scheduled(ws, today)
    return Project.load(p.dir).tasks[i]


def deliver_scheduled(ws: Workspace, today: dt.date | None = None) -> int:
    """Copies every open task whose scheduled date has come into Today (and so Week), once: its marker
    then reads "added", so removing it from Today doesn't bring it back. Closed projects are skipped.
    Front ends call this whenever Today or Week is shown. Returns how many tasks were added.
    Mirrors ProjKit `Ops.deliverScheduled`."""
    day = (today or _today()).isoformat()
    added = 0
    for p in ws.projects(include_closed=False):
        if p.legacy or p.parse_error or p.status in ("closed", ARCHIVED) or ws.is_in_closed(p):
            continue
        due = [i for i, t in enumerate(p.tasks)
               if t["scheduled"] and not t["scheduled_added"] and not t["done"] and t["scheduled"] <= day]
        for i in due:
            x, _ = copy_to_today(ws, p, str(i + 1))     # gives the task a link id (saved) if it had none
            _add_to_week(ws, x["text"], x["id"])          # also when it was in Today already
            p.body = body_set_task_scheduled(p.body, i, p.tasks[i]["scheduled"], added=True)
            p.save()
            added += 1
    return added


def move_task(p: Project, ref: str, position: int) -> dict:
    """Move a task to 1-based `position` in the list."""
    i = _task_index(p, ref)
    t = p.tasks[i]
    p.body = body_move_task(p.body, i, position - 1)
    p.save()
    return t


def remove_task(p: Project, ref: str, ws: Workspace | None = None) -> dict:
    """Deletes a task with its notes and attachment links; its photo files are deleted too. With `ws`,
    a project task's copy on the Week list goes too."""
    i = _task_index(p, ref)
    t = p.tasks[i]
    p.body = body_remove_task(p.body, i)
    p.save()
    _delete_unreferenced_photos(p, [ph["path"] for ph in t["photos"]])
    if ws is not None and t["id"] and not ws.is_list(p):
        _drop_from_week(ws, {t["id"]})
    return t


# ---- project files (## Project Files: named links to ~/Documents files or URLs) ----
# body_* functions are byte-identical with ios/ProjKit ReadmeBody file functions.

def is_url(target: str) -> bool:
    return bool(URL_SCHEME_RE.match(target))


# An imported copy lives in the project's own Documents/ folder and is linked relative to the project
# folder (like photos): "./Documents/quote.pdf". Everything else is relative to the home folder.
LOCAL_DOCS = "./Documents/"
DOCS_DIR = "Documents"


def is_local_target(target: str) -> bool:
    return target.startswith(LOCAL_DOCS)


def check_file_target(target: str) -> str:
    """A stored target is a URL, a path relative to the home folder starting 'Documents/', or a path
    in the project's own Documents/ folder starting './Documents/'."""
    t = target.strip()
    if not t or any(c in t for c in "<>\n\r"):
        raise OpError(f"invalid link target: {target!r}")
    if is_url(t):
        return t
    if is_local_target(t):
        rest = t[len(LOCAL_DOCS):].rstrip("/")
        if not rest or any(part in ("..", ".", "") for part in rest.split("/")):
            raise OpError(f"not a path in the project's Documents folder: {t!r}")
        return LOCAL_DOCS + rest
    if not t.startswith("Documents/") or len(t) <= len("Documents/"):
        raise OpError(f"file paths must be under Documents/ (got {t!r})")
    if any(part in ("..", ".") for part in t.split("/")):
        raise OpError(f"'..' is not allowed in file paths: {t!r}")
    return t.rstrip("/")


def default_file_name(target: str) -> str:
    if is_url(target):
        host = re.sub(r"^[A-Za-z][A-Za-z0-9+.-]*://", "", target).split("/")[0].split("?")[0]
        return host.removeprefix("www.") or target
    name = target.rsplit("/", 1)[-1]
    return name.rsplit(".", 1)[0] if "." in name.lstrip(".") else name


def _clean_name(name: str | None, target: str) -> str:
    n = " ".join((name or "").replace("\r", "\n").split("\n")).strip() or default_file_name(target)
    return n.replace("[", "(").replace("]", ")")     # brackets would break the [name](target) syntax


def format_file_line(name: str | None, target: str) -> str:
    t = check_file_target(target)
    dest = t if is_url(t) and not any(c in t for c in " ()") else f"<{t}>"
    return f"- [{_clean_name(name, t)}]({dest})"


def body_add_file(body: str, name: str | None, target: str) -> str:
    line = format_file_line(name, target)
    lines = body.rstrip("\n").split("\n")
    b = section_bounds(lines, "Project Files")
    if b is None:
        notes = next((i for i, l in enumerate(lines) if l.strip().lower() == "## notes"), len(lines))
        block = ["## Project Files", line] + ([""] if notes < len(lines) else [])
        if notes > 0 and lines[notes - 1].strip():
            block.insert(0, "")
        lines[notes:notes] = block
    else:
        idx = file_line_indices(lines)
        if idx:
            pos = idx[-1] + 1
        else:
            pos = b[1]
            while pos > b[0] + 1 and not lines[pos - 1].strip():
                pos -= 1
        lines.insert(pos, line)
    return "\n".join(lines) + "\n"


def _file_line(body: str, index: int) -> tuple[list[str], int]:
    lines = body.rstrip("\n").split("\n")
    idx = file_line_indices(lines)
    if not 0 <= index < len(idx):
        raise OpError(f"no project file #{index + 1}")
    return lines, idx[index]


def body_edit_file(body: str, index: int, name: str | None, target: str | None) -> str:
    """Change the name and/or target of entry `index` (None keeps the current value)."""
    lines, i = _file_line(body, index)
    cur = parse_file_line(lines[i])
    t = cur["target"] if target is None else target
    lines[i] = format_file_line(cur["name"] if name is None else name, t)
    return "\n".join(lines) + "\n"


def body_remove_file(body: str, index: int) -> str:
    lines, i = _file_line(body, index)
    del lines[i]
    return "\n".join(lines) + "\n"


def normalize_file_path(raw: str, home: Path | None = None) -> str:
    """Accepts 'Documents/…', '~/Documents/…', an absolute path under ~/Documents, or the
    iCloud Drive form (…/com~apple~CloudDocs/Documents/…) and returns 'Documents/…'."""
    home = home or Path.home()
    t = raw.strip().strip('"').strip("'")
    if is_url(t):
        return t
    if t.startswith("~/"):
        t = str(home) + t[1:]
    marker = "/com~apple~CloudDocs/Documents/"
    if marker in t:
        return check_file_target("Documents/" + t.split(marker, 1)[1])
    if t.startswith("/"):
        try:
            rel = Path(t).relative_to(home)
        except ValueError:
            raise OpError(f"file must be under {home}/Documents: {t}")
        t = str(rel)
    return check_file_target(t)


def resolve_file(target: str, home: Path | None = None, base: Path | None = None) -> Path:
    """Absolute path of a 'Documents/…' target (refuses anything outside ~/Documents), or of a
    './Documents/…' target inside the project folder `base`."""
    t = check_file_target(target)
    if is_local_target(t):
        if base is None:
            raise OpError(f"{t} is in a project's own folder")
        docs = (base / DOCS_DIR).resolve()
        p = (base / t[len("./"):]).resolve()
        if not p.is_relative_to(docs):
            raise OpError(f"not in the project's Documents folder: {target}")
        return p
    home = (home or Path.home()).resolve()
    p = (home / t).resolve()
    if not p.is_relative_to(home / "Documents"):
        raise OpError(f"not under ~/Documents: {target}")
    return p


def _file_index(p: Project, ref: str) -> int:
    files = p.files
    if ref.isdigit():
        i = int(ref) - 1
        if 0 <= i < len(files):
            return i
        raise OpError(f"no project file #{ref} (project has {len(files)})")
    hits = [i for i, f in enumerate(files) if ref.lower() in f["name"].lower() or ref.lower() in f["target"].lower()]
    if len(hits) != 1:
        raise OpError(f"file reference '{ref}' matches {len(hits)} entries")
    return hits[0]


def add_file(p: Project, target: str, name: str | None = None) -> dict:
    t = normalize_file_path(target)
    p.body = body_add_file(p.body, name, t)
    p.save()
    return p.files[-1]          # new entries always go after the last link


def edit_file(p: Project, ref: str, name: str | None = None, target: str | None = None) -> dict:
    i = _file_index(p, ref)
    p.body = body_edit_file(p.body, i, name, normalize_file_path(target) if target else None)
    p.save()
    return p.files[i]


def remove_file(p: Project, ref: str) -> dict:
    i = _file_index(p, ref)
    f = p.files[i]
    p.body = body_remove_file(p.body, i)
    p.save()
    return f


# ---- task attachments (indented links under a task: files under ~/Documents or URLs) ----
# body_*_task_file functions are byte-identical with ios/ProjKit ReadmeBody task file functions.
TASK_FILE_INDENT = "  "


def _task_file_line(body: str, task: int, index: int) -> tuple[list[str], int]:
    lines = body.rstrip("\n").split("\n")
    blocks = task_blocks(lines)
    if not 0 <= task < len(blocks):
        raise OpError(f"no task #{task + 1}")
    idx = task_file_indices(lines, blocks[task])
    if not 0 <= index < len(idx):
        raise OpError(f"task #{task + 1} has no attachment #{index + 1}")
    return lines, idx[index]


def body_add_task_file(body: str, task: int, name: str | None, target: str) -> str:
    """Adds an attachment after the task's last attachment (or at the end of its detail lines)."""
    line = TASK_FILE_INDENT + format_file_line(name, target)
    lines = body.rstrip("\n").split("\n")
    blocks = task_blocks(lines)
    if not 0 <= task < len(blocks):
        raise OpError(f"no task #{task + 1}")
    idx = task_file_indices(lines, blocks[task])
    lines.insert(idx[-1] + 1 if idx else blocks[task][1], line)
    return "\n".join(lines) + "\n"


def body_edit_task_file(body: str, task: int, index: int, name: str | None, target: str | None) -> str:
    lines, i = _task_file_line(body, task, index)
    stripped = lines[i].lstrip(" \t")
    cur = parse_file_line(stripped)
    indent = lines[i][:len(lines[i]) - len(stripped)]
    lines[i] = indent + format_file_line(cur["name"] if name is None else name,
                                         cur["target"] if target is None else target)
    return "\n".join(lines) + "\n"


def body_remove_task_file(body: str, task: int, index: int) -> str:
    lines, i = _task_file_line(body, task, index)
    del lines[i]
    return "\n".join(lines) + "\n"


def _task_file_index(t: dict, ref: str) -> int:
    files = t["files"]
    if ref.isdigit():
        i = int(ref) - 1
        if 0 <= i < len(files):
            return i
        raise OpError(f"no attachment #{ref} (task has {len(files)})")
    hits = [i for i, f in enumerate(files) if ref.lower() in f["name"].lower() or ref.lower() in f["target"].lower()]
    if len(hits) != 1:
        raise OpError(f"attachment reference '{ref}' matches {len(hits)} entries")
    return hits[0]


def add_task_file(p: Project, task: str, target: str, name: str | None = None) -> dict:
    """Attach a file under ~/Documents or a URL to a task (by reference: nothing is copied)."""
    i = _task_index(p, task)
    p.body = body_add_task_file(p.body, i, name, normalize_file_path(target))
    p.save()
    return p.tasks[i]["files"][-1]       # always inserted after the task's last attachment


def edit_task_file(p: Project, task: str, ref: str, name: str | None = None, target: str | None = None) -> dict:
    i = _task_index(p, task)
    j = _task_file_index(p.tasks[i], ref)
    p.body = body_edit_task_file(p.body, i, j, name, normalize_file_path(target) if target else None)
    p.save()
    return p.tasks[i]["files"][j]


def remove_task_file(p: Project, task: str, ref: str) -> dict:
    i = _task_index(p, task)
    j = _task_file_index(p.tasks[i], ref)
    f = p.tasks[i]["files"][j]
    p.body = body_remove_task_file(p.body, i, j)
    p.save()
    return f


# ---- import: copies of files and folders in the project's own Documents/ folder ----
# Removing a link never deletes the copy. Mirrors ProjKit `Ops.importFiles`.

def unique_import_name(name: str, taken: set[str], is_dir: bool = False) -> str:
    """`name`, or 'name 2.ext', 'name 3.ext'… when it's in `taken` (lowercased names). Same as ProjKit
    `ReadmeBody.uniqueImportName`."""
    if name.lower() not in taken:
        return name
    stem, ext = name, ""
    if not is_dir and "." in name.lstrip("."):
        stem, ext = name.rsplit(".", 1)
        ext = "." + ext
    n = 2
    while f"{stem} {n}{ext}".lower() in taken:
        n += 1
    return f"{stem} {n}{ext}"


def _visible_files(folder: Path, prefix: str = "") -> list[tuple[Path, str]]:
    """(file, path relative to `folder`) for every visible file: entries A-Z (ignoring case), a folder's
    files where the folder sorts."""
    out = []
    for c in sorted((c for c in folder.iterdir() if not c.name.startswith(".")), key=lambda c: c.name.casefold()):
        if c.is_dir():
            out += _visible_files(c, f"{prefix}{c.name}/")
        elif c.is_file():
            out.append((c, prefix + c.name))
    return out


def import_files(p: Project, sources: list[Path], task: str | None = None) -> list[dict]:
    """Copies files and folders into the project's Documents/ folder and links each copied file
    ('./Documents/…'), in Project Files or under `task`. A folder keeps its structure; hidden files
    are skipped; a name already in Documents/ gets ' 2', ' 3'…. Returns the new entries."""
    check_editable(p)
    i = None if task is None else _task_index(p, task)
    docs = p.dir / DOCS_DIR
    taken = {c.name.lower() for c in docs.iterdir()} if docs.is_dir() else set()
    plan: list[tuple[Path, str]] = []
    for src in sources:
        if src.name.startswith("."):
            continue
        if src.is_dir():
            top = unique_import_name(src.name, taken, is_dir=True)
            plan += [(f, f"{top}/{rel}") for f, rel in _visible_files(src)]
        elif src.is_file():
            top = unique_import_name(src.name, taken)
            plan.append((src, top))
        else:
            raise OpError(f"not found: {src}")
        taken.add(top.lower())
    if not plan:
        raise OpError("nothing to import: no files found")
    copied = []
    try:
        for f, rel in plan:
            dst = docs / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(f, dst)
            copied.append(dst)
        body = p.body
        for _, rel in plan:
            target = LOCAL_DOCS + rel
            body = body_add_file(body, None, target) if i is None else body_add_task_file(body, i, None, target)
        p.body = body
        p.save()
    except Exception:
        for d in copied:
            d.unlink(missing_ok=True)
        raise
    return p.files[-len(plan):] if i is None else p.tasks[i]["files"][-len(plan):]


def local_doc_refs(body: str) -> set[str]:
    """Paths in Documents/ that some link of the README points at ('./Documents/a.pdf' -> 'a.pdf')."""
    out = set()
    for ln in body.splitlines():
        f = parse_file_line(ln.lstrip(" \t"))
        if f and is_local_target(f["target"]):
            out.add(f["target"][len(LOCAL_DOCS):].rstrip("/"))
    return out


def _task_docs(t: dict) -> list[str]:
    return [f["target"][len(LOCAL_DOCS):] for f in t["files"] if is_local_target(f["target"])]


def _same_file(a: Path, b: Path) -> bool:
    return a.is_file() and b.is_file() and a.read_bytes() == b.read_bytes()


def _check_doc_move(docs: list[str], src: Path, dst: Path) -> None:
    """Refuses when a different file already has the path at the destination (the same file is fine)."""
    for d in docs:
        s, t = src / DOCS_DIR / d, dst / DOCS_DIR / d
        if t.exists() and s.exists() and not _same_file(s, t):
            raise OpError(f"{dst.name}/{DOCS_DIR}/{d} already exists")


def _move_docs(docs: list[str], src: Path, dst: Path, still_used: set[str]) -> None:
    """Moves a task's imported files along with the task, keeping their paths; a file another link
    left behind still uses is copied instead, and one already at the destination isn't copied again.
    Folders left with nothing visible are removed."""
    for d in docs:
        s, t = src / DOCS_DIR / d, dst / DOCS_DIR / d
        if not s.is_file():
            continue
        if d in still_used:
            if not t.exists():
                t.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(s, t)
            continue
        if t.exists():
            s.unlink()                       # the same file is already there (checked before)
        else:
            t.parent.mkdir(parents=True, exist_ok=True)
            s.rename(t)
        folder, root = s.parent, src / DOCS_DIR
        while folder != root and folder.is_dir() and not any(not c.name.startswith(".") for c in folder.iterdir()):
            shutil.rmtree(folder)
            folder = folder.parent


# ---- photos ("- ![note](<Photos/file.jpg>)": under "## Photos", or indented under a task) ----
# Files live in the project's own Photos/ folder (they move with it); Proj creates them, so removing a
# photo deletes its file. body_*_photo functions are byte-identical with ios/ProjKit ReadmeBody.
PHOTO_EXTS = {".jpg", ".jpeg", ".png", ".heic", ".heif", ".gif", ".webp"}


def _clean_photo_note(note: str | None) -> str:
    t = " ".join((note or "").replace("\r", "\n").split("\n")).strip()
    return t.replace("[", "(").replace("]", ")")


def format_photo_line(note: str | None, path: str) -> str:
    if not parse_photo_line(f"- ![](<{path}>)"):
        raise OpError(f"not a photo path: {path}")
    return f"- ![{_clean_photo_note(note)}](<{path}>)"


def new_photo_name(ext: str = ".jpg", now: dt.datetime | None = None) -> str:
    """"2026-11-06 101230-k3x9.jpg": sortable, and unique enough to move between projects and the Archive."""
    import secrets
    alphabet = "abcdefghijkmnpqrstuvwxyz23456789"
    ext = ext.lower() if ext.startswith(".") else "." + ext.lower()
    stamp = (now or dt.datetime.now()).strftime("%Y-%m-%d %H%M%S")
    return f"{stamp}-{''.join(secrets.choice(alphabet) for _ in range(4))}{ext}"


def _photo_line(body: str, index: int) -> tuple[list[str], int]:
    lines = body.rstrip("\n").split("\n")
    idx = photo_line_indices(lines)
    if not 0 <= index < len(idx):
        raise OpError(f"no photo #{index + 1}")
    return lines, idx[index]


def body_add_photo(body: str, note: str | None, path: str) -> str:
    """Adds a photo after the last one in ## Photos (creating the section just before ## Notes, or at the end)."""
    line = format_photo_line(note, path)
    lines = body.rstrip("\n").split("\n")
    b = section_bounds(lines, "Photos")
    if b is None:
        notes = next((i for i, l in enumerate(lines) if l.strip().lower() == "## notes"), len(lines))
        new = ["## Photos", line] + ([""] if notes < len(lines) else [])
        if notes > 0 and lines[notes - 1].strip():
            new.insert(0, "")
        lines[notes:notes] = new
    else:
        idx = photo_line_indices(lines)
        if idx:
            pos = idx[-1] + 1
        else:
            pos = b[1]
            while pos > b[0] + 1 and not lines[pos - 1].strip():
                pos -= 1
        lines.insert(pos, line)
    return "\n".join(lines) + "\n"


def body_edit_photo(body: str, index: int, note: str | None) -> str:
    lines, i = _photo_line(body, index)
    lines[i] = format_photo_line(note, parse_photo_line(lines[i])["path"])
    return "\n".join(lines) + "\n"


def body_remove_photo(body: str, index: int) -> str:
    lines, i = _photo_line(body, index)
    del lines[i]
    return "\n".join(lines) + "\n"


def _task_photo_line(body: str, task: int, index: int) -> tuple[list[str], int]:
    lines = body.rstrip("\n").split("\n")
    blocks = task_blocks(lines)
    if not 0 <= task < len(blocks):
        raise OpError(f"no task #{task + 1}")
    idx = task_photo_indices(lines, blocks[task])
    if not 0 <= index < len(idx):
        raise OpError(f"task #{task + 1} has no photo #{index + 1}")
    return lines, idx[index]


def body_add_task_photo(body: str, task: int, note: str | None, path: str) -> str:
    """Adds a photo after the task's last photo (or at the end of its detail lines)."""
    line = TASK_FILE_INDENT + format_photo_line(note, path)
    lines = body.rstrip("\n").split("\n")
    blocks = task_blocks(lines)
    if not 0 <= task < len(blocks):
        raise OpError(f"no task #{task + 1}")
    idx = task_photo_indices(lines, blocks[task])
    lines.insert(idx[-1] + 1 if idx else blocks[task][1], line)
    return "\n".join(lines) + "\n"


def body_edit_task_photo(body: str, task: int, index: int, note: str | None) -> str:
    lines, i = _task_photo_line(body, task, index)
    stripped = lines[i].lstrip(" \t")
    lines[i] = lines[i][:len(lines[i]) - len(stripped)] + format_photo_line(note, parse_photo_line(stripped)["path"])
    return "\n".join(lines) + "\n"


def body_remove_task_photo(body: str, task: int, index: int) -> str:
    lines, i = _task_photo_line(body, task, index)
    del lines[i]
    return "\n".join(lines) + "\n"


def photo_path(p: Project, path: str) -> Path:
    """The file of a photo entry (paths are relative to the project folder)."""
    if not parse_photo_line(f"- ![](<{path}>)"):
        raise OpError(f"not a photo path: {path}")
    return p.dir / path


def _referenced_photos(p: Project) -> set[str]:
    lines = p.body.splitlines()
    return {ph["path"] for ln in lines if (ph := parse_photo_line(ln.lstrip(" \t")))}


def _delete_unreferenced_photos(p: Project, paths: list[str]) -> None:
    keep = _referenced_photos(p)
    for path in paths:
        if path not in keep:
            (p.dir / path).unlink(missing_ok=True)


def _check_photo_move(photos: list[dict], src: Path, dst: Path) -> None:
    for ph in photos:
        if (dst / ph["path"]).exists() and (src / ph["path"]).exists():
            raise OpError(f"{dst.name}/{ph['path']} already exists")


def _move_photos(photos: list[dict], src: Path, dst: Path) -> None:
    """Moves a task's photo files along with the task (to or from the Archive)."""
    for ph in photos:
        s, d = src / ph["path"], dst / ph["path"]
        if s.exists():
            d.parent.mkdir(exist_ok=True)
            s.rename(d)


def _photo_index(photos: list[dict], ref: str) -> int:
    if ref.isdigit():
        i = int(ref) - 1
        if 0 <= i < len(photos):
            return i
        raise OpError(f"no photo #{ref} (there are {len(photos)})")
    hits = [i for i, ph in enumerate(photos) if ref.lower() in ph["note"].lower() or ref.lower() in ph["path"].lower()]
    if len(hits) != 1:
        raise OpError(f"photo reference '{ref}' matches {len(hits)} photos")
    return hits[0]


def add_photo(p: Project, data: bytes, ext: str, note: str | None = None, task: str | None = None,
              now: dt.datetime | None = None) -> dict:
    """Saves an image into the project's Photos/ folder and adds it to the project (or to a task)."""
    check_editable(p)
    ext = ext.lower() if ext.startswith(".") else "." + ext.lower()
    if ext not in PHOTO_EXTS:
        raise OpError(f"not a photo type Proj knows: {ext} ({', '.join(sorted(PHOTO_EXTS))})")
    if not data:
        raise OpError("the photo is empty")
    i = _task_index(p, task) if task is not None else None
    name = new_photo_name(ext, now)
    path = f"{PHOTO_DIR}/{name}"
    folder = p.dir / PHOTO_DIR
    folder.mkdir(exist_ok=True)
    (folder / name).write_bytes(data)
    try:
        p.body = body_add_photo(p.body, note, path) if i is None else body_add_task_photo(p.body, i, note, path)
        p.save()
    except BaseException:
        (folder / name).unlink(missing_ok=True)
        raise
    return p.photos[-1] if i is None else p.tasks[i]["photos"][-1]


def add_photo_file(p: Project, src: Path, note: str | None = None, task: str | None = None) -> dict:
    """Copies an image file into the project's Photos/ folder (photos belong to the project)."""
    src = Path(src).expanduser()
    if not src.is_file():
        raise OpError(f"no such file: {src}")
    return add_photo(p, src.read_bytes(), src.suffix, note, task)


def edit_photo_note(p: Project, ref: str, note: str | None, task: str | None = None) -> dict:
    if task is None:
        j = _photo_index(p.photos, ref)
        p.body = body_edit_photo(p.body, j, note)
        p.save()
        return p.photos[j]
    i = _task_index(p, task)
    j = _photo_index(p.tasks[i]["photos"], ref)
    p.body = body_edit_task_photo(p.body, i, j, note)
    p.save()
    return p.tasks[i]["photos"][j]


def remove_photo(p: Project, ref: str, task: str | None = None) -> dict:
    """Removes a photo and deletes its file (unless another entry still shows it)."""
    if task is None:
        j = _photo_index(p.photos, ref)
        ph = p.photos[j]
        p.body = body_remove_photo(p.body, j)
    else:
        i = _task_index(p, task)
        j = _photo_index(p.tasks[i]["photos"], ref)
        ph = p.tasks[i]["photos"][j]
        p.body = body_remove_task_photo(p.body, i, j)
    p.save()
    _delete_unreferenced_photos(p, [ph["path"]])
    return ph


# ---- task notes (indented "  - text" lines under a task, shown below it) ----
# body_*_task_note functions are byte-identical with ios/ProjKit ReadmeBody task note functions.
def _clean_task_note(text: str) -> str:
    t = " ".join(text.replace("\r", "\n").split("\n")).strip()
    if not t:
        raise OpError("note text is empty")
    if FILE_RE.match("- " + t):
        raise OpError("a note can't be just a link; attach it to the task instead")
    if parse_photo_line("- " + t):
        raise OpError("a note can't be just a photo; add the photo to the task instead")
    return t


def _task_note_line(body: str, task: int, index: int) -> tuple[list[str], int]:
    lines = body.rstrip("\n").split("\n")
    blocks = task_blocks(lines)
    if not 0 <= task < len(blocks):
        raise OpError(f"no task #{task + 1}")
    idx = task_note_indices(lines, blocks[task])
    if not 0 <= index < len(idx):
        raise OpError(f"task #{task + 1} has no note #{index + 1}")
    return lines, idx[index]


def body_add_task_note(body: str, task: int, text: str) -> str:
    """Adds a note after the task's last note (or directly under the task line)."""
    line = TASK_FILE_INDENT + "- " + _clean_task_note(text)
    lines = body.rstrip("\n").split("\n")
    blocks = task_blocks(lines)
    if not 0 <= task < len(blocks):
        raise OpError(f"no task #{task + 1}")
    idx = task_note_indices(lines, blocks[task])
    lines.insert(idx[-1] + 1 if idx else blocks[task][0] + 1, line)
    return "\n".join(lines) + "\n"


def body_edit_task_note(body: str, task: int, index: int, text: str) -> str:
    lines, i = _task_note_line(body, task, index)
    stripped = lines[i].lstrip(" \t")
    lines[i] = lines[i][:len(lines[i]) - len(stripped)] + "- " + _clean_task_note(text)
    return "\n".join(lines) + "\n"


def body_remove_task_note(body: str, task: int, index: int) -> str:
    lines, i = _task_note_line(body, task, index)
    del lines[i]
    return "\n".join(lines) + "\n"


def _task_note_index(t: dict, ref: str) -> int:
    notes = t["notes"]
    if ref.isdigit():
        i = int(ref) - 1
        if 0 <= i < len(notes):
            return i
        raise OpError(f"no note #{ref} (task has {len(notes)})")
    hits = [i for i, n in enumerate(notes) if ref.lower() in n.lower()]
    if len(hits) != 1:
        raise OpError(f"note reference '{ref}' matches {len(hits)} notes")
    return hits[0]


def add_task_note(p: Project, task: str, text: str) -> str:
    i = _task_index(p, task)
    p.body = body_add_task_note(p.body, i, text)
    p.save()
    return p.tasks[i]["notes"][-1]       # always inserted after the task's last note


def edit_task_note(p: Project, task: str, ref: str, text: str) -> str:
    i = _task_index(p, task)
    j = _task_note_index(p.tasks[i], ref)
    p.body = body_edit_task_note(p.body, i, j, text)
    p.save()
    return p.tasks[i]["notes"][j]


def remove_task_note(p: Project, task: str, ref: str) -> str:
    i = _task_index(p, task)
    j = _task_note_index(p.tasks[i], ref)
    n = p.tasks[i]["notes"][j]
    p.body = body_remove_task_note(p.body, i, j)
    p.save()
    return n


def open_file_entry(entry: dict, base: Path | None = None) -> None:
    """Open a Project Files entry on this Mac (default app / browser); `base` is the project folder."""
    target = entry["target"] if entry["kind"] == "url" else str(resolve_file(entry["target"], base=base))
    if entry["kind"] == "file" and not Path(target).exists():
        raise OpError(f"file not found: {target}")
    r = subprocess.run(["open", target], capture_output=True, text=True)
    if r.returncode != 0:
        raise OpError(f"could not open {target}: {r.stderr.strip() or r.returncode}")


# ---- receipts --------------------------------------------------------------
def remove_receipt(p: Project, index: int) -> dict:
    """Detach a receipt from the project (the file in the receipts folder is kept)."""
    rec = _seq(p, "receipts")
    if not 0 <= index < len(rec):
        raise OpError(f"no receipt #{index + 1}")
    r = rec.pop(index)
    p.save()
    return r


def file_tags(path: Path) -> list[str] | None:
    """Finder tags of a file (None if they cannot be read, e.g. not macOS)."""
    attr = "com.apple.metadata:_kMDItemUserTags"
    try:
        r = subprocess.run(["xattr", "-px", attr, str(path)], capture_output=True, text=True)
    except FileNotFoundError:
        return None
    if r.returncode != 0:
        return []  # attribute absent
    try:
        raw = plistlib.loads(bytes.fromhex(r.stdout.replace("\n", "").replace(" ", "")))
    except Exception:
        return []
    return [t.split("\n")[0] for t in raw]


def tag_file(path: Path, tag: str = RECEIPT_TAG) -> None:
    """Add a Finder tag (merging with existing tags)."""
    if shutil.which("tag"):
        subprocess.run(["tag", "-a", tag, str(path)], check=True, capture_output=True)
        return
    attr = "com.apple.metadata:_kMDItemUserTags"
    r = subprocess.run(["xattr", "-px", attr, str(path)], capture_output=True, text=True)
    tags = plistlib.loads(bytes.fromhex(r.stdout.replace("\n", "").replace(" ", ""))) if r.returncode == 0 else []
    if not any(t.split("\n")[0] == tag for t in tags):
        tags.append(tag)
        data = plistlib.dumps(tags, fmt=plistlib.FMT_BINARY).hex()
        subprocess.run(["xattr", "-wx", attr, data, str(path)], check=True)


def receipt_target(ws: Workspace, path: str, home: Path | None = None) -> Path:
    """Absolute location of a receipt entry's path: 'Documents/…' is relative to the home folder
    (same form as Project Files); anything else is relative to the receipts root."""
    if path.startswith("Documents/"):
        return resolve_file(path, home)
    root = ws.receipts_root.expanduser().resolve()
    t = (root / path).resolve()
    if not path or not t.is_relative_to(root):
        raise OpError(f"receipt outside {ws.receipts_root}: {path}")
    return t


def receipt_ref(ws: Workspace, src: Path, home: Path | None = None) -> str:
    """How a receipt file is referenced: relative to the receipts root when it lives there,
    otherwise as 'Documents/…' (it must be under ~/Documents so every device can reach it)."""
    root = ws.receipts_root.expanduser().resolve()
    if src.is_relative_to(root):
        return str(src.relative_to(root))
    return normalize_file_path(str(src), home)


def add_receipt(ws: Workspace, p: Project, src: Path, amount: float | None = None,
                vendor: str | None = None, date: dt.date | None = None, tag: bool = True) -> dict:
    """Reference a receipt by path. The file is the single source of truth: it is never
    copied or moved, only referenced where it is (and given the Finder tag 'receipt')."""
    check_editable(p)
    src = src.expanduser().absolute()
    if not src.is_file():
        raise OpError(f"not a file: {src}")
    rel = receipt_ref(ws, src.resolve())
    if any(r.get("path") == rel for r in p.receipts):
        raise OpError(f"receipt already attached: {rel}")
    if tag:
        tag_file(src)
    entry = CommentedMap(path=rel, amount=amount, vendor=vendor, date=date or _today())
    _seq(p, "receipts").append(entry)
    p.save()
    return entry


def receipt_file_name(description: str, date: dt.date, ext: str) -> str:
    """"2026-10-09 Shingles-roof.pdf". Same as Ops.receiptFileName (ios/ProjKit)."""
    desc = _BAD_NAME.sub("-", description.strip())
    if re.match(r"^\d{4}-\d{2}-\d{2} ", desc):
        desc = desc[11:]
    desc = desc or "Receipt"
    e = ext.lower().strip(".")
    return f"{date.isoformat()} {desc}" + (f".{e}" if e else "")


def save_receipt(ws: Workspace, p: Project, data: bytes, ext: str, description: str = "",
                 amount: float | None = None, vendor: str | None = None, date: dt.date | None = None,
                 tag: bool = True) -> dict:
    """Saves a new receipt that has no other original (a photo from Photos, a scan) as
    <receipts>/<year>/<date> <description>.<ext> and references it. Existing files are never
    copied: use add_receipt for those. Same as Ops.addReceipt(data:) (ios/ProjKit)."""
    check_editable(p)
    if not data:
        raise OpError("the receipt is empty")
    date = date or _today()
    vendor = (vendor or "").strip() or None
    name = receipt_file_name(description.strip() or (vendor or ""), date, ext)
    rel = f"{date.year:04d}/{name}"
    target = ws.receipts_root.expanduser() / rel
    if target.exists():
        raise OpError(f"receipt already exists: {rel}")
    if any(r.get("path") == rel for r in p.receipts):
        raise OpError(f"receipt already attached: {rel}")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)
    if tag:
        try:
            tag_file(target)
        except (OSError, subprocess.CalledProcessError):
            pass    # tags are a convenience; `proj lint --fix` adds missing ones
    entry = CommentedMap(path=rel, amount=amount, vendor=vendor, date=date)
    _seq(p, "receipts").append(entry)
    p.save()
    return entry


def save_receipt_file(ws: Workspace, p: Project, src: Path, description: str | None = None,
                      amount: float | None = None, vendor: str | None = None,
                      date: dt.date | None = None) -> dict:
    """Copies an image (e.g. exported from Photos) into the receipts folder as a new receipt.
    The description defaults to the file's name."""
    src = Path(src).expanduser()
    if not src.is_file():
        raise OpError(f"no such file: {src}")
    if src.suffix.lower() not in PHOTO_EXTS | {".pdf"}:
        raise OpError(f"not an image or PDF: {src.name}")
    return save_receipt(ws, p, src.read_bytes(), src.suffix,
                        src.stem if description is None else description, amount, vendor, date)


# ---- idea backlog ----------------------------------------------------------
def backlog_path(ws: Workspace) -> Path:
    return ws.root / f"{BACKLOG_STEM}.md"


def ideas(ws: Workspace) -> list[str]:
    f = backlog_path(ws)
    if not f.exists():
        return []
    return [l[2:].strip() for l in f.read_text(encoding="utf-8").splitlines() if l.startswith("- ")]


def _write_ideas(ws: Workspace, items: list[str]) -> None:
    require_root(ws)
    f = backlog_path(ws)
    lines = f.read_text(encoding="utf-8").splitlines() if f.exists() else []
    # keep whatever precedes the first bullet (title, intro text)
    head = "\n".join(itertools.takewhile(lambda l: not l.startswith("- "), lines)).rstrip() or "# Idea Backlog"
    tmp = f.with_name(f".{f.name}.tmp")
    tmp.write_text(head + "\n\n" + "".join(f"- {i}\n" for i in items), encoding="utf-8")
    tmp.replace(f)


def add_idea(ws: Workspace, text: str) -> None:
    items = ideas(ws)
    items.append(text.strip())
    _write_ideas(ws, items)


def _idea_index(items: list[str], ref: str) -> int:
    if ref.isdigit() and 0 < int(ref) <= len(items):
        return int(ref) - 1
    hits = [i for i, t in enumerate(items) if ref.lower() in t.lower()]
    if len(hits) != 1:
        raise OpError(f"idea reference '{ref}' matches {len(hits)} ideas")
    return hits[0]


def remove_idea(ws: Workspace, ref: str) -> str:
    items = ideas(ws)
    text = items.pop(_idea_index(items, ref))
    _write_ideas(ws, items)
    return text


def promote_idea(ws: Workspace, ref: str, area: str, title: str | None = None) -> Project:
    items = ideas(ws)
    idea = items[_idea_index(items, ref)]
    p = new_project(ws, title or idea, area)
    add_note(p, f"Promoted from idea backlog: {idea}")
    remove_idea(ws, ref)
    return p


# ---- Overview layout (0 - Overview.md: area order, collapsed areas, project order per area) ----
# Mirrors ios/ProjKit Overview.swift. Areas by folder name; projects by folder name, case-insensitive.
STATUS_ORDER = {"active": 0, "blocked": 1, "on-hold": 2, "completed-on-hold": 3, "backlog": 4, "idea": 5, "archived": 6, "closed": 7}
OVERVIEW_HEAD = ("# Overview\n\nLayout of the Projects overview: area order, collapsed areas, and project order "
                 "within areas. Written by proj; safe to edit.")
_OV_SECTIONS = ("areas", "collapsed", "order")


@dataclass
class Overview:
    areas: list[str] = field(default_factory=list)              # area order, top first
    collapsed: list[str] = field(default_factory=list)          # areas shown as just their heading
    order: dict[str, list[str]] = field(default_factory=dict)   # area -> project folder names, top first
    head: str = OVERVIEW_HEAD
    extra: str = ""                                              # other `## ` sections, kept as is

    def is_collapsed(self, area: str) -> bool:
        return area.lower() in {a.lower() for a in self.collapsed}

    def has_order(self, area: str) -> bool:
        return bool(self.order.get(area))


def overview_path(ws: Workspace) -> Path:
    return ws.root / f"{OVERVIEW_STEM}.md"


def parse_overview(text: str) -> Overview:
    ov, head, extra = Overview(), [], []
    section, area = None, None

    def bullet(ln: str) -> str | None:
        return ln[2:].strip() or None if ln.startswith(("- ", "* ")) else None

    for ln in text.splitlines():
        if ln.startswith("## "):
            section, area = ln[3:].strip().lower(), None
            if section not in _OV_SECTIONS:
                extra.append(ln)
            continue
        if section is None:
            head.append(ln)
        elif section == "areas":
            if n := bullet(ln):
                ov.areas.append(n)
        elif section == "collapsed":
            if n := bullet(ln):
                ov.collapsed.append(n)
        elif section == "order":
            if ln.startswith("### "):
                area = ln[4:].strip()
                ov.order.setdefault(area, [])
            elif area is not None and (n := bullet(ln)):
                ov.order[area].append(n)
        else:
            extra.append(ln)
    ov.head = "\n".join(head).strip() or OVERVIEW_HEAD
    ov.extra = "\n".join(extra).strip()
    return ov


def format_overview(ov: Overview) -> str:
    out = [ov.head]
    for heading, items in (("Areas", ov.areas), ("Collapsed", ov.collapsed)):
        out += ["", f"## {heading}"] + (["", *(f"- {a}" for a in items)] if items else [])
    out += ["", "## Order"]
    for area, names in ov.order.items():
        if names:
            out += ["", f"### {area}", *(f"- {n}" for n in names)]
    if ov.extra:
        out += ["", ov.extra]
    return "\n".join(out).rstrip() + "\n"


def overview(ws: Workspace) -> Overview:
    f = overview_path(ws)
    return parse_overview(f.read_text(encoding="utf-8")) if f.exists() else Overview()


def _write_overview(ws: Workspace, ov: Overview) -> None:
    f = overview_path(ws)
    tmp = f.with_name(f".{f.name}.tmp")
    tmp.write_text(format_overview(ov), encoding="utf-8")
    tmp.replace(f)


def project_area(ws: Workspace, p: Project) -> str:
    """The area a project is shown under on the overview (closed projects keep theirs)."""
    return p.area or ws.location_area(p) or "—"


# -- areas --
def sort_areas(ov: Overview, areas: list[str]) -> list[str]:
    """Manually ordered areas first (in their order), then the rest by name."""
    rank: dict[str, int] = {}
    for i, a in enumerate(ov.areas):
        rank.setdefault(a.lower(), i)
    return sorted(areas, key=lambda a: (0, rank[a.lower()], "") if a.lower() in rank else (1, 0, a.lower()))


def overview_areas(ws: Workspace, ov: Overview | None = None) -> list[str]:
    """Every area on the overview (folders, plus areas only closed projects still name), in order."""
    names = list(ws.areas())
    for p in ws.projects():
        a = project_area(ws, p)
        if a not in names:
            names.append(a)
    return sort_areas(ov or overview(ws), names)


def move_area(ws: Workspace, area: str, to: int | None = None, before: str | None = None,
              after: str | None = None) -> list[str]:
    """Reorder an area: to a 1-based position, or just before/after another area.
    Writes the whole area order."""
    ov = overview(ws)
    all_areas = overview_areas(ws, ov)
    if area not in all_areas:
        raise OpError(f"no area '{area}'")
    rest = [a for a in all_areas if a != area]
    if to is not None:
        if not 1 <= to <= len(rest) + 1:
            raise OpError(f"position must be 1–{len(rest) + 1}")
        i = to - 1
    else:
        ref = before or after or ""
        if ref not in rest:
            raise OpError(f"no area '{ref}'")
        i = rest.index(ref) + (1 if after else 0)
    rest.insert(i, area)
    ov.areas = rest
    _write_overview(ws, ov)
    return rest


def reset_area_order(ws: Workspace) -> None:
    """Areas back to alphabetical."""
    ov = overview(ws)
    ov.areas = []
    _write_overview(ws, ov)


def set_collapsed(ws: Workspace, areas: list[str], collapsed: bool) -> None:
    """Collapse areas on the overview to just their heading (or expand them again)."""
    ov = overview(ws)
    existing = overview_areas(ws, ov)
    unknown = [a for a in areas if a not in existing]
    if unknown:
        raise OpError(f"no area '{unknown[0]}'")
    names = {a.lower() for a in areas}
    keep = [a for a in ov.collapsed if a.lower() not in names]
    if collapsed:
        keep += areas
    have = {a.lower() for a in existing}
    ov.collapsed = [a for a in keep if a.lower() in have]           # forget deleted areas
    _write_overview(ws, ov)


# -- projects within an area --
def default_sort_key(p: Project) -> tuple:
    return STATUS_ORDER.get("legacy" if p.legacy else p.status, 9), p.title.lower()


def sort_projects(ov: Overview, area: str, projects: list[Project]) -> list[Project]:
    """Manually ordered projects first (in their order), then the rest by status and title."""
    rank: dict[str, int] = {}
    for i, n in enumerate(ov.order.get(area, [])):
        rank.setdefault(n.lower(), i)
    return sorted(projects, key=lambda p: (0, rank[p.folder_name.lower()], ()) if p.folder_name.lower() in rank
                  else (1, 0, default_sort_key(p)))


def area_projects(ws: Workspace, area: str, ov: Overview | None = None) -> list[Project]:
    """Every project of an area (closed ones included), in overview order."""
    ov = ov or overview(ws)
    return sort_projects(ov, area, [p for p in ws.projects() if project_area(ws, p) == area])


def move_project(ws: Workspace, p: Project, to: int | None = None, before: str | None = None,
                 after: str | None = None) -> list[Project]:
    """Reorder a project within its area: to a 1-based position, or just before/after another project
    (by folder name). Writes the area's whole order, so later status changes no longer reorder it."""
    area, ov = project_area(ws, p), overview(ws)
    rest = [q for q in area_projects(ws, area, ov) if q.folder_name.lower() != p.folder_name.lower()]
    if to is not None:
        if not 1 <= to <= len(rest) + 1:
            raise OpError(f"position must be 1–{len(rest) + 1}")
        i = to - 1
    else:
        ref = (before or after or "").lower()
        hits = [k for k, q in enumerate(rest) if q.folder_name.lower() == ref]
        if not hits:
            raise OpError(f"no project '{before or after}' in area '{area}'")
        i = hits[0] + (1 if after else 0)
    rest.insert(i, p)
    ov.order[area] = [q.folder_name for q in rest]
    _write_overview(ws, ov)
    return rest


def reset_order(ws: Workspace, area: str | None = None) -> None:
    """Projects back to the default order (status, then name) in one area, or in all."""
    ov = overview(ws)
    if area is None:
        ov.order = {}
    else:
        ov.order.pop(area, None)
    _write_overview(ws, ov)


def retarget_overview(ws: Workspace, old: str, new: str) -> None:
    """After a project rename, keep its place."""
    if not overview_path(ws).exists():
        return
    ov = overview(ws)
    ov.order = {a: [new if n.lower() == old.lower() else n for n in names] for a, names in ov.order.items()}
    _write_overview(ws, ov)


# ---- Today list (0 - Today/README.md: tasks to do today, many copied from projects) ----
# A copied task and its original share a hidden id ("<!-- task:k3x9q2 -->" at the end of
# both lines); ticking either one ticks every task with that id. Mirrors ios/ProjKit Ops.
TODAY_README = """---
format: 1
title: Today
area: Today
status: active
---

## Tasks
"""


def new_task_id() -> str:
    import secrets
    alphabet = "abcdefghijkmnpqrstuvwxyz23456789"
    return "".join(secrets.choice(alphabet) for _ in range(8))


def body_set_task_id(body: str, index: int, task_id: str) -> str:
    """Gives task `index` a link id (replacing any it had)."""
    lines, i = _task_line(body, index)
    lines[i] = lines[i][:6] + split_task_text(lines[i][6:])[0] + _task_suffix(task_id)
    return "\n".join(lines) + "\n"


def ensure_today(ws: Workspace) -> Project:
    t = ws.today()
    if t is None:
        require_root(ws)
        ws.today_dir.mkdir(exist_ok=True)
        readme = ws.today_dir / README
        if not readme.exists():
            readme.write_text(TODAY_README)
        t = Project.load(ws.today_dir)
    return t


def linked_projects(ws: Workspace) -> list[Project]:
    """Everything a task link can point into: all projects (closed too) plus Today, Week and the Archive."""
    extra = [q for q in (ws.today(), ws.week(), ws.archive()) if q is not None and q.parse_error is None]
    return [p for p in ws.projects() if not p.legacy and p.parse_error is None] + extra


def sync_task_done(ws: Workspace, task_id: str, done: bool, skip: Path | None = None) -> int:
    """Sets done on every task carrying `task_id` (except in `skip`'s folder). Returns how many changed."""
    changed = 0
    for q in linked_projects(ws):
        if skip is not None and q.dir.resolve() == skip.resolve():
            continue
        body = q.body
        while True:                      # positions shift as tasks settle: look again after each one
            i = next((n for n, (tid, d) in enumerate(_task_ids_done(body))
                      if tid == task_id and d != done), None)
            if i is None:
                break
            body, _ = body_settle_task(body_set_task(body, i, done), i)
            changed += 1
        if body != q.body:
            q.body = body
            if done:
                _complete_if_all_done(q, ws)
            q.save()
    return changed


def today_ids(ws: Workspace) -> set[str]:
    t = ws.today()
    return {x["id"] for x in t.tasks if x["id"]} if t else set()


def task_sources(ws: Workspace) -> dict[str, Project]:
    """Link id -> the project (not Today) whose task carries it (the Archive for archived tasks)."""
    out = {}
    archive = ws.archive()
    for q in ws.projects() + ([archive] if archive else []):
        if q.legacy or q.parse_error:
            continue
        for t in q.tasks:
            if t["id"]:
                out.setdefault(t["id"], q)
    return out


def today_sources(ws: Workspace) -> dict[str, tuple[str, Project | None]]:
    """Link id -> (label, project) for Today's "from …" line; an archived original reads
    "<project> (archived)" with no project."""
    out: dict[str, tuple[str, Project | None]] = {}
    for tid, q in task_sources(ws).items():
        if ws.is_archive(q):
            src = next((t["from"] for t in q.tasks if t["id"] == tid), None) or "Archive"
            out[tid] = (f"{src} (archived)", None)
        else:
            out[tid] = (q.title, q)
    return out


def copy_to_today(ws: Workspace, p: Project, ref: str) -> tuple[dict, bool]:
    """Copies a project's task into Today, linked so done state stays in step.
    Returns (the Today task, False if it was already there)."""
    if ws.is_today(p):
        raise OpError("that task is already in Today")
    check_editable(p)
    i = _task_index(p, ref)
    t = p.tasks[i]
    tid = t["id"]
    if not tid:
        tid = new_task_id()
        p.body = body_set_task_id(p.body, i, tid)
        p.save()
    today = ensure_today(ws)
    for x in today.tasks:
        if x["id"] == tid:
            return x, False
    body = body_add_task(today.body, t["text"], tid)
    last = _task_count(body) - 1
    if t["done"]:
        body = body_set_task(body, last, True)
    today.body, j = body_settle_task(body, last)
    today.save()
    if not t["done"]:
        _add_to_week(ws, t["text"], tid)    # what's on for today is on for this week
    return today.tasks[j], True


def open_tasks(ws: Workspace, ov: Overview | None = None) -> list[dict]:
    """All Open Tasks: every not-done task of every project that isn't closed or archived (Today and the Archive
    aren't projects here), grouped by project in overview order (areas, then projects in each area).
    Each group is {"area", "project", "tasks": [(0-based index, task), ...]}; projects with no open
    tasks are left out. Mirrors ProjKit `Ops.openTasks`."""
    ov = ov or overview(ws)
    out = []
    for area in overview_areas(ws, ov):
        for p in area_projects(ws, area, ov):
            if p.legacy or p.parse_error or p.status in ("closed", ARCHIVED) or ws.is_in_closed(p):
                continue
            tasks = [(i, t) for i, t in enumerate(p.tasks) if not t["done"]]
            if tasks:
                out.append({"area": area, "project": p, "tasks": tasks})
    return out


def area_open_counts(ws: Workspace, ov: Overview | None = None) -> dict[str, int]:
    """Open tasks per area (the area headers' "Personal (7)"): the tasks All Open Tasks lists, so closed
    projects don't count. Every area is a key, 0 when it has none. Mirrors ProjKit `Ops.areaOpenCounts`."""
    ov = ov or overview(ws)
    out = {a: 0 for a in overview_areas(ws, ov)}
    for g in open_tasks(ws, ov):
        out[g["area"]] = out.get(g["area"], 0) + len(g["tasks"])
    return out


def copy_many_to_today(ws: Workspace, picks: list[tuple[Project, int]]) -> int:
    """Copies several tasks ((project, 0-based index) pairs) into Today, linked; returns how many were
    new there (ones already in Today are skipped). Mirrors ProjKit `Ops.copyManyToToday`."""
    added = 0
    for p, i in picks:
        added += copy_to_today(ws, p, str(i + 1))[1]
    return added


def today_list(ws: Workspace) -> Project:
    """The Today list as front ends show it: created if missing, with tasks whose scheduled date has come."""
    ensure_today(ws)
    deliver_scheduled(ws)
    return ws.today()


def _drop_from_today(ws: Workspace, ids: set[str]) -> int:
    """Removes Today's copies of the tasks with these link ids."""
    t = ws.today()
    if t is None or t.parse_error or not ids:
        return 0
    drop = [i for i, x in enumerate(t.tasks) if x["id"] in ids]
    body = t.body
    for i in reversed(drop):
        body = body_remove_task(body, i)
    if drop:
        t.body = body
        t.save()
    return len(drop)


def clear_today_done(ws: Workspace) -> int:
    """Removes ticked-off tasks from Today (their originals are untouched). Returns how many."""
    today = ws.today()
    if today is None:
        return 0
    done = [i for i, t in enumerate(today.tasks) if t["done"]]
    body = today.body
    for i in reversed(done):
        body = body_remove_task(body, i)
    if done:
        today.body = body
        today.save()
    return len(done)


# ---- Week list (0 - Week/README.md): what matters this week ----------------------
# Works like Today (copies share a link id with their original), plus: whatever goes into Today goes
# here too; a task leaves Week once it's done, archived, deleted from its project or its project is
# closed (`prune_week`); and tasks can be pinned to the top (`pinned:` link ids in the front matter,
# always quoted, kept in the same order as the tasks). Mirrors ios/ProjKit Ops (Week list).
WEEK_README = """---
format: 1
title: Week
area: Week
status: active
---

## Tasks
"""

WEEK_SORTS = ("project", "name")


def ensure_week(ws: Workspace) -> Project:
    w = ws.week()
    if w is None:
        require_root(ws)
        ws.week_dir.mkdir(exist_ok=True)
        readme = ws.week_dir / README
        if not readme.exists():
            readme.write_text(WEEK_README)
        w = Project.load(ws.week_dir)
    return w


def week_list(ws: Workspace) -> Project:
    """The Week list as front ends show it: created if missing, with tasks whose scheduled date has come,
    finished tasks pruned."""
    ensure_week(ws)
    deliver_scheduled(ws)
    prune_week(ws)
    return ws.week()


def week_ids(ws: Workspace) -> set[str]:
    w = ws.week()
    return {x["id"] for x in w.tasks if x["id"]} if w else set()


def week_pinned(w: Project) -> list[str]:
    """Link ids of the pinned Week tasks."""
    v = w.meta.get("pinned")
    return [str(x) for x in v if x is not None] if isinstance(v, list) else []


def _set_pinned(w: Project, ids: list[str]) -> None:
    w.meta["pinned"] = CommentedSeq(DoubleQuotedScalarString(i) for i in ids)


def _pinned_in_order(w: Project, pins: list[str]) -> list[str]:
    """`pins` that are on the list, in task order."""
    pins = set(pins)
    return [t["id"] for t in w.tasks if t["id"] in pins]


def _add_to_week(ws: Workspace, text: str, tid: str) -> tuple[dict, bool]:
    w = ensure_week(ws)
    for x in w.tasks:
        if x["id"] == tid:
            return x, False
    body = body_add_task(w.body, text, tid)
    w.body, j = body_settle_task(body, _task_count(body) - 1)
    w.save()
    return w.tasks[j], True


def copy_to_week(ws: Workspace, p: Project, ref: str) -> tuple[dict, bool]:
    """Copies a task (of a project, or of Today) onto the Week list, linked so done state stays in step.
    Returns (the Week task, False if it was already there)."""
    if ws.is_week(p) or ws.is_archive(p):
        raise OpError("only tasks of a project or of Today can go on the Week list")
    check_editable(p)
    i = _task_index(p, ref)
    t = p.tasks[i]
    if t["done"]:
        raise OpError(f"“{t['text']}” is already done")
    tid = t["id"]
    if not tid:
        tid = new_task_id()
        p.body = body_set_task_id(p.body, i, tid)
        p.save()
    return _add_to_week(ws, t["text"], tid)


def _drop_from_week(ws: Workspace, ids: set[str]) -> int:
    w = ws.week()
    if w is None or w.parse_error or not ids:
        return 0
    drop = [i for i, t in enumerate(w.tasks) if t["id"] in ids]
    return _remove_week_tasks(w, drop)


def _remove_week_tasks(w: Project, drop: list[int]) -> int:
    tasks = w.tasks
    body = w.body
    for i in reversed(drop):
        body = body_remove_task(body, i)
    left = {t["id"] for i, t in enumerate(tasks) if i not in drop and t["id"]}
    pins = week_pinned(w)
    kept = [x for x in pins if x in left]
    if not drop and kept == pins:
        return 0
    w.body = body
    if kept != pins:
        _set_pinned(w, kept)
    w.save()
    return len(drop)


def prune_week(ws: Workspace) -> int:
    """Takes finished tasks off the Week list: done ones, and copies whose original is done, archived (as
    a task) or in a closed or archived project. Returns how many."""
    w = ws.week()
    if w is None or w.parse_error:
        return 0
    ended: set[str] = set()
    for q in ws.projects() + [x for x in (ws.today(), ws.archive()) if x is not None]:
        if q.legacy or q.parse_error:
            continue
        gone = ws.is_archive(q) or q.status in ("closed", ARCHIVED) or ws.is_in_closed(q)
        ended |= {t["id"] for t in q.tasks if t["id"] and (gone or t["done"])}
    return _remove_week_tasks(w, [i for i, t in enumerate(w.tasks) if t["done"] or t["id"] in ended])


def body_reorder_tasks(body: str, order: list[int]) -> str:
    """Puts the tasks (with their detail lines) in `order` (old 0-based indexes, new order first)."""
    cur = list(range(len(order)))
    for k, want in enumerate(order):
        j = cur.index(want)
        if j != k:
            body = body_move_task(body, j, k)
            cur.insert(k, cur.pop(j))
    return body


def pin_week_task(ws: Workspace, ref: str, pinned: bool = True) -> dict:
    """Pins a Week task to the very top (or unpins it: it goes just below the pinned ones)."""
    w = ensure_week(ws)
    i = _task_index(w, ref)
    tid = w.tasks[i]["id"]
    if not tid:
        tid = new_task_id()
        w.body = body_set_task_id(w.body, i, tid)
    others = [x for x in _pinned_in_order(w, week_pinned(w)) if x != tid]
    if pinned:
        w.body = body_move_task(w.body, i, 0)
        _set_pinned(w, [tid] + others)
    else:
        w.body = body_move_task(w.body, i, len(others))
        _set_pinned(w, others)
    w.save()
    return next(t for t in w.tasks if t["id"] == tid)


def move_week_task(ws: Workspace, ref: str, position: int) -> dict:
    """Moves a Week task to 1-based `position`, kept within its group: pinned tasks stay on top."""
    w = ensure_week(ws)
    i = _task_index(w, ref)
    t = w.tasks[i]
    pins = _pinned_in_order(w, week_pinned(w))
    k = len(pins)
    lo, hi = (1, k) if t["id"] in pins else (k + 1, len(w.tasks))
    w.body = body_move_task(w.body, i, max(lo, min(position, hi)) - 1)
    if t["id"] in pins:
        _set_pinned(w, _pinned_in_order(w, pins))
    w.save()
    return t


def sort_week(ws: Workspace, by: str) -> None:
    """Sorts the Week tasks below the pinned ones: by project (then the list's order; tasks of no
    project last) or by name. Pinned tasks keep their places."""
    if by not in WEEK_SORTS:
        raise OpError(f"bad sort '{by}' (use {', '.join(WEEK_SORTS)})")
    w = ensure_week(ws)
    pins = set(week_pinned(w))
    tasks = w.tasks
    src = {tid: label for tid, (label, _) in today_sources(ws).items()}

    def key(i: int):
        t = tasks[i]
        if by == "name":
            return (t["text"].casefold(), i)
        label = src.get(t["id"] or "", "")
        return (label == "", label.casefold(), i)
    top = [i for i, t in enumerate(tasks) if t["id"] in pins]
    rest = sorted((i for i, t in enumerate(tasks) if t["id"] not in pins), key=key)
    body = body_reorder_tasks(w.body, top + rest)
    if body != w.body:
        w.body = body
        w.save()


# ---- Archive (0 - Archive/README.md): tasks moved out of their projects ----------
ARCHIVE_README = """---
format: 1
title: Archive
area: Archive
status: active
---

## Tasks
"""

ARCHIVE_SORTS = ("newest", "oldest", "name", "project")


def ensure_archive(ws: Workspace) -> Project:
    a = ws.archive()
    if a is None:
        require_root(ws)
        ws.archive_dir.mkdir(exist_ok=True)
        readme = ws.archive_dir / README
        if not readme.exists():
            readme.write_text(ARCHIVE_README)
        a = Project.load(ws.archive_dir)
    return a


def archive_task(ws: Workspace, p: Project, ref: str, date: dt.date | None = None) -> dict:
    """Moves a task (with its notes and attachments) from its project to the Archive, recording
    the project and today's date. Its Today link id is kept. Returns the archived task."""
    if ws.is_list(p):
        raise OpError("only tasks in a project can be archived")
    check_editable(p)
    i = _task_index(p, ref)
    a = ensure_archive(ws)
    body = body_add_task_block(a.body, body_task_block(p.body, i))
    a.body = body_set_task_archived(body, len(task_blocks(body.split("\n"))) - 1,
                                    (date or _today()).isoformat(), p.folder_name)
    _check_photo_move(p.tasks[i]["photos"], p.dir, a.dir)
    docs = _task_docs(p.tasks[i])
    _check_doc_move(docs, p.dir, a.dir)
    a.save()                                 # written before the original is removed: never lost
    _move_photos(p.tasks[i]["photos"], p.dir, a.dir)
    p.body = body_remove_task(p.body, i)
    _move_docs(docs, p.dir, a.dir, local_doc_refs(p.body))
    p.save()
    prune_week(ws)                           # an archived task leaves the Week list
    return a.tasks[-1]


def archived_tasks(ws: Workspace, project: str | None = None, since: dt.date | None = None,
                   sort: str = "newest") -> list[tuple[int, dict]]:
    """(index in the Archive, task) pairs, optionally only those from `project` (folder name,
    case-insensitive) or archived on or after `since`, sorted newest first, oldest first,
    by name or by project."""
    a = ws.archive()
    if a is None:
        return []
    return filter_archived(list(enumerate(a.tasks)), project, since, sort)


def filter_archived(items: list[tuple[int, dict]], project: str | None = None, since: dt.date | None = None,
                    sort: str = "newest") -> list[tuple[int, dict]]:
    if sort not in ARCHIVE_SORTS:
        raise OpError(f"bad sort '{sort}' (use {', '.join(ARCHIVE_SORTS)})")
    out = [(i, t) for i, t in items
           if (project is None or (t["from"] or "").lower() == project.lower())
           and (since is None or (t["archived"] or "") >= since.isoformat())]
    newest = lambda x: (x[1]["archived"] or "", x[0])            # latest date, then latest archived
    if sort == "newest":
        out.sort(key=newest, reverse=True)
    elif sort == "oldest":
        out.sort(key=newest)
    elif sort == "name":
        out.sort(key=lambda x: (x[1]["text"].casefold(), x[0]))
    else:
        out.sort(key=lambda x: (x[1]["archived"] or "", x[0]), reverse=True)
        out.sort(key=lambda x: (x[1]["from"] or "").casefold())
    return out


def archive_projects(ws: Workspace) -> list[str]:
    """Original project names found in the Archive, A-Z."""
    a = ws.archive()
    names = {t["from"] for t in a.tasks if t["from"]} if a else set()
    return sorted(names, key=str.casefold)


def restore_task(ws: Workspace, ref: str) -> tuple[dict, Project]:
    """Moves an archived task back to its project's task list (above the done tasks when open)."""
    a = ws.archive()
    if a is None:
        raise OpError("the Archive is empty")
    i = _task_index(a, ref)
    t = a.tasks[i]
    p = next((q for q in ws.projects() if t["from"] and q.folder_name.lower() == t["from"].lower()), None)
    if p is None:
        raise OpError(f"project '{t['from']}' no longer exists")
    if p.legacy or p.parse_error:
        raise OpError(f"'{p.folder_name}' can't be edited right now")
    check_editable(p)
    body = body_add_task_block(p.body, body_task_block(a.body, i))
    p.body, j = body_settle_task(body_set_task_archived(body, _task_count(body) - 1, None, None),
                                 _task_count(body) - 1)
    _check_photo_move(t["photos"], a.dir, p.dir)
    docs = _task_docs(t)
    _check_doc_move(docs, a.dir, p.dir)
    p.save()
    _move_photos(t["photos"], a.dir, p.dir)
    a.body = body_remove_task(a.body, i)
    _move_docs(docs, a.dir, p.dir, local_doc_refs(a.body))
    a.save()
    return p.tasks[j], p


def move_task_to(ws: Workspace, p: Project, ref: str, dest: Project) -> dict:
    """Moves a task (with its notes, attachments and photo files) to another project's task list
    (above its done tasks when open). Its Today link id is kept, so a copy in Today keeps syncing. Returns the moved task."""
    if any(ws.is_list(q) for q in (p, dest)):
        raise OpError("tasks can only be moved between projects")
    if p.dir.resolve() == dest.dir.resolve():
        raise OpError("the task is already in that project")
    if dest.legacy or dest.parse_error:
        raise OpError(f"'{dest.folder_name}' can't be edited right now")
    check_editable(p)
    check_editable(dest)
    i = _task_index(p, ref)
    photos = p.tasks[i]["photos"]
    _check_photo_move(photos, p.dir, dest.dir)
    docs = _task_docs(p.tasks[i])
    _check_doc_move(docs, p.dir, dest.dir)
    body = body_add_task_block(dest.body, body_task_block(p.body, i))
    dest.body, j = body_settle_task(body, _task_count(body) - 1)
    dest.save()                              # written before the original is removed: never lost
    _move_photos(photos, p.dir, dest.dir)
    p.body = body_remove_task(p.body, i)
    _move_docs(docs, p.dir, dest.dir, local_doc_refs(p.body))
    p.save()
    return dest.tasks[j]


def retarget_archived(ws: Workspace, old: str, new: str) -> int:
    """After a project rename, points its archived tasks at the new name. Returns how many."""
    a = ws.archive()
    if a is None or a.parse_error:
        return 0
    body, n = a.body, 0
    for i, t in enumerate(a.tasks):
        if t["from"] and t["from"].lower() == old.lower():
            body = body_set_task_archived(body, i, t["archived"], new)
            n += 1
    if n:
        a.body = body
        a.save()
    return n
