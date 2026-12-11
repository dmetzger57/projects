---
product: Projbook
kicker: Technical Note
title: Where Your Projects Live
subtitle: Using Projbook on all your devices, with other people, or privately on one device
requires: iOS / iPadOS 17 or later · macOS 15 or later
output: Projbook-Technical-Note-Storage.pdf
---

# Where Your Projects Live

[TOC]

## In short

Projbook doesn't keep your projects inside the app or on a company server. It keeps them in **one ordinary
folder that you choose**, called your **projects folder**. Everything else follows from that one idea:

- **Wherever that folder is, your projects are.** Put it in cloud storage and every device that can see
  the folder sees the same projects.
- **Whoever can open that folder can see your projects.** Share the folder and you share the projects.
  Keep it on one device and nobody else can see them.
- **"Cloud storage" means any service you like.** iCloud Drive, Google Drive, Dropbox, Microsoft OneDrive,
  Proton Drive, a home file server: if it shows up as a folder on your device, Projbook can use it.

This note explains the three ways people set this up, and how to choose between them:

| Setup | Best for | Where the folder lives |
|---|---|---|
| **All my devices** | One person with an iPhone, an iPad and a Mac | In your cloud storage |
| **Working together** | A family, a couple, or a small team planning together | In cloud storage, shared with the others |
| **Private, on one device** | The most privacy, with no cloud at all | On the device itself |

## The big idea: your projects are files in a folder

Most apps keep your information in their own hidden database, often on the company's own servers. To
move it, share it or back it up, you have to use the features that company gives you.

Projbook works the other way round. Each project is a **folder**, and inside it is a plain text file with
its goals, tasks and notes, along with its photos and documents. Your areas (such as *Home* or *Garden*) are
folders too, and they all sit inside your projects folder. You can open these folders yourself in the
**Files** app on iPhone and iPad, or in the **Finder** on the Mac.

Projbook doesn't sync, upload or share anything itself. It reads and writes the folder you gave it, and
that's all. Moving your projects between devices, or between people, is done by **whatever storage the
folder is in**, and you choose that storage.

> **Note:** Projbook collects no data and has no account, no server and no subscription. The only
> companies that can ever hold a copy of your projects are the storage services you choose to use.

### What counts as "storage"

Any place that appears as a folder in the **Files** app (iPhone and iPad) or the **Finder** (Mac) can hold
your projects folder:

| Kind of storage | Examples | How it appears |
|---|---|---|
| **Apple's cloud** | iCloud Drive | Built in. Files app › Browse › *iCloud Drive*; Finder sidebar › *iCloud Drive* |
| **Other cloud services** | Google Drive, Dropbox, Microsoft OneDrive, Proton Drive, Box | Once you install the service's own app, it appears as a location in the Files app and in the Finder sidebar |
| **Your own equipment** | A home file server or network drive (NAS), an external drive on the Mac | Files app › Browse › *Connect to Server*; Finder › Go › *Connect to Server*, or the drive in the sidebar |
| **The device itself** | On My iPhone, On My iPad, a folder on your Mac | Files app › Browse › *On My iPhone*; any folder in your Mac's home folder |

You don't need iCloud. If your household already uses Google Drive or Dropbox, use that. If you want
your plans with a company that can't read them, use a service with end-to-end encryption (see
[Privacy at a glance](#privacy-at-a-glance)).

## Setup 1: All your devices, one set of projects

![One projects folder in your cloud storage, used by your iPhone, iPad and Mac](images/multi-device.svg)

This is the most common setup: one person, several devices. Your projects folder lives in your cloud
storage, and Projbook on each device opens **that same folder**. Tick a task off on your iPhone and it's
ticked off on your Mac a moment later. Add a photo on your iPad and it's there on your phone.

### How to set it up

1. On your first device, open Projbook. For iCloud Drive › Documents › Projects (the usual place), tap
   **Allow Access to Your Documents Folder** and choose **iCloud Drive › Documents**: Projbook creates
   **Projects** in it if needed. For a folder anywhere else, tap **Use a Shared or Different Projects
   Folder**, go to your cloud storage (for example *Google Drive*), create a folder named **Projects**,
   open it and tap **Open**. Either way, Projbook offers to set it up with starter areas.
2. On each of your other devices, install Projbook and do the same, picking **the same Projects folder**.
   Projbook recognizes it and opens it straight away.

On the Mac, the folder is chosen in **Proj › Settings › Folders**. On iPhone and iPad, it's in
**More › Settings**.

### What to expect

- **Changes take a moment to travel.** Your storage service carries them between devices, usually within
  seconds to a minute, depending on the service and your connection. To check for changes right away, pull
  down on a list (on the Mac, **View › Refresh** or ⌘R).
- **No connection? Keep working.** Projbook works on the copy of the folder that's on the device.
  Your changes are sent when the device is back online.
- **Keep the folder on the device.** Some services save space by keeping only a placeholder until you
  open a file, and then fetch it when it's needed, which takes a moment. For the smoothest experience, turn
  on the service's "keep downloaded" or "available offline" option for the Projects folder.

> **Tip:** Everything in the projects folder travels with it, including photos and receipts. Projects
> with many large photos take more of your storage plan and take longer to arrive on a new device.

## Setup 2: Working together on the same projects

![Several people's devices all using one shared projects folder](images/shared.svg)

Because your projects are just a folder, sharing them is as simple as **sharing the folder**. Everyone
you share it with opens the shared folder in Projbook, and you all see and change the same projects: the
same renovation plan, the same shopping list, the same trip checklist.

### How to set it up

1. **Share the folder from your storage service,** the same way you'd share any folder there. For
   example:
    - **iCloud Drive:** in the Files app, touch and hold the Projects folder › **Share** › **Collaborate**,
      and allow others to **make changes**.
    - **Google Drive, Dropbox, OneDrive, Proton Drive:** use the service's own **Share** button and give
      the others permission to **edit**.
2. **Each person accepts the invitation,** installs Projbook, taps **Use a Shared or Different Projects Folder**
   and picks the shared folder (it usually appears under *Shared* or *Shared with me* in their storage).

Everyone needs their own account with the same storage service, because the sharing is done by that
service, not by Projbook.

### Good to know before you share

- **You share the whole folder.** Everyone can see every project in it, along with its notes, photos and
  receipts. That includes the lists that sit at the top of the folder: **Today**, **Week**, the **Idea
  Backlog** and the **Archive**. A shared folder works like one shared notebook, with one shared Today list.
- **Keep private projects in a separate folder.** Projbook opens one projects folder at a time, and you
  can switch in Settings. A common arrangement is a private folder for yourself and a shared one for the
  family.
- **Give edit permission.** If someone can only *view* the folder, Projbook shows them everything but
  can't save their changes.
- **Keep receipts inside the shared folder.** At setup, leave **Keep receipts in this folder** on, so
  receipts are shared along with the projects.
- **Linked files stay where they are.** A *Project File* is a link to a document somewhere else, such as a
  manual in your own Documents folder. Others can only open it if that document is shared with them too.
  Photos and receipts added in Projbook live inside the projects folder, so they're always shared.
- **Avoid changing the same project at the same moment.** Projbook saves a whole project at once, and it
  can't merge two people's changes made at the very same time. Most services keep the most recent change,
  and some keep the other one as a "conflicted copy" file next to it. In practice, give each change a few
  seconds to arrive, and refresh before a big edit.
- **Everyone needs Projbook on an Apple device** to use the app. Anyone else with access can still read
  the projects as plain text files on any computer, including Windows and Android.

## Setup 3: Private, on one device only

![A projects folder kept on the iPhone itself, with no cloud storage involved](images/device-only.svg)

If you want the most privacy, keep your projects folder **on the device itself** and out of any cloud. Your
projects then never leave that device: no company stores them and nobody else can open them.

### How to set it up

- **iPhone or iPad:** tap **Use a Shared or Different Projects Folder** › **On My iPhone** (or **On My iPad**), create a
  folder named **Projects**, open it and tap **Open**.
- **Mac:** choose or create a folder that isn't synced to any cloud service, for example a **Projects**
  folder directly in your home folder.

> **Note:** On a Mac, check that the folder you choose isn't synced without you knowing. If **Desktop &
> Documents Folders** is turned on in **System Settings › [your name] › iCloud › iCloud Drive**, your
> Desktop and Documents folders are in iCloud. Folders inside Google Drive, Dropbox or OneDrive are synced
> too. Your home folder itself is not synced.

### What you give up

- **No syncing.** The projects on your iPhone and on your Mac are two separate sets that know nothing
  about each other.
- **No sharing.** Other people can't see or change your projects.
- **Backups are up to you.** If the device is lost or broken, so are the projects, unless they're backed
  up. On iPhone and iPad, files in *On My iPhone* are included in the device's backups. For the most
  private option, back up to your own computer with an **encrypted** backup. On a Mac, use **Time Machine**
  with an external drive.

You can change your mind later: see [Moving your projects](#moving-your-projects).

## Choosing the right setup

Answer these three questions:

1. **Do I want my projects on more than one device?** If yes, the folder must be in cloud storage
   (Setup 1). If no, device-only storage (Setup 3) is the simplest and most private choice.
2. **Do I want to plan together with someone?** If yes, share the folder (Setup 2). Keep anything
   personal in a separate, unshared folder.
3. **Which company, if any, should hold a copy?** Pick the service you already trust, or one with
   end-to-end encryption, or none at all.

You can mix setups. For example, a private folder in iCloud Drive that syncs your own devices, plus a
family folder in Google Drive shared with your partner, switching between them in Settings.

## Privacy at a glance

| Setup | Who can see your projects | Copies kept by |
|---|---|---|
| **Private, on one device** | Only someone using that device | Nobody else (plus your own backups) |
| **All my devices** | You, on your devices | Your storage service |
| **Working together** | You and everyone you shared the folder with | Your storage service, and each person's devices |

Your storage service's privacy also matters:

- **End-to-end encrypted** storage means the company stores your files but **can't read them**. Proton
  Drive works this way for everyone. iCloud Drive works this way when you turn on **Advanced Data
  Protection** (Settings › [your name] › iCloud).
- **Standard** cloud storage, such as Google Drive, Dropbox, OneDrive and iCloud Drive without Advanced
  Data Protection, encrypts your files but keeps the keys, so the company could read them if it chose to
  or was required to.

Projbook itself sees nothing in any of these setups. It has no server and sends nothing anywhere.

## Moving your projects

Your projects folder is a normal folder, so you can move it whenever you like, even to a completely
different service:

1. **Close Projbook on every device** that uses the folder.
2. **Copy the whole Projects folder** to its new home, using the Files app or the Finder. Copy the folder
   itself, not just what's inside it.
3. **Open the copy in Projbook:** on each device, go to **Settings** and choose the new folder as your
   Projects folder.
4. Once everything looks right on every device, delete the old folder if you no longer need it.

The same steps work for turning a private folder into a shared one, or for making a private copy of a
shared one.

## Checking a storage service

Apple's iCloud Drive works with Projbook out of the box. Other services work through the Files app and the
Finder, and their apps differ in how well they let other apps work on their folders. Before you move
years of plans, do this two-minute test:

1. Choose a new, empty folder in the service as your projects folder and let Projbook set it up.
2. Add a project with a task and a photo.
3. Open the same folder on a second device (or in the service's website) and check that the project and
   photo are there.
4. Tick the task off on the second device and check that the first device shows it after a refresh.

If a service's folders appear greyed out in the folder picker, or Projbook can't save to them, that service
doesn't let other apps open its folders on that device. Use a different service for your projects.

## Questions and answers

**Do I need iCloud?**
No. iCloud Drive is the easiest choice on Apple devices, but any storage that appears in the Files app or
the Finder can work, and device-only storage needs no cloud at all.

**Can I use Projbook on my iPhone and my partner's iPad at the same time?**
Yes. Share the projects folder with your partner (Setup 2) and each of you chooses it in Projbook.

**I changed something on my phone, but my Mac doesn't show it.**
Give the storage service a moment, then refresh (⌘R on the Mac, pull down on iPhone and iPad). Check that
both devices are online, signed in to the same storage account, and using the same folder.

**I see a file named "conflicted copy".**
Two devices changed the same project at the same moment, and the storage service kept both versions. Open
the project in Projbook and check it. If something is missing, you can find it in the conflicted copy (a
plain text file) and add it again, then delete the copy.

**What happens to my projects if I delete Projbook?**
Nothing. They're in your folder, not in the app. Reinstall Projbook, choose the folder, and carry on.

**Can I read my projects without Projbook?**
Yes. Each project's main file is plain text that any text editor can open, on any computer.

## Words used in this note

| Word | Meaning |
|---|---|
| **Projects folder** | The one folder Projbook works on. It holds your areas, your projects and your Today, Week and Archive lists. |
| **Cloud storage** | A service that keeps your files on its computers and copies them to your devices: iCloud Drive, Google Drive, Dropbox, OneDrive, Proton Drive and others. |
| **Sync** | Keeping the same folder up to date on several devices. The storage service does this, not Projbook. |
| **Shared folder** | A folder that its owner has invited other people to open and change. |
| **Device-only storage** | A folder kept on one device and nowhere else, such as *On My iPhone*. |
| **End-to-end encryption** | Your files are locked with a key only your devices have, so the storage company can't read them. |
