// Runs actions, owns hotkey registration and recording, and publishes
// state for the window and menu.

import AppKit
import ServiceManagement

enum HotkeyState: Equatable {
    case active          // registered system-wide
    case off             // turned off by the user
    case taken           // another app already owns this combination
    case invalid         // spec did not parse
}

final class Controller: ObservableObject {
    static let shared = Controller()

    @Published private(set) var trusted = AXIsProcessTrusted()
    @Published private(set) var hotkeyStates: [String: HotkeyState] = [:]
    @Published private(set) var recordingID: String?
    @Published private(set) var status = ""
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    /// Called when the "show-window" action runs; set by AppDelegate.
    var showWindow: () -> Void = {}

    private let settings = Settings.shared
    private let windows = WindowManager.shared
    private var restoreFrames: [WindowRef: CGRect] = [:]
    private var recorder: Any?
    private var trustTimer: Timer?

    private init() {
        // Accessibility trust has no change notification; poll for it.
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = AXIsProcessTrusted()
            if now != self.trusted { self.trusted = now }
        }
    }

    // MARK: Hotkeys

    func hotkey(for action: Actions.Action) -> Hotkeys.Hotkey? {
        let spec = settings.hotkeySpec(for: action)
        return spec.isEmpty ? nil : Hotkeys.parse_hotkey(spec)
    }

    /// Human-readable shortcut, e.g. "⌃⌥←", or nil when off.
    func hotkeyLabel(for action: Actions.Action) -> String? {
        hotkey(for: action).map(Hotkeys.hotkey_label)
    }

    func registerHotkeys() {
        HotKeyCenter.shared.unregisterAll()
        var states: [String: HotkeyState] = [:]
        for (index, action) in Engine.actions.enumerated() {
            let spec = settings.hotkeySpec(for: action)
            if spec.isEmpty { states[action.id] = .off; continue }
            guard let k = Hotkeys.parse_hotkey(spec), let code = KeyCodes.byName[k.key] else {
                states[action.id] = .invalid
                continue
            }
            let id = action.id
            let ok = HotKeyCenter.shared.register(
                id: UInt32(index + 1), keyCode: code, modifiers: KeyCodes.carbonModifiers(k)
            ) { [weak self] in self?.perform(id) }
            states[action.id] = ok ? .active : .taken
        }
        hotkeyStates = states
    }

    func startRecording(_ action: Actions.Action) {
        stopRecording()
        recordingID = action.id
        // Release global hotkeys so the combination being recorded reaches us.
        HotKeyCenter.shared.unregisterAll()
        recorder = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.record(event)
            return nil
        }
        status = "Press the new shortcut for \(action.title). Esc cancels, ⌫ turns it off."
    }

    func stopRecording() {
        if let recorder { NSEvent.removeMonitor(recorder) }
        recorder = nil
        if recordingID != nil {
            recordingID = nil
            registerHotkeys()
        }
    }

    private func record(_ event: NSEvent) {
        guard let id = recordingID, let action = Engine.action(id) else { return stopRecording() }
        let flags = event.modifierFlags.intersection([.control, .option, .command, .shift])
        if flags.isEmpty && event.keyCode == 53 { // Esc
            status = ""
            return stopRecording()
        }
        if flags.isEmpty && event.keyCode == 51 { // Delete
            settings.hotkeyOverrides[id] = ""
            status = "\(action.title): shortcut off."
            return stopRecording()
        }
        guard let raw = KeyCodes.spec(keyCode: event.keyCode, flags: flags),
              let k = Hotkeys.parse_hotkey(raw) else {
            status = "That key can't be a shortcut. Include ⌃, ⌥, ⌘ or ⇧ (F-keys may stand alone)."
            return
        }
        let spec = Hotkeys.hotkey_spec(k)
        // One shortcut, one action: take it away from whoever had it.
        var moved: [String] = []
        for other in Engine.actions where other.id != id && settings.hotkeySpec(for: other) == spec {
            settings.hotkeyOverrides[other.id] = ""
            moved.append(other.title)
        }
        settings.hotkeyOverrides[id] = spec == action.hotkey ? nil : spec
        status = "\(action.title): \(Hotkeys.hotkey_label(k))"
            + (moved.isEmpty ? "" : " (removed from \(moved.joined(separator: ", ")))")
        stopRecording()
    }

    func resetHotkey(_ action: Actions.Action) {
        settings.hotkeyOverrides[action.id] = nil
        registerHotkeys()
    }

    func resetAllHotkeys() {
        settings.hotkeyOverrides = [:]
        registerHotkeys()
        status = "All shortcuts reset to their defaults."
    }

    // MARK: Actions

    func perform(_ id: String) {
        guard let action = Engine.action(id) else { return }
        if action.kind == "app" { return showWindow() }

        guard AXIsProcessTrusted() else {
            trusted = false
            status = "Tessera needs Accessibility access to move windows."
            windows.requestTrust()
            return
        }
        guard let window = windows.focusedWindow(), let frame = windows.frame(of: window),
              let screen = ScreenSpace.screen(containing: frame) else {
            status = "No window to arrange. Click a window, then try again."
            NSSound.beep()
            return
        }
        let area = ScreenSpace.usableArea(of: screen)

        switch action.kind {
        case "snap":
            move(window, from: frame, to: Engine.snap(id, area: area, window: frame, gap: settings.gap))
            status = action.title
        case "display":
            let screens = ScreenSpace.ordered
            guard screens.count > 1, let i = screens.firstIndex(of: screen) else {
                status = "Only one display."
                return NSSound.beep()
            }
            let step = id == "next-display" ? 1 : screens.count - 1
            let target = screens[(i + step) % screens.count]
            let to = ScreenSpace.usableArea(of: target)
            move(window, from: frame, to: Engine.translate(frame, from: area, to: to))
            status = action.title
        case "restore":
            guard let original = restoreFrames.removeValue(forKey: window) else {
                status = "Nothing to restore for this window."
                return NSSound.beep()
            }
            windows.setFrame(original, of: window)
            status = "Restored"
        case "tile":
            let list = windows.tileableWindows(on: screen, focused: window)
            guard !list.isEmpty else {
                status = "No windows to tile on this display."
                return NSSound.beep()
            }
            let frames = Engine.tile(id, area: area, count: list.count, gap: settings.gap, mainRatio: settings.mainRatio)
            for (w, target) in zip(list, frames) {
                if let current = windows.frame(of: w) { move(w, from: current, to: target) }
            }
            status = "\(action.title): \(list.count) window\(list.count == 1 ? "" : "s")"
        default:
            break
        }
    }

    private func move(_ w: WindowRef, from current: CGRect, to target: CGRect) {
        if restoreFrames[w] == nil { restoreFrames[w] = current }
        windows.setFrame(target, of: w)
    }

    // MARK: Permission & login item

    func requestAccessibility() {
        windows.requestTrust()
        windows.openAccessibilitySettings()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            status = "Couldn't change the login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
