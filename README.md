# Elevate

A custom interface layer for macOS. First up: a dynamic notch that turns the MacBook camera housing into a live, interactive island (music, charging, your OrderTrack orders, and much more on the way; see [ROADMAP.md](ROADMAP.md)).

## Install or update

Paste this into Terminal. It quits Elevate if it's running, downloads the newest build, replaces the app in Applications and opens it.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Zebra0723/Elevate/claude/compassionate-hopper-knznkm/scripts/install-mac.sh)
```

Elevate lives in the menu bar (the capsule icon), with no Dock icon. The menu has Open Notch, Customise… (⌘,), Now Playing status, Orders (opens the notch on the Orders tab), Copy Update Command and Quit.

## Customise

Open it from the menu bar icon or the gear in the open notch. A live preview at the top shows the notch (open, music, new song, charging, orders, new order) as you change things.

- Look: colour (match album art or your own), visualiser (bars, wave, off), open notch size, corner roundness, album glow, header text, clock (on/off, 24-hour), battery in header, animation speed
- Music: music beside the camera, song change pop-up
- Behaviour: open on hover and hover delay, haptics, quit other notch apps, launch at login
- Alerts: charging and low battery pop-ups
- OrderTrack: status, Orders tab on or off, new order pop-ups, daily reminders, hide money amounts

## What works now

- The notch sits exactly over the camera housing and is invisible until something happens.
- Hover: the notch swells; rest on it (or click) and it drops open.
- Music from Spotify (other apps are ignored): album art and bouncing bars either side of the camera, tinted with the album colour. Open it for big artwork, title, artist, a draggable progress bar and previous / play-pause / next. Click the artwork to bring Spotify to the front. Spotify shows even while it's paused and another app (a browser video, say) is playing.
- When a new song starts, the notch drops a little to show its title and artist, then tucks back.
- Album art glides between the small, pop-up and open notch; the open notch glows softly in the album's colour.
- Charging, unplugged, fully charged and low battery pop-ups.
- Only one notch app at a time: the installer quits boring.notch, Atoll, NotchNook, Alcove, DynamicNotch, NotchDrop, MewNotch, NotchFree, Dynamic Lake, MediaMate and Notchmeister, and Elevate quits them whenever they start (switch off in Customise).
- Clock and date in the open notch, battery level in its header.
- OrderTrack (see below).
- Macs without a notch (or external displays) get a black pill that appears only when needed.

## OrderTrack in the notch

Elevate reads OrderTrack's data file on this Mac (`~/Library/Application Support/OrderTrack/ordertrack-data.json`) and never writes to it, so it works whether OrderTrack is open or not. Anything OrderTrack saves, including orders from Comet, shows up within a second.

- **Orders tab** in the open notch (switch between the music page and Orders with the little switch top left; the box gets a red dot when something is overdue):
  - Open orders, due this week (and how many are overdue), money still to collect (and late payments), revenue this month against last month.
  - The next 7 days: a red dot on days something has to ship, a blue dot on days a finance payment is due.
  - Needs attention, worked out exactly like OrderTrack's Home page: overdue orders, late payments, orders due soon, low stock, orders to confirm. Plus a warning when Comet is on but OrderTrack is closed (Comet can't take orders then).
  - Click anything to bring OrderTrack to the front.
- **New order pop-up**: the notch drops to show "New Chameleon order", the order number, customer and colour, with the shell's colour, the price, and "Comet" if it came in over iMessage. Click it to open the Orders tab.
- **Reminders**: once a day for each overdue order, late payment or order due today, the notch shows it (with "+2" if there are more). They wait until you're actually using the Mac.
- **Hide money amounts** in Customise, for screen sharing. Note that the notch shows customer names and order details without OrderTrack's passcode; switch the Orders tab off in Customise if that matters.

To check what Elevate reads, run this in Terminal:

```bash
/Applications/Elevate.app/Contents/MacOS/Elevate --orders-report
```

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
| `Services/OrderTrackData.swift` | Reads OrderTrack's data and works out what its Home page shows |
| `Services/OrderTrackService.swift` | Watches OrderTrack's data, new order and reminder pop-ups |
| `App/SettingsWindow.swift` | The Customise window and its live preview |
| `Support/AppSettings.swift` | Every setting, saved in UserDefaults |
| `Support/SnapshotRenderer.swift` | `Elevate --snapshot <dir>` renders every state (and Customise) to PNG |
| `Support/SampleOrders.swift` | Made-up OrderTrack data for snapshots, the preview and CI's check of the maths |
