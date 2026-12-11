# Contributing to Visor

Thanks for helping. Visor is a small project and every contribution counts, including bug reports, ideas, docs and code. Beginners are welcome: the starter tasks below are good first contributions.

## Ways to help

- **Report a bug**: open an issue with the *Bug report* template. Include your macOS version and Mac model, because notch sizes and system APIs differ between models.
- **Suggest a feature**: open an issue with the *Feature request* template, saying the problem first and the idea second.
- **Write code or docs**: pick an issue (look for `good first issue`), comment that you're working on it, then open a pull request.

## Set up

You need macOS 14 or later and the Xcode Command Line Tools. The full Xcode app is optional.

```bash
xcode-select --install
git clone https://github.com/Akshat-Verma07/visor.git
cd visor
swift build                 # check it compiles
./scripts/install.sh        # build, install to ~/Applications and start it
```

`install.sh` replaces any running copy, so run it after every change to try it for real.

To stop Visor and remove it:

```bash
./scripts/uninstall.sh
```

## Testing your change

Visor sits above the menu bar, where screenshots and UI tests are awkward. `scripts/debug.sh` sends commands to the running app so you can check things without the mouse:

```bash
./scripts/debug.sh home              # open a tab for 10 s (home | shelf | focus)
./scripts/debug.sh snapshot          # save the panel to ~/Library/Application Support/Visor/snapshot.png
./scripts/debug.sh calendar-sample   # fill the calendar card with fake events
./scripts/debug.sh pomodoro-test     # run a 3-second focus timer
./scripts/debug.sh "shelf-add:/path/to/file"
```

The log is at `~/Library/Logs/Visor.log`:

```bash
tail -f ~/Library/Logs/Visor.log
```

Before opening a pull request, please check:

- [ ] `swift build` has no errors or new warnings
- [ ] You ran it with `./scripts/install.sh` and tried the feature by hand
- [ ] Hovering, opening and closing the notch still work
- [ ] If you changed the UI, you attached a `snapshot` image to the PR

## Code layout

| File | What it does |
|---|---|
| `Sources/Visor/main.swift` | Entry point (no Dock icon) |
| `AppDelegate.swift` | Creates the panel and feature models; debug hook |
| `NotchState.swift` | Open/closed state, current tab, notch geometry |
| `NotchPanel.swift` | Floating panel above the menu bar, pointer tracking |
| `NotchRootView.swift` | Notch shape, header, tabs, Home layout |
| `Features/*.swift` | One file per feature: model and its SwiftUI view together |

To add a feature, create `Features/YourFeature.swift` with an `ObservableObject` model and a SwiftUI view. Create the model in `AppDelegate`, pass it in with `.environmentObject`, and place the view in `NotchRootView`.

## Style

- Follow the style of the surrounding code (Swift API Design Guidelines, 4-space indent).
- Keep UI updates on the main thread; do slow work (files, scripts) on a background queue.
- Poll only while the notch is open, so the app stays light on battery.
- **Privacy:** Visor makes no network requests and keeps all data on the user's Mac. Changes that send data anywhere need a discussion in an issue first.
- Keep pull requests small and focused on one change.

## Pull requests

1. Fork the repo and create a branch: `git checkout -b fix-shelf-rename`
2. Make your change, with clear commit messages ("Add disk space row to system card")
3. Push and open a pull request describing **what** changed and **why**, with a snapshot for UI changes

## Starter tasks

Good first contributions, roughly easiest first:

- Add a disk free-space row to the system card
- Add a 10-minute "medium break" option to the focus timer
- Show a "Paused" label in the music card when playback is paused
- Replace the repeated `"Visor"` strings with one shared constant
- Add a **Launch at login** toggle inside the app (`SMAppService`), so downloaded copies don't need `install.sh`
- Build a universal binary (Apple Silicon + Intel) in `scripts/release.sh`
- Add a clipboard-history tab

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
