import AppKit
import Combine
import ServiceManagement

enum FloatLevel: String, CaseIterable, Identifiable {
    case standard
    case aboveDock

    var id: String { rawValue }
    var title: String { self == .standard ? "Above windows" : "Above everything" }
    var windowLevel: NSWindow.Level { self == .standard ? .floating : .statusBar }
}

/// All user preferences, saved in UserDefaults. Views observe it; the rest of the
/// app listens to `changed` to react after a value has been stored.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    /// Fires after any setting has changed (on the main thread).
    let changed = PassthroughSubject<Void, Never>()

    private let defaults = UserDefaults.standard

    // MARK: General
    @Published var showMenuBarIcon: Bool { didSet { save(showMenuBarIcon, "showMenuBarIcon") } }
    @Published var showHUD: Bool { didSet { save(showHUD, "showHUD") } }
    @Published var playSound: Bool { didSet { save(playSound, "playSound") } }
    @Published var soundName: String { didSet { save(soundName, "soundName") } }
    @Published var followAcrossSpaces: Bool { didSet { save(followAcrossSpaces, "followAcrossSpaces") } }
    @Published var floatLevel: FloatLevel { didSet { save(floatLevel.rawValue, "floatLevel") } }
    @Published var frameRate: Int { didSet { save(frameRate, "frameRate") } }
    @Published var hasSeenWelcome: Bool { didSet { save(hasSeenWelcome, "hasSeenWelcome") } }

    // MARK: Appearance
    @Published var showBorder: Bool { didSet { save(showBorder, "showBorder") } }
    @Published var borderWhileFocused: Bool { didSet { save(borderWhileFocused, "borderWhileFocused") } }
    @Published var borderColorHex: String { didSet { save(borderColorHex, "borderColorHex") } }
    @Published var borderWidth: Double { didSet { save(borderWidth, "borderWidth") } }
    @Published var cornerRadius: Double { didSet { save(cornerRadius, "cornerRadius") } }
    @Published var showBadge: Bool { didSet { save(showBadge, "showBadge") } }
    @Published var inactiveOpacity: Double { didSet { save(inactiveOpacity, "inactiveOpacity") } }

    // MARK: Shortcuts
    @Published private(set) var shortcuts: [ShortcutAction: KeyShortcut] = [:]

    // MARK: Launch at login (lives in ServiceManagement, not UserDefaults)
    @Published var launchAtLoginError: String? = nil
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
                launchAtLoginError = nil
            } catch {
                launchAtLoginError = "macOS said no: \(error.localizedDescription) Move PinTop to Applications and try again."
            }
        }
    }

    static let defaultCornerRadius: Double = {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26 ? 16 : 10
    }()

    static let borderPresets: [String] = ["#FF6B3D", "#FF3D77", "#A35BFF", "#3D8BFF", "#1FC7A0", "#FFC23D"]
    static let sounds: [String] = ["Pop", "Tink", "Glass", "Purr", "Bottle", "Morse", "Submarine"]

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "showMenuBarIcon": true,
            "showHUD": true,
            "playSound": true,
            "soundName": "Pop",
            "followAcrossSpaces": false,
            "floatLevel": FloatLevel.standard.rawValue,
            "frameRate": 60,
            "hasSeenWelcome": false,
            "showBorder": true,
            "borderWhileFocused": true,
            "borderColorHex": "#FF6B3D",
            "borderWidth": 2.5,
            "cornerRadius": AppSettings.defaultCornerRadius,
            "showBadge": true,
            "inactiveOpacity": 1.0
        ])
        showMenuBarIcon = d.bool(forKey: "showMenuBarIcon")
        showHUD = d.bool(forKey: "showHUD")
        playSound = d.bool(forKey: "playSound")
        soundName = d.string(forKey: "soundName") ?? "Pop"
        followAcrossSpaces = d.bool(forKey: "followAcrossSpaces")
        floatLevel = FloatLevel(rawValue: d.string(forKey: "floatLevel") ?? "") ?? .standard
        frameRate = d.integer(forKey: "frameRate")
        hasSeenWelcome = d.bool(forKey: "hasSeenWelcome")
        showBorder = d.bool(forKey: "showBorder")
        borderWhileFocused = d.bool(forKey: "borderWhileFocused")
        borderColorHex = d.string(forKey: "borderColorHex") ?? "#FF6B3D"
        borderWidth = d.double(forKey: "borderWidth")
        cornerRadius = d.double(forKey: "cornerRadius")
        showBadge = d.bool(forKey: "showBadge")
        inactiveOpacity = d.double(forKey: "inactiveOpacity")

        var loaded: [ShortcutAction: KeyShortcut] = [:]
        for action in ShortcutAction.allCases {
            let key = "shortcut." + action.rawValue
            if let data = d.data(forKey: key) {
                // Stored as JSON; an empty value means the user cleared it.
                if let s = try? JSONDecoder().decode(KeyShortcut.self, from: data) { loaded[action] = s }
            } else {
                loaded[action] = action.defaultShortcut
            }
        }
        shortcuts = loaded
    }

    // MARK: Shortcut editing

    func shortcut(for action: ShortcutAction) -> KeyShortcut? { shortcuts[action] }

    func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutAction) {
        // A combination can only belong to one action.
        if let shortcut {
            for (other, existing) in shortcuts where other != action && existing == shortcut {
                shortcuts[other] = nil
                defaults.set(Data(), forKey: "shortcut." + other.rawValue)
            }
        }
        shortcuts[action] = shortcut
        let key = "shortcut." + action.rawValue
        if let shortcut, let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: key)
        } else {
            defaults.set(Data(), forKey: key)
        }
        notify()
    }

    func resetShortcuts() {
        for action in ShortcutAction.allCases {
            defaults.removeObject(forKey: "shortcut." + action.rawValue)
        }
        var all: [ShortcutAction: KeyShortcut] = [:]
        for action in ShortcutAction.allCases { all[action] = action.defaultShortcut }
        shortcuts = all
        notify()
    }

    func resetAppearance() {
        showBorder = true
        borderWhileFocused = true
        borderColorHex = "#FF6B3D"
        borderWidth = 2.5
        cornerRadius = AppSettings.defaultCornerRadius
        showBadge = true
        inactiveOpacity = 1.0
    }

    // MARK: Helpers

    var borderColor: NSColor { NSColor(hex: borderColorHex) ?? .systemOrange }

    func playFeedbackSound(pinned: Bool) {
        guard playSound else { return }
        let name = pinned ? soundName : (soundName == "Pop" ? "Bottle" : soundName)
        NSSound(named: NSSound.Name(name))?.play()
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        notify()
    }

    private func notify() {
        if Thread.isMainThread {
            changed.send()
        } else {
            DispatchQueue.main.async { self.changed.send() }
        }
    }
}

// MARK: - Color <-> hex

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                  green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255,
                  alpha: 1)
    }

    var hexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "#FF6B3D" }
        let r = Int((c.redComponent * 255).rounded())
        let g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }
}
