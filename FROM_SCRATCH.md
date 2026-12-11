# Building Visor from scratch without AI: what you'd need to know

This is everything someone would have to learn, look up or figure out by trial and error to build this app alone, using only docs, books, forums and experimentation. It's roughly in the order you'd hit each topic.

---

## 1. Swift, the language

- Variables, constants, type inference, optionals (`?`, `!`, `if let`, `guard let`, `??`)
- Structs vs classes (value vs reference types) and when each matters
- Enums with associated values and `switch` pattern matching (`case 61...67`, `case let x where …`)
- Closures, trailing closures, capture lists (`[weak self]`) and why retain cycles leak memory
- Protocols and extensions (`NSApplicationDelegate`, `Decodable`, `ObservableObject`)
- Generics (`FirstMouseHostingView<Content: View>`)
- Error handling: `do / try / catch`, `try?`
- `Codable` / `JSONDecoder` for turning API JSON into structs
- String formatting (`String(format: "%d:%02d", …)`) and date formatting
- Property wrappers (`@Published`, `@State`, `@EnvironmentObject`): what they generate

## 2. SwiftUI (the UI)

- Views as values, `body`, view composition
- Layout: `HStack` / `VStack` / `ZStack`, `Spacer`, `.frame`, alignment, padding, `GeometryReader`
- State management: `@State`, `ObservableObject` + `@Published`, `@EnvironmentObject`, and when the view refreshes
- Shapes: `UnevenRoundedRectangle`, `Circle().trim()` for progress rings, strokes, dashed borders
- Animation: `withAnimation`, spring parameters, `.transition`, animating size changes
- `TimelineView` for a live clock
- SF Symbols: finding names (the SF Symbols app), multicolor rendering
- Drag and drop: `.onDrop(of:isTargeted:)`, `.onDrag`, `NSItemProvider`, `UTType.fileURL`
- `.contextMenu`, `.help` tooltips, `.buttonStyle(.plain)`
- Its limits: SwiftUI alone **cannot** make a borderless floating window over the menu bar. You have to drop down to AppKit.

## 3. AppKit (the hard part, and poorly documented for this use)

- App lifecycle without SwiftUI's `App`: `NSApplication.shared`, `delegate`, `run()`
- **Activation policy**: `.accessory` and `LSUIElement` for no Dock icon or menu bar
- **NSWindow vs NSPanel**, style masks (`.borderless`, `.nonactivatingPanel`)
- **Window levels**: why `.floating` isn't enough and you need above `.mainMenu` to sit over the menu bar
- **collectionBehavior**: `.canJoinAllSpaces`, `.stationary`, `.fullScreenAuxiliary`, so the notch shows on every desktop and next to full-screen apps
- Transparent windows: `backgroundColor = .clear`, `isOpaque = false`, `hasShadow`
- `ignoresMouseEvents`: letting clicks pass through when closed so the menu bar still works
- **acceptsFirstMouse**: without it, the first click on a button in an inactive panel is swallowed. This takes hours to discover.
- Hosting SwiftUI inside AppKit: `NSHostingView`
- `canBecomeKey` / `canBecomeMain` and how focus stealing annoys users
- `NSWorkspace`: opening files, Finder reveal, file icons, finding apps by bundle ID
- `NSRunningApplication`: checking if Music or Spotify is running, single-instance check

## 4. Screen geometry and the notch

- `NSScreen.screens`, `NSScreen.main`, and which one is the built-in display
- **Notch detection**: `safeAreaInsets.top > 0` (macOS 12+)
- **Notch width**: `frame.width − auxiliaryTopLeftArea.width − auxiliaryTopRightArea.width`. This is barely documented; most people learn it from forum posts or other open-source apps.
- AppKit coordinates start **bottom-left** (y goes up), unlike SwiftUI and most of the web
- Points vs pixels (Retina 2×), and different notch sizes on 14" vs 16" models
- Multiple monitors, monitors without a notch, and reacting to `didChangeScreenParametersNotification` when a display is plugged in or resolution changes

## 5. Detecting the pointer

- Options: tracking areas (only inside your own window), `NSEvent.addGlobalMonitorForEvents` (may need Accessibility permission, misses some events), or **polling `NSEvent.mouseLocation`**, which needs no permission and is cheap at 30 Hz
- **Run loop modes**: a timer on `.default` stops firing while the user drags a file. It must be on `.common`. A classic gotcha.
- `NSEvent.pressedMouseButtons` to tell a hover from a drag
- Hysteresis / UX: a delay before closing, a bigger trigger zone while dragging, not closing while the mouse button is held

## 6. macOS privacy (TCC): the biggest time sink

- Every protected resource needs an **Info.plist usage string**, or the request silently fails or crashes:
  - `NSCalendarsFullAccessUsageDescription` (macOS 14 changed the calendar API: `requestFullAccessToEvents`)
  - `NSAppleEventsUsageDescription` for controlling other apps
- Protected folders (Desktop, Documents, Downloads): reading them programmatically triggers a prompt or fails, but a **user drag-and-drop is allowed**
- Permissions are tied to the **code signature**. Ad-hoc signing changes it each build, so prompts come back. Developer ID signing fixes that.
- Resetting permissions while testing: `tccutil reset Calendar io.github.akshat-verma07.visor`
- System Settings → Privacy & Security, and how users would grant a permission they first denied

## 7. The integrations

**Calendar (EventKit)**
- `EKEventStore`, predicates by date range, `EKEvent` fields, all-day events, calendar colours
- `EKEventStoreChanged` notifications

**System monitor (CPU, RAM, temperature, battery)**
- CPU load: `host_statistics(HOST_CPU_LOAD_INFO)` gives tick counters, and usage is the *difference* between two samples. One sample alone means nothing.
- Memory: `host_statistics64(HOST_VM_INFO64)` page counts × page size (16 KB on Apple Silicon). Deciding what counts as "used" (app + wired + compressed, not file cache) to match Activity Monitor.
- Calling C APIs from Swift: `withUnsafeMutablePointer`, `withMemoryRebound`, `mach_msg_type_number_t`
- Temperature: there's **no public API**. Apple Silicon sensors are read through undocumented IOKit HID functions loaded with `dlopen`/`dlsym`; sensor names (`PMU tdie…`) differ by chip. You learn this from other open-source system monitors, not Apple's docs.
- Fallbacks when a private API disappears: `ProcessInfo.thermalState`
- Battery: `IOPSCopyPowerSourcesInfo` and friends from `IOKit.ps`
- Sampling cost: only poll fast while visible

**Drag and drop, properly**
- SwiftUI's `.onDrop` only sees real file URLs. The floating screenshot thumbnail, Photos and many browsers offer **file promises** (`NSFilePromiseReceiver`): the file doesn't exist until you accept the drop and tell the source where to write it.
- Some sources only provide raw image data (`.png` / `.tiff` on the pasteboard)
- Handling all three means using AppKit's `NSDraggingDestination` (`registerForDraggedTypes`, `performDragOperation`)

**Music**
- The "obvious" route, the private **MediaRemote** framework, is blocked for third-party apps on recent macOS. You'd only find this out by trying it, or from GitHub issues.
- Fallback: **AppleScript** for Music and Spotify: `player state`, `current track`, `playpause`, `next track`
- Running AppleScript: `NSAppleScript` vs `osascript` via `Process`, and threading
- Not launching the player by accident (check it's running first)

**Files (Shelf)**
- `FileManager`: Application Support directory, create, copy, remove, list folders
- Copy vs reference vs bookmark (`URL.bookmarkData`) trade-offs
- Finder **moves** on same-volume drags (⌥ copies), so dragged-out items leave the shelf
- Handling name collisions (one UUID folder per item)

**Pomodoro**
- Timers that don't drift: store an **end date** and compute the remaining time; don't just subtract 1 every second
- Sleep/wake behaviour, playing a system sound (`NSSound(named:)`)

## 8. Threading

- UI must be updated on the **main thread**. `DispatchQueue.main.async` after background work.
- Background queues for AppleScript and file copies so the UI doesn't freeze
- Swift 6 strict concurrency (`Sendable`, `@MainActor`) warnings and errors. Many people pin Swift 5 language mode to avoid them.

## 9. Building and packaging without Xcode's wizards

- Swift Package Manager: `Package.swift`, executable targets, `swift build -c release`
- **.app bundle structure** by hand: `Contents/MacOS/<binary>`, `Contents/Info.plist`, `Contents/Resources`
- Required Info.plist keys (`CFBundleIdentifier`, `CFBundleExecutable`, `CFBundlePackageType`, `LSMinimumSystemVersion`, `LSUIElement`)
- **Code signing**: `codesign --sign -` (ad-hoc) vs an Apple Developer ID ($99/yr)
- **Notarization** and **Gatekeeper**: needed for distributing to other people. Unsigned downloads are blocked or quarantined (`xattr -d com.apple.quarantine`).
- Distribution: zip, DMG, Homebrew cask, GitHub Releases, Sparkle for auto-updates

## 10. Starting at login

- Options: **LaunchAgent** plist in `~/Library/LaunchAgents`, `SMAppService.mainApp.register()` (macOS 13+, wants a properly signed app), or old Login Items
- LaunchAgent keys: `RunAtLoad`, `KeepAlive` (+ `SuccessfulExit` so Quit really quits), `LimitLoadToSessionType`, `StandardErrorPath`
- `launchctl bootstrap / bootout / print gui/$(id -u)/…` (the old `load`/`unload` commands are deprecated)
- Preventing two copies running at once

## 11. Debugging and testing

- Reading logs: `NSLog`, `Console.app`, `log show / log stream`, redirecting stderr to a file
- `lldb`, attaching to a running process
- Instruments: checking that the 30 Hz polling and timers don't eat CPU or battery
- Testing UI you can't easily screenshot (it sits above the menu bar). For example, render the view to a PNG yourself (`cacheDisplay`), or add a debug command channel (`DistributedNotificationCenter`).
- Testing on a Mac without a notch, with an external display, in full-screen apps, across Spaces, and after sleep/wake

## 12. Design and UX

- The notch shape: matching the hardware's black and its corner radii so the transition looks seamless
- Dark-only styling, legible small type, spacing on a ~640×220 pt canvas
- Interaction details: open delay, close delay, don't steal focus, don't block the menu bar, a quit option for an app with no menu
- Accessibility: tooltips, VoiceOver labels, contrast

## 13. Where you'd learn it

- Apple Developer Documentation (AppKit, SwiftUI, EventKit, IOKit, Service Management)
- WWDC session videos (SwiftUI, privacy and macOS windowing sessions)
- *The Swift Programming Language* book (free, swift.org)
- Hacking with Swift / Swift by Sundell / objc.io for practical SwiftUI and AppKit
- Stack Overflow and Apple Developer Forums for the undocumented bits (window levels, notch geometry, acceptsFirstMouse)
- Reading existing open-source macOS menu-bar and notch utilities on GitHub to see how they solved the same problems
- `man launchctl`, `man launchd.plist`, `man codesign`

## Rough effort for a solo developer

| Background | Estimate |
|---|---|
| Already knows Swift + AppKit | 1–2 weeks |
| Knows iOS/SwiftUI but not AppKit | 3–5 weeks (windowing, TCC and packaging are the new parts) |
| New to Swift | 2–3 months, including learning the language and Apple's frameworks |

The parts that take the longest aren't the features. They're **window behaviour over the menu bar**, **privacy permissions**, **pointer and drag detection**, and **packaging, signing and login launch**. They're scattered across docs, and you mostly learn them by hitting the problem.
