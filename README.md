# Elevate

A custom interface layer for macOS. First up: a dynamic notch that turns the MacBook camera housing into a live, interactive island (music, charging, and much more on the way; see [ROADMAP.md](ROADMAP.md)).

## Install or update

Paste this into Terminal. It quits Elevate if it's running, downloads the newest build, replaces the app in Applications and opens it.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Zebra0723/Elevate/claude/compassionate-hopper-knznkm/scripts/install-mac.sh)
```

Elevate lives in the menu bar (the capsule icon), with no Dock icon. The menu has Open Notch, Customise… (⌘,), Now Playing status, Copy Update Command and Quit.

## Customise

Open it from the menu bar icon or the gear in the open notch. A live preview at the top shows the notch (open, music, new song, charging) as you change things.

- Look: colour (match album art or your own), visualiser (bars, wave, off), open notch size, corner roundness, album glow, header text, clock (on/off, 24-hour), battery in header, animation speed
- Music: music beside the camera, song change pop-up
- Behaviour: open on hover and hover delay, haptics, quit other notch apps, launch at login
- Alerts: charging and low battery pop-ups

## What works now

- The notch sits exactly over the camera housing and is invisible until something happens.
- Hover: the notch swells; rest on it (or click) and it drops open.
- Music from Spotify (other apps are ignored): album art and bouncing bars either side of the camera, tinted with the album colour. Open it for big artwork, title, artist, a draggable progress bar and previous / play-pause / next. Click the artwork to bring Spotify to the front. Spotify shows even while it's paused and another app (a browser video, say) is playing.
- When a new song starts, the notch drops a little to show its title and artist, then tucks back.
- Album art glides between the small, pop-up and open notch; the open notch glows softly in the album's colour.
- Charging, unplugged, fully charged and low battery pop-ups.
- Only one notch app at a time: the installer quits boring.notch, Atoll, NotchNook, Alcove, DynamicNotch, NotchDrop, MewNotch, NotchFree, Dynamic Lake, MediaMate and Notchmeister, and Elevate quits them whenever they start (switch off in Customise).
- Clock and date in the open notch, battery level in its header.
- Macs without a notch (or external displays) get a black pill that appears only when needed.

## How it's built

- Swift + SwiftUI, with an AppKit panel above the menu bar on every Space. Swift package, no Xcode project: `Package.swift`, sources in `Sources/Elevate`.
- `scripts/bundle.sh` compiles a universal binary and assembles `Elevate.app`.
- Every push to `main` or a `claude/*` branch builds on GitHub Actions (`.github/workflows/build-mac.yml`), renders PNG snapshots of every notch state (artifact `notch-snapshots`) and publishes `Elevate.zip` to the `latest` release.
- Now Playing uses [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause). Since macOS 15.4 only Apple-signed programs can read what's playing, so the adapter runs through the system's Perl, which is allowed to. Elevate reads Spotify's own state with it, listens for Spotify's play/pause announcements, and sends controls through MediaRemote while Spotify is the active player or by AppleScript otherwise (macOS then asks once to let Elevate control Spotify).

## Code map

| Path | What |
|---|---|
| `Notch/NotchController.swift` | Places the panel over the notch, tracks the pointer, follows display changes |
| `Notch/NotchViewModel.swift` | The notch's state (idle, peek, compact, alert, expanded) and sizes |
| `Notch/NotchShape.swift` | The animatable notch outline |
| `Views/` | Compact, alert and expanded content |
| `Services/NowPlayingService.swift` | Spotify's now playing state and controls |
| `Services/BatteryService.swift` | Battery level and charging events |
| `Services/NotchAppGuard.swift` | Quits other notch apps |
| `App/SettingsWindow.swift` | The Customise window and its live preview |
| `Support/AppSettings.swift` | Every setting, saved in UserDefaults |
| `Support/SnapshotRenderer.swift` | `Elevate --snapshot <dir>` renders every state (and Customise) to PNG |
