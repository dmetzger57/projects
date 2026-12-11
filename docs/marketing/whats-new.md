---
product: Projbook
kicker: Release Notes
title: What's New
subtitle: Changes since TestFlight version 0.3.0 · December 11, 2026
version: Next build after 0.3.0
requires: iOS / iPadOS 17 or later · macOS 15 or later
output: Projbook-Whats-New.pdf
---

# What's New

[TOC]

This build adds three things since version 0.3.0, the last TestFlight build (6 December 2026): a way to freeze finished projects, a simpler first-time setup, and a way to copy files straight into a project.

It is written for testers and everyday users. You don't need to know anything about how Projbook works inside. Everything here applies to the iPhone, iPad and Mac apps, and the same features also reach the web page and the command-line tool for those who use them.

## At a glance

| What's new | What it does for you | Where to find it |
| --- | --- | --- |
| **Archived status** | Locks a project so nothing in it can be changed or deleted by accident | A project's **Status**, choose **Archived** |
| **One-step setup** | Allow access to your Documents folder once, and Projbook finds your projects, receipts and linked files | First launch, and **Settings › Folders** |
| **Import File** | Copies files, or a whole folder, into a project so they always travel with it | **Import File…** next to **Attach File…** on a task, and next to **Add File…** under Project Files |

## New features

### Import File: copy files into a project

You can now copy files, or a whole folder, into a project. Until now, Projbook could only *link* to a file where you keep it, so the link broke if the file was moved or renamed. An imported file is a copy that belongs to the project.

**How to import**

1. Open a project.
2. For the whole project, go to **Project Files**, tap **Add File or Link**, then **Import File…**. For one task, touch and hold the task (on the Mac, right-click it), then choose **Import File…**, just below **Attach File…**.
3. In the file picker, choose one file, several files, or a folder, and tap **Open**.

Projbook copies what you chose into the project's own **Documents** folder and adds a link for each file. Tap a link to open the file.

**What to expect**

- **Folders keep their shape.** Import a folder called *Quotes* with a subfolder *Old*, and you get the same folders inside the project. Every file in them gets its own link.
- **Hidden system files are left out**, such as the invisible `.DS_Store` files the Mac creates.
- **No file is overwritten.** If the project already has a *quote.pdf*, the new copy is named *quote 2.pdf*.
- **Your original stays where it was**, untouched. Changing or deleting it later doesn't affect the copy.
- **Copies travel with the project.** Renaming the project, closing or reopening it, or moving it to another area doesn't break the links.
- **Copies travel with their task.** Archive a task, bring it back, or move it to another project, and its imported files go with it.
- **Removing a link keeps the file.** Projbook never deletes an imported copy. If you no longer need it, delete it yourself from the project's Documents folder in Files or Finder.
- **It works when sharing.** If you share your Projects folder with family, they can open imported files too, because the files are inside the shared folder.

### Archived status: freeze a project

A project can now be set to **Archived**. Use it for work that is finished and that you want to keep exactly as it is, such as last year's renovation that you look back on.

**How to archive a project:** open the project and set its **Status** to **Archived**.

While a project is archived:

- A lock banner at the top explains that the project can't be changed.
- Everything can still be read and opened: goals, tasks, notes, files, links, photos and receipts.
- Nothing can be added, edited, ticked or removed, and the project can't be closed or deleted.
- Its tasks leave the **Week** list and **All Open Tasks**, and the area's open-task counts no longer include them.
- A copy of one of its tasks that is still in **Today** stays there, but its checkbox is greyed out.
- Tasks scheduled for a future date wait. They aren't added to Today until the project gets another status.
- The project stays in its area on the Overview, and you can still drag it to a different place in the list.

**To unlock it**, set the status to anything else, such as **Active**. Everything works as before.

### One-step setup: allow access to your Documents folder

Setting up Projbook now takes one choice instead of three. Apple requires every app to ask before it reads your files, so Projbook asks for your **Documents** folder once. That single permission covers your projects, your receipts and any files you link to.

**On first launch**

1. Tap **Allow Access to Your Documents Folder**.
2. In the picker, choose **iCloud Drive › Documents** (on the Mac, **Documents**) and tap **Open**.
3. Projbook uses the **Projects** folder inside it, and creates it if you're new. Receipts go to **Documents › Receipts** if you have that folder.

If your projects are somewhere else, such as a folder a family member shared with you, tap **Use a Shared or Different Projects Folder** instead and choose that folder.

## Changes to existing screens

- **Settings › Folders is simpler.** It now shows one line: **Allow Access to … Documents** when access hasn't been given yet (with a red mark), or **Access to … Documents: Allowed** with a note saying where your projects are stored.
- **Projects and Receipts moved under Other Locations.** This section is folded away because most people never need it. It opens by itself only when your projects or receipts are somewhere other than your Documents folder. To move back to the standard place, click **Projects** there and choose **Documents › Projects**: the folder is created if needed, and the folder you used before is left untouched.
- **A reminder bar appears until access is allowed.** At the top of the app it reads *Allow access to your Documents folder in Settings so Project Files and receipts open*. **Open Settings** takes you straight there; **Not Now** hides it until you next open the app.
- **Clearer wording when a file needs access.** Opening a linked file before access is allowed now shows **Allow Access to Your Documents Folder**, with an **Allow Access** button that opens the picker, and the file opens as soon as you've chosen the folder.
- **Existing setups carry over.** If you already chose your Projects and Receipts folders inside Documents in an earlier version, Projbook now treats them as part of the Documents access. You don't need to choose anything again.

## What to try

Tick these off as you go, and tell us about anything that surprises you.

**Import File**

- ☐ Import a single PDF into Project Files and open it.
- ☐ Import several files at once.
- ☐ Import a folder that has a subfolder inside it, and check that every file has its own link.
- ☐ Import the same file twice and check that the second copy is named with a 2.
- ☐ Import a file into a task, then archive the task and bring it back from the Archive. The file should still open.
- ☐ Move a task with an imported file to another project and open the file there.
- ☐ Rename the project and check that its imported files still open.
- ☐ Remove an imported file's link and check in Files or Finder that the copy is still in the project's Documents folder.

**Archived status**

- ☐ Set a project to Archived and try to add a task, tick one, or delete the project. Each should be blocked.
- ☐ Check that its tasks have gone from the Week list and All Open Tasks.
- ☐ Set it back to Active and check that editing works again.

**Setup and Settings**

- ☐ On a device that has never had Projbook, go through first launch with **Allow Access to Your Documents Folder**.
- ☐ Look at **Settings › Folders** and check that it shows one line with where your projects are stored.
- ☐ If you use a folder shared by family, set it up with **Use a Shared or Different Projects Folder**, then check that the reminder bar appears and that **Not Now** hides it.

## Good to know

- **Archived is not the same as the Archive.** The **Archive** (a separate list) holds individual *tasks* you've put away. The **Archived** status freezes a whole *project* where it is.
- **Attach File or Import File?** Attach links to a file where you keep it and uses no extra space, but the link breaks if that file moves. Import makes a copy that always works, but takes up storage, and the copy doesn't change when you edit the original.
- **Large imports take a moment.** Files still downloading from iCloud are fetched before they're copied, so importing a big folder can take a little while.
- **Your projects are safe.** Nothing in this update moves or changes your existing projects, files or receipts.
- **Sending feedback:** take a screenshot in the app and share it with **TestFlight**, or open TestFlight, choose Projbook and tap **Send Beta Feedback**. Say what you did, what you expected and what happened.
