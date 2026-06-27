# Stop Tahoe Updates

A tiny macOS menu-bar app that blocks the **macOS Tahoe (macOS 26) major upgrade** while leaving
**App Store app updates and minor security updates fully enabled**.

## How it works

There is no consumer API to *permanently* erase a major macOS upgrade — Apple removed
`softwareupdate --ignore` for major OS updates in macOS 11. The only supported lever is a
**software-update deferral configuration profile**:

- `forceDelayedMajorSoftwareUpdates = true`
- `enforcedSoftwareUpdateMajorOSDeferredInstallDelay = 90` (1–90 days)

This payload defers **major** OS upgrades (Tahoe) by up to **90 days** from their release date.
It does **not** touch:

- App Store / third-party app updates
- Minor OS updates (e.g. 15.7.x security patches)

So Tahoe stops being offered, everything else keeps updating. It's a **rolling 90-day deferral**,
not a permanent block — re-arm it from the menu when it lapses.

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

- **Block macOS Tahoe upgrade** → writes the profile and opens System Settings. Go to
  **General ▸ Device Management** (or **Profiles**), select **"Stop macOS Tahoe Upgrade"**,
  click **Install**, enter your admin password once.
- **Allow Tahoe upgrade (remove block)** → opens the Profiles pane; select the profile and click **–**.
- **Deferral length** → 30 / 60 / 90 days (90 is the max Apple allows).
- **Recheck status** → reads the real enforced state (no admin needed) and updates the icon.

## Notes / limitations

- 90 days is Apple's hard cap for major-OS deferral. After it lapses, re-install from the menu.
- Status is read from `/Library/Managed Preferences/com.apple.applicationaccess.plist`, which is
  world-readable, so detection is live and accurate without admin rights. Right after you click
  "Block", the icon shows blocked optimistically; it reflects the true enforced state once you've
  approved the profile in System Settings and hit Recheck (or relaunch).
- Unsigned/ad-hoc signed — built for personal use on your own machine.

## Files

- `Sources/StopTahoe/main.swift` — the whole app (MenuBarExtra + profile generation)
- `Info.plist` — bundle metadata, marks it as a menu-bar agent
- `build.sh` — compiles with `swiftc` and assembles the `.app`
