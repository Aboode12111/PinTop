import AppKit
import Combine

/// Notices the person switching PinTop on for Accessibility. macOS sometimes applies
/// that switch only to a fresh start of PinTop, so when a fresh start would have
/// it but this one doesn't, PinTop restarts itself.
final class AccessibilityWatcher: ObservableObject {
    static let shared = AccessibilityWatcher()

    /// macOS has applied the switch, but this copy of PinTop needs a restart to use it
    /// (shown only if restarting by itself didn't do it).
    @Published private(set) var needsRestart = false

    private var timer: Timer?
    private var checking = false
    private var ticks = 0

    private enum Keys {
        static let lastRestart = "accessibilityRestartAt"
        static let restarted = "restartedForAccessibility"
    }

    private init() {}

    func start() {
        guard timer == nil, !Permissions.hasAccessibility else { return }
        Permissions.lastAccessibilityRequest = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        if Permissions.hasAccessibility {
            Log.debug("accessibility applied without a restart")
            needsRestart = false
            stop()
            return
        }
        ticks += 1
        // Check every 2 s for a while after PinTop asked, then every 20 s.
        let recent = Date().timeIntervalSince(Permissions.lastAccessibilityRequest) < 600
        guard !checking, recent || ticks % 10 == 0 else { return }
        checking = true
        DispatchQueue.global(qos: .utility).async {
            let onForFreshStart = Permissions.accessibilityOnInFreshProcess()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.checking = false
                guard onForFreshStart, !Permissions.hasAccessibility else { return }
                self.stop()
                self.restartToApply()
            }
        }
    }

    private func restartToApply() {
        let defaults = UserDefaults.standard
        let now = Date().timeIntervalSince1970
        // Restarted for this a moment ago and it still isn't applied: don't loop,
        // let the person restart from Settings.
        guard now - defaults.double(forKey: Keys.lastRestart) > 60 else {
            Log.debug("accessibility is on for a fresh start; already restarted once")
            needsRestart = true
            return
        }
        defaults.set(now, forKey: Keys.lastRestart)
        defaults.set(true, forKey: Keys.restarted)
        Log.debug("accessibility is on for a fresh start: restarting to apply it")
        HUD.shared.show(symbol: "checkmark.shield.fill", title: "Accessibility is on",
                        subtitle: "Restarting PinTop to use it…", tint: .systemGreen)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            Permissions.relaunch()
        }
    }

    /// Restart chosen by the person in Settings.
    func restartNow() {
        UserDefaults.standard.set(true, forKey: Keys.restarted)
        Permissions.relaunch()
    }

    /// True on the first start after PinTop restarted itself for Accessibility.
    static func consumeRestartFlag() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: Keys.restarted) else { return false }
        defaults.removeObject(forKey: Keys.restarted)
        return true
    }
}
