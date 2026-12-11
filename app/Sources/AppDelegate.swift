// App lifecycle: the menubar item, the main window, and switching between
// menubar-only and regular (Dock) app as the window opens and closes.

import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private let controller = Controller.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.showWindow = { [weak self] in self?.showWindow() }
        buildMainMenu()
        buildStatusItem()
        controller.registerHotkeys()
        if Settings.shared.openWindowAtLaunch || !AXIsProcessTrusted() {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Window

    @objc func showWindow() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: MainView()))
            w.title = "Tessera"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setContentSize(NSSize(width: 560, height: 720))
            w.center()
            w.setFrameAutosaveName("TesseraMainWindow")
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        controller.stopRecording()
        // Back to a menubar-only app: no Dock icon, no app menu.
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: Menubar item

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Tessera")
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Rebuilt on every open so shortcuts and permission state are current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu == statusItem.menu else { return }
        menu.removeAllItems()

        if !AXIsProcessTrusted() {
            let item = NSMenuItem(title: "Allow Accessibility Access…", action: #selector(requestAccess), keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            menu.addItem(item)
            menu.addItem(.separator())
        }

        for group in Engine.groups where group != "Tessera" {
            menu.addItem(.sectionHeader(title: group))
            for action in Engine.actions where action.group == group {
                let item = NSMenuItem(title: action.title, action: #selector(runAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = action.id
                if let k = controller.hotkey(for: action) {
                    item.keyEquivalent = KeyCodes.menuKeyEquivalent(k.key)
                    item.keyEquivalentModifierMask = KeyCodes.menuModifiers(k)
                }
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Tessera…", action: #selector(showWindow), keyEquivalent: "")
        open.target = self
        if let show = Engine.action("show-window"), let k = controller.hotkey(for: show) {
            open.keyEquivalent = KeyCodes.menuKeyEquivalent(k.key)
            open.keyEquivalentModifierMask = KeyCodes.menuModifiers(k)
        }
        menu.addItem(open)
        menu.addItem(NSMenuItem(title: "Quit Tessera", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func runAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        // Let the menu close and focus settle on the previous app first.
        DispatchQueue.main.async { self.controller.perform(id) }
    }

    @objc private func requestAccess() {
        controller.requestAccessibility()
        showWindow()
    }

    // MARK: App menu (shown while the window is open)

    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Tessera", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Tessera", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Tessera", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }
}
