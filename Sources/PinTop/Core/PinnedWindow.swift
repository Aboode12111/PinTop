import AppKit
import CoreMedia
import ScreenCaptureKit

enum PinError: LocalizedError {
    case windowNotCapturable
    var errorDescription: String? {
        "macOS wouldn't let PinTop show this window. Try pinning it again."
    }
}

/// One pinned window: streams its pixels with ScreenCaptureKit into a floating
/// overlay, and keeps that overlay glued to the real window.
final class PinnedWindow: NSObject, SCStreamOutput, SCStreamDelegate, OverlayDelegate {
    let windowID: CGWindowID
    let pid: pid_t
    let element: AXUIElement
    let appName: String
    let appIcon: NSImage?
    private(set) var title: String

    /// Called when the real window goes away (closed, app quit, capture stopped).
    var onGone: ((PinnedWindow) -> Void)?
    var onTitleChange: (() -> Void)?

    private let panel: OverlayPanel
    private var stream: SCStream?
    private var filter: SCContentFilter?
    /// macOS swaps a window's close, minimize and zoom buttons for a "being shared"
    /// badge while any app streams it. So PinTop streams only while the live copy is
    /// showing (you're in another app), never while you use the window itself.
    private var wantsCapture = true
    private var captureStarting = false
    private var onFirstCapture: ((Error?) -> Void)?
    private var observer: AXObserver?
    private var lastAXFrame: CGRect = .zero
    private var capturedSize: CGSize = .zero
    private var isMoving = false
    private var settleWork: DispatchWorkItem?
    private var resizeWork: DispatchWorkItem?
    private(set) var mode: OverlayMode = .hidden
    private var stopped = false
    /// While the real window is being brought forward, keep the copy out of the way
    /// so it can't catch the click that is being passed on.
    private var focusingUntil = Date.distantPast
    /// Close, minimize and zoom buttons, relative to the window's top-left corner.
    private var buttonFrames: [CGRect] = []
    /// Where the real window was when a drag of the copy began.
    private var dragOrigin: CGPoint?

    private let observedNotifications: [String] = [
        kAXMovedNotification, kAXResizedNotification, kAXUIElementDestroyedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification, kAXTitleChangedNotification
    ]

    init(element: AXUIElement, pid: pid_t, windowID: CGWindowID) {
        AXUIElementSetMessagingTimeout(element, AX.messagingTimeout)
        self.element = element
        self.pid = pid
        self.windowID = windowID
        let app = NSRunningApplication(processIdentifier: pid)
        self.appName = app?.localizedName ?? "App"
        self.appIcon = app?.icon
        self.title = AX.title(of: element)
        let axFrame = AX.frame(of: element) ?? CGRect(x: 0, y: 0, width: 400, height: 300)
        self.lastAXFrame = axFrame
        self.panel = OverlayPanel(frame: AX.cocoaRect(fromAX: axFrame))
        super.init()
        panel.surfaceView.delegate = self
        applySettings()
    }

    var displayTitle: String { title.isEmpty ? appName : title }

    // MARK: Lifecycle

    /// Starts the live copy. `pickedFilter` comes from macOS's window picker; without
    /// it PinTop looks the window up itself, which needs Screen Recording.
    func start(pickedFilter: SCContentFilter? = nil, completion: @escaping (Error?) -> Void) {
        installObserver()
        onFirstCapture = completion
        if let pickedFilter {
            begin(filter: pickedFilter)
            return
        }
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { [weak self] content, error in
            DispatchQueue.main.async {
                guard let self, !self.stopped else { return }
                guard let scWindow = content?.windows.first(where: { $0.windowID == self.windowID }) else {
                    Log.debug("window \(self.windowID) not in shareable content: \(String(describing: error))")
                    self.finishFirstCapture(error ?? PinError.windowNotCapturable)
                    return
                }
                self.begin(filter: SCContentFilter(desktopIndependentWindow: scWindow))
            }
        }
    }

    private func begin(filter: SCContentFilter) {
        guard !stopped else { return }
        self.filter = filter
        updateCapture()
    }

    private func finishFirstCapture(_ error: Error?) {
        let callback = onFirstCapture
        onFirstCapture = nil
        callback?(error)
    }

    /// Starts or stops streaming to match `wantsCapture`. The first start always runs,
    /// so a window that can't be shown is reported right away.
    private func updateCapture() {
        guard !stopped, !captureStarting, let filter else { return }
        let want = wantsCapture || onFirstCapture != nil
        if want, stream == nil {
            let stream = SCStream(filter: filter, configuration: makeConfiguration(filter: filter), delegate: self)
            do {
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
            } catch {
                captureFailed(error)
                return
            }
            self.stream = stream
            captureStarting = true
            stream.startCapture { [weak self] error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.captureStarting = false
                    if let error {
                        if self.stream === stream { self.stream = nil }
                        self.captureFailed(error)
                        return
                    }
                    self.finishFirstCapture(nil)
                    self.updateCapture()
                }
            }
        } else if !want, let stream {
            self.stream = nil
            stream.stopCapture { _ in }
        }
    }

    private func captureFailed(_ error: Error) {
        Log.debug("capture of window \(windowID) failed: \(error)")
        if onFirstCapture != nil {
            finishFirstCapture(error)
        } else if !stopped {
            PinManager.shared.unpin(windowID: windowID, reason: "Can't show this window anymore")
        }
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        Log.debug("window \(windowID) now unpinned")
        settleWork?.cancel()
        resizeWork?.cancel()
        removeObserver()
        stream?.stopCapture { _ in }
        stream = nil
        panel.orderOut(nil)
        panel.close()
    }

    private func makeConfiguration(filter: SCContentFilter) -> SCStreamConfiguration {
        let scale = max(1, CGFloat(filter.pointPixelScale))
        let size = lastAXFrame.size
        capturedSize = size
        let config = SCStreamConfiguration()
        config.width = max(2, Int(size.width * scale))
        config.height = max(2, Int(size.height * scale))
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(10, AppSettings.shared.frameRate)))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.queueDepth = 5
        config.scalesToFit = true
        config.ignoreShadowsSingleWindow = true
        config.backgroundColor = CGColor.clear
        return config
    }

    private func updateStreamConfiguration() {
        guard let stream, let filter else { return }
        stream.updateConfiguration(makeConfiguration(filter: filter)) { _ in }
    }

    // MARK: Settings

    func applySettings() {
        let s = AppSettings.shared
        panel.surfaceView.applyStyle(borderEnabled: s.showBorder,
                                     color: s.borderColor,
                                     width: CGFloat(s.borderWidth),
                                     radius: CGFloat(s.cornerRadius),
                                     badgeEnabled: s.showBadge)
        panel.level = s.floatLevel.windowLevel
        var behavior: NSWindow.CollectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        if s.followAcrossSpaces { behavior.insert(.canJoinAllSpaces) }
        panel.collectionBehavior = behavior
        if mode == .mirror { panel.alphaValue = CGFloat(s.inactiveOpacity) }
    }

    func frameRateChanged() { updateStreamConfiguration() }

    // MARK: State

    /// Re-evaluates where the overlay should be and whether it should be visible.
    /// `onScreenIDs` is the set of windows currently visible on this Space.
    func refresh(allHidden: Bool, onScreenIDs: Set<CGWindowID>, frontmostPID: pid_t?) {
        guard !stopped else { return }
        syncFrame()

        let settings = AppSettings.shared
        let appHidden = NSRunningApplication(processIdentifier: pid)?.isHidden ?? false
        let onThisSpace = onScreenIDs.contains(windowID)
        let isFocused = frontmostPID == pid && AX.focusedWindow(of: pid).flatMap(AX.windowID(of:)) == windowID

        let newMode: OverlayMode
        if allHidden || appHidden || AX.isMinimized(element) || AX.isFullScreen(element) {
            // A full-screen window has a Space of its own; a copy of it would cover everything.
            newMode = .hidden
        } else if !onThisSpace && !settings.followAcrossSpaces {
            newMode = .hidden
        } else if isFocused || Date() < focusingUntil {
            newMode = (settings.showBorder && settings.borderWhileFocused && !isMoving) ? .border : .hidden
        } else {
            newMode = .mirror
        }
        setMode(newMode)
        if newMode == .mirror { updateWindowControls() }
    }

    /// Draws the window's own buttons over macOS's "being shared" badge in the copy.
    private func updateWindowControls() {
        if buttonFrames.count != 3 { buttonFrames = AX.windowButtonFrames(of: element) }
        panel.surfaceView.setWindowControls(badge: sharingBadgeFrame(), buttons: buttonFrames)
    }

    /// The small "being shared" badge macOS 26 puts where the window's buttons were,
    /// relative to the window's top-left corner. It is its own little window.
    private func sharingBadgeFrame() -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenAboveWindow], windowID) as? [[String: Any]] else {
            return nil
        }
        for info in list {
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: boundsDict),
                  r.width < 140, r.height < 40,
                  lastAXFrame.contains(CGPoint(x: r.midX, y: r.midY)),
                  r.minY - lastAXFrame.minY < 40 else { continue }
            return r.offsetBy(dx: -lastAXFrame.minX, dy: -lastAXFrame.minY)
        }
        return nil
    }

    private func setMode(_ newMode: OverlayMode) {
        let opacity = CGFloat(AppSettings.shared.inactiveOpacity)
        if newMode != mode || newMode == .mirror {
            panel.apply(mode: newMode, opacity: opacity)
        }
        if newMode != mode { Log.debug("window \(windowID) now \(newMode)") }
        mode = newMode
        wantsCapture = newMode == .mirror
        updateCapture()
    }

    private func syncFrame() {
        guard let axFrame = AX.frame(of: element) else { return }
        if axFrame != lastAXFrame {
            let sizeChanged = axFrame.size != lastAXFrame.size
            lastAXFrame = axFrame
            panel.setFrame(AX.cocoaRect(fromAX: axFrame), display: true)
            if sizeChanged { scheduleResize() }
        } else if panel.frame != AX.cocoaRect(fromAX: axFrame) {
            panel.setFrame(AX.cocoaRect(fromAX: axFrame), display: true)
        }
    }

    private func scheduleResize() {
        resizeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.lastAXFrame.size != self.capturedSize else { return }
            self.updateStreamConfiguration()
        }
        resizeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    // MARK: Focus

    /// Brings the real window forward. With `clickAt` (global, top-left origin), the
    /// click that landed on the copy is then passed on to the real window, so the
    /// first click already works: the close button closes, a button presses.
    func focusRealWindow(clickAt point: CGPoint? = nil) {
        focusingUntil = Date().addingTimeInterval(0.8)
        // Hide the copy right away so the real window takes over without a double image,
        // and so the copy can't catch the passed-on click.
        setMode(AppSettings.shared.showBorder && AppSettings.shared.borderWhileFocused ? .border : .hidden)
        AX.focus(window: element, pid: pid)
        if let point { passClick(at: point, attempt: 0) }
        for delay in [0.08, 0.25, 0.85] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { PinManager.shared.refreshAll() }
        }
    }

    /// Clicks only once the real window is the one under the pointer; never clicks
    /// whatever happens to be there instead.
    private func passClick(at point: CGPoint, attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            guard let self, !self.stopped else { return }
            let top = Mouse.windowID(at: point)
            if top == self.windowID {
                Log.debug("passing click on to window \(self.windowID) at \(point)")
                Mouse.click(at: point)
            } else if attempt < 20 {
                self.passClick(at: point, attempt: attempt + 1)
            } else {
                Log.debug("not passing click: window \(top.map(String.init) ?? "none") is on top at \(point)")
            }
        }
    }

    // MARK: Accessibility notifications

    private func installObserver() {
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, notification, refcon in
            guard let refcon else { return }
            let me = Unmanaged<PinnedWindow>.fromOpaque(refcon).takeUnretainedValue()
            me.handle(notification: notification as String)
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let observer = created else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in observedNotifications {
            AXObserverAddNotification(observer, element, name as CFString, refcon)
        }
        let app = AXUIElementCreateApplication(pid)
        AXObserverAddNotification(observer, app, kAXFocusedWindowChangedNotification as CFString, refcon)
        AXObserverAddNotification(observer, app, kAXApplicationHiddenNotification as CFString, refcon)
        AXObserverAddNotification(observer, app, kAXApplicationShownNotification as CFString, refcon)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        self.observer = observer
    }

    private func removeObserver() {
        guard let observer else { return }
        for name in observedNotifications {
            AXObserverRemoveNotification(observer, element, name as CFString)
        }
        let app = AXUIElementCreateApplication(pid)
        AXObserverRemoveNotification(observer, app, kAXFocusedWindowChangedNotification as CFString)
        AXObserverRemoveNotification(observer, app, kAXApplicationHiddenNotification as CFString)
        AXObserverRemoveNotification(observer, app, kAXApplicationShownNotification as CFString)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        self.observer = nil
    }

    private func handle(notification: String) {
        guard !stopped else { return }
        switch notification {
        case kAXUIElementDestroyedNotification:
            onGone?(self)
        case kAXMovedNotification, kAXResizedNotification:
            if mode == .border || mode == .hidden {
                // The real window is being dragged: hide the outline until it settles,
                // so it never lags behind.
                isMoving = true
                if mode == .border { setMode(.hidden) }
                settleWork?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    self?.isMoving = false
                    PinManager.shared.refreshAll()
                }
                settleWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
            }
            syncFrame()
        case kAXTitleChangedNotification:
            let newTitle = AX.title(of: element)
            if newTitle != title {
                title = newTitle
                onTitleChange?()
            }
        default:
            PinManager.shared.refreshAll()
        }
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid else { return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let info = attachments.first,
              let statusRaw = info[SCStreamFrameInfo.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRaw),
              status == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer,
              let surfaceRef = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue()
        else { return }
        let surface = unsafeBitCast(surfaceRef, to: IOSurface.self)
        panel.surfaceView.display(surface: surface)
    }

    // MARK: SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            // Only the current stream matters; a paused one may report its stop late.
            guard let self, !self.stopped, stream === self.stream else { return }
            Log.debug("stream of window \(self.windowID) stopped: \(error)")
            // "Stop Sharing" in macOS's menu ends the pin; anything else means the
            // window went away.
            let stoppedByPerson = (error as NSError).code == SCStreamError.Code.userStopped.rawValue
            PinManager.shared.unpin(windowID: self.windowID, reason: stoppedByPerson ? "Unpinned" : "Window closed")
        }
    }

    // MARK: OverlayDelegate

    func overlayClicked(at point: NSPoint) { focusRealWindow(clickAt: AX.globalPoint(fromCocoa: point)) }

    func overlayActivated() { focusRealWindow() }

    func overlayDragBegan() {
        syncFrame()
        dragOrigin = lastAXFrame.origin
    }

    func overlayDragged(by total: CGSize) {
        guard let origin = dragOrigin else { return }
        // AppKit's y grows upward, Accessibility's grows downward.
        let newOrigin = CGPoint(x: origin.x + total.width, y: origin.y - total.height)
        guard newOrigin != lastAXFrame.origin else { return }
        lastAXFrame.origin = newOrigin
        panel.setFrame(AX.cocoaRect(fromAX: lastAXFrame), display: true)
        AX.setPosition(of: element, to: newOrigin)
    }

    func overlayDragEnded() {
        dragOrigin = nil
        Log.debug("window \(windowID) dragged to \(AX.frame(of: element).map { "\($0.origin)" } ?? "?")")
        PinManager.shared.refreshAll()
    }

    func overlayRequestsUnpin() { PinManager.shared.unpin(windowID: windowID) }

    func overlayMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem(title: "Bring to Front", symbol: "macwindow") { [weak self] in
            self?.focusRealWindow()
        })
        menu.addItem(ClosureMenuItem(title: "Unpin", symbol: "pin.slash") { [weak self] in
            guard let self else { return }
            PinManager.shared.unpin(windowID: self.windowID)
        })
        menu.addItem(.separator())
        let opacity = NSMenuItem(title: "Opacity in Background", action: nil, keyEquivalent: "")
        opacity.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: nil)
        let sub = NSMenu()
        for value in [1.0, 0.85, 0.7, 0.5, 0.35] {
            let item = ClosureMenuItem(title: "\(Int(value * 100))%", symbol: nil) {
                AppSettings.shared.inactiveOpacity = value
            }
            item.state = abs(AppSettings.shared.inactiveOpacity - value) < 0.01 ? .on : .off
            sub.addItem(item)
        }
        opacity.submenu = sub
        menu.addItem(opacity)
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: "PinTop Settings…", symbol: "gearshape") {
            SettingsWindowController.shared.show(page: .general)
        })
        return menu
    }
}

/// NSMenuItem that runs a closure. Keeps menu code short.
final class ClosureMenuItem: NSMenuItem {
    private var handler: (() -> Void)?

    convenience init(title: String, symbol: String?, keyEquivalent: String = "", handler: @escaping () -> Void) {
        self.init(title: title, action: #selector(ClosureMenuItem.run), keyEquivalent: keyEquivalent)
        self.handler = handler
        self.target = self
        if let symbol {
            self.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
    }

    @objc private func run() { handler?() }
}
