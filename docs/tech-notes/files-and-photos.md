---
product: Projbook
kicker: Technical Note
title: Files, Photos and Your Storage
subtitle: What Projbook copies, what it only links to, and what your own changes in the Files app or Finder do
requires: iOS / iPadOS 17 or later · macOS 15 or later
output: Projbook-Technical-Note-Files.pdf
---

# Files, Photos and Your Storage

[TOC]

## In short

Projbook handles the things you add to a project or task in one of two ways:

- **Linked:** **Project Files**, **task attachments** and **receipts you choose from your files**. Projbook
  writes down *where the file is*, and the file stays exactly where you keep it. Nothing is copied, so a
  link takes up no extra storage. But if you later move, rename or delete that file, the link stops
  working.
- **Copied:** **photos**, **imported files** and **scanned receipts**. Projbook saves a new file of its own, and it lives
  inside folders that Projbook looks after. These files use storage, and they travel with the project.
  What you do in your photo library afterwards doesn't affect them.

| What you add | Linked or copied | Where the file is | Extra storage used |
|---|---|---|---|
| **Project File** (a document for the whole project) | Linked | Wherever you keep it, in your **Documents** folder | None |
| **Task attachment** (**Attach File**) | Linked | Wherever you keep it, in your **Documents** folder | None |
| **Link to a web page** | Linked | On the web | None |
| **Imported file** (**Import File**, project or task) | Copied | The project's own **Documents** folder | One full copy of each file |
| **Photo** (project or task), from the camera or your photo library | Copied | The project's own **Photos** folder | One scaled-down copy of each photo |
| **Receipt** chosen with **Choose File** | Linked | Wherever you keep it, in your **Documents** folder | None |
| **Receipt** from the scanner or **Choose from Photos** | Copied (a new file) | Your **Receipts** folder | One new file |

The rest of this note explains both kinds, what they cost in storage, and what happens to them when you
change things inside Projbook and outside it.

## Linked files: Project Files and task attachments

When you add a **Project File** to a project, or use **Attach File** on a task, Projbook doesn't take the
file. It adds a single line to the project's text file, with a name you choose and the file's **path**,
its address inside your Documents folder:

```
- [Roof quote](<Documents/House/Quotes/Smith Roofing 2026.pdf>)
```

When you tap the link, Projbook goes to that address and opens whatever file is there. That has some
useful consequences:

- **There is only ever one copy of the document.** Edit the quote in Pages or Preview and the link opens
  the edited version. Link the same manual to five projects and it's still one file.
- **Links use no storage of their own.** A link is one line of text.
- **The address has to stay right.** Projbook doesn't watch your files. If the file at that address is
  moved, renamed or deleted, the link has nothing to open.

### Linked files must be in your Documents folder

Every link starts with `Documents/`, meaning your **Documents** folder: **iCloud Drive › Documents** on
iPhone and iPad, and **Documents** in your home folder on the Mac (which is in iCloud Drive when **Desktop
& Documents Folders** is turned on). Writing it this way lets the same link open on all your devices.
Files elsewhere, such as in Downloads, on an external drive or in another cloud service, can't be linked.
Move them into your Documents folder first.

So that Projbook can open these files, it needs access to your Documents folder. You usually allow it
when you first open Projbook; if not, a reminder points you to **Settings › Folders** (under
**More** on iPhone and iPad, **Proj › Settings › Folders** on the Mac). Choose the **Documents** folder
itself, not a folder inside it.

> **Note:** This is a different setting from your **projects folder**. Your projects can live in any
> storage, but linked files are always found through the Documents folder on the device you're using.

### Links to web pages

**Attach Link**, or a Project File that starts with `https://`, works the same way: Projbook stores only
the web address. If the page moves or is taken down, the link stops working.

## Copied files: photos

Photos are different, because a photo in your photo library isn't a file Projbook can link to. When you
use **Take Photo** or **Choose Photo** (on a project or on a task), Projbook:

1. Makes a **new copy** of the picture, turned the right way up and saved as a JPEG no larger than
   2560 pixels on its longest side. That's plenty for viewing on any screen, and usually much smaller
   than the original.
2. Saves the copy in the project's own **Photos** folder, under a name made from the date and time, such
   as `2026-11-06 101230-k3x9.jpg`.
3. Adds a line to the project's text file that shows the photo and its caption.

The photo now belongs to the project:

- **It travels with the project.** Close, reopen or rename the project and its photos come along.
  Archive a task, or move it to another project, and its photos move with it.
- **It's independent of your photo library.** Deleting the original from the Photos app doesn't remove
  it from Projbook, and deleting it in Projbook doesn't touch the original.
- **It uses storage twice.** If you keep the original in your photo library (and iCloud Photos), the
  picture is stored once there and once, scaled down, in your projects folder.
- **Projbook deletes it when you delete it.** Removing a photo, or a task that has photos, deletes those
  photo files too. The only exception is a file that another line still shows.

## Receipts

Receipts follow the same two rules, depending on how you add them:

- **Choose File** links to a receipt you already have, such as a PDF from an email. The file stays where it
  is and is never copied or moved. Like Project Files, it must be in your Documents folder, or in your
  Receipts folder.
- **Scan** (with the camera) and **Choose from Photos** create a **new file**, because there's no other
  file to link to. It's saved in your **Receipts** folder, in a folder for the year, with the date and
  vendor in its name, for example `Receipts/2026/2026-10-09 Shingles.pdf`. An existing file is never
  overwritten.

Your Receipts folder is set in **Settings**: either **Inside Projects** (a `3 - Receipts` folder in your
projects folder, so receipts travel and are shared with it) or a folder of your own, such as
**Documents › Receipts**. Either way, receipts are kept **outside** the project folders, so they don't go
away when a project does.

## How your storage is used

Projbook has no storage of its own. Everything it keeps is in folders you chose, and it counts against
whatever storage those folders are in:

| Item | Where it is stored | Counts against |
|---|---|---|
| Project text files | Your projects folder | The projects folder's storage. Tiny: a few kilobytes each. |
| Photos | Each project's **Photos** folder, inside your projects folder | The projects folder's storage. The biggest item in most projects. |
| Archived tasks' photos | `0 - Archive/Photos`, inside your projects folder | The projects folder's storage |
| Scanned receipts and receipts from Photos | Your Receipts folder | That folder's storage |
| Linked documents | Wherever you keep them | Their own storage, as before. Linking adds nothing. |

**To keep storage down:**

- Link documents instead of saving extra copies of them inside your projects.
- Delete photos you no longer need in Projbook (not in the Files app: see below), and delete them from your
  photo library too if you only took them for the project.
- Archiving a task doesn't save space: its photos move to the Archive, they aren't deleted. Deleting the
  task does free the space.
- A deleted project goes to the Trash or *Recently Deleted*, so its photos still use space until that is
  emptied.

## Copied files: imported files

**Import File** (in Project Files, or on a task next to **Attach File**) copies the files you choose into
the project's own **Documents** folder and adds a link to each copy. Choose several files at once, or a
folder: the folder is copied with its subfolders (hidden files such as `.DS_Store` are left out), and every
file in it gets its own link. If a file or folder of that name is already in the project's Documents
folder, the copy gets a number: `quote.pdf` becomes `quote 2.pdf`.

The link to an imported copy is written relative to the project, as `./Documents/quote.pdf`, so:

- **It travels with the project.** Rename, close, reopen or move the project to another area and the
  links keep working. Archive a task, restore it or move it to another project, and its imported files
  go with it (a file that another link in the project still uses is copied instead of moved).
- **It works on every device and when shared**, because the file is inside the projects folder. No
  Documents folder access is needed to open it.
- **It's independent of the original.** Changing or deleting the file you imported from doesn't affect
  the copy, and the copy uses storage of its own.
- **Removing a link keeps the copy.** Unlike photos, imported files are never deleted by Projbook; delete
  them yourself in the project's Documents folder if you no longer need them.

## What your actions inside Projbook do

| You do this in Projbook | Effect on files |
|---|---|
| Remove a Project File, attachment or receipt | Only the link is removed. **The file itself is not touched**, imported copies included. |
| Delete a photo | The photo file is deleted from the project's Photos folder. |
| Delete a task | Its photo files are deleted. Its linked and imported files are not touched. |
| Archive a task, or restore it | Its photos move to `0 - Archive/Photos` and back, its imported files to `0 - Archive/Documents` and back. Links come along unchanged. |
| Move a task to another project | Its photos and imported files move to the other project's Photos and Documents folders. Links come along unchanged. |
| Copy a task to Today | Only the task's text is copied. No files are copied. |
| Rename, close or reopen a project | The project's folder is renamed or moved, with its photos inside it. Links to files **outside** the project keep working. See the warning below for files **inside** it. |
| Delete a project | The project's whole folder, with its photos and anything else you put in it, goes to the Trash (Mac) or *Recently Deleted* (iPhone and iPad), where you can put it back. Linked files elsewhere and receipt files are not touched. |

> **Warning:** Every project folder has a **Documents** subfolder. Use **Import File** to put files there:
> those links are relative to the project and keep working when it moves. If you instead **link** (Attach
> File, Add File) to a file there, its address includes the project's folder name and area, and renaming,
> closing, reopening or deleting the project breaks the link until you edit it.

## What your actions outside Projbook do

Your projects are ordinary folders, so you can see and change everything in the **Files** app and the
**Finder**. Projbook only finds out about these changes the next time it reads the folder, and it doesn't
correct anything for you.

### Documents you've linked to

| You do this in the Files app or Finder | Result in Projbook |
|---|---|
| Edit the document | Fine. The link opens the edited version. |
| **Rename** it, or **move** it to another folder | The link breaks: Projbook can't find the file. Edit the link to point at the new place, or move the file back. |
| **Delete** it | The link breaks. If you put the file back from the Trash, the link works again. |
| Move it out of your Documents folder (to Downloads, another cloud service, an external drive) | The link breaks, and the new place can't be linked. |
| Rename a folder that contains linked files | Every link to a file in that folder (or below it) breaks. |
| Let iCloud remove the downloaded copy to save space (*Optimize Mac Storage*, *Remove Download*) | Fine. The file is downloaded again when you open it, which takes a moment and needs a connection. |

### Photos and project folders

| You do this in the Files app or Finder | Result in Projbook |
|---|---|
| Delete or rename a file in a project's **Photos** folder | The photo shows as missing. The line is still in the project, but its picture is gone. |
| Drop a picture into a **Photos** folder yourself | It doesn't appear. Projbook shows only photos listed in the project's text file. Add pictures with **Choose Photo** instead. |
| Put other files into a project's folder | They stay with the folder and move with it, but Projbook doesn't show them unless you link them. Remember that links into a project's folder break when the project is renamed or closed. |
| Rename or move a project's folder yourself | Its photos stay with it. Its links to files elsewhere keep working. Links into its own folder break, and the project's place in a custom project order is lost. Renaming in Projbook is safer. |
| Delete a project's folder yourself | The project, its photos and anything inside it go to the Trash. Linked documents elsewhere and receipts are not affected. |
| Delete a file in your Receipts folder | That receipt's link breaks. Its amount stays in the project's totals, but the file can't be opened. |

## Sharing and other devices

When you share a projects folder with other people (see the *Where Your Projects Live* technical note),
here's what they get:

- **Photos and imported files are shared**, because they're inside the projects folder.
- **Receipts are shared** if your Receipts folder is **Inside Projects**.
- **Linked documents are not shared** automatically. Everyone sees the link, but each device looks for the
  file in **its own** Documents folder. Someone else can open it only if they have the same file at the
  same place in their Documents folder, for example in a folder shared with them and kept in the same
  place in their Documents. If you want everyone to be able to open a document, a link to a shared web
  document (such as a Google Docs or iCloud Drive share link) is often simpler.

On your own devices, links work everywhere as long as each device has allowed access to the same iCloud
Drive Documents folder (**Settings › Folders**).

## Finding and fixing broken links

A link that can't be opened shows an error when you tap it, naming the file it looked for. To fix it:

1. Turn on **Show Paths** (in the Project Files section) to see each link's address.
2. Find the file in the Files app or Finder. If it was moved or renamed, either move it back, or **edit**
   the link and pick the file again with **Browse**.
3. If the file is gone for good, remove the link, or add the file again from wherever you have it.

> **Tip:** On the Mac, the `proj lint` command checks every project at once. It reports links whose file
> is missing (L014) and photos whose file is missing (L015).

## Questions and answers

**If I attach a 50 MB PDF to a task, does my storage go up by 50 MB?**
No. The task only stores the PDF's address. The PDF uses its 50 MB once, where it already is.

**If I add a photo from my photo library, does my storage go up?**
Yes, by the size of Projbook's scaled-down copy, usually a few hundred kilobytes to a couple of megabytes.
The original stays in your library.

**I deleted a photo from the Photos app. Is it gone from my project?**
No. The project has its own copy.

**I deleted a project. Are the documents I linked to gone?**
No. Only the project's own folder goes to the Trash. Documents you linked to stay where they are.

**I tidied up my Documents folder and now some links don't open. Why?**
Links point at a file's exact place and name. Moving or renaming the file, or a folder it's in, breaks the
link. Edit the link to point at the new place, as described in
[Finding and fixing broken links](#finding-and-fixing-broken-links).

**Can I link to a file in Google Drive or Dropbox?**
Not as a file, because linked files must be in your Documents folder. Use the service's share link
instead, with **Attach Link** or as a web Project File.

## Words used in this note

| Word | Meaning |
|---|---|
| **Link** | A line in a project that records where a file or web page is. The file itself isn't copied. |
| **Path** | A file's address, made of the folders it's in and its name, such as `Documents/House/Quotes/quote.pdf`. |
| **Project File** | A link from a project to a document or web page. |
| **Attachment** | A link from a task to a document or web page. |
| **Documents folder** | iCloud Drive › Documents on iPhone and iPad; Documents in your home folder on the Mac. Linked files must be here. |
| **Projects folder** | The folder holding your areas and projects, chosen in Settings. Photos are kept inside it. |
| **Receipts folder** | Where scanned receipts are saved: inside your projects folder, or a folder you choose. |
| **Broken link** | A link whose file has been moved, renamed or deleted, so it can't be opened. |
