import AppKit
import Combine
import ScreenCaptureKit

/// What the UI shows about a pinned window.
struct PinnedItem: Identifiable, Equatable {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let icon: NSImage?

    static func == (a: PinnedItem, b: PinnedItem) -> Bool {
        a.id == b.id && a.title == b.title
    }
}

/// Owns every pinned window and decides when each overlay shows.
final class PinManager: ObservableObject {
    static let shared = PinManager()

    @Published private(set) var items: [PinnedItem] = []
    @Published private(set) var allHidden = false

    private var pins: [CGWindowID: PinnedWindow] = [:]
    private var order: [CGWindowID] = []
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var cancellables: Set<AnyCancellable> = []
    private var pending: Set<CGWindowID> = []
    /// Windows pinned through macOS's window picker.
    private var picked: Set<CGWindowID> = []
    var hasPickedWindows: Bool { !picked.isEmpty }
    private var lastFrameRate = AppSettings.shared.frameRate

    private init() {}

    var count: Int { order.count }
    func isPinned(_ id: CGWindowID) -> Bool { pins[id] != nil }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification
        ]
        for name in names {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refreshAll()
            })
        }
        observers.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
                                            object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            for id in self.order where self.pins[id]?.pid == app.processIdentifier {
                self.unpin(windowID: id, silent: true)
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            self?.refreshAll()
        })

        AppSettings.shared.changed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.settingsChanged() }
            .store(in: &cancellables)

        // Safety net for anything the notifications miss.
        let t = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in self?.refreshAll() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Commands

    /// Pins the window you're using, or unpins it if it is already pinned.
    func toggleFocusedWindow() {
        guard Permissions.hasAccessibility else {
            HUD.shared.show(symbol: "lock.fill", title: "Accessibility access needed", subtitle: "Open PinTop settings to allow it", tint: .systemOrange)
            SettingsWindowController.shared.show(page: .permissions)
            return
        }
        let app = NSWorkspace.shared.frontmostApplication
        let isSelf = app?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        let window = app.flatMap { isSelf ? nil : AX.focusedWindow(of: $0.processIdentifier) }
        let id = window.flatMap(AX.windowID(of:))

        if let id, pins[id] != nil {
            unpin(windowID: id)
            return
        }
        // Without Screen Recording, the person picks the window in macOS's own picker.
        guard Permissions.hasScreenRecording else {
            pickWithSystemPicker()
            return
        }
        if isSelf {
            HUD.shared.show(symbol: "cursorarrow.click.2", title: "Click the window to pin first", subtitle: "Then press the shortcut", tint: .systemBlue)
            return
        }
        guard let app, let window, let id else {
            HUD.shared.show(symbol: "macwindow.badge.plus", title: "No window to pin", subtitle: app?.localizedName, tint: .systemGray)
            return
        }
        pin(element: window, pid: app.processIdentifier, windowID: id)
    }

    /// Opens macOS's window picker; the window chosen there gets pinned.
    /// Works without the Screen Recording permission.
    func pickWithSystemPicker() {
        guard Permissions.hasAccessibility else {
            SettingsWindowController.shared.show(page: .permissions)
            return
        }
        HUD.shared.show(symbol: "macwindow.on.rectangle", title: "Choose the window to pin",
                        subtitle: "Point at it and click Share This Window", tint: .systemBlue)
        SystemPicker.shared.pickWindow { [weak self] filter in
            guard let self else { return }
            let target = SystemPicker.window(for: filter)
            Log.debug("picked window: \(target.map { "\($0.id) pid \($0.pid)" } ?? "not found")")
            defer { SystemPicker.shared.turnOffIfUnused() }
            guard let target, let element = AX.findWindow(pid: target.pid, windowID: target.id) else {
                HUD.shared.show(symbol: "exclamationmark.triangle.fill", title: "Couldn't reach that window",
                                subtitle: "Try picking it again", tint: .systemOrange)
                return
            }
            guard self.pins[target.id] == nil else { return }
            self.pin(element: element, pid: target.pid, windowID: target.id, pickedFilter: filter)
        }
    }

    /// Pins a window chosen in the window picker.
    func pin(windowID: CGWindowID, pid: pid_t) {
        guard pins[windowID] == nil else { return }
        guard Permissions.hasAccessibility else {
            SettingsWindowController.shared.show(page: .permissions)
            return
        }
        guard let element = AX.findWindow(pid: pid, windowID: windowID) else {
            HUD.shared.show(symbol: "exclamationmark.triangle.fill", title: "Couldn't reach that window", subtitle: "Try clicking it and using the shortcut", tint: .systemOrange)
            return
        }
        guard Permissions.hasScreenRecording else {
            pickWithSystemPicker()
            return
        }
        pin(element: element, pid: pid, windowID: windowID)
    }

    private func pin(element: AXUIElement, pid: pid_t, windowID: CGWindowID, pickedFilter: SCContentFilter? = nil) {
        guard !pending.contains(windowID) else { return }
        pending.insert(windowID)

        let pinned = PinnedWindow(element: element, pid: pid, windowID: windowID)
        pinned.onGone = { [weak self] p in self?.unpin(windowID: p.windowID, silent: false, reason: "Window closed") }
        pinned.onTitleChange = { [weak self] in self?.publish() }
        pins[windowID] = pinned
        order.append(windowID)
        if pickedFilter != nil { picked.insert(windowID) }
        publish()

        pinned.start(pickedFilter: pickedFilter) { [weak self] error in
            guard let self else { return }
            self.pending.remove(windowID)
            if let error {
                Log.debug("pin of window \(windowID) failed: \(error)")
                self.unpin(windowID: windowID, silent: true)
                HUD.shared.show(symbol: "exclamationmark.triangle.fill", title: "Couldn't pin window", subtitle: error.localizedDescription, tint: .systemRed)
                return
            }
            self.refreshAll()
        }
        if allHidden { allHidden = false }
        HUD.shared.show(icon: pinned.appIcon, symbol: "pin.fill", title: "Pinned on top", subtitle: pinned.displayTitle, tint: AppSettings.shared.borderColor)
        AppSettings.shared.playFeedbackSound(pinned: true)
    }

    func unpin(windowID: CGWindowID, silent: Bool = false, reason: String? = nil) {
        guard let pinned = pins.removeValue(forKey: windowID) else { return }
        order.removeAll { $0 == windowID }
        pending.remove(windowID)
        pinned.stop()
        if picked.remove(windowID) != nil { SystemPicker.shared.turnOffIfUnused() }
        publish()
        if !silent {
            HUD.shared.show(icon: pinned.appIcon, symbol: "pin.slash.fill", title: reason ?? "Unpinned", subtitle: pinned.displayTitle, tint: .systemGray)
            AppSettings.shared.playFeedbackSound(pinned: false)
        }
    }

    func unpinAll() {
        guard !order.isEmpty else {
            HUD.shared.show(symbol: "pin.slash", title: "Nothing is pinned", subtitle: nil, tint: .systemGray)
            return
        }
        let n = order.count
        for id in order { unpin(windowID: id, silent: true) }
        HUD.shared.show(symbol: "pin.slash.fill", title: n == 1 ? "Unpinned 1 window" : "Unpinned \(n) windows", subtitle: nil, tint: .systemGray)
        AppSettings.shared.playFeedbackSound(pinned: false)
    }

    func toggleVisibility() {
        guard !order.isEmpty else {
            HUD.shared.show(symbol: "pin.slash", title: "Nothing is pinned", subtitle: nil, tint: .systemGray)
            return
        }
        allHidden.toggle()
        refreshAll()
        HUD.shared.show(symbol: allHidden ? "eye.slash.fill" : "eye.fill",
                        title: allHidden ? "Pinned windows hidden" : "Pinned windows showing",
                        subtitle: allHidden ? "Press the shortcut again to bring them back" : nil,
                        tint: allHidden ? .systemGray : AppSettings.shared.borderColor)
    }

    func focus(windowID: CGWindowID) {
        pins[windowID]?.focusRealWindow()
    }

    /// Sample windows for the README screenshots (snapshot mode only).
    func loadDemoItems() {
        func icon(_ path: String) -> NSImage? {
            FileManager.default.fileExists(atPath: path) ? NSWorkspace.shared.icon(forFile: path) : nil
        }
        items = [
            PinnedItem(id: 1, pid: 0, appName: "FaceTime", title: "Team Call",
                       icon: icon("/System/Applications/FaceTime.app")),
            PinnedItem(id: 2, pid: 0, appName: "Notes", title: "Launch Plan",
                       icon: icon("/System/Applications/Notes.app")),
            PinnedItem(id: 3, pid: 0, appName: "Safari", title: "Release Notes",
                       icon: icon("/Applications/Safari.app"))
        ]
    }

    // MARK: Refresh

    func refreshAll() {
        guard !pins.isEmpty else { return }
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let onScreen = PinManager.onScreenWindowIDs()
        for id in order {
            pins[id]?.refresh(allHidden: allHidden, onScreenIDs: onScreen, frontmostPID: frontPID)
        }
    }

    private func settingsChanged() {
        let rateChanged = lastFrameRate != AppSettings.shared.frameRate
        lastFrameRate = AppSettings.shared.frameRate
        for pinned in pins.values {
            pinned.applySettings()
            if rateChanged { pinned.frameRateChanged() }
        }
        refreshAll()
    }

    private func publish() {
        items = order.compactMap { id in
            guard let p = pins[id] else { return nil }
            return PinnedItem(id: id, pid: p.pid, appName: p.appName, title: p.displayTitle, icon: p.appIcon)
        }
    }

    /// IDs of windows the window server is showing on the current Space(s).
    static func onScreenWindowIDs() -> Set<CGWindowID> {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        var ids = Set<CGWindowID>()
        for info in list {
            if let n = info[kCGWindowNumber as String] as? NSNumber { ids.insert(CGWindowID(n.uint32Value)) }
        }
        return ids
    }

    /// Window ID → stacking position (0 = frontmost) for windows on the current Space.
    static func frontToBackOrder() -> [CGWindowID: Int] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [:] }
        var order: [CGWindowID: Int] = [:]
        for (index, info) in list.enumerated() {
            if let n = info[kCGWindowNumber as String] as? NSNumber { order[CGWindowID(n.uint32Value)] = index }
        }
        return order
    }
}
