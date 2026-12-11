# Visor

A visor for the top of your Mac's screen. It turns the MacBook notch into a small hub: move the pointer onto the notch and it opens.

- **Home**: now playing (Apple Music / Spotify) with play/pause/next/previous, a system monitor (CPU load, RAM used, CPU temperature, battery), and a compact agenda of your next events
  - Click the player icon to bring Spotify / Music to the front
  - Click the system card to open Activity Monitor
  - Click the calendar card to open the Calendar app
- **Shelf**: drag files onto the notch to keep them for later, then drag them out, double-click to open, or right-click to remove. Screenshots can be dragged straight from the floating thumbnail without saving them first.
- **Focus**: Pomodoro timer (25/5, with a 15 min long break every 4th session). The time shows beside the closed notch while it runs, and the notch pops open when a phase ends.

It has no Dock icon and no menu bar item. It starts automatically every time you log in.

On Macs or displays without a notch, it draws a small black "notch" at the top centre of the menu bar.

## Requirements

- macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`). The full Xcode app is not needed.

## Install / update

```bash
./scripts/install.sh
```

This builds the app, copies it to `~/Applications/Visor.app`, and registers a LaunchAgent (`~/Library/LaunchAgents/io.github.akshat-verma07.visor.plist`). The agent starts the app at login and restarts it if it crashes.

On first run macOS asks for:

| Permission | Used for |
|---|---|
| Calendars | Upcoming events |
| Automation → Music / Spotify | Reading the current track and controlling playback |

The system monitor needs no permission. Visor makes no network requests.

CPU temperature comes from the Apple Silicon thermal sensors through IOKit functions that aren't in Apple's public SDK. If a future macOS blocks them, the card falls back to macOS's thermal state (Normal / Warm / Hot / Critical).

Each rebuild gets a new ad-hoc code signature, so macOS may ask again after you reinstall.

## Uninstall

```bash
./scripts/uninstall.sh          # keeps shelf files
./scripts/uninstall.sh --purge  # also deletes shelf files and settings
```

## Settings

Change the focus length with the − / + buttons on the Focus tab. It is remembered between runs.

## Where things live

| What | Where |
|---|---|
| Shelf files | `~/Library/Application Support/Visor/Shelf/` |
| Log | `~/Library/Logs/Visor.log` |
| App | `~/Applications/Visor.app` |

## Development

```bash
swift build                  # debug build
./scripts/build-app.sh       # makes build/Visor.app
./scripts/install.sh         # build + install + restart
```

Debug commands, sent to the running app:

```bash
./scripts/debug.sh home            # open a tab for 10s (home | shelf | focus)
./scripts/debug.sh collapse
./scripts/debug.sh pomodoro-test   # 3-second focus timer
./scripts/debug.sh snapshot        # render panel to ~/Library/Application Support/Visor/snapshot.png
./scripts/debug.sh "shelf-add:/path/to/file"
./scripts/debug.sh calendar-sample # fill the calendar card with fake events (until restart)
./scripts/debug.sh open-player     # same as clicking the player icon
```

### Code map

| File | What it does |
|---|---|
| `Sources/Visor/main.swift` | Entry point (accessory app, no Dock icon) |
| `AppDelegate.swift` | Creates the panel and models; screen changes; debug hook |
| `NotchState.swift` | Open/closed state, tab, notch geometry from `NSScreen` |
| `NotchPanel.swift` | Floating borderless panel + `HoverController` (pointer polling) |
| `NotchRootView.swift` | The black notch shape, header, tabs, Home layout |
| `Features/Shelf.swift` | File shelf (copy in, drag out) |
| `Features/Music.swift` | Music / Spotify via AppleScript |
| `Features/SystemMonitor.swift` | CPU / RAM via Mach host statistics, temperature via IOKit HID sensors, battery via IOKit power sources |
| `Features/CalendarEvents.swift` | EventKit events |
| `Features/Pomodoro.swift` | Focus timer |

## Known limits

- Music works with Apple Music and Spotify only. Other players (browsers, VLC) aren't shown, because the system-wide "now playing" API is private and locked down on recent macOS.
- If you drag a shelf item out to Finder on the same disk, Finder moves it, so it leaves the shelf. Hold ⌥ while dropping to copy it instead.
- Debug commands can't add files from `~/Desktop`, `~/Documents` or `~/Downloads` (macOS privacy). A real drag-and-drop works fine.
