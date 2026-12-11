// User preferences, persisted in UserDefaults.

import Foundation

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    /// Points between windows and around the screen edge.
    @Published var gap: Double { didSet { d.set(gap, forKey: "gap") } }
    /// Width share of the main window in the Main + Stack layout.
    @Published var mainRatio: Double { didSet { d.set(mainRatio, forKey: "mainRatio") } }
    @Published var openWindowAtLaunch: Bool { didSet { d.set(openWindowAtLaunch, forKey: "openWindowAtLaunch") } }
    /// action id → hotkey spec; "" means the hotkey is turned off.
    @Published var hotkeyOverrides: [String: String] { didSet { d.set(hotkeyOverrides, forKey: "hotkeyOverrides") } }

    private init() {
        d.register(defaults: ["gap": 8.0, "mainRatio": 0.6, "openWindowAtLaunch": true])
        gap = d.double(forKey: "gap")
        mainRatio = d.double(forKey: "mainRatio")
        openWindowAtLaunch = d.bool(forKey: "openWindowAtLaunch")
        hotkeyOverrides = d.dictionary(forKey: "hotkeyOverrides") as? [String: String] ?? [:]
    }

    /// The spec in effect for an action: the user's override or the default.
    func hotkeySpec(for action: Actions.Action) -> String {
        hotkeyOverrides[action.id] ?? action.hotkey
    }
}
