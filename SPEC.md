# Project Folder Format — v1

This is the contract shared by the `proj` CLI, the web UI and the SwiftUI iPhone app (`ios/`).
The files are the source of truth; any index/database is a rebuildable cache.

## Layout

```
$PROJ_ROOT (default ~/Documents/Projects)
├── 0 - Idea Backlog.md          backlog (ideas.md format, see below)
├── 0 - Overview.md              optional: area order, collapsed areas, project order (see below)
├── 0 - Today/README.md          the Today list (see Tasks below), created on first use
├── 0 - Week/README.md           the Week list (see Tasks below), created on first use
├── 0 - Archive/README.md        archived tasks from all projects, created on first use
├── 1 - Template/                template copied by `proj new`
├── 2 - Closed/<Project>/        closed projects (flat; area kept in front matter)
├── 3 - Receipts/                optional receipts root inside the workspace (iPhone setup for
│                                people without ~/Documents/Receipts; same <year>/ layout)
└── <Area>/<Project>/
    ├── README.md                required
    ├── Documents/               required: the project's own files (imported copies, see Project Files)
    ├── Photos/                  optional: photos added to the project or its tasks (created on first use)
    └── Receipts/                required (may stay empty; receipts are referenced, see below)
```

- Top-level folders whose names match `^\d+ - ` are reserved; all other top-level folders are **areas**.
- Hidden files (`.DS_Store`, …) are ignored.
- **No symlinks or Finder aliases.** `~/Documents` is iCloud-synced and symlinks do not sync reliably.

### Setup

A folder with no `1 - Template` and no areas (or no folder at all) **needs setup**. Setting it up
(`proj init`, the web UI's Set up page, the apps' Set Up Projects screen) creates, leaving anything that
exists alone: the folder itself, `1 - Template/` with `Documents/`, `Receipts/` and the default
`README.md` (the empty front matter and `## Description`, `## Project Files`, `## Notes`), `2 - Closed/`,
`0 - Idea Backlog.md` (`# Idea Backlog`), optionally `3 - Receipts/`, and the chosen areas. Area names
follow the naming rules below, can't match `^\d+ - `, and are unique ignoring case. Before setup, tools
don't write into the folder: Today, Week and the Archive are created on first use only in a folder that exists.
When `PROJ_RECEIPTS` isn't set, a workspace with its own `3 - Receipts/` uses it as the receipts root if
`~/Documents/Receipts` doesn't exist.

## README.md

YAML front matter, then a Markdown body.

```yaml
---
format: 1
title: Digital Photo Archive        # display name; should equal the folder name
area: Digital Infrastructure        # must equal parent folder unless closed
status: active                      # idea | backlog | active | blocked | on-hold | completed-on-hold | archived | closed
created: 2026-11-02
closed: null                        # date when status = closed
tags: [photos]
goals:
  - text: Define updated storage structure
    done: false
  - text: Define keyword scheme
    done: true
    done_on: 2026-11-05
links:
  - title: Web-Check
    url: https://github.com/Lissy93/web-check
receipts:
  - path: 2026/2026-11-04 B&H scanner.pdf   # relative to $PROJ_RECEIPTS (default ~/Documents/Receipts)
    amount: 412.50
    vendor: B&H
    date: 2026-11-04
---

## Description
Free text.

## Tasks
- [ ] Order scanner
  - Ask about the 3-year warranty
  - [Quote](<Documents/Quotes/Epson FF-680W.pdf>)
  - [Product page](https://epson.com/ff-680w)
- [x] Pick storage location

## Project Files
- [Scanner manual](<Documents/Manuals/Epson FF-680W.pdf>)
- [Planning doc](https://docs.google.com/document/d/…/edit)

## Notes
### 2026-11-02
- Initial template format
```

Rules:
- Front-matter key order must be preserved by writers. Keys a writer does not change must be
  preserved; the Python tool also keeps comments, and the iPhone app re-emits untouched keys
  byte-for-byte (comments on changed keys may be dropped).
- The iPhone app only edits keys it fully understands (scalars, flow lists, block lists of
  scalars or flat mappings); keys using other YAML (block scalars, anchors, nesting) are left as is.
- Dates are ISO `YYYY-MM-DD`.
- Notes are `### YYYY-MM-DD` headings under `## Notes`, newest last; writers append to today's heading or create it.
- Tasks are GitHub-style task-list lines (`- [ ] text`, `- [x] text`) in an optional `## Tasks` section; any other
  lines in that section (intro text, indented details) are kept. Tasks are numbered by order of their lines.
  Writers add new tasks after the last task line, creating the section just before `## Notes` (or at the end)
  when missing; editing or ticking changes only that line. When ticking a task leaves every task of a project
  done (ticked there or through its copy in Today), writers set `status: completed-on-hold` (shown as
  "Completed – On Hold"); closed projects, Today and the Archive are left alone, and unticking doesn't change
  the status back. Indented, non-blank lines directly under a task
  are its details: moving or deleting a task moves or deletes them with it. List order is the file order,
  so reordering moves lines. A task's attachments are detail lines that are indented Project Files links
  (`  - [Friendly name](<Documents/…>)`, `  - [Name](<./Documents/…>)` or `  - [Name](https://…)`, same target
  rules as Project Files below); writers indent them two spaces and add new ones after the task's last
  attachment (else at the end of its detail lines), and a new task goes after the last task's detail lines.
  Files are referenced by path; only importing copies them (see Project Files); `proj lint` reports
  attachments pointing at missing files as L014. Every other detail line is a
  task note, shown indented below the task: its text is the line without indentation and without a leading
  `- ` or `* `. Writers store a note as one line `  - text` (newlines folded to spaces), add new ones after
  the task's last note (else directly under the task line), and refuse a note that would read as an attachment. Goals (front matter) are longer-term outcomes;
  tasks are the to-do checklist.
- **Photos:** a photo is a file in the project's own `Photos/` folder, shown with a Markdown image line whose
  alt text is its note: `- ![Hinges on the left doors](<Photos/2026-11-06 101230-k3x9.jpg>)`. Project photos
  are lines in an optional `## Photos` section (writers create it just before `## Notes`, or at the end, and add
  new photos after the last one); a task's photos are such lines indented two spaces among its detail lines
  (added after its last photo, else at the end of its detail lines), and are neither attachments nor notes.
  The path is always written in angle brackets, relative to the folder of the README, and must be
  `Photos/<file name>` (no subfolders, no leading dot); other images are ordinary text. Notes are one line, may
  be empty, and `[`/`]` are written as `(`/`)`. File names are `YYYY-MM-DD HHMMSS-xxxx.<ext>` (4 chars of
  `a-z2-9`); the iPhone app saves JPEGs at most 2560 px on the long side. Proj creates these files (photos from
  the camera or Photos, uploads, `proj photo add` copies), so removing a photo, or a task with photos, deletes
  the file unless another line still shows it. Archiving a task moves its photo files to `0 - Archive/Photos/`
  and restoring moves them back, so paths stay the same. `proj lint` reports photos whose file is missing as L015.
- **Today list:** `0 - Today/README.md` at the projects root is a project outside the areas (front matter
  `title: Today`, `area: Today`), created on first use. Its `## Tasks` are the tasks to do today. A task copied
  in from a project gets a link id, written at the end of both task lines as `<!-- task:k3x9q2ab -->` (8 chars
  of `a-z2-9`, hidden when rendered); the visible text is the line without it, and editing a task keeps it.
  Ticking or unticking any task with an id sets every task with that id (in Today and all projects, closed
  ones included) the same way. A task is copied at most once; removing or clearing it from Today leaves the
  original alone. Tasks added directly to Today have no id when added by hand, but writers that also keep
  the Week list give them one (below).
- **Week list:** `0 - Week/README.md` at the projects root is a project outside the areas (front matter
  `title: Week`, `area: Week`), created on first use. Its `## Tasks` are what matters this week and work like
  Today's: copies share the original's link id, and ticking either ticks both. In addition:
  - Whatever goes into Today goes on the Week list too: a task copied into Today from a project (unless it's
    already done), and a task added directly to Today, which then gets a link id shared by both copies.
    Tasks can also be copied onto the Week list directly from a project or added to it directly (with an id).
    A task is on the list at most once.
  - A task leaves the Week list when it's done (ticked anywhere), when its original is deleted from or
    archived out of its project, or when its project is closed or deleted. Writers prune on those operations and again
    whenever the list is shown, so changes made by hand are caught too. Removing a task from Today doesn't
    touch Week.
  - Pinned tasks: `pinned:` in the front matter lists their link ids, always double-quoted, in the same order
    as the tasks (`pinned:\n  - "k3x9q2ab"`). Pinned tasks sit at the top of the list: pinning moves a task
    to the very top, unpinning moves it just below the pinned ones, and moving a task keeps it within its
    group. A finished pinned task's id is dropped from the list (`pinned: []` when none are left).
  - Sorting (by project title A–Z with tasks of no project last, or by task text A–Z) reorders only the
    tasks below the pinned ones and keeps their relative order otherwise.
- **Archive:** `0 - Archive/README.md` at the projects root is a project outside the areas (front matter
  `title: Archive`, `area: Archive`), created on first use. Archiving moves a project task with its detail
  lines to the end of the Archive's `## Tasks` (written there before it is removed from the project) and
  marks it `<!-- archived:YYYY-MM-DD from:<project folder> -->` after the text and before any link id:
  `- [x] Order scanner <!-- archived:2026-11-05 from:Photo Archive --> <!-- task:k3x9q2ab -->`. The visible
  text is the line without both comments; editing keeps them. Project names containing `-->` can't be
  recorded. Renaming a project rewrites its archived tasks' `from:`. Restoring moves the task back to the
  end of that project's tasks (closed projects included) without the marker; the link id stays, so a copy
  still in Today keeps syncing either way. Today and Archive tasks can't be archived.
- **Reminders:** scheduling an Apple Reminder for a task (in the Reminders list `Projects Tasks`, created on
  first use; its notes are `Project: <title>`) records the local time on the task line as
  `<!-- reminder:YYYY-MM-DDTHH:MM -->`, after the text and before any archive marker and link id:
  `- [ ] Call the plumber <!-- reminder:2026-11-10T09:00 --> <!-- task:k3x9q2ab -->`. The visible text is the
  line without it; editing, archiving, restoring and moving keep it; scheduling again replaces it. It is not
  copied to Today. Clearing it only removes the marker (the reminder stays in Reminders).
- **Scheduled tasks:** a project's open task can be scheduled for a date (today or later), recorded on the task
  line as `<!-- scheduled:YYYY-MM-DD -->` after the text and before any reminder, archive marker and link id:
  `- [ ] Mow the lawn <!-- scheduled:2026-12-05 --> <!-- reminder:2026-12-05T09:00 --> <!-- task:k3x9q2ab -->`.
  The visible text is the line without it; editing, archiving, restoring and moving keep it. Today, Week and
  Archive tasks can't be scheduled, nor can done ones.
  - When the date has come (that day or later) and the task is still open and its project isn't closed, writers
    copy it into Today (and so onto the Week list, as for any copy into Today, also when it was in Today
    already), and mark it `<!-- scheduled:YYYY-MM-DD added -->` so it is added once: removing it from Today
    doesn't bring it back. Writers do this whenever Today or Week is shown (the web UI on every page, the apps
    also once a day on reload), so dates are caught however the file was edited.
  - Scheduling (with a new date) or removing the date takes the task's copies off Today and Week; a task
    scheduled for today is then added straight back. Setting the date the task already has changes nothing.
- **Moving a task to another project:** the task line with all its detail lines (notes, attachments, photos)
  goes unchanged to the end of the other project's tasks (closed projects included), written there before
  it is removed from the first project. Its photo files move to the other project's `Photos/` (same paths);
  if a file of that name is already there, the move is refused. Its imported files (`./Documents/…`
  attachments) go along the same way, and also when a task is archived (to `0 - Archive/Documents/`) or
  restored: same paths, refused only when a different file has the path there (an identical one is fine);
  a file another link left behind still points at is copied rather than moved, and folders left with no
  visible files are removed. The link id stays, so a copy in Today keeps
  syncing. Today and Archive tasks can't be moved this way.
- Unknown front-matter keys must be preserved (forward compatibility).

- Project Files entries are Markdown links on their own line: `- [Friendly name](<target>)`. The target is
  a URL (`scheme://…`), a file path relative to the home folder that starts with `Documents/`
  (so it resolves to ~/Documents on the Mac and iCloud Drive › Documents on the iPhone), or a path in the
  project's own `Documents/` folder that starts with `./Documents/`, relative to the folder of the README
  (so it moves with the project: rename, close, another area, a shared projects folder). File targets are
  always written in angle brackets; URLs only when they contain spaces or parentheses. Names never contain
  `[` or `]` (writers replace them with parentheses); an empty name defaults to the file name without its
  extension, or the URL's host without `www.`. Targets must not contain `<`, `>`, `..` segments or line
  breaks. Other lines in the section are free text and are kept. `proj lint` reports links to missing
  files as L014.
- **Importing** copies files or folders into the project's `Documents/` folder and adds a `./Documents/…`
  link per copied file, after the last Project Files entry or the task's last attachment, named by default.
  A folder keeps its structure (`./Documents/Quotes/Old/c.txt`); hidden files and folders are skipped; files
  are listed A–Z ignoring case, a folder's files where the folder sorts. A top-level name already in
  `Documents/` (ignoring case) gets ` 2`, ` 3`… before its extension (folders: at the end):
  `quote.pdf` → `quote 2.pdf`. Removing a link, or the task, leaves the copy in place.

Optional keys written by tools:
- `migrated_from: Readme.pages` — set by `proj migrate`; the original is kept as `Readme.legacy.pages`.

## Idea backlog (`0 - Idea Backlog.md`)

A heading/intro followed by one `- ` bullet per idea. Writers preserve everything before the first bullet.

```markdown
# Idea Backlog

- Backyard Sequoia tree
```

## Overview layout (`0 - Overview.md`)

Optional; written on the first reorder or collapse. Areas are named by folder name; projects by folder
name, matched case-insensitively.

```markdown
# Overview

Layout of the Projects overview: area order, collapsed areas, and project order within areas. Written by proj; safe to edit.

## Areas

- House
- Digital Infrastructure

## Collapsed

- Digital Infrastructure

## Order

### House
- Roof Repair
- Garden
```

- `## Areas`: the area order, top first. Listed areas come first, then unlisted ones (e.g. new areas) A–Z.
  Moving an area writes the complete list; resetting removes it.
- `## Collapsed`: areas shown as just their name (their projects hidden). Writers drop areas that no longer exist.
- `## Order`: one `### <Area>` per area whose projects were reordered, top first. Listed projects come first,
  then unlisted ones (e.g. new projects) by status (active, blocked, on-hold, completed-on-hold, backlog, idea, archived, closed), then
  title. Closed projects are listed under the area in their front matter, since the Closed filter shows
  them there. Reordering writes the area's complete list, so after that, status changes no longer move
  projects in that area. Resetting an area removes its list. Names that match no project are ignored.
- Renaming a project rewrites its name under `## Order`. Writers keep the text before the first `## `
  heading and any other `## ` sections.

## Receipts

The receipt file is the single source of truth. Adding a receipt records where the file already is;
it is **never copied or moved**. Each entry's `path` is either

- relative to `$PROJ_RECEIPTS` (default `~/Documents/Receipts`) when the file lives there, e.g. `2026/2026-10-09 Shingles.pdf`, or
- `Documents/…` (relative to the home folder, the same form as Project Files) for a file anywhere else under `~/Documents`.

Files outside `~/Documents` are refused, since the iPhone app could not reach them. The only time a new
file is written is a receipt that has no other original: a document scanned on the iPhone, or a photo
taken from Photos (apps: Add Receipt › Choose from Photos; web: "Add receipt from Photos";
CLI: `proj receipt import`). It is saved as `$PROJ_RECEIPTS/<year>/YYYY-MM-DD <description>.<ext>`
(`.pdf` for scans, `.jpg` from the apps; the description defaults to the vendor, else `Receipt`), and an
existing file of that name is never overwritten. Receipt files carry the Finder tag `receipt`
(the iPhone app cannot set tags; `proj lint` reports untagged receipts as L013 and `--fix` adds the tag).

## Deleting a project

Deleting moves the project's folder, open or closed, to the Trash (macOS) or Recently Deleted (the Files app on
iPhone and iPad), never erasing it, so it can be put back. Writers then take the Today and Week copies of its
tasks off those lists (by link id), and drop its name from the manual project order in `0 - Overview.md`.
Archived tasks stay in `0 - Archive` with their "from" project name. Only projects can be deleted: not Today,
Week, the Archive, the Template or an area.

## Archived projects

`status: archived` makes a project read-only. While a project has it, writers change nothing in its folder:
not its README (goals, tasks, notes, sections, links, receipts, title), not its photos, and they don't close,
rename, delete or move tasks into or out of it, archive its tasks or copy them to Today or Week. The one
change allowed is a new status (any but `closed`), which makes it editable again. Setting `archived` takes its
tasks' copies off the Week list (as closing does); copies in Today stay, but can't be ticked while the
original is archived, since that would tick the original. Its scheduled tasks aren't delivered to Today
until it has another status, and its open tasks are left out of All Open Tasks and the areas' counts.
It stays in its area (it is not moved like a closed project) and can still be reordered on the overview,
since that changes `0 - Overview.md`, not the project. A writer that is about to save a project re-reads
its README and refuses when both the file and the new content say `archived`.

## Naming

Project folder names are unique across all areas (case-insensitive), because `2 - Closed` is flat.

## Machine schema

`schema/project.schema.json` (JSON Schema 2020-12) validates the front matter.
