// The main window: permission status, every action with its shortcut (click
// to record a new one) and a live preview drawn by the Faber engine, plus
// settings.

import SwiftUI

struct MainView: View {
    @ObservedObject var controller = Controller.shared
    @ObservedObject var settings = Settings.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            if !controller.trusted { permissionBanner }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Engine.groups, id: \.self) { group in
                        GroupBox {
                            VStack(spacing: 0) {
                                let items = Engine.actions.filter { $0.group == group }
                                ForEach(Array(items.enumerated()), id: \.element.id) { i, action in
                                    ActionRow(action: action)
                                    if i < items.count - 1 { Divider().padding(.leading, 52) }
                                }
                            }
                        } label: {
                            Text(group).font(.headline)
                        }
                    }
                    settingsBox
                }
                .padding(18)
            }
            Divider()
            footer
        }
        .frame(minWidth: 520, idealWidth: 560, minHeight: 480, idealHeight: 720)
        .onDisappear { controller.stopRecording() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            LayoutPreview(action: Engine.action("master")!, size: CGSize(width: 40, height: 28))
            VStack(alignment: .leading, spacing: 2) {
                Text("Tessera").font(.title2.weight(.semibold))
                Text("Arrange windows from the menu bar, this window, or anywhere with a shortcut.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(18)
    }

    private var permissionBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Allow Tessera to arrange windows").font(.headline)
                Text("macOS only lets apps move other apps' windows with Accessibility access. Turn on Tessera in System Settings › Privacy & Security › Accessibility.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Open Settings…") { controller.requestAccessibility() }
        }
        .padding(14)
        .background(Color.orange.opacity(0.1))
    }

    private var settingsBox: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("Gap between windows") {
                    HStack {
                        Slider(value: $settings.gap, in: 0...40, step: 1)
                        Text("\(Int(settings.gap)) pt").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                LabeledContent("Main window width (Main + Stack)") {
                    HStack {
                        Slider(value: $settings.mainRatio, in: 0.3...0.75, step: 0.05)
                        Text("\(Int((settings.mainRatio * 100).rounded())) %").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Toggle("Open this window when Tessera starts", isOn: $settings.openWindowAtLaunch)
                Toggle("Start Tessera at login", isOn: Binding(
                    get: { controller.launchAtLogin },
                    set: { controller.setLaunchAtLogin($0) }))
                HStack {
                    Spacer()
                    Button("Reset All Shortcuts") { controller.resetAllHotkeys() }
                }
            }
            .padding(.vertical, 4)
        } label: {
            Text("Settings").font(.headline)
        }
    }

    private var footer: some View {
        HStack {
            Text(controller.status.isEmpty ? "Repeat a halves shortcut to cycle ½ → ⅔ → ⅓." : controller.status)
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            Text("Layout engine: Faber").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }
}

struct ActionRow: View {
    let action: Actions.Action
    @ObservedObject var controller = Controller.shared
    @ObservedObject var settings = Settings.shared

    var body: some View {
        HStack(spacing: 12) {
            LayoutPreview(action: action, size: CGSize(width: 40, height: 26))
            Text(action.title)
            Spacer()
            shortcutButton
            if settings.hotkeyOverrides[action.id] != nil {
                Button { controller.resetHotkey(action) } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).help("Reset to \(Hotkeys.parse_hotkey(action.hotkey).map(Hotkeys.hotkey_label) ?? "default")")
            }
            Button(action.kind == "app" ? "Show" : "Apply") { controller.perform(action.id) }
                .help(action.kind == "app" ? "" : "Apply to the frontmost window of the app you used last")
        }
        .padding(.vertical, 6)
    }

    private var shortcutButton: some View {
        let recording = controller.recordingID == action.id
        let state = controller.hotkeyStates[action.id]
        let label = recording ? "Type shortcut…" : (controller.hotkeyLabel(for: action) ?? "Off")
        return Button {
            recording ? controller.stopRecording() : controller.startRecording(action)
        } label: {
            Text(label)
                .font(.system(.body, design: .rounded).monospacedDigit())
                .frame(minWidth: 96)
        }
        .buttonStyle(.bordered)
        .tint(recording ? .accentColor : (state == .taken ? .red : nil))
        .help(state == .taken ? "Another app already uses this shortcut, so it isn't active. Click to choose another."
                              : "Click to record a new shortcut")
    }
}

/// A thumbnail of what an action does, computed by the Faber engine on a
/// miniature screen.
struct LayoutPreview: View {
    let action: Actions.Action
    let size: CGSize
    @ObservedObject var settings = Settings.shared

    var body: some View {
        Canvas { ctx, sz in
            let screen = CGRect(origin: .zero, size: sz)
            ctx.fill(Path(roundedRect: screen, cornerRadius: 4), with: .color(.secondary.opacity(0.18)))
            for (i, r) in tiles(in: screen).enumerated() {
                let shape = Path(roundedRect: r, cornerRadius: 2)
                ctx.fill(shape, with: .color(.accentColor.opacity(i == 0 ? 0.9 : 0.5)))
            }
            if let symbol = symbol {
                ctx.draw(Text(Image(systemName: symbol)).font(.system(size: sz.height * 0.5)).foregroundStyle(.secondary),
                         at: CGPoint(x: sz.width / 2, y: sz.height / 2))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var symbol: String? {
        switch action.id {
        case "next-display": return "arrow.right"
        case "previous-display": return "arrow.left"
        case "restore": return "arrow.uturn.backward"
        case "show-window": return "macwindow"
        default: return nil
        }
    }

    private func tiles(in screen: CGRect) -> [CGRect] {
        let gap = 2.0
        switch action.kind {
        case "snap":
            let window = CGRect(x: screen.width * 0.3, y: screen.height * 0.3, width: screen.width * 0.45, height: screen.height * 0.45)
            return [Engine.snap(action.id, area: screen, window: window, gap: gap)]
        case "tile":
            return Engine.tile(action.id, area: screen, count: action.id == "monocle" ? 1 : 3, gap: gap, mainRatio: settings.mainRatio)
        default:
            return []
        }
    }
}
