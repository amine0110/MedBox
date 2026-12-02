# MedBox — plan (v1, 2026-12-02)

Personal iPhone app to keep track of the medicines at home, so that months
after buying one you still know what it is for, how to take it, and whether
it has expired. Working name "MedBox" (easy to change).

## What it stores (per medicine)
- Name
- Photo of the box (main photo) + optional second photo (blister, leaflet)
- What it is for: one or more illness tags ("headache", "fever", "cough")
- How to take it: free text ("1 tablet, 3×/day, max 5 days")
- Expiry date (month + year is enough; stored as the last day of that month)
- Boxes left (optional), notes, barcode data (GTIN / batch) when scanned

## What it does
- One search bar: matches name, illness tags, notes.
- Two views: **All** (sorted by expiry: expired, expiring within 2 months, ok)
  and **By illness** (grouped by tag, tap a tag to see its medicines).
- Expiry badges and local reminders: 30 days before, and on the expiry day (9:00).
- Fast entry: photo of the box → on-device text reading (Vision) suggests the
  name and the expiry date; the square DataMatrix code on many boxes (GS1)
  gives the exact expiry date, GTIN and batch. You always confirm.
- Backup to a home server: every change is sent to the `medbox-backup`
  service (Tailscale only, port 8081, its own user and folder).
  Fresh install → restores from the backup. Daily snapshot on the server,
  60 days kept.

## Rules
- The app only stores what you enter (from the pharmacist, the doctor or the
  leaflet). It never suggests what a medicine is for or what dose to take.
- Everything runs on the phone; no cloud model, no account.
- Test data in the Simulator is fake and never points at the real backup.

## Setup
- SwiftUI, iOS 26, SwiftData, hand-written MedBox.xcodeproj with a synchronized folder.
- Team, bundle id, backup host and iPhone id in the git-ignored
  `Config/Local.xcconfig` (see `Config/Local.example.xcconfig`).
- Free Apple accounts allow only **3 apps installed** from Xcode at a time,
  each signed for 7 days; `tools/reinstall.sh` re-signs it on a schedule.

## Server
- `server/medbox_backup.py` (Python stdlib), systemd `medbox-backup`,
  data `/var/lib/medbox-backup/{medicines,photos,trash}`, tailnet only.
- API: `GET /health`, `GET /api/medicines`, `PUT|DELETE /api/medicines/<uuid>`,
  `PUT|GET /api/photos/<uuid>-<n>.jpg`. Deletes move files to `trash/`.

## Later ideas
- Family member field ("for whom"), shared cabinet.
- Home-screen widget "expiring soon".
- Look up the medicine name from the GTIN in a public database.

## Status
- 2026-12-02: v1 built and tested in the Simulator (add, box reading, search,
  illness view, backup, restore, delete). Backup service live; app installed
  on the phone with the auto-reinstall agent (9:55/21:55).
