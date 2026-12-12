# Roadmap

Goal: everything Atoll does, plus custom features, with Elevate's own look.

Key: [x] done · [ ] planned · (P) needs a macOS permission · (R) relies on private or undocumented macOS APIs, so it may break with updates

## Foundation
- [x] Notch panel over the camera on every Space and over fullscreen apps
- [x] Exact notch size from the display; black pill on screens without a notch
- [x] States: idle, peek on hover, compact live activity, alert, expanded
- [x] Spring animations, outward-curving top corners, trackpad haptic on open
- [x] Menu bar icon, launch at login, one-line installer, CI builds and releases
- [x] Quits other notch apps (installer and whenever they start)
- [x] Album art glides between states, blur-in content, album-colour glow, pressable buttons
- [x] Stable code signature so macOS remembers permissions across updates (a certificate the installer makes on your Mac)
- [x] Customise window with live preview (colour, visualiser, size, corners, glow, header text, clock, animation speed, behaviour, alerts)
- [ ] Export and import settings
- [x] Tabs in the open notch (Home and Orders)
- [ ] "Open to" tab, tab rail option, two-finger swipe between tabs
- [ ] Onboarding that explains each permission before asking
- [x] Animation speed
- [ ] Reduce Motion support, island margin on external displays, choose display
- [ ] In-app updates
- [ ] Keyboard shortcut to open and close the notch

## Media
- [x] Now Playing from Spotify only (your choice): art, title, artist, progress, controls (R)
- [x] Compact music activity with album-tinted bars
- [ ] AppleScript fallback for Music and Spotify if the adapter ever breaks
- [ ] Seek with arrow keys while open; skip 15s for podcasts; shuffle and repeat
- [ ] Favourite / like the current song (Music, Spotify via Web API)
- [x] Synced lyrics (LRCLIB), under the closed notch and beside the player when open
- [ ] Word-by-word lyrics highlighting, lyrics offset adjust, Spotify's own lyrics as a fallback
- [ ] Real audio-reactive visualiser (Core Audio process tap) (P)
- [ ] Source picker (if you ever want more than Spotify) and per-app volume mixer
- [ ] Minimal player mode, floating media controls
- [x] Track change pop-up

## Live activities and HUDs
- [x] Charging, unplugged, fully charged, low battery
- [ ] Live charging wattage
- [ ] Volume, brightness and keyboard backlight HUDs replacing the system ones (P, R)
- [x] Headphones connected card (spinning 3D headphones, name, battery ring), disconnected and low battery cards
- [ ] AirPods left/right/case batteries and listening mode
- [ ] Wi-Fi, Personal Hotspot and offline HUDs
- [ ] Focus mode changes
- [ ] Screen recording indicator with stop button
- [ ] Camera and microphone in-use indicators
- [ ] Download progress (Safari, Chrome, Firefox, ...)
- [ ] Timer live activity with pause and stop

## Productivity
- [x] Screenshot catcher: new screenshots pop into the notch to drag into any app or copy; Screenshots tab
- [x] Elevate Command (fn Space): apps, Elevate actions, orders, sums, web search and Ask Claude
- [x] Apple Intelligence in fn Space: ask anything, follow-ups, knows your orders, music and tennis when relevant
- [x] Selected text in any app: rewrite, fix, shorten, friendlier, professional, translate, summarise, reply, put back in place
- [x] Screenshots: Copy Text (on-device OCR), Explain with Apple Intelligence, Ask Claude About It
- [x] To-Do list: opens when the Mac wakes, natural-language adding, Today / Upcoming / Anytime / Done / lists, repeats, steps, notch reminders, fn Space adding
- [ ] To-Do: Plan My Day with Apple Intelligence, break a to-do into steps, suggestions from OrderTrack and the tennis bot
- [ ] To-Do: sync with Apple Reminders
- [ ] File shelf: drop files on the notch, drag them out, AirDrop, Quick Look, convert
- [ ] Clipboard history (tab and keyboard panel), skips password manager items
- [ ] Timers with presets, naming, mirrored from the Clock app
- [ ] Calendar (3 days, week, month) and reminders (P)
- [ ] Terminal tab (SwiftTerm), pop-out window
- [ ] Notes
- [x] AI screen assistant (explain the latest screenshot)

## System
- [ ] CPU, GPU, memory, network and disk stats
- [ ] Battery popover with wattage and time remaining
- [ ] Keep Awake button and shortcut
- [ ] Weather (Open-Meteo)
- [ ] AI usage meters (Claude, Codex, Gemini, Cursor, ...)

## Lock screen (R)
- [ ] Player with big artwork, widgets (weather, battery, calendar), unlock animation

## Custom (yours)
- [x] OrderTrack Orders tab: open, due this week, to collect, this month, 7-day strip, needs attention
- [x] New order pop-ups, with the shell colour, price and Comet badge
- [x] Daily reminders for overdue orders, late payments and orders due today
- [x] Warning when Comet is on but OrderTrack is closed
- [x] Hide money amounts
- [ ] Mark an item arrived or change an order's status from the notch (needs OrderTrack to accept changes from Elevate)
- [ ] Open a specific order in OrderTrack (needs a link scheme in OrderTrack)
- [x] TennisTVBot Tennis tab: each bot's latest run, newest picks, free-game scout, accuracy
- [x] Run the Tennis TV bot from the notch
- [x] New picks and bot failed pop-ups
- [ ] Results as matches finish (needs TennisTVBot to grade picks into cumulative-stats.json)
- [ ] _More of your ideas here_
