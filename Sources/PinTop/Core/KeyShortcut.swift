import AppKit
import Carbon.HIToolbox

/// A global keyboard shortcut, stored as a Carbon key code + Carbon modifier mask.
struct KeyShortcut: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32
    var keyLabel: String

    // MARK: Display

    var modifierSymbols: [String] {
        var parts: [String] = []
        if modifiers & UInt32(controlKey) != 0 { parts.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { parts.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { parts.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { parts.append("⌘") }
        return parts
    }

    /// Each key as its own keycap, e.g. ["⌃", "⌥", "P"].
    var keycaps: [String] { modifierSymbols + [keyLabel] }

    var displayString: String { keycaps.joined() }

    // MARK: NSMenu helpers (only used to *show* the shortcut next to menu items)

    var menuKeyEquivalent: String {
        if keyLabel.count == 1 { return keyLabel.lowercased() }
        return ""
    }

    var menuModifierMask: NSEvent.ModifierFlags {
        KeyShortcut.cocoaFlags(fromCarbon: modifiers)
    }

    // MARK: Validation

    /// macOS 15+ refuses hot keys that only use ⌥ or ⌥⇧, so require ⌘ or ⌃
    /// unless it is a function key.
    var isValidGlobalHotKey: Bool {
        let strong = UInt32(cmdKey) | UInt32(controlKey)
        return modifiers & strong != 0 || KeyShortcut.functionKeyCodes.contains(Int(keyCode))
    }

    // MARK: Defaults

    static let defaultTogglePin = KeyShortcut(keyCode: UInt32(kVK_ANSI_P),
                                              modifiers: UInt32(controlKey | optionKey),
                                              keyLabel: "P")
    static let defaultUnpinAll = KeyShortcut(keyCode: UInt32(kVK_ANSI_P),
                                             modifiers: UInt32(controlKey | optionKey | shiftKey),
                                             keyLabel: "P")
    static let defaultToggleVisibility = KeyShortcut(keyCode: UInt32(kVK_ANSI_H),
                                                     modifiers: UInt32(controlKey | optionKey),
                                                     keyLabel: "H")

    // MARK: Conversion from NSEvent

    init(keyCode: UInt32, modifiers: UInt32, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    init?(event: NSEvent) {
        guard event.type == .keyDown else { return nil }
        let code = Int(event.keyCode)
        let label: String
        if let special = KeyShortcut.specialKeyNames[code] {
            label = special
        } else if let chars = event.characters(byApplyingModifiers: []), !chars.isEmpty,
                  let scalar = chars.unicodeScalars.first, !CharacterSet.controlCharacters.contains(scalar) {
            label = chars.uppercased()
        } else {
            return nil
        }
        self.keyCode = UInt32(event.keyCode)
        self.modifiers = KeyShortcut.carbonFlags(fromCocoa: event.modifierFlags)
        self.keyLabel = label
    }

    static func carbonFlags(fromCocoa flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    static func cocoaFlags(fromCarbon flags: UInt32) -> NSEvent.ModifierFlags {
        var result: NSEvent.ModifierFlags = []
        if flags & UInt32(controlKey) != 0 { result.insert(.control) }
        if flags & UInt32(optionKey) != 0 { result.insert(.option) }
        if flags & UInt32(shiftKey) != 0 { result.insert(.shift) }
        if flags & UInt32(cmdKey) != 0 { result.insert(.command) }
        return result
    }

    static func symbols(for flags: NSEvent.ModifierFlags) -> [String] {
        KeyShortcut(keyCode: 0, modifiers: carbonFlags(fromCocoa: flags), keyLabel: "").modifierSymbols
    }

    static let functionKeyCodes: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ]

    static let specialKeyNames: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_ANSI_KeypadEnter: "⌤",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
        kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"
    ]
}

/// The actions a global shortcut can trigger.
enum ShortcutAction: String, CaseIterable, Identifiable {
    case togglePin
    case unpinAll
    case toggleVisibility

    var id: String { rawValue }

    var title: String {
        switch self {
        case .togglePin: return "Pin a window / unpin the one you're using"
        case .unpinAll: return "Unpin all windows"
        case .toggleVisibility: return "Hide / show pinned windows"
        }
    }

    var subtitle: String {
        switch self {
        case .togglePin: return "Press it, then pick a window to keep it on top. Press it in a pinned window to let go."
        case .unpinAll: return "Let go of every pinned window at once."
        case .toggleVisibility: return "Hide pinned windows for a moment, without unpinning them."
        }
    }

    var symbol: String {
        switch self {
        case .togglePin: return "pin.fill"
        case .unpinAll: return "pin.slash.fill"
        case .toggleVisibility: return "eye.slash.fill"
        }
    }

    var defaultShortcut: KeyShortcut {
        switch self {
        case .togglePin: return .defaultTogglePin
        case .unpinAll: return .defaultUnpinAll
        case .toggleVisibility: return .defaultToggleVisibility
        }
    }
}
