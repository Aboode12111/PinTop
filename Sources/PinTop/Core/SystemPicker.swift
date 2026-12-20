import AppKit
import ScreenCaptureKit

/// macOS's own window picker ("Share a Window"). A window the person picks there
/// can be shown live without the Screen Recording permission, because picking it
/// is the permission.
final class SystemPicker: NSObject, SCContentSharingPickerObserver {
    static let shared = SystemPicker()

    private var onPick: ((SCContentFilter) -> Void)?
    private var observing = false

    /// Shows the picker; `onPick` runs on the main thread with the chosen window.
    func pickWindow(_ onPick: @escaping (SCContentFilter) -> Void) {
        let picker = SCContentSharingPicker.shared
        if !observing {
            picker.add(self)
            // macOS lets an app share only one window through its picker unless the
            // app raises this; with the default, a second pin showed macOS's
            // "Currently Sharing" panel instead of the picker.
            picker.maximumStreamCount = 100
            observing = true
        }
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = [.singleWindow]
        config.allowsChangingSelectedContent = false
        if let ownID = Bundle.main.bundleIdentifier { config.excludedBundleIDs = [ownID] }
        picker.defaultConfiguration = config
        self.onPick = onPick
        picker.isActive = true
        NSApp.activate(ignoringOtherApps: true)
        picker.present(using: .window)
        Log.debug("system picker presented")
    }

    /// While the picker is on, macOS shows a screen-sharing button in the menu bar.
    /// Turn it off once no window pinned through it is left.
    func turnOffIfUnused() {
        guard onPick == nil, !PinManager.shared.hasPickedWindows else { return }
        let picker = SCContentSharingPicker.shared
        if picker.isActive {
            picker.isActive = false
            Log.debug("system picker off")
        }
    }

    /// The real window behind a picked filter.
    static func window(for filter: SCContentFilter) -> (id: CGWindowID, pid: pid_t)? {
        if #available(macOS 15.2, *),
           let window = filter.includedWindows.first,
           let pid = window.owningApplication?.processID {
            return (window.windowID, pid)
        }
        // Older macOS: find the on-screen window with exactly the picked frame.
        let rect = filter.contentRect
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]]) ?? []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else { continue }
            if abs(bounds.minX - rect.minX) < 2, abs(bounds.minY - rect.minY) < 2,
               abs(bounds.width - rect.width) < 2, abs(bounds.height - rect.height) < 2 {
                return (id, pid)
            }
        }
        return nil
    }

    // MARK: SCContentSharingPickerObserver

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        Log.debug("picked: rect \(filter.contentRect), stream \(stream == nil ? "none" : "existing")")
        DispatchQueue.main.async {
            let callback = self.onPick
            self.onPick = nil
            callback?(filter)
        }
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Log.debug("picker cancelled")
        DispatchQueue.main.async {
            self.onPick = nil
            self.turnOffIfUnused()
        }
    }

    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Log.debug("picker failed: \(error)")
        DispatchQueue.main.async {
            self.onPick = nil
            self.turnOffIfUnused()
            HUD.shared.show(symbol: "exclamationmark.triangle.fill", title: "Couldn't open the window picker",
                            subtitle: error.localizedDescription, tint: .systemRed)
        }
    }
}
