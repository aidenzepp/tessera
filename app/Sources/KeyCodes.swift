// Key names used by the Faber hotkey parser ↔ macOS virtual key codes,
// Carbon modifier masks and menu key equivalents.

import AppKit
import Carbon.HIToolbox

enum KeyCodes {
    static let byName: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E,
        "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J,
        "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O,
        "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
        "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y,
        "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
        "return": kVK_Return, "space": kVK_Space, "delete": kVK_Delete, "escape": kVK_Escape,
        "tab": kVK_Tab,
        "minus": kVK_ANSI_Minus, "equal": kVK_ANSI_Equal, "comma": kVK_ANSI_Comma,
        "period": kVK_ANSI_Period, "slash": kVK_ANSI_Slash, "semicolon": kVK_ANSI_Semicolon,
        "quote": kVK_ANSI_Quote, "backslash": kVK_ANSI_Backslash, "grave": kVK_ANSI_Grave,
        "bracketleft": kVK_ANSI_LeftBracket, "bracketright": kVK_ANSI_RightBracket,
        "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6,
        "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
    ]

    static let byCode: [Int: String] = Dictionary(uniqueKeysWithValues: byName.map { ($1, $0) })

    static func carbonModifiers(_ k: Hotkeys.Hotkey) -> UInt32 {
        var m: UInt32 = 0
        if k.control { m |= UInt32(controlKey) }
        if k.option { m |= UInt32(optionKey) }
        if k.command { m |= UInt32(cmdKey) }
        if k.shift { m |= UInt32(shiftKey) }
        return m
    }

    static func menuModifiers(_ k: Hotkeys.Hotkey) -> NSEvent.ModifierFlags {
        var m: NSEvent.ModifierFlags = []
        if k.control { m.insert(.control) }
        if k.option { m.insert(.option) }
        if k.command { m.insert(.command) }
        if k.shift { m.insert(.shift) }
        return m
    }

    /// The string NSMenuItem.keyEquivalent wants for a key name.
    static func menuKeyEquivalent(_ key: String) -> String {
        func scalar(_ v: Int) -> String { String(Character(UnicodeScalar(UInt16(v))!)) }
        switch key {
        case "left": return scalar(NSLeftArrowFunctionKey)
        case "right": return scalar(NSRightArrowFunctionKey)
        case "up": return scalar(NSUpArrowFunctionKey)
        case "down": return scalar(NSDownArrowFunctionKey)
        case "return": return "\r"
        case "space": return " "
        case "delete": return "\u{8}"
        case "escape": return "\u{1b}"
        case "tab": return "\t"
        case "minus": return "-"
        case "equal": return "="
        case "comma": return ","
        case "period": return "."
        case "slash": return "/"
        case "semicolon": return ";"
        case "quote": return "'"
        case "backslash": return "\\"
        case "grave": return "`"
        case "bracketleft": return "["
        case "bracketright": return "]"
        default:
            if key.count > 1, key.hasPrefix("f"), let n = Int(key.dropFirst()) {
                return scalar(NSF1FunctionKey + n - 1)
            }
            return key
        }
    }

    /// Turn a key press into the spec text the Faber parser reads.
    static func spec(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> String? {
        guard let name = byCode[Int(keyCode)] else { return nil }
        var parts: [String] = []
        if flags.contains(.control) { parts.append("ctrl") }
        if flags.contains(.option) { parts.append("opt") }
        if flags.contains(.shift) { parts.append("shift") }
        if flags.contains(.command) { parts.append("cmd") }
        parts.append(name)
        return parts.joined(separator: "+")
    }
}
