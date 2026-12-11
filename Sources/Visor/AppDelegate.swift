import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let state = NotchState()
    let shelf = ShelfModel()
    let music = MusicModel()
    let system = SystemMonitor()
    let calendar = CalendarModel()
    let pomodoro = PomodoroModel()

    private var panel: NotchPanel?
    private var hover: HoverController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only one copy may run (the login agent and a manual launch could collide).
        if let id = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if !others.isEmpty {
                NSApp.terminate(nil)
                return
            }
        }

        buildPanel()

        hover = HoverController(state: state)
        hover?.panel = panel
        hover?.onExpand = { [weak self] in
            self?.shelf.reload()
            self?.music.refresh()
            self?.calendar.reload()
            self?.system.sample()
        }
        hover?.start()

        pomodoro.onPhaseEnd = { [weak self] _ in
            // Pop the notch open for a few seconds so the user sees the phase change.
            self?.state.tab = .focus
            self?.hover?.expand(holdFor: 4)
        }

        system.start(isExpanded: { [weak self] in self?.state.isExpanded ?? false })
        calendar.start()
        music.start(isExpanded: { [weak self] in self?.state.isExpanded ?? false })

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // Debug hook for testing without the mouse, e.g. `./scripts/debug.sh shelf`
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(debugCommand(_:)),
            name: Notification.Name("io.github.akshat-verma07.visor.debug"), object: nil)
    }

    /// Commands: home | shelf | focus (open that tab for 10s), collapse, pomodoro-test (3s timer).
    @objc private func debugCommand(_ note: Notification) {
        guard let cmd = note.object as? String else { return }
        DispatchQueue.main.async { [self] in
            switch cmd {
            case "collapse":
                hover?.collapse()
            case "snapshot":
                snapshot()
            case "calendar-sample":
                calendar.debugSample()
            case "open-player":
                music.openPlayer()
            case let c where c.hasPrefix("shelf-add:"):
                // Puts a file URL on a private pasteboard and runs the real drop handler.
                let url = URL(fileURLWithPath: String(c.dropFirst("shelf-add:".count)))
                let pb = NSPasteboard.withUniqueName()
                pb.clearContents()
                pb.writeObjects([url as NSURL])
                _ = shelf.accept(pasteboard: pb)
                pb.releaseGlobally()
            case let c where c.hasPrefix("shelf-add-image:"):
                // Like dropping a screenshot that has no file: only PNG data on the pasteboard.
                let path = String(c.dropFirst("shelf-add-image:".count))
                if let image = NSImage(contentsOfFile: path),
                   let tiff = image.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    let pb = NSPasteboard.withUniqueName()
                    pb.clearContents()
                    pb.setData(png, forType: .png)
                    _ = shelf.accept(pasteboard: pb)
                    pb.releaseGlobally()
                }
            case "pomodoro-test":
                pomodoro.debugSetRemaining(3)
                pomodoro.start()
            default:
                if let tab = NotchTab(rawValue: cmd) {
                    state.tab = tab
                    hover?.expand(holdFor: 10)
                }
            }
        }
    }

    private func buildPanel() {
        guard let screen = NotchGeometry.targetScreen() else { return }
        state.update(for: screen)

        let panel = NotchPanel(contentRect: state.panelRect)
        let root = NotchRootView()
            .environmentObject(state)
            .environmentObject(shelf)
            .environmentObject(music)
            .environmentObject(system)
            .environmentObject(calendar)
            .environmentObject(pomodoro)

        // AppKit container receives drops (files, file promises, image data);
        // the SwiftUI content sits inside it.
        let container = DropContainerView(frame: NSRect(origin: .zero, size: state.panelRect.size))
        container.onTargetChange = { [weak self] targeted in self?.state.dropTargeted = targeted }
        container.onDrop = { [weak self] pasteboard in
            guard let self else { return false }
            self.state.tab = .shelf
            return self.shelf.accept(pasteboard: pasteboard)
        }

        let host = FirstMouseHostingView(rootView: root)
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        panel.contentView = container
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
        self.panel = panel
    }

    /// Renders the panel to ~/Library/Application Support/Visor/snapshot.png (debug only).
    private func snapshot() {
        guard let view = panel?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let url = shelf.directory.deletingLastPathComponent().appendingPathComponent("snapshot.png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    @objc private func screensChanged() {
        guard let screen = NotchGeometry.targetScreen() else { return }
        state.update(for: screen)
        panel?.setFrame(state.panelRect, display: true)
    }
}
