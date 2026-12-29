# Pulse — a process manager for macOS

Native SwiftUI + Core Animation. macOS 15+, Apple Silicon. English and ไทย (Thai).

Bundle ID `com.devded.pulse` · © 2026 Bundit Nuntates · [Devded.com](https://devded.com)

```bash
./scripts/build-app.sh      # → build/Pulse.app
open build/Pulse.app
```

### Xcode
Open `Pulse.xcodeproj` (generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen);
after changing `project.yml` or adding files, run `xcodegen generate`). Signing is automatic with team
`NAL3DNSG7G`, hardened runtime on, App Sandbox off (Pulse must read other processes).

**Share with other Macs (Developer ID + notarization) from Xcode:**
1. Product ▸ Archive (destination: My Mac).
2. Organizer ▸ **Distribute App** ▸ **Direct Distribution** ▸ Distribute. Xcode creates the Developer ID
   certificate if it is missing, uploads to Apple's notary service, waits and staples the ticket.
3. Export ▸ you get a `Pulse.app` that opens on any Mac without a Gatekeeper warning.

The command-line route (`scripts/notarize.sh`) does the same thing without Xcode; see *Signing and sharing*.

### Icon
The source is `Resources/logo/*.svg`. After changing it, run `swift scripts/make-icon.swift Resources`, then
`iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns`.

## Screens
- **Overview** — one-sentence health verdict, processor strip recorder, memory, network, per-core bars, busiest processes.
- **Processes** — every process (incl. root), sortable, searchable (⌘F), right-click menu, details panel.
- **Applications** — helpers rolled up into their app (Chrome = 22 processes → one card).
- **Memory** — Activity-Monitor-equivalent breakdown, pressure explained in plain words, biggest consumers.
- **Network** — live throughput, per-app traffic and every connection (remote, service, state, RTT).
- Menu-bar extra with CPU % and the busiest processes.

Language: the EN | ไทย switch at the bottom of the sidebar, or View ▸ Language. It switches live;
the first launch follows the Mac's preferred language.

Shortcuts: ⌘1–⌘5 screens · ⌘F find · ⌘⌫ quit · ⌥⌘⌫ force quit · ⇧⌘P pause · Esc close details.

## How it reads data (no admin rights)
| Data | Source | Note |
|---|---|---|
| Your own processes | `proc_pid_rusage` (libproc) | memory = physical footprint, same as Activity Monitor |
| root / other users | `/bin/ps` (setuid root) | memory is **resident size**, labelled as such |
| System CPU / memory | `host_processor_info`, `host_statistics64` | |
| Per-app network | `/usr/bin/nettop -L 1` | only runs while network data is on screen |

Stopping a root-owned process asks macOS for your password (system dialog); Pulse never sees it.

## Performance
All continuous motion (the background lines, the live dot) is Core Animation, which runs in the
render server, not in Pulse. Motion stops when the window is hidden and is off when *Reduce Motion* is on.

## Signing and sharing
`build-app.sh` signs with the first identity it finds, in this order: `SIGN_IDENTITY` (env), a
**Developer ID Application** certificate, an **Apple Development** certificate, otherwise ad-hoc.
It always uses the hardened runtime plus `scripts/Pulse.entitlements`, so the same build can be notarized.

- **Apple Development** (current): runs on this Mac. On other Macs, Gatekeeper blocks it
  ("cannot be opened because the developer cannot be verified").
- **To share with other people**: create a *Developer ID Application* certificate (Xcode ▸ Settings ▸
  Accounts ▸ Manage Certificates ▸ +), store notary credentials once with
  `xcrun notarytool store-credentials pulse-notary`, then:

```bash
./scripts/build-app.sh
ditto -c -k --keepParent build/Pulse.app build/Pulse.zip
xcrun notarytool submit build/Pulse.zip --keychain-profile pulse-notary --wait
xcrun stapler staple build/Pulse.app
```
