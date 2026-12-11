# Visor

**Turn your MacBook's notch into a small hub.** Move the pointer onto the notch and Visor opens: a file shelf, music controls, a system monitor, your next events and a focus timer. Move away and it tucks back into the notch.

![Visor's Home tab: music controls, CPU and RAM meters, CPU temperature, battery, and upcoming calendar events](docs/images/home.png)

Free and open source (MIT). No account, no network requests, and everything stays on your Mac.

## Features

| | |
|---|---|
| **Shelf** | Drag files onto the notch to keep them for later, then drag them out wherever you need them. Screenshots can go straight from the floating thumbnail, before you save them. |
| **Music** | Now playing from Apple Music or Spotify, with play/pause, next and previous. Click the app icon to bring the player to the front. |
| **System monitor** | CPU load, RAM used, CPU temperature and battery at a glance. Click to open Activity Monitor. |
| **Calendar** | Your next events from every calendar in the Calendar app (iCloud, Google, Exchange). Click to open Calendar. |
| **Focus timer** | Pomodoro sessions (25/5, long break every 4th). The countdown shows beside the closed notch, and the notch pops open when it's time for a break. |

![The Shelf tab holding four files](docs/images/shelf.png)

![The Focus tab with a 25-minute timer](docs/images/focus.png)

Visor has no Dock icon or menu bar item. On Macs and displays without a notch, it draws a small black notch at the top of the screen.

## Requirements

- macOS 14 Sonoma or later
- A Mac with Apple Silicon (M1 or later) for the downloadable release. Intel Macs can try building from source (untested).

## Install

### Download (easiest)

1. Download `Visor-<version>-arm64.zip` from the [latest release](https://github.com/Akshat-Verma07/visor/releases/latest) and unzip it.
2. Move **Visor.app** to your **Applications** folder.
3. Open it. Visor isn't signed with a paid Apple Developer ID yet, so the first time macOS will say it can't verify the app. Either:
    - right-click **Visor.app** → **Open** → **Open**, or
    - run `xattr -cr /Applications/Visor.app` in Terminal, then open it normally.
4. To start Visor automatically, add it in **System Settings → General → Login Items**.

### Build from source

Needs the Xcode Command Line Tools (`xcode-select --install`); the full Xcode app isn't required.

```bash
git clone https://github.com/Akshat-Verma07/visor.git
cd visor
./scripts/install.sh
```

This builds Visor, installs it to `~/Applications`, and sets it to start at every login (restarting it if it ever crashes).

### Permissions

macOS asks the first time a feature needs access:

| Permission | Used for |
|---|---|
| Calendars | Showing your upcoming events |
| Automation → Music / Spotify | Reading the current track and controlling playback |

The system monitor and shelf need no permissions.

## Uninstall

Downloaded copy: quit Visor with the ⏻ button in the notch, remove it from Login Items, and delete it from Applications.

Built from source:

```bash
./scripts/uninstall.sh          # keeps your shelf files
./scripts/uninstall.sh --purge  # also deletes shelf files and settings
```

## Privacy

- Visor makes **no network requests**: no analytics, no telemetry, no updates check.
- Shelf files are copied to `~/Library/Application Support/Visor/Shelf` and stay there until you remove them.
- Calendar events and the current track are read live and never stored.

## Known limits

- Music supports Apple Music and Spotify only. Other players (browsers, VLC) don't appear, because macOS's system-wide "now playing" API is private and locked down.
- CPU temperature uses undocumented Apple Silicon sensor APIs. If a future macOS blocks them, Visor shows the system's thermal state (Normal / Warm / Hot) instead.
- Dragging a shelf item to Finder on the same disk moves it off the shelf. Hold ⌥ while dropping to copy it instead.

## Contributing

Bug reports, ideas and pull requests are welcome, including from beginners. See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, testing and a list of starter tasks.

### Making a release

```bash
./scripts/release.sh
```

This builds `dist/Visor-<version>-<arch>.zip` and its checksum, and prints the steps to publish it on GitHub. Bump `CFBundleShortVersionString` in `Resources/Info.plist` first.

## License

[MIT](LICENSE) © 2026 Akshat Verma
