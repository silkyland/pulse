<p align="center"><img src="Resources/logo/pulse-icon.svg" width="120" alt=""></p>
<h1 align="center">Pulse</h1>
<p align="center">A free process manager for Mac that explains itself. In English and Thai.</p>

<p align="center">
  <a href="https://github.com/silkyland/pulse/releases/latest/download/Pulse.zip"><b>Download for Mac</b></a> ·
  <a href="https://pulse.devded.com">Website</a> ·
  <a href="https://buymeacoffee.com/silkyland">Buy me a beer</a> ·
  <a href="https://paypal.me/nuntates">PayPal</a>
</p>

![Pulse Overview: processor load, memory, network and the busiest processes](screenshots/1-overview.png)

Pulse shows what is using your processor, memory and network, says whether that is a problem, and lets you quit it.

## Install

1. Download [Pulse.zip](https://github.com/silkyland/pulse/releases/latest/download/Pulse.zip) and unzip it.
2. Move `Pulse.app` to your Applications folder and open it.

Needs macOS 15 or later on Apple silicon. The app is signed with a Developer ID and notarized by Apple.
It has no account and no analytics, and makes no internet connections of its own.

## What it does

| Screen | |
|---|---|
| **Overview** | One sentence on how your Mac is doing, a processor chart, memory, network, each core and the busiest processes. |
| **Processes** | Every process, including the system's. Sort, search with ⌘F, right-click for actions, click for details. |
| **Applications** | Helper processes counted under the app they belong to, so Chrome is one card. |
| **Memory** | The same breakdown as Activity Monitor, with each term explained, and the biggest users. |
| **Network** | Live speed, traffic per app and every open connection. |
| **Menu bar** | Processor load at a glance, and the five busiest processes. |

<table>
  <tr>
    <td><img src="screenshots/3-applications.png" alt="Applications screen"></td>
    <td><img src="screenshots/4-memory.png" alt="Memory screen"></td>
  </tr>
  <tr>
    <td><img src="screenshots/2-processes.png" alt="Processes screen"></td>
    <td><img src="screenshots/5-network.png" alt="Network screen"></td>
  </tr>
</table>

**Shortcuts:** ⌘1–⌘5 screens · ⌘F find · ⌘⌫ quit · ⌥⌘⌫ force quit · ⇧⌘P pause updates · Esc close details

**Language:** the first launch follows your Mac. Switch with EN | ไทย at the bottom of the sidebar, or View ▸ Language.

## ภาษาไทย

Pulse บอกว่าอะไรกำลังใช้ CPU หน่วยความจำ และเน็ตของ Mac บอกด้วยว่าน่าห่วงไหม แล้วสั่งปิดได้จากตรงนั้น ใช้ฟรี

1. ดาวน์โหลด [Pulse.zip](https://github.com/silkyland/pulse/releases/latest/download/Pulse.zip) แล้วแตกไฟล์
2. ย้าย `Pulse.app` ไปไว้ใน Applications แล้วเปิดใช้งาน

ต้องใช้ macOS 15 ขึ้นไป และเครื่องที่ใช้ชิป Apple รายละเอียดเพิ่มเติมอยู่ที่ [pulse.devded.com/th](https://pulse.devded.com/th/)

## Support Pulse

Pulse is free. If it saved you a restart, you can buy me a beer.

- [Buy me a beer](https://buymeacoffee.com/silkyland)
- [PayPal](https://paypal.me/nuntates)

Found a problem? [Open an issue](https://github.com/silkyland/pulse/issues).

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

## Build it yourself

```bash
./scripts/build-app.sh      # → build/Pulse.app
open build/Pulse.app
```

Or open `Pulse.xcodeproj`. It is generated from `project.yml` by [XcodeGen](https://github.com/yonaskolb/XcodeGen);
run `xcodegen generate` after changing `project.yml` or adding files. The App Sandbox is off because Pulse must read
other processes.

`build-app.sh` signs with the first identity it finds: `SIGN_IDENTITY` (env), a Developer ID Application certificate,
an Apple Development certificate, otherwise ad-hoc.

**Icon.** The source is `Resources/logo/*.svg`. After changing it, run `swift scripts/make-icon.swift Resources`, then
`iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns`.

**Website.** The text is in `site/build.py`. Run `python3 site/build.py`, then `npx wrangler deploy` inside `site/`.

## Release a new version

1. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` and the same two values in
   `scripts/build-app.sh`, then run `xcodegen generate`.
2. Notarize, either way:
   - **Xcode:** Product ▸ Archive, then Distribute App ▸ Direct Distribution, then Export.
   - **Command line:** `./scripts/notarize.sh`. It needs notary credentials saved once with
     `xcrun notarytool store-credentials pulse-notary`.
3. Zip the app as `Pulse.zip` (the download links expect that name) and attach it to a GitHub release:
   `ditto -c -k --keepParent Pulse.app Pulse.zip`

---

[MIT License](LICENSE) · © 2026 Bundit Nuntates · [Devded.com](https://devded.com)
