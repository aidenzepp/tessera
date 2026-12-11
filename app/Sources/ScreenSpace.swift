// Coordinate conversion. Cocoa (NSScreen) puts the origin at the bottom-left
// of the primary display with y growing up; the Accessibility API and the
// window server put it at the top-left with y growing down. The engine and
// WindowManager work in the top-left space.

import AppKit

enum ScreenSpace {
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func topLeft(fromCocoa r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    /// The whole display, in top-left coordinates.
    static func frame(of screen: NSScreen) -> CGRect {
        topLeft(fromCocoa: screen.frame)
    }

    /// The display minus the menu bar and Dock, in top-left coordinates.
    static func usableArea(of screen: NSScreen) -> CGRect {
        topLeft(fromCocoa: screen.visibleFrame)
    }

    static func id(of screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// The screen showing most of `r` (top-left coordinates).
    static func screen(containing r: CGRect) -> NSScreen? {
        NSScreen.screens.max { overlap(frame(of: $0), r) < overlap(frame(of: $1), r) }
    }

    /// Screens left to right (then top to bottom), for next/previous display.
    static var ordered: [NSScreen] {
        NSScreen.screens.sorted {
            let a = frame(of: $0), b = frame(of: $1)
            return a.minX != b.minX ? a.minX < b.minX : a.minY < b.minY
        }
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let i = a.intersection(b)
        return i.isNull ? 0 : i.width * i.height
    }
}
