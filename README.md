<p align="center">
  <img src="docs/images/hero.png" alt="MedBox: the medicines at home, what they are for, how to take them, and when they expire" width="100%">
</p>

# MedBox

A small, private iPhone app for the medicines you keep at home.

You buy a medicine, get better, and months later you find the box in a drawer.
What was it for? How many a day? Is it still good? MedBox remembers this for you.

- 📸 **Photo first.** Take a picture of the box. The phone reads the name and the
  expiry date on its own, and you check them.
- 🔲 **Reads the square code** (GS1 DataMatrix) printed on many boxes, which gives
  the exact expiry date, product code and batch.
- 🏷️ **What it's for.** Tag each medicine with illnesses in your own words
  ("fever", "cough"), plus how to take it, as the leaflet or pharmacist says.
- 🔎 **One search bar** finds a medicine by name *or* by illness. The **By illness**
  view lists everything that treats a cough, with expired boxes kept apart.
- ⏰ **Expiry at a glance.** Red for expired, orange for within 2 months, green for good.
  A reminder comes a month before a box expires, and another on the day.
- 🏠 **Backup to your own server.** Every change, photos included, is copied to a tiny
  server at home (over [Tailscale](https://tailscale.com)). Reinstall the app and
  everything comes back. No cloud account, no tracking.

<p align="center">
  <img src="docs/images/screens.png" alt="Screens: list sorted by expiry, browse by illness, search, medicine page" width="100%">
</p>

> [!NOTE]
> MedBox only stores what **you** enter. It never suggests what a medicine is for or
> how much to take. Always follow the leaflet, your pharmacist or your doctor.
> The medicines in the screenshots are made up.

## How it works

```mermaid
flowchart LR
    A[📷 Box photo] --> B[Vision on the phone<br/>text + DataMatrix]
    B --> C[Name, expiry,<br/>GTIN, batch]
    C --> D[(SwiftData<br/>on the iPhone)]
    D --> E[Search · By illness ·<br/>Reminders]
    D <-->|JSON + JPEG<br/>over Tailscale| F[(medbox-backup<br/>home server)]
```

Everything runs on the phone: text reading uses Apple's Vision framework, and
there is no cloud model or account. The backup server is a single Python file
using only the standard library.

## Project layout

| Path | What it is |
| --- | --- |
| `MedBox/` | The SwiftUI app (iOS 26, SwiftData) |
| `MedBox/Scan/BoxText.swift` | Pure parsing of what the camera read: GS1 codes, printed dates (`EXP 09/2027`, `PER 01/2027`, `MAR 2027`…), name guesses |
| `MedBox/Services/BackupService.swift` | Sends only what changed, restores on a fresh install |
| `server/` | Backup server, systemd units, daily snapshot timer, deploy script |
| `tools/parsetest/` | Tests for the box-text parser |
| `tools/reinstall.sh` | Re-signs and reinstalls the app every week (free Apple accounts sign apps for 7 days) |
| `tools/make_*.py` | App icon, fake box photos and README images |

## Build it

You need a Mac with Xcode 26 or later, and an iPhone on iOS 26.

1. Copy the local settings file and fill it in. It is git-ignored, so your team id,
   server address and phone id stay on your Mac.
   ```bash
   cp Config/Local.example.xcconfig Config/Local.xcconfig
   ```
2. Open `MedBox.xcodeproj` and run it on your iPhone. A free Apple account works.
3. Want to try it without data first? Run in the Simulator with the `-demo`
   launch argument to get the fake medicines from the screenshots.

The Simulator never talks to your real server. To test the backup there, run a
local copy of the server and pass `MEDBOX_BACKUP_URL`:

```bash
MEDBOX_DATA=/tmp/medbox-test MEDBOX_PORT=18081 python3 server/medbox_backup.py
```

```bash
SIMCTL_CHILD_MEDBOX_BACKUP_URL=http://127.0.0.1:18081 xcrun simctl launch booted <your.bundle.id>
```

### Parser tests

```bash
swiftc -o /tmp/parsetest tools/parsetest/main.swift MedBox/Scan/BoxText.swift MedBox/Model/Medicine.swift && /tmp/parsetest
```

## Backup server

A Linux machine with systemd that your phone can reach over Tailscale
(a small container is plenty).

```bash
server/deploy.sh root@my-server
```

This creates a `medbox` system user, installs the service on port 8081 and a daily
snapshot timer (kept 60 days). The server only answers Tailscale addresses
(100.64.0.0/10) and localhost. Data lives in `/var/lib/medbox-backup`:

```
medicines/<uuid>.json      one file per medicine
photos/<uuid>-1.jpg        box photo (and -2 for a second photo)
trash/YYYY-MM-DD/          deleted medicines are moved here, never erased
snapshots/                 daily .tar.gz
```

| Method | Path | |
| --- | --- | --- |
| `GET` | `/health` | `{"ok": true}` |
| `GET` | `/api/medicines` | all records |
| `PUT` / `DELETE` | `/api/medicines/<uuid>` | save / move to trash |
| `PUT` / `GET` | `/api/photos/<uuid>-<1\|2>.jpg` | JPEG up to 8 MB |

> [!IMPORTANT]
> The app talks plain HTTP to `*.ts.net` hosts, which is fine inside Tailscale
> (WireGuard encrypts the traffic). Don't expose port 8081 to the internet.

## Weekly reinstall (free Apple account)

Apps signed with a free account stop opening after 7 days. `tools/reinstall.sh`
rebuilds and reinstalls when 2 days or fewer are left; data in the app is kept.

```bash
tools/reinstall.sh --force
```

```bash
sed "s|__HOME__|$HOME|g" tools/app.personal.medbox.reinstall.plist > ~/Library/LaunchAgents/app.personal.medbox.reinstall.plist
```

```bash
launchctl load ~/Library/LaunchAgents/app.personal.medbox.reinstall.plist
```

Run the script once by hand first: macOS doesn't let background jobs read
`~/Documents`, so it keeps a copy of the project in
`~/Library/Application Support/MedBoxReinstall`.

## Ideas for later

- "For whom" field and a shared family cabinet
- Home-screen widget for boxes expiring soon
- Look up the medicine name from its product code

## License

[MIT](LICENSE)
