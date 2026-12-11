import AppKit
import SwiftUI

enum NotchTab: String, CaseIterable {
    case home, shelf, focus

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .shelf: return "tray.full.fill"
        case .focus: return "timer"
        }
    }
}

/// Shared UI state: is the notch open, which tab is showing, and the geometry of the notch.
final class NotchState: ObservableObject {
    @Published var isExpanded = false
    @Published var tab: NotchTab = .home
    @Published var dropTargeted = false

    /// Size of the physical notch (or a fake one on screens without a notch).
    @Published private(set) var notchSize = CGSize(width: 190, height: 32)
    /// Size of the opened notch.
    @Published private(set) var expandedSize = CGSize(width: 640, height: 220)

    private(set) var screenFrame: CGRect = .zero

    func update(for screen: NSScreen) {
        screenFrame = screen.frame
        notchSize = NotchGeometry.notchSize(for: screen)
        expandedSize = CGSize(width: max(620, notchSize.width + 360), height: notchSize.height + 168)
    }

    /// Rect of the notch in global screen coordinates (origin bottom-left).
    var notchRect: CGRect {
        CGRect(x: screenFrame.midX - notchSize.width / 2,
               y: screenFrame.maxY - notchSize.height,
               width: notchSize.width, height: notchSize.height)
    }

    var expandedRect: CGRect {
        CGRect(x: screenFrame.midX - expandedSize.width / 2,
               y: screenFrame.maxY - expandedSize.height,
               width: expandedSize.width, height: expandedSize.height)
    }

    /// The panel is always the expanded size; when collapsed it is see-through and ignores the mouse.
    var panelRect: CGRect { expandedRect }
}

enum NotchGeometry {
    /// Prefer the built-in screen that has a notch; otherwise the main screen.
    static func targetScreen() -> NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    static func notchSize(for screen: NSScreen) -> CGSize {
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            return CGSize(width: width, height: screen.safeAreaInsets.top)
        }
        // No notch (external display or older Mac): draw a fake one in the menu bar.
        return CGSize(width: 190, height: NSStatusBar.system.thickness)
    }
}
