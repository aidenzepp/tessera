// Reads and moves other apps' windows through the Accessibility API.
// Requires the user to grant Tessera access in System Settings ›
// Privacy & Security › Accessibility.

import AppKit
import ApplicationServices

/// A window of another app. AXUIElement is a CF type, so identity goes
/// through CFEqual/CFHash.
struct WindowRef: Hashable {
    let element: AXUIElement
    let pid: pid_t

    static func == (a: WindowRef, b: WindowRef) -> Bool { CFEqual(a.element, b.element) }
    func hash(into h: inout Hasher) { h.combine(CFHash(element)) }
}

final class WindowManager {
    static let shared = WindowManager()

    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var lastExternalApp: NSRunningApplication?

    private init() {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPID {
            lastExternalApp = front
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != self.ownPID else { return }
            self.lastExternalApp = app
        }
    }

    // MARK: Permission

    var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to System Settings.
    func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Finding windows

    /// The app actions apply to: the frontmost app, or, while Tessera's own
    /// window is in front, whichever app was in front before it.
    func targetApp() -> NSRunningApplication? {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPID {
            return front
        }
        if let last = lastExternalApp, !last.isTerminated { return last }
        return nil
    }

    func focusedWindow() -> WindowRef? {
        guard let app = targetApp() else { return nil }
        let axApp = appElement(app.processIdentifier)
        for attr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let w = element(axApp, attr), isMovable(w) {
                return WindowRef(element: w, pid: app.processIdentifier)
            }
        }
        return windows(of: app).first
    }

    /// Standard, unminimised windows of `app`.
    func windows(of app: NSRunningApplication) -> [WindowRef] {
        let axApp = appElement(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return [] }
        return list.filter(isMovable).map { WindowRef(element: $0, pid: app.processIdentifier) }
    }

    /// Every tileable window on `screen`, front to back.
    func tileableWindows(on screen: NSScreen, focused: WindowRef?) -> [WindowRef] {
        let screenID = ScreenSpace.id(of: screen)

        // The window server knows the stacking order and which windows are
        // actually on screen (this Space, not hidden). Match AX windows to it.
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        var stack: [(pid: pid_t, bounds: CGRect)] = []
        for entry in info {
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                  let dict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict) else { continue }
            stack.append((pid, bounds))
        }

        var found: [(window: WindowRef, depth: Int)] = []
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isHidden && app.processIdentifier != ownPID {
            for w in windows(of: app) {
                guard let f = frame(of: w),
                      let s = ScreenSpace.screen(containing: f), ScreenSpace.id(of: s) == screenID,
                      let depth = stack.firstIndex(where: { $0.pid == w.pid && Self.close($0.bounds, f) })
                else { continue }
                found.append((w, depth))
            }
        }
        var ordered = found.sorted { $0.depth < $1.depth }.map(\.window)
        if let focused, let i = ordered.firstIndex(of: focused), i != 0 {
            ordered.insert(ordered.remove(at: i), at: 0)
        }
        return ordered
    }

    // MARK: Geometry

    /// Window frame in top-left screen coordinates.
    func frame(of w: WindowRef) -> CGRect? {
        var p: CFTypeRef?
        var s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w.element, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(w.element, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s,
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &origin)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: origin, size: size)
    }

    func setFrame(_ r: CGRect, of w: WindowRef) {
        // Apps with "enhanced user interface" on (set by assistive tools)
        // animate every resize; switch it off for the move.
        let axApp = appElement(w.pid)
        let enhanced = bool(axApp, "AXEnhancedUserInterface") == true
        if enhanced { AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        defer {
            if enhanced { AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
        }
        // Size, move, size again: a window moving to a smaller display can be
        // clamped by its old screen on the first resize.
        setSize(r.size, of: w)
        setPosition(r.origin, of: w)
        setSize(r.size, of: w)
    }

    // MARK: AX helpers

    private func appElement(_ pid: pid_t) -> AXUIElement {
        let e = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(e, 1.0) // never hang on an unresponsive app
        return e
    }

    private func element(_ e: AXUIElement, _ attr: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, attr as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    private func string(_ e: AXUIElement, _ attr: String) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, attr as CFString, &v) == .success else { return nil }
        return v as? String
    }

    private func bool(_ e: AXUIElement, _ attr: String) -> Bool? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, attr as CFString, &v) == .success else { return nil }
        return (v as? NSNumber)?.boolValue
    }

    private func isMovable(_ w: AXUIElement) -> Bool {
        guard string(w, kAXSubroleAttribute) == (kAXStandardWindowSubrole as String) else { return false }
        if bool(w, kAXMinimizedAttribute) == true { return false }
        if bool(w, "AXFullScreen") == true { return false }
        return true
    }

    private func setPosition(_ p: CGPoint, of w: WindowRef) {
        var p = p
        if let v = AXValueCreate(.cgPoint, &p) {
            AXUIElementSetAttributeValue(w.element, kAXPositionAttribute as CFString, v)
        }
    }

    private func setSize(_ s: CGSize, of w: WindowRef) {
        var s = s
        if let v = AXValueCreate(.cgSize, &s) {
            AXUIElementSetAttributeValue(w.element, kAXSizeAttribute as CFString, v)
        }
    }

    private static func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
    }
}
