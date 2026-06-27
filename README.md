# Stop Tahoe Updates

A tiny macOS menu-bar app to avoid the **macOS Tahoe (macOS 26) major upgrade** while keeping
**App Store app updates** working. It offers two independent tools.

> **Important:** macOS *never* auto-installs a major upgrade. Tahoe only ever appears as an
> *offer* you must actively click. This app is about not being nagged into it — it doesn't
> protect against an upgrade you choose to install.

## Tool 1 — Defer the upgrade (works only within 90 days of release)

There is no consumer API to *permanently* erase a major macOS upgrade — Apple removed
`softwareupdate --ignore` for major OS updates in macOS 11. The supported lever is a
**software-update deferral configuration profile**:

- `forceDelayedMajorSoftwareUpdates = true`
- `enforcedSoftwareUpdateMajorOSDeferredInstallDelay = 90` (1–90 days)

This hides a **major** OS upgrade until **N days after its release date** (max 90). It does **not**
touch App Store apps or minor security updates.

**The catch:** the delay is measured from the update's *release date*, not from when you install
the profile. Once 90 days have passed since Tahoe shipped, the deferral can no longer hide it and
**re-installing the profile won't reset the clock.** Use this only if you're within 90 days of a
major release (e.g. to skip the initial launch-window push).

## Tool 2 — Silence the upgrade nag (works any time)

Past the 90-day window, the only way to stop the "macOS Tahoe is available" nag is to turn off
**automatic OS update checking** (`softwareupdate --schedule off`). This stops all OS-update
discovery, so no more Tahoe notifications.

- **App Store app updates keep working** — they're a separate system.
- Trade-off: macOS won't auto-check for *minor security updates* either. Check them manually from
  System Settings ▸ General ▸ Software Update, or re-enable checks from the menu when you want.

There is no supported way to mute *only* the Tahoe nag while keeping security-update nags — major
and minor updates share the same channel.

## Why approval is manual

Apple blocks installing configuration profiles from the command line on non-MDM Macs. The app
therefore **generates** the profile and **opens System Settings** so you approve it with one click.

## Build & run

```bash
./build.sh
open StopTahoeUpdates.app
```

A shield icon appears in the menu bar. The app is an agent (`LSUIElement`) — no Dock icon.

To launch at login: System Settings ▸ General ▸ Login Items ▸ add `StopTahoeUpdates.app`.

## Using it

- **Block macOS Tahoe upgrade** → writes the deferral profile and opens System Settings. Go to
  **General ▸ Device Management** (or **Profiles**), select **"Stop macOS Tahoe Upgrade"**,
  click **Install**, enter your admin password once.
- **Allow Tahoe upgrade (remove block)** → opens the Profiles pane; select the profile and click **–**.
- **Deferral length** → 30 / 60 / 90 days (90 is the max Apple allows).
- **Silence macOS update nags…** → turns off automatic OS update checking (admin prompt). App Store
  apps keep updating; you check OS updates manually.
- **Re-enable OS update checks** → turns automatic checking back on.
- **Recheck status** → re-reads the real state (no admin needed) and updates the menu.

## Notes / limitations

- 90 days is Apple's hard cap for major-OS deferral, measured from the update's release date.
- Status is read from `/Library/Managed Preferences/com.apple.applicationaccess.plist`, which is
  world-readable, so detection is live and accurate without admin rights. Right after you click
  "Block", the icon shows blocked optimistically; it reflects the true enforced state once you've
  approved the profile in System Settings and hit Recheck (or relaunch).
- Unsigned/ad-hoc signed — built for personal use on your own machine.

## Files

- `Sources/StopTahoe/main.swift` — the whole app (MenuBarExtra + profile generation)
- `Info.plist` — bundle metadata, marks it as a menu-bar agent
- `build.sh` — compiles with `swiftc` and assembles the `.app`
