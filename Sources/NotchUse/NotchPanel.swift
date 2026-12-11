import AppKit
import SwiftUI

/// A borderless, transparent panel that floats above the menu bar on every Space,
/// including next to full-screen apps, without stealing focus from the active app.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Lets the first click on a button work even though the panel is not active.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Watches the pointer and opens/closes the notch.
/// Polling `NSEvent.mouseLocation` needs no Accessibility permission and keeps
/// working while the user drags a file from Finder.
final class HoverController {
    let state: NotchState
    weak var panel: NotchPanel?
    var onExpand: (() -> Void)?

    private var timer: Timer?
    private var outsideSince: Date?
    private var holdOpenUntil: Date?

    init(state: NotchState) {
        self.state = state
    }

    func start() {
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // .common keeps the timer firing during drags and menu tracking.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private var isMouseDown: Bool { NSEvent.pressedMouseButtons & 1 == 1 }

    private func tick() {
        let p = NSEvent.mouseLocation

        if !state.isExpanded {
            // Hover zone: the notch itself (extended up past the screen edge).
            var zone = state.notchRect.insetBy(dx: -6, dy: -4)
            if isMouseDown {
                // Dragging something: be generous so files are easy to drop.
                zone = state.notchRect.insetBy(dx: -80, dy: -40)
            }
            if zone.contains(p) {
                expand(dragging: isMouseDown)
            }
            return
        }

        let keepOpenZone = state.expandedRect.insetBy(dx: -14, dy: -14)
        let held = (holdOpenUntil ?? .distantPast) > Date()
        if keepOpenZone.contains(p) || isMouseDown || held {
            outsideSince = nil
            return
        }
        if let since = outsideSince {
            if Date().timeIntervalSince(since) > 0.3 { collapse() }
        } else {
            outsideSince = Date()
        }
    }

    func expand(dragging: Bool = false, holdFor seconds: TimeInterval = 0) {
        if seconds > 0 { holdOpenUntil = Date().addingTimeInterval(seconds) }
        if dragging { state.tab = .shelf }
        guard !state.isExpanded else { return }
        NSLog("NotchUse: expand (dragging=\(dragging))")
        outsideSince = nil
        panel?.ignoresMouseEvents = false
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            state.isExpanded = true
        }
        onExpand?()
    }

    func collapse() {
        NSLog("NotchUse: collapse")
        outsideSince = nil
        holdOpenUntil = nil
        panel?.ignoresMouseEvents = true
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
            state.isExpanded = false
        }
    }
}
