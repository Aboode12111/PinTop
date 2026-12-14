import AppKit
import ApplicationServices

/// Private but long-stable call used by most macOS window managers to map an
/// Accessibility window element to its window-server ID.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Small, safe wrappers around the Accessibility C API.
enum AX {
    /// Keeps a frozen app from stalling PinTop: give up on any AX call after this long.
    static let messagingTimeout: Float = 0.25

    static func app(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        return app
    }

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard _AXUIElementGetWindow(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    static func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }

    static func windows(of pid: pid_t) -> [AXUIElement] {
        let app = AX.app(pid)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return [] }
        return list
    }

    static func focusedWindow(of pid: pid_t) -> AXUIElement? {
        let app = AX.app(pid)
        return element(app, kAXFocusedWindowAttribute) ?? element(app, kAXMainWindowAttribute)
    }

    static func findWindow(pid: pid_t, windowID: CGWindowID) -> AXUIElement? {
        windows(of: pid).first { AX.windowID(of: $0) == windowID }
    }

    static func title(of window: AXUIElement) -> String {
        string(window, kAXTitleAttribute) ?? ""
    }

    static func isMinimized(_ window: AXUIElement) -> Bool {
        bool(window, kAXMinimizedAttribute) ?? false
    }

    /// Frame in Accessibility coordinates (origin at the top-left of the main display).
    static func frame(of window: AXUIElement) -> CGRect? {
        var posValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let posValue, let sizeValue,
              CFGetTypeID(posValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posValue as! AXValue, .cgPoint, &point)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }

    /// Frames of the close, minimize and zoom buttons, relative to the window's top-left corner.
    static func windowButtonFrames(of window: AXUIElement) -> [CGRect] {
        guard let windowFrame = frame(of: window) else { return [] }
        return [kAXCloseButtonAttribute, kAXMinimizeButtonAttribute, kAXZoomButtonAttribute].compactMap { attribute in
            guard let button = element(window, attribute), let f = frame(of: button) else { return nil }
            return f.offsetBy(dx: -windowFrame.minX, dy: -windowFrame.minY)
        }
    }

    static func setPosition(of window: AXUIElement, to point: CGPoint) {
        var p = point
        guard let value = AXValueCreate(.cgPoint, &p) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    /// Brings a window of another app to the front and gives it keyboard focus.
    static func focus(window: AXUIElement, pid: pid_t) {
        let app = AX.app(pid)
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(window, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid)?.activate(options: [])
        // Raise once more after activation so the right window ends up on top.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
    }

    // MARK: Coordinates

    /// Height of the main (menu bar) display, which anchors both coordinate systems.
    static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? NSScreen.main?.frame.height ?? 0
    }

    /// Accessibility (top-left origin) → AppKit (bottom-left origin).
    static func cocoaRect(fromAX rect: CGRect) -> NSRect {
        NSRect(x: rect.minX,
               y: primaryScreenHeight - rect.maxY,
               width: rect.width,
               height: rect.height)
    }

    /// AppKit screen point (bottom-left origin) → global display point (top-left origin).
    static func globalPoint(fromCocoa point: NSPoint) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }
}

/// Passing a click on to a real window.
enum Mouse {
    /// The window that would receive a click at `point` (global, top-left origin).
    /// Skips PinTop's own windows, which never catch the passed-on click, and the
    /// see-through full-screen layers of the Dock and the desktop.
    static func windowID(at point: CGPoint) -> CGWindowID? {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let screens = NSScreen.screens.map { $0.frame.size }
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]) ?? []
        for info in list {
            guard let owner = info[kCGWindowOwnerPID as String] as? pid_t, owner != ownPID,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.contains(point) else { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 { continue }
            let layer = info[kCGWindowLayer as String] as? Int ?? 0
            let coversScreen = screens.contains { bounds.width >= $0.width && bounds.height >= $0.height - 40 }
            if layer != 0 && coversScreen { continue }
            return id
        }
        return nil
    }

    /// Sends a single left click at `point` (global, top-left origin).
    static func click(at point: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                      mouseCursorPosition: point, mouseButton: .left) else { return }
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.post(tap: .cghidEventTap)
        }
    }
}

/// Permission checks and shortcuts into System Settings.
enum Permissions {
    static var hasAccessibility: Bool {
        if SnapshotMode.isActive || AXIsProcessTrusted() { return true }
        // AXIsProcessTrusted can keep saying no until PinTop restarts. A real
        // Accessibility request shows whether the switch is on right now.
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(),
                                                   kAXFocusedApplicationAttribute as CFString, &value)
        return result == .success
    }
    /// Optional. With it, the shortcut pins the window you're using right away;
    /// without it, you choose the window in macOS's window picker.
    static var hasScreenRecording: Bool { SnapshotMode.isActive || CGPreflightScreenCaptureAccess() }
    /// Everything PinTop can't work without.
    static var requiredGranted: Bool { hasAccessibility }

    static func requestAccessibility() {
        // After an update, the switch in System Settings still shows PinTop as
        // allowed, but macOS doesn't apply it to the new version. Clear PinTop's
        // own entry first so macOS asks again and the switch really works.
        clearStaleEntry(service: "Accessibility")
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        openAccessibilitySettings()
    }

    static func requestScreenRecording() {
        clearStaleEntry(service: "ScreenCapture")
        if !CGRequestScreenCaptureAccess() {
            openScreenRecordingSettings()
        }
    }

    /// Removes PinTop's own row for one permission in System Settings (same as
    /// selecting PinTop there and clicking the minus button). Only ever touches PinTop.
    static func clearStaleEntry(service: String) {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        task.arguments = ["reset", service, bundleID]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
            Log.debug("cleared \(service) entry: exit \(task.terminationStatus)")
        } catch {
            Log.debug("couldn't clear \(service) entry: \(error)")
        }
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    private static func open(_ string: String) {
        if let url = URL(string: string) { NSWorkspace.shared.open(url) }
    }

    /// macOS only applies a new Screen Recording grant after the app restarts.
    static func relaunch() {
        let path = Bundle.main.bundleURL.path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }
}
