# Elevate

A custom interface layer for macOS. First up: a dynamic notch that turns the MacBook camera housing into a live, interactive island (music with live lyrics, charging, screenshots, your OrderTrack orders, your tennis bot, and much more on the way; see [ROADMAP.md](ROADMAP.md)).

## Install or update

Paste this into Terminal. It quits Elevate if it's running, downloads the newest build, replaces the app in Applications, signs it and opens it.

The first time, the installer makes a signing certificate on your Mac ("Elevate Local Signing" in your login keychain) and signs every update with it, so macOS remembers the permissions you give Elevate instead of asking again after each update. macOS may ask once to let codesign use that key: enter your Mac password and choose Always Allow.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Zebra0723/Elevate/claude/compassionate-hopper-knznkm/scripts/install-mac.sh)
```

Elevate lives in the menu bar (the capsule icon), with no Dock icon. The menu has Open Notch, Elevate Command, Customise… (⌘,), Now Playing and Lyrics status, Orders (opens the notch on the Orders tab), Tennis (opens it on the Tennis tab), Screenshots, Copy Update Command and Quit.

## Customise

Open it from the menu bar icon or the gear in the open notch. A live preview at the top shows the notch (open, music, new song, charging, orders, new order, tennis, new picks, screenshot, headphones) as you change things.

- Look: colour (match album art or your own), visualiser (bars, wave, off), open notch size, corner roundness, album glow, header text, clock (on/off, 24-hour), battery in header, animation speed
- Music: music beside the camera, song change pop-up, lyrics (on or off, under the notch, instead of the clock when open)
- Behaviour: open on hover and hover delay, haptics, quit other notch apps, launch at login
- Alerts: charging and low battery pop-ups
- OrderTrack: status, Orders tab on or off, new order pop-ups, daily reminders, hide money amounts
- Tennis bot: status, GitHub token, Tennis tab on or off, new picks and bot failure pop-ups
- Screenshots: status, pop-ups on or off, Screenshots tab on or off
- Elevate Command: shortcut (fn Space, ⌥ Space, ⌃ Space, ⌥⌘ Space or off), status, Try It
- To-Do: open when your Mac wakes up, notch reminders when a to-do is due, Open To-Do
- Headphones: connect card on or off, disconnect card, low battery warnings, picture (Choose Photo… cuts out a photo of your own headphones, or use the drawing), colour of the drawn headphones (Black, White Smoke, Blue, Green, Sand), what's connected, Test
- Apple Intelligence: status, ask from Elevate Command on or off, work on selected text on or off

## What works now

- The notch sits exactly over the camera housing and is invisible until something happens.
- Hover: the notch swells; rest on it (or click) and it drops open.
- Music from Spotify (other apps are ignored): album art and bouncing bars either side of the camera, tinted with the album colour. Open it for big artwork, title, artist, a draggable progress bar and previous / play-pause / next. Click the artwork to bring Spotify to the front. Spotify shows even while it's paused and another app (a browser video, say) is playing.
- When a new song starts, the notch drops a little to show its title and artist, then tucks back.
- Live lyrics: while a song plays, the line being sung shows just under the notch, each new line rising in as the last floats away. Open the notch and the lyrics scroll beside the player in place of the clock. They come from [LRCLIB](https://lrclib.net), a free, open lyrics database, and found lyrics are remembered so each song is looked up once. Songs without synced lyrics just show the music as before.
- Album art glides between the small, pop-up and open notch; the open notch glows softly in the album's colour.
- Charging, unplugged, fully charged and low battery pop-ups.
- Headphones: connect your Bose (or any Bluetooth headphones) and the notch drops into a card like AirPods on iPhone. A 3D drawing of the headphones spins in and keeps turning, with their name, "Connected" and a battery ring that fills to the level (red at 20% or below). Customise → Headphones → Choose Photo… swaps the drawing for a photo of your own headphones (one you took, or one saved from the maker's site): Elevate lifts them off the background on your Mac, like Photos does, and the photo spins in and sways in 3D. A small card says when they disconnect, and another when their battery reaches 20% and 10%. The battery is the one macOS shows in the Bluetooth menu, read from the device or from System Information; it can take a few seconds after connecting. macOS asks once to let Elevate use Bluetooth.
- Only one notch app at a time: the installer quits boring.notch, Atoll, NotchNook, Alcove, DynamicNotch, NotchDrop, MewNotch, NotchFree, Dynamic Lake, MediaMate and Notchmeister, and Elevate quits them whenever they start (switch off in Customise).
- Clock and date in the open notch, battery level in its header.
- Screenshots: take one and it pops into the notch. Drag it straight into Messages, Discord, Mail or Finder, or click it to copy. The Screenshots tab keeps the last few (right-click for Copy Text, Explain with Apple Intelligence, Ask Claude About It, Open, Show in Finder, Move to Trash). Copy Text reads the words in the screenshot on your Mac, with Apple's Vision framework. Elevate watches the folder macOS saves screenshots to, so macOS asks once to let it see that folder (the Desktop by default). Tip: switch off Show Floating Thumbnail in ⇧⌘5 → Options and they pop up straight away instead of after a few seconds.
- OrderTrack and TennisTVBot (see below).
- Elevate Command, To-Do and Apple Intelligence (see below).
- Macs without a notch (or external displays) get a black pill that appears only when needed.

## Elevate Command

Press **fn Space** anywhere and a search bar drops in, like Spotlight but yours:

- Apps: type a few letters ("saf" for Safari, "vsc" for Visual Studio Code) and press Return.
- Elevate's actions: Play / Pause, Next Song, Previous Song, Open the Notch, Orders, Run Tennis Bot, Tennis Bot, Screenshots, Copy Latest Screenshot, Sleep Display, Toggle Dark Mode, Customise Elevate.
- Your orders: type an order number or a customer's name to find it.
- Sums: "12*7+3", "2^10", "15% * 80", "(3 + 4) x 2". Return copies the answer.
- To-dos: "todo buy milk", or anything with a day or time ("call mum tomorrow 5pm"), adds it without opening anything. Type part of a to-do's name to find it, or "to-do" to open the list.
- Questions: ask Apple Intelligence (see below).
- Anything else: search Google or ask Claude.

↑ ↓ move, Return runs, esc clears what you typed and then closes. Things you use most float to the top when it opens.

fn can't be used by macOS's ordinary shortcut system, so for fn Space Elevate watches for those two keys, which needs Accessibility permission (macOS asks the first time; or System Settings → Privacy & Security → Accessibility → Elevate). It only reacts to fn Space and lets every other key straight through. Thanks to the local signing above, macOS remembers the permission across updates. If you'd rather not give it, pick ⌥ Space, ⌃ Space or ⌥⌘ Space in Customise, which need no permission. If the emoji picker opens as well, set System Settings → Keyboard → Press 🌐 key to → Do Nothing.

## To-Do

A to-do list that's there the moment you open your Mac: it shows up in the middle of the screen each time your Mac wakes or unlocks (at most once every 2 minutes), and when Elevate starts just after you log in. esc or clicking elsewhere puts it away. Open it any time from fn Space ("to-do"), the menu bar icon, or a to-do reminder in the notch.

- Type it how you'd say it: "call mum tomorrow 5pm", "dentist 20 Dec 3:30pm #Health", "gym every weekday at 7am", "pay rent on the 1st every month !!", "check oven in 20 minutes". Chips under the field show what it understood (day, time, priority, list, repeat) before you press Return, and those words come out of the title. Dates are British: 20/12 is 20 December. "at 5" and "3:30" mean the afternoon; write "am" for mornings.
- Priority: !, !! or !!! (or !high, p1). Lists: #anything makes or picks a list. Repeats: every day, every 2 weeks, every tuesday evening, every weekday, monthly…
- Pages: Today (late ones first), Upcoming (by day), Anytime (no date), Done, and your lists. ⌘1 to ⌘4 switch pages, ⌘N jumps to the add field.
- Tick a to-do off with a click (Undo appears for a few seconds). Ticking off a repeating one makes the next one. Hover for Today, Tomorrow and Delete; right-click for more; click a to-do to edit its notes, day, time, priority, list, repeat and steps.
- When a to-do with a time comes due, the notch pops up with it (click to open the list).
- Saved in ~/Library/Application Support/Elevate/Todos.json, written a moment after each change. A file that can't be read is kept aside rather than overwritten.
- Switch the wake-up and reminders off in Customise → To-Do.

## Apple Intelligence

Apple's own on-device model, built into Elevate Command. It's free, private and works offline: it runs on your Mac and nothing is sent anywhere. It needs macOS 26 or later on an Apple silicon Mac, with Apple Intelligence switched on in System Settings → Apple Intelligence & Siri.

- Ask anything: type a question into fn Space ("what's due this week?", "write a birthday message for my mum") and press Return. The answer writes itself out in the panel. Type a follow-up and press Return to carry on; press Return on its own to copy the answer, esc to go back.
- It knows your stuff when it's relevant: ask about orders, money, a customer, the song that's playing or your tennis picks and Elevate hands it the facts from OrderTrack, Spotify and TennisTVBot (respecting Hide money amounts). Other questions get none of that.
- Selected text, in any app: select some text, press fn Space, and pick Rewrite, Fix Spelling & Grammar, Make Shorter, Make Friendlier, Make More Professional, Translate to English, Summarise or Write a Reply, or type your own instruction ("make it funnier"). Return puts the new text in place of the selection (⌘Return copies it instead). This uses the Accessibility permission fn Space already has; apps that don't share their selection just get the normal search.
- Ready-made: What's This Song About? (using the lyrics), Explain My Tennis Picks, Summarise My Orders and Explain Latest Screenshot (reads the screenshot, then explains it, handy for error messages). Right-click a screenshot in the notch for Explain with Apple Intelligence too.

It's much smaller than Claude, so it's best at short writing jobs and quick questions. For anything hard, use Ask Claude (in fn Space, or Ask Claude About It on a screenshot, which copies it and opens claude.ai so you can paste it with ⌘V).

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

## TennisTVBot in the notch

TennisTVBot runs on GitHub Actions, so Elevate reads it through GitHub's API every 5 minutes (and when you open the Tennis tab).

- **Tennis tab** (the tennis ball in the switch top left; it gets a red dot when the main bot's last run failed):
  - Each bot's latest run: Tennis TV, Superbru, UK VPN, Scout and Roster, with a green, red or pulsing orange dot and how long ago. Click one to open that run on GitHub.
  - The newest picks the bot submitted: the competition, the first three picks with how sure it was, and "+N more".
  - **Run now** starts the Tennis TV bot on GitHub straight away.
  - How many free games the scout found open, and overall accuracy once results are graded.
- **New picks pop-up** when the bot submits picks for a competition, with its most confident pick. Click it to open the Tennis tab.
- **Bot failed pop-up** when a bot that was working fails. Bots that keep failing don't pop up again.

### Connecting it

TennisTVBot is private, so Elevate needs a GitHub token to read it:

1. Customise → Tennis bot → **Create a Token on GitHub…** (opens GitHub's fine-grained token page, partly filled in).
2. Repository access: **Only select repositories** → TennisTVBot.
3. Permissions: **Contents: Read-only** and **Actions: Read and write** (write is only for Run now; Read-only is fine without it). Pick a long expiry.
4. Generate, copy, paste it into Customise and press Save.

The token is kept in your login Keychain. If you're signed in to the GitHub CLI (`gh auth login`), Elevate uses that instead and no token is needed. To check what Elevate sees:

```bash
/Applications/Elevate.app/Contents/MacOS/Elevate --tennis-report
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
| `Services/LyricsService.swift` | Finds synced lyrics on LRCLIB and follows playback line by line |
| `Services/LyricsData.swift` | Reads LRC lyrics and LRCLIB's replies |
| `Services/BatteryService.swift` | Battery level and charging events |
| `Services/HeadphonesService.swift` | Bluetooth headphones connecting and disconnecting, and their battery |
| `Services/HeadphonesPhoto.swift` | Your own headphones photo: picking it, cutting out the background (Vision), saving it |
| `Views/HeadphonesViews.swift` | The headphones card, its battery ring, and the 3D headphones drawing |
| `Support/HeadphonesReport.swift` | `Elevate --headphones-report`: CI's check of the battery reading and warnings |
| `Services/NotchAppGuard.swift` | Quits other notch apps |
| `Services/ScreenshotService.swift` | Watches the screenshot folder, thumbnails, copy and drag |
| `Command/CommandModel.swift` | Elevate Command's results: apps, actions, orders, sums, web |
| `Command/CommandSearch.swift` | Fuzzy matching, the calculator and the list of apps |
| `Command/CommandPanel.swift` | The floating search panel and its keys |
| `Command/CommandHotKey.swift` | fn Space (and the other shortcuts), anywhere in macOS |
| `Command/CommandModel+Todo.swift` | To-dos in Elevate Command: open the list, find one, add one |
| `Todo/TodoParser.swift` | Reads days, times, !priority, #lists and repeats out of what's typed |
| `Todo/TodoStore.swift` | The to-dos: adding, ticking off, repeats, due reminders, saving |
| `Todo/TodoView.swift` | The To-Do panel: greeting, add field, pages, rows, the editor |
| `Todo/TodoPanel.swift` | The floating panel, its keys, and opening it when the Mac wakes |
| `Support/TodoReport.swift` | `Elevate --todo-report`: CI's check of the parser, repeats and saving |
| `Command/CommandModel+AI.swift` | Apple Intelligence in Elevate Command: asking, follow-ups, selected text, replacing it |
| `AI/AppleIntelligence.swift` | The on-device model (Foundation Models): status, chats, errors |
| `AI/AIPrompts.swift` | What's sent to it: instructions, text actions, and the facts for orders, music and tennis |
| `AI/ScreenText.swift` | Reads text from screenshots (Vision) and the selection in other apps (Accessibility) |
| `AI/AIReport.swift` | `Elevate --ai-report` and the prompts report CI checks |
| `Services/OrderTrackData.swift` | Reads OrderTrack's data and works out what its Home page shows |
| `Services/OrderTrackService.swift` | Watches OrderTrack's data, new order and reminder pop-ups |
| `Services/TennisBotData.swift` | Reads TennisTVBot's runs, picks, scout and accuracy from GitHub's replies |
| `Services/TennisBotService.swift` | Checks GitHub every 5 minutes, Run now, picks and failure pop-ups |
| `Services/GitHubToken.swift` | The GitHub token, kept in the Keychain (or the GitHub CLI's login) |
| `App/SettingsWindow.swift` | The Customise window and its live preview |
| `Support/AppSettings.swift` | Every setting, saved in UserDefaults |
| `Support/SnapshotRenderer.swift` | `Elevate --snapshot <dir>` renders every state (and Customise) to PNG |
| `Support/SampleOrders.swift` | Made-up OrderTrack data for snapshots, the preview and CI's check of the maths |
| `Support/SampleTennis.swift` | Made-up TennisTVBot replies for snapshots and the preview |
