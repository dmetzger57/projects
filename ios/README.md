# Proj for iPhone, iPad and Mac

A native SwiftUI app for the same `~/Documents/Projects` folder the `proj` CLI and web UI use.
It reads and writes the README.md files directly in iCloud Drive, so it works anywhere,
without the Mac being on, and changes show up in `proj` on the Mac.

**Setup:** an empty folder is set up for you (areas, template, Closed, backlog) · **New Area** ·
**Today:** the day's task list: swipe right on any project's task (or long-press › Copy to Today) to
add it; ticking it in either place ticks both; add tasks directly; Clear Done for a fresh day ·
**Week:** the tab after Today: what matters this week. Anything added to Today lands here too; swipe right on
a project's task › Week (or long-press › Copy to Week) to add one, or add tasks directly. Done, archived or
deleted tasks (and those of a closed project) drop off. Swipe right › Pin (or long-press › Pin to Top) keeps a
task on top; Sort sorts the rest by project or by name; drag or long-press › Move to reorder ·
**Open Tasks:** next to Today, every open task of every project that isn't closed, grouped by project in
overview order (tap a project's name to open it); tap a task's circle to mark it done (in its project and its
Today copy; Undo appears at the top), or swipe right › Done; tap **Select** to pick tasks (or Select All per
project) and Copy to Today, or swipe right › Today on one; filter with search; tasks already in Today show ☀; ⋯ › Edit… edits a task's
text and ↗ opens its project scrolled to it; the ⋯ menu (or long-press) also has Add Note…, Take/Choose Photo…,
Add Link…, Schedule… (Remove Date) and Add Reminder…, plus Remove Link and Delete Photo when the task has some, and a left swipe has Edit, Note, Remind and Open; each task shows its notes,
links, photo count, scheduled date and reminder ·
**Scheduled tasks:** swipe right on a project's task › Schedule (or long-press › Schedule…) and pick a day,
today or later: on that day the task goes into Today and Week (today's date adds it right away). The task shows
"Scheduled Fri, Dec 5" (tap it to change the date); long-press › Remove Date takes it off Today and Week again.
Taking it off Today by hand doesn't bring it back ·
**Reminders:** swipe right on a task (or long-press › Add Reminder…) to create an Apple Reminder in the
“Projects Tasks” list: the text starts as the task's and can be edited, pick the date and time; the task then
shows 🔔 with the time (long-press › Forget Reminder clears that; the reminder stays in Reminders) ·
**Archive:** swipe left on a task (or long-press › Archive) to move it, with its notes and attachments,
to the Archive tab, which shows each task's project and date and filters by project and date archived and
sorts newest/oldest, A–Z or by project; a project's own archived tasks show under its Tasks (Show/Hide);
swipe right to restore one ·
**Projects:** projects by area (each area's and project's name shows its open tasks, e.g. "Personal (7)", "Roof (4)"; closed projects don't count toward their area), filters, search, goal progress and spending; tap an area's name to collapse it
to just the name, or use the Collapse All / Expand All toolbar button (also in each area's ⋯ menu); reorder areas from the area's ⋯ menu or + › Reorder Areas, and projects within an area by
dragging or long-press › Move (the same layout as the web overview) ·
**Project:** status, goals (tap to tick off, long-press or right-click › Edit Goal to change the text, swipe to delete), a **Tasks** checklist (tap the box
to tick, tap the text to edit, swipe or long-press to edit, move or delete; drag to reorder; long-press ›
Attach File/Link to add files from iCloud Drive › Documents or URLs, or Import File to copy files or a whole
folder into the project's own Documents folder, tap one to open it; long-press › Add Note
for notes shown under the task, tap a note to edit it, long-press it to delete), notes, **Photos** (Take Photo with the camera or Choose from Photos, with a note; tap to view, touch and hold
to edit the note or delete; long-press a task › Take Photo / Choose Photo for the task's own photos), editing
Description, **Project Files** links to files in iCloud Drive › Documents or to URLs (browse or
type a path, friendly names, Show Paths, tap to open; **Import File…** copies picked files or folders into the
project's Documents folder and links each one, so they move with the project), links, and receipts (scan with the camera, choose from Photos, or pick a file,
preview, detach), rename, close and reopen, delete (Actions › Delete Project…, or long-press or right-click a project
in the list or on the overview: the folder goes to the Trash or Recently Deleted), and the **Archived** status
(read-only: a lock banner, editing hidden and Delete off until another status is chosen) · **Ideas:** add, delete, make into a project ·
pull to refresh; reloads when you return to the app.

**iCloud sync:** there's no way for an app to make iCloud Drive sync on demand, so Proj does the closest
thing. When it opens, comes back to the foreground, or you pull to refresh (⌘R on the Mac), it shows what's on
the device, asks iCloud for the newest version of every project README and the Overview / Idea Backlog, and
reloads once they arrive (waiting up to 15 s; a note at the bottom shows progress, or what's still
downloading). When it closes (to the background on iPhone/iPad, Quit on the Mac), it first lets any save in
progress finish, so iCloud has every change to upload; the upload itself is done by the system.

**On iPad** (and other wide windows): Projects shows a sidebar of projects beside the selected project,
or, with none selected, an **Overview** of project tiles by area like the web UI (tap the area name to collapse
it, Collapse All / Expand All in the toolbar or on an area name's long-press menu, long-press a tile to move it; the ⊞ button returns to it). Other screens keep their content in a centered,
readable column. In narrow Split View or Slide Over it falls back to the iPhone layout.

## About and license

Settings › About shows the version and build, a **Source Code** link to
https://github.com/dmetzger57/projects, and **License & Acknowledgements** (the MIT license, bundled as
`App/LICENSE.txt`, a copy of the repo's `LICENSE` that a test keeps identical). The app has no third-party
Swift packages or CocoaPods.

## Mac app

The same app runs natively on the Mac (macOS 15+): one multiplatform SwiftUI target, not Catalyst. It has a
sidebar (Today, Week, Projects, Open Tasks, Ideas, Archive) instead of tabs, the iPad's wide layout (project list, Overview
tiles, project details), Settings in the app menu (⌘,), Proj › About Proj (GitHub link and MIT license) and View › Refresh (⌘R); it also reloads whenever you
switch back to it. Project Files open in their usual app (Preview, Pages…) instead of Quick Look. There's no
camera or document scanner; add photos with Choose Photo, and receipts with Choose from Photos or Choose File (Receipts section, or Actions › Add Receipt).

It's sandboxed, so on first launch it asks you to **allow access to your Documents folder**. It then uses
Documents › Projects (created if missing) and Documents › Receipts, and opens Project Files from there; it
remembers the access. A Projects or Receipts folder somewhere else (e.g. one shared with you) can be chosen
instead, on the first screen or in Settings (Other Locations › Projects › Documents › Projects switches back, creating
the folder if needed and leaving the other one alone). Until Documents access is allowed, a banner reminds you to allow
it in Settings.

- `make install-mac`: Release build, signed with your Apple Development certificate, copied to
  /Applications (`MAC_DEST=~/Applications` to change) and opened. `make install` also does this.
- `make pkg`: an installer package, `dist/Proj-<version>.pkg` (universal: Apple silicon and Intel), that puts
  Proj in /Applications. Without a Developer ID Installer certificate (paid program) it is unsigned and the
  app isn't notarized: it installs normally on this Mac; on another Mac, open the package and the app with
  Control-click › Open (or approve them in System Settings › Privacy & Security). With that certificate in
  your keychain, the package is signed automatically. To give the app to other Macs, use `make mac-release`.
- `make mac-release`: the same package, but the app is signed with **Developer ID** and the package is
  **notarized** by Apple and stapled. It installs on any Mac (macOS 15+) with no warnings; send the
  `.pkg` by any route (AirDrop, Messages, a download link). One-time setup (paid program):
  1. Xcode → Settings → Accounts → your team → **Manage Certificates** → **+** →
     **Developer ID Application**, then **+** → **Developer ID Installer**.
  2. Create an app-specific password at [account.apple.com](https://account.apple.com) → Sign-In and
     Security → App-Specific Passwords, then save it for the notary service:
     `xcrun notarytool store-credentials proj-notary --apple-id <your Apple ID> --team-id <team id>`.

  The script checks both before building, and prints Apple's log if notarization is rejected.
- `make mac PROJECT="Test project"`: Debug build on a copy of your projects, kept in the app's sandbox
  container (`~/Library/Containers/com.dmetzger57.proj/Data/tmp/ProjTest`).

## Install on your iPhone (free Apple ID)

1. **Install Xcode** from the Mac App Store and open it once. Accept the license and let it
   install the iOS platform when it offers to.
2. **Add your Apple ID:** Xcode → Settings → Accounts → **+** → Apple ID. This creates a free
   "Personal Team".
3. **Prepare the iPhone:** connect it by USB and tap *Trust This Computer*. Then turn on
   **Settings → Privacy & Security → Developer Mode**; the phone restarts.
4. **Open the project:** `open ios/Proj.xcodeproj`
   - Select the **Proj** target → **Signing & Capabilities** → Team: *your name (Personal Team)*.
   - If Xcode says the bundle ID is unavailable, change it to something unique, e.g.
     `com.<yourname>.proj` (or run `python3 ios/make_xcodeproj.py --bundle-id com.<yourname>.proj`).
5. **Run:** choose your iPhone as the run destination (top bar) and press **⌘R**.
   The first time, the iPhone will refuse to open the app. Go to **Settings → General → VPN & Device
   Management**, trust your developer certificate, then open Proj.
6. **In the app:** tap *Allow Access to Your Documents Folder* → **iCloud Drive › Documents** → Open.
   Projects and Receipts inside it are used automatically.

### Free account limits

- The app **stops opening after 7 days**. Connect the phone and press ⌘R in Xcode again
  (after the first time, it can also deploy over Wi-Fi). Nothing is lost, because your data
  lives in iCloud Drive, not in the app.
- At most 3 apps installed from Xcode at once on a free account.
- The app does not use iCloud entitlements, which free accounts can't use. It works through
  folders you pick in the Files picker, which it remembers.

## Publishing and sharing with family (paid Apple Developer Program)

A paid membership ($99/year) removes the 7-day limit and allows TestFlight and App Store distribution.

**One-time setup after enrolling**
1. Xcode → Settings → Accounts: your Apple ID now shows a **Developer Team** (role Admin) in place
   of "Personal Team". Compare its Team ID (developer.apple.com/account → Membership details) with
   `DEVELOPMENT_TEAM` in the project. An individual enrollment usually **keeps the Personal Team's
   ID**, and then the project needs no change. If the ID is different, run
   `python3 ios/make_xcodeproj.py --team <NEWTEAMID>` once and commit.
2. **Clear Xcode's cached profiles**, or builds keep reusing the free team's 7-day profiles:
   ```sh
   mv ~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/* ~/.Trash/
   make install      # fetches new profiles from the paid team
   ```
   Check: `security cms -D -i ios/build/dev/Build/Products/Debug-iphoneos/Proj.app/embedded.mobileprovision`
   should show an `ExpirationDate` a year out. The Mac app embeds no profile, so it has no
   expiry date. Reinstall on **every** device. A device you skip keeps its old app, which stops
   opening when the 7-day profile expires.
3. If the bundle ID `com.dmetzger57.proj` is refused (only possible with a new Team ID), pick a new
   one, e.g. `com.dmetzger57.projapp`, in Signing & Capabilities.
4. In [App Store Connect](https://appstoreconnect.apple.com) → Apps → **+** → New App: iOS, any
   available name (the home-screen name stays "Proj"), the bundle ID from step 3, SKU `proj`.
   Under **App Privacy**, answer "No data collected".

**Each release**
```sh
sh ios/release.sh            # runs the checks, archives, uploads (build number = date/time)
```
The build appears in App Store Connect → **TestFlight** after processing.

**Sharing with family through TestFlight**
- **External testing:** TestFlight → *External Testing* → **+** group "Family" → add the build →
  submit for Beta App Review (the first time only; usually under a day) → **Enable Public Link**,
  and send that link. Family members install the free **TestFlight** app, then tap the link.
- TestFlight builds expire after **90 days**. Run `release.sh` again before then; testers update
  in the TestFlight app.
- For no expiry, submit the same build for App Store review, either public or as an
  **unlisted** app (request unlisted distribution from Apple), and share the link.

**Family members' data**
- On first launch they choose a folder in *their* iCloud Drive. If it is empty, Proj offers to
  **set it up**: areas, template, Closed folder, idea backlog, and optionally `3 - Receipts`
  for receipts. No Mac is needed.
- To **share projects**, share your whole `Projects` folder in the Files app (Share →
  Collaborate) and have them choose the shared folder in Proj. Their edits then show up in
  `proj` on your Mac. Share the whole folder, not one area: Proj expects to be given the
  folder that *contains* the areas.
- Amounts are shown in each phone's local currency. The files store plain numbers.

## How it works

- `ProjKit/`: Swift package `ProjKitCore`, a port of the Python model and `ops.py`
  (README parsing, notes and sections, goals, links, receipts, close and reopen, rename, ideas),
  with no dependencies. Its small YAML reader and writer handles the front-matter format in
  [`../SPEC.md`](../SPEC.md). Keys the app doesn't change are written back byte-for-byte;
  changed keys are written in the same style as the Python tool.
- All file access is coordinated with `NSFileCoordinator`, which downloads evicted iCloud files
  and keeps edits from other devices from interleaving. Each edit re-reads the README first.
- `App/`: the SwiftUI app (iOS 17+, macOS 15+). Platform-specific code (camera, document scanner, colors,
  toolbar placement) is in `App/Platform.swift`; the Mac entitlements are in `Mac/Proj.entitlements`.
- A receipt picked with **Choose File** is linked by its path, never copied (pick it from iCloud Drive › Documents).
  Only scanned receipts and receipts chosen from Photos become new files, saved as
  `Receipts/<year>/<date> <description>.pdf` (or `.jpg`; the photo is scaled down like task photos). iOS can't set Finder tags,
  so run `proj lint --fix` on the Mac to add the `receipt` tag (lint reports it as L013).

## Checks (no Xcode needed)

Simulator testing (Debug builds): `PROJ_DEBUG_ROOT=<folder>` uses that projects folder, `PROJ_DEBUG_TAB=projects|ideas|archive|settings`
picks the starting tab, and `PROJ_DEBUG_OPEN=<project>` opens a project (add `PROJ_DEBUG_MOVE=<task number>` to open its Move to Project sheet) (pass them to `simctl launch` with a `SIMCTL_CHILD_` prefix).

```sh
cd ios/ProjKit && swift run Checks   # core tests, including byte-identical round-trip of real READMEs
sh ios/crosscheck.sh                 # Swift edits a copy of your projects; Python verifies and lints it
```

`Proj.xcodeproj` is generated by `make_xcodeproj.py`. New Swift files in `App/` are picked up
automatically, so regenerate it only to change build settings.

If Xcode won't open the project: File → New → Project → iOS App (SwiftUI, name "Proj").
Delete the generated Swift files, drag in the `App/` folder, then File → Add Package
Dependencies → Add Local… → `ios/ProjKit`, and add `ProjKitCore` to the target.
