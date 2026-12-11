---
product: Projbook
title: User Guide
subtitle: Install, set up and start tracking your projects on iPhone, iPad and Mac
---

# Projbook User Guide

[TOC]

## Welcome to Projbook

Projbook is a project tracker for everything in your life that has more than one step: renovating a
kitchen, planting a vegetable garden, training for a marathon, planning a trip, building a side project.
It gives each of these a home with its goals, tasks, notes, photos, documents, links and receipts, and it
shows you what to do next, today and this week.

What makes Projbook different is **where your information lives**. Most project apps keep your plans inside
their own database, on their own servers. Projbook keeps every project as an ordinary folder in **your own
iCloud Drive**, with a plain, readable text file inside. The app is a polished way to work with those
folders, but the folders are yours: you can open them in the Files app or Finder, read them in any text
editor, back them up, and keep them forever, with or without Projbook.

Projbook runs on **iPhone, iPad and Mac**. All your devices work on the same folders, so a task you tick off
on your phone is ticked off on your Mac a moment later. There's no account to create, no server, no
subscription, and the app collects no data.

> **Note:** On your home screen and in the Dock, the app is called **Proj**. This guide calls it Projbook.

### Who this guide is for

This guide is for anyone starting out with Projbook. It explains how to install the app, set up your
projects folder, and use it day to day. You don't need any technical knowledge. A short appendix covers
the optional web interface and command-line tool for people who want them.

### How the guide is organized

1. **Why Projbook**: its main advantages and the kinds of things people use it for.
2. **Key concepts**: areas, projects, goals, tasks and the other building blocks.
3. **Installing Projbook** and **Setting up your projects folder**.
4. **Your first project**: a short walkthrough.
5. **Planning your day and week**: Today, Week, Open Tasks, scheduling and reminders.
6. **Keeping things organized**, **Sharing**, and **Tips and troubleshooting**.

## Why Projbook

### Key advantages

**Your data stays yours.** Every project is a folder in your iCloud Drive holding a text file you can read.
Nothing is locked inside an app. If you stop using Projbook tomorrow, your projects are still there, intact
and readable.

**Private by design.** There is no Projbook account and no Projbook server. Your projects travel only
between your own devices, through your own iCloud. The app collects no data of any kind.

**Everywhere you are.** Native apps for iPhone, iPad and Mac, all working on the same folders and kept in
sync by iCloud Drive. The apps work without a network connection and catch up when you're back online.

**From big picture to next step.** The Overview shows every area of your life at a glance, with progress
bars and spending. Today and Week show only what you've decided to do now. In between, Open Tasks lists
everything still to do across every project.

**Everything about a project in one place.** Goals and tasks sit beside notes, photos, links, documents and
receipts, so the quote from the contractor, the photo of the leak and the receipt for the shingles are all
in the Roof Repair project, not scattered across apps.

**Works with the tools you already use.** Tasks can become Apple Reminders. Documents stay where they are
in iCloud Drive and are linked, never duplicated. Photos come from the camera or your photo library.

**Free and open.** Projbook is open-source software under the MIT License. It has no ads, no in-app
purchases and no subscription.

### What people use it for

| Use | How Projbook helps |
|---|---|
| **Home improvement and repairs** | Track quotes, contractors and to-dos; attach photos of the problem and the result; keep receipts with their amounts, and see what each project has cost. |
| **Garden and outdoor projects** | Plan beds and planting with goals for the season; schedule tasks such as "Fertilize" for the right week; keep photos of progress. |
| **Health and fitness** | Break a goal such as a marathon into training tasks; copy this week's sessions to Today. |
| **Learning and hobbies** | Track courses, practice and materials; link to lessons and reference documents. |
| **Family and life admin** | Plan trips, events, school paperwork and finances; share a projects folder with family so everyone sees the same list. |
| **Side projects** | Keep goals, ideas and next steps for a website, a home server or a photo book, with links to the documents and services involved. |
| **Ideas for later** | Jot ideas down in the Idea Backlog without committing to them, and turn one into a project when you're ready. |

## Key concepts

Projbook has a small number of building blocks. Once you know them, everything else follows.

```
Projects folder (in iCloud Drive)
├── Home                         ← an area
│   ├── Kitchen Remodel          ← a project (goals, tasks, notes, photos…)
│   └── Roof Repair
├── Garden                       ← another area
│   └── Vegetable Beds
├── Today, Week, Archive         ← lists that span all projects
├── Idea Backlog                 ← ideas that aren't projects yet
└── Closed                       ← finished projects
```

### The projects folder

Everything lives in one **projects folder**, usually called *Projects*, in your iCloud Drive. You choose it
the first time you open the app, and every device you use should point at the same folder. Inside it are
your areas and a few special folders that Projbook manages for you (their names start with a number, such
as `0 - Today` or `2 - Closed`, so they sort to the top).

### Areas

An **area** is a part of your life that groups related projects: *Home*, *Garden*, *Health*, *Work*,
*Learning*. Areas are simply the folders at the top of your projects folder. You choose a few when you set
up, and you can add more at any time. On the Overview, each area shows its projects and how many open tasks
they have, for example *Home (8)*.

### Projects

A **project** is anything with an outcome and more than one step. Each project belongs to one area and is a
folder containing a `README.md` file (its goals, tasks and notes) plus subfolders for documents, photos and
receipts. A project page in the app brings all of these together:

| Part | What it's for |
|---|---|
| **Status** | Where the project stands (see the table below). |
| **Description** | A few lines on what the project is and why it matters. |
| **Goals** | The longer-term outcomes, such as "Choose cabinets" or "Pass the inspection". Tick them off as they're reached; the Overview shows a progress bar. |
| **Tasks** | The to-do checklist: the concrete next steps. Tasks can have their own notes, attachments, photos, a scheduled date and a reminder. |
| **Notes** | A dated journal. Each note is filed under the day you wrote it. |
| **Photos** | Pictures from the camera or your photo library, each with an optional caption. |
| **Project Files** | Links to documents elsewhere in iCloud Drive (manuals, plans, quotes) or to web pages, which are never moved or copied, and to files you **import**: copies kept in the project's own Documents folder. |
| **Links** | Web addresses related to the project. |
| **Receipts** | What you've spent, with vendor, amount and date, linked to the receipt file. The Overview shows each project's total. |

### Project status

| Status | Meaning |
|---|---|
| **Idea** | A possibility, not yet planned. |
| **Backlog** | Planned for later. |
| **Active** | Being worked on now. |
| **Blocked** | Waiting on something or someone. |
| **On Hold** | Paused on purpose. |
| **Completed – On Hold** | Every task is done. Projbook sets this automatically when you tick off the last open task, so you can decide whether to close the project or add more. |
| **Archived** | Frozen. Nothing about the project can be changed, and it can't be closed or deleted, until you give it another status. It stays in its area; see below. |
| **Closed** | Finished. Closing a project moves it to the Closed folder; it keeps its area and can be reopened at any time. |

**Archived projects are read-only.** Use Archived to protect a project you want to keep exactly as it is,
such as a finished renovation you refer back to. You can still open it, read everything, and open its files,
links, photos and receipts, but its editing controls are hidden and Delete is turned off. Its tasks leave the
Week list and All Open Tasks; a copy still in Today shows its checkbox greyed out. To change anything, set the
status back to any other value, such as Active, and everything works as before.

### Goals or tasks?

Use **goals** for the outcomes that define success and **tasks** for the steps that get you there. A
kitchen remodel might have three goals (*Final design approved*, *Cabinets installed*, *Passed
inspection*) and a dozen tasks (*Get three contractor quotes*, *Choose countertop material*, …).

### Lists that span projects

| List | What it shows |
|---|---|
| **Today** | The tasks you've chosen for today. Copy tasks in from any project, or add one-off tasks directly. Ticking a task in Today also ticks it in its project, and the other way round. |
| **Week** | What matters this week. Everything you add to Today also lands here. Pin the most important tasks to the top. Finished tasks drop off on their own. |
| **Open Tasks** | Every open task in every project that isn't closed, grouped by project. Ideal for a weekly review. |
| **Archive** | Tasks you've put away, with their notes and attachments, so finished work stops cluttering a project without being deleted. |
| **Ideas** | The Idea Backlog: one line per idea. Turn an idea into a project when you're ready. |

## Installing Projbook

### What you need

- **iPhone or iPad:** iOS or iPadOS 17 or later.
- **Mac:** macOS 15 (Sequoia) or later, Apple silicon or Intel.
- **iCloud Drive** turned on, signed in with your Apple Account, on each device you'll use: on iPhone and
  iPad in **Settings › [your name] › iCloud › iCloud Drive**, on the Mac in **System Settings ›
  [your name] › iCloud › iCloud Drive**.

### iPhone and iPad

While Projbook is in testing, it's installed through **TestFlight**, Apple's free app for trying apps before
they're released.

1. Install **TestFlight** from the App Store.
2. Open the Projbook invitation link on your iPhone or iPad.
3. Tap **Accept**, then **Install**. The app appears on your home screen as **Proj**.

TestFlight lets you know when a new version is available. To update automatically, open TestFlight, tap
Proj and turn on **Automatic Updates**. Each test version works for 90 days; a newer one will be available
before then.

> **Note:** Once Projbook is published on the App Store, you'll install it from there like any other app.

### Mac

The Mac app comes as an installer package, `Proj-<version>.pkg`.

1. Double-click the package and follow the steps. It installs **Proj** in your Applications folder.
2. Open Proj from Applications or Launchpad.

The installer is signed and notarized by Apple, so it opens without security warnings.

## Setting up your projects folder

The first time you open Projbook, it asks you to allow access to your Documents folder. Your projects
live in **Documents › Projects**, receipts in **Documents › Receipts**, and the files you link to projects
are in Documents too, so this one step covers all of them.

### Starting fresh

1. Tap **Allow Access to Your Documents Folder** (on the Mac, click it).
2. In the folder picker, choose **iCloud Drive › Documents** and tap **Open**. If there's no **Projects**
   folder in it yet, Projbook creates one.
3. Projbook sees that the folder is empty and shows **Set Up Projects**:
    - **Areas:** start with *Home*, *Personal* and *Work*, or change them. Swipe to remove one, type in
      **Add an area** to add your own. You can add more later.
    - **Keep receipts in this folder:** leave this on unless you already keep receipts in a folder of your
      own. Receipts saved by the app then go into the projects folder.
4. Tap **Set Up Folder**. Projbook creates your areas, a project template, the Closed folder and the Idea
   Backlog. Nothing already in the folder is changed.

### Using an existing folder

If your projects are already in **Documents › Projects** (set up on another device), allow access to
Documents as above: Projbook finds them and opens them straight away.

If your projects folder is somewhere else, such as a folder shared with you by someone else, tap
**Use a Shared or Different Projects Folder** instead and choose it. Projbook then reminds you to allow
access to your Documents folder in Settings, so the files your own projects link to can open; tap
**Not Now** to put that off.

### Using more than one device

Install Projbook on each device and allow access to Documents (or choose **the same projects folder**) on each. iCloud Drive keeps them in
sync: a change on one device appears on the others a moment later.

The projects folder doesn't have to be in iCloud Drive: any storage that appears in the Files app or the
Finder (Google Drive, Dropbox, OneDrive, Proton Drive, or a folder kept only on the device) can hold it. The
technical note *Where Your Projects Live* explains the choices, including sharing a folder with family and
keeping projects private on one device.

### Folder settings

The app can only open folders you've given it access to. On the Mac open **Proj › Settings** (⌘,) and
check the **Folders** section. It normally has one line, **Access to … Documents: Allowed**. If it says
**Allow Access to … Documents** instead, click it and choose your Documents folder.

**Other Locations** (collapsed unless you use them) holds the two exceptions:

| Setting | What it is |
|---|---|
| **Projects** | Documents › Projects, unless you chose another folder (e.g. one shared with you). Choose **Documents › Projects** here to go back to the standard place: it's created if needed, and the other folder is left as it is. |
| **Receipts** | Documents › Receipts if you have it, *Inside Projects*, or a folder of your own. |

On iPhone and iPad, the same settings are in **Settings**, under the **More** tab.

## Getting around

On **iPhone**, the tabs along the bottom are **Today**, **Week**, **Projects**, **Open Tasks** and
**More** (Ideas, Archive and Settings). On **iPad and Mac**, the same sections are in a sidebar, and
Projects shows a list of projects beside the selected project, or an Overview of project tiles by area.

![The Mac app: the Projects list by area, and the Overview with progress and spending](../screenshots/mac-projects.png)

**The Overview** shows, for each area, its projects with their status, a progress bar for goals and one
for tasks, the money spent, and the date of the last change. Use **Show: Open / Closed / All** to choose
which projects appear, and the search field to find text in projects, goals and notes.

**Gestures.** Most actions on a task or project are a gesture away:

| Action | iPhone and iPad | Mac |
|---|---|---|
| Quick actions (Today, Week, Schedule, Remind, Move…) | Swipe right on a task | Swipe right with two fingers, or right-click |
| Archive or edit | Swipe left on a task | Swipe left with two fingers, or right-click |
| All actions for an item | Touch and hold | Right-click (or Control-click) |
| Reorder | Drag, or touch and hold › Move | Drag, or right-click › Move |
| Refresh from iCloud | Pull down on a list | View › Refresh (⌘R) |

## Your first project

Let's create a project from start to finish. The example is a garden project, but the steps are the same
for anything.

### Create the project

1. Go to **Projects** and tap **+** › **New Project**.
2. Enter a **Name** (*Vegetable Beds*), choose the **Area** (*Garden*) and a **Status** (*Active*).
3. Tap **Create**. The new project opens.

> **Tip:** Need a new area first? Tap **+** › **New Area**.

### Describe it and set goals

- Add a short **Description**: what you want to achieve and why.
- Under **Goals**, add two or three outcomes, such as *Build two raised beds* and *First harvest by July*.
  Tap a goal to tick it off when it's reached; touch and hold it to edit or delete it.

### Add tasks

Type each step into the **Tasks** section: *Measure the space*, *Buy lumber*, *Order soil*.

- **Tick** a task by tapping its box. Done tasks move to the bottom of the list.
- **Edit** a task by tapping its text; **reorder** by dragging.
- **Touch and hold** a task for more: **Add Note** (details shown under the task), **Attach File** or
  **Attach Link** (a quote, a product page), **Import File** (copies files or a folder into the project),
  **Take Photo** or **Choose Photo**, **Move to Project…**,
  **Archive** and **Delete**.

When you tick the last open task, Projbook sets the project to **Completed – On Hold**, so it's clear the
plan is done.

### Keep notes, photos, files and receipts

- **Notes:** add a note whenever something happens worth remembering ("Soil delivery moved to Friday"). Each
  is filed under today's date.
- **Photos:** **Take Photo** with the camera or **Choose from Photos**, with an optional caption.
- **Project Files:** link documents that live elsewhere in iCloud Drive › Documents, such as a planting plan
  or a manual, or a web address. Tap one to open it.
- **Import File:** copy files, or a whole folder, into the project itself (its **Documents** folder), for
  example a contractor's quotes from your Downloads. Choose any number of files or a folder; a folder keeps
  its subfolders, and every file gets its own link. Imported copies travel with the project and with their
  task, and removing a link keeps the copy.
- **Receipts:** **Add Receipt** and **Scan Document** with the camera (iPhone and iPad), **Choose from
  Photos**, or **Choose File** for a receipt you already have. Enter the vendor and amount; the project's
  total appears on the Overview.

> **Note:** Photos, scanned receipts and imported files are saved as new files inside your projects folder.
> Project Files and receipts you choose from iCloud Drive are *linked*: the original file stays where it is.

### Finish the project

When the project is done, open its **Actions** menu and choose **Close Project**. It moves to the Closed
folder and out of your everyday view (choose **Show: Closed** on the Overview to see it). To pick it up
again, open it and choose **Reopen**.

To get rid of a project altogether, for example one made by mistake, choose **Actions › Delete Project…**,
or touch and hold (on a Mac, right-click) the project in the list. Projbook asks first, then moves the
project's folder to the Trash on a Mac, or to **Recently Deleted** in the Files app on iPhone and iPad, so you
can still get it back. Its tasks leave Today and Week; tasks you archived from it stay in the Archive.

## Planning your day and week

Projects hold everything; **Today** and **Week** hold only what you've decided to do now.

![Today: tasks copied from projects show where they came from; one-off tasks can be added directly](images/mac-today.png)

### Today

- **Add from a project:** swipe right on a task and choose **Today** (or touch and hold › **Copy to
  Today**). The copy shows which project it came from.
- **Add directly:** type into **Add a task** for one-off items such as *Pick up dry cleaning*.
- **Tick either copy:** ticking a task in Today ticks it in its project, and the other way round.
- **Start fresh:** **Clear Done** removes finished tasks from Today. They stay ticked in their projects.

### Week

Week is your list for the next few days. Everything you add to Today lands here too, and you can add tasks
directly or copy them from a project (swipe right › **Week**).

- **Pin** what matters most (swipe right › **Pin**, or touch and hold › **Pin to Top**).
- **Sort** the rest by project or by name.
- Finished tasks drop off on their own, as do tasks that are archived, deleted or belong to a closed or deleted
  project.

### Open Tasks

**Open Tasks** lists every open task of every project, grouped by project in Overview order. It's the place
for a weekly review.

![Open Tasks: everything still to do across projects, with a filter](../screenshots/mac-open-tasks.png)

- Tap a task's circle to mark it done (with **Undo** at the top if you change your mind).
- Tap **Select**, pick several tasks, and **Copy to Today** in one go.
- Use the **⋯** menu on a task to edit it, add a note, photo or link, schedule it or add a reminder.
- Type in the filter to find tasks by text.

### Scheduling a task for a day

Swipe right on a task › **Schedule** (or touch and hold › **Schedule…**) and pick a day. On that day, the
task appears in Today and Week by itself. The task shows its date, such as *Scheduled Fri, Dec 5*; tap it
to change the date, or choose **Remove Date**.

### Reminders

To be notified at a specific time, swipe right on a task › **Remind** (or touch and hold › **Add
Reminder…**), and choose a date and time. Projbook creates an Apple Reminder in a list called **Projects
Tasks**, so the notification arrives even when Projbook isn't open. The first time, allow Projbook to use
Reminders when asked.

## Keeping things organized

### Archive finished tasks

Swipe left on a task › **Archive** (or touch and hold › **Archive**) to move it, with its notes,
attachments and photos, to the **Archive**. The Archive can be filtered by project and by when tasks were
archived. Swipe right on an archived task to **restore** it to its project.

![The Archive: filter by project and date; restore a task with a swipe](images/mac-archive.png)

### Arrange the Overview

- **Collapse** an area to just its name by tapping the name; **Collapse All Areas** and **Expand All
  Areas** are in the toolbar.
- **Reorder areas** with **+** › **Reorder Areas…**, or from an area's **⋯** menu › **Move Area**.
- **Reorder projects** within an area by dragging them, or touch and hold › **Move**. **Sort Projects by
  Status** returns an area to the default order.

### Capture ideas

Not ready to start something? Add it to **Ideas** in one line. When the time comes, swipe right on the idea
(or use **Make Project…**) to turn it into a project in the area of your choice.

### Move a task to another project

Touch and hold a task › **Move to Project…** (or swipe right › **Move**). It goes with its notes,
attachments and photos.

### Rename a project

Open the project's **Actions** menu › **Rename**. This renames both the project and its folder.

## Sharing projects with family

Because your projects are ordinary iCloud Drive folders, you share them the way you share any folder.

1. In the **Files** app (or Finder), find your **Projects** folder.
2. Choose **Share** › **Collaborate**, and invite the people you want. Give them permission to make changes
   if they'll be editing.
3. Each person accepts the invitation, installs Projbook, taps **Use a Shared or Different Projects
   Folder**, and chooses the **shared Projects folder**. (Their own Documents folder isn't used for
   projects then; files linked from their Documents won't be on your devices, and the other way round.)

From then on, everyone sees the same projects and changes appear for everyone.

> **Tip:** Share the whole projects folder, not a single area: Projbook needs the folder that *contains*
> the areas.

## Tips and troubleshooting

**A change from another device hasn't appeared yet.** iCloud decides when files are uploaded and
downloaded. Projbook asks iCloud for the latest version whenever you open it, return to it, or refresh
(pull down on a list, or ⌘R on the Mac). A note at the bottom of the screen shows what's still downloading.
Give it a few seconds, and make sure the other device has an internet connection.

**Where exactly are my projects?** In the folder you chose at setup, usually **iCloud Drive › Documents ›
Projects**. Open it in the Files app or Finder to see each area and project as folders. The app shows the
current location in **Settings › Folders**.

**"Choose the Receipts folder in Settings to add receipts."** Open **Settings**, tap **Receipts**, and choose
**Inside Projects** or a folder of your own.

**A linked file won't open.** Check that **Settings › Folders** says *Allowed*; if it says **Allow Access to …
Documents**, tap it and choose your iCloud Drive Documents folder.

**Backing up.** Your projects are files in iCloud Drive, so they're included in your usual backups, such as
Time Machine on the Mac. You can also copy the Projects folder anywhere you like.

**Editing files by hand.** Each project's `README.md` is plain text and can be edited in any text editor.
Projbook preserves anything it doesn't understand. Keep the headings (`## Tasks`, `## Notes` and so on) as
they are, so the app can find each section.

**The TestFlight version expired.** Open TestFlight and install the latest version. Your projects aren't
affected: they live in iCloud Drive, not in the app.

**Stopping.** Delete the app. Your projects folder stays in iCloud Drive until you delete it yourself.

## Appendix A: Glossary

| Term | Meaning |
|---|---|
| **Area** | A top-level folder that groups related projects, such as Home or Garden. |
| **Archive** | Where archived tasks are kept, with their project and date. They can be restored. |
| **Closed** | A finished project, kept in the Closed folder with its area. Can be reopened. |
| **Goal** | A longer-term outcome of a project, ticked off when reached. |
| **Idea Backlog** | A one-line-per-idea list of possible projects. |
| **Open Tasks** | Every open task across all projects that aren't closed. |
| **Overview** | The view of all areas and projects with status, progress and spending. |
| **Project** | A folder in an area with a README.md file, documents, photos and receipts. |
| **Project Files** | Links from a project to documents in iCloud Drive or to web pages. |
| **Projects folder** | The one folder holding all your areas and projects, usually in iCloud Drive. |
| **Task** | One step in a project's checklist. |
| **Today / Week** | Your lists for today and this week, made of copies of project tasks and one-off tasks. |

## Appendix B: For technical users

Projbook also comes with a **web interface** and a **command-line tool** (`proj`) for the Mac. They work on
the same folders as the apps, so you can mix them freely. Both are installed from the source code and need
Python 3.11 or later.

```sh
git clone https://github.com/dmetzger57/projects.git
cd projects
python3 -m venv .venv && .venv/bin/pip install -e .
.venv/bin/proj --help
```

A few examples:

```sh
proj ls                                   # every area and project, with open tasks
proj new "Roof Repair" -a Home            # create a project
proj task add roof "Get three quotes"     # add a task (projects match by partial name)
proj task today roof "Get three quotes"   # copy it to Today
proj today                                # show Today
proj serve                                # open the web interface in your browser
```

The file format is documented in `SPEC.md` in the source repository, and the full list of commands in its
`README.md`. Projbook is free, open-source software under the MIT License.
