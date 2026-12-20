import AppKit

// PinTop — keep any window on top with one shortcut.

// A running PinTop starts itself with this flag to ask: would a fresh start of
// PinTop be allowed to use Accessibility? (A running copy can keep the old answer.)
if CommandLine.arguments.contains(Permissions.accessibilityCheckFlag) {
    exit(AXIsProcessTrusted() ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
