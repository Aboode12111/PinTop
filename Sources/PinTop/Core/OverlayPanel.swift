import AppKit
import QuartzCore

enum OverlayMode: Equatable {
    /// Nothing shown.
    case hidden
    /// The live copy of the window floats on top and catches clicks.
    case mirror
    /// You are using the real window; only the colored outline is drawn, clicks pass through.
    case border
}

protocol OverlayDelegate: AnyObject {
    /// A click on the copy (mouse down and up without dragging). `point` is in
    /// screen coordinates (AppKit, bottom-left origin).
    func overlayClicked(at point: NSPoint)
    /// The copy's content was dragged: bring the real window forward, nothing else.
    func overlayActivated()
    /// Dragging the copy by its title bar: began, moved (total distance since the
    /// mouse went down, AppKit units), ended.
    func overlayDragBegan()
    func overlayDragged(by total: CGSize)
    func overlayDragEnded()
    func overlayRequestsUnpin()
    func overlayMenu() -> NSMenu
}

/// A borderless, non-activating panel that sits exactly over the pinned window.
final class OverlayPanel: NSPanel {
    let surfaceView = OverlaySurfaceView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))

    convenience init(frame: NSRect) {
        self.init(contentRect: frame,
                  styleMask: [.borderless, .nonactivatingPanel],
                  backing: .buffered,
                  defer: false)
        surfaceView.frame = NSRect(origin: .zero, size: frame.size)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isMovable = false
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        contentView = surfaceView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func apply(mode: OverlayMode, opacity: CGFloat) {
        switch mode {
        case .hidden:
            orderOut(nil)
        case .mirror:
            surfaceView.showsContent = true
            ignoresMouseEvents = false
            hasShadow = true
            alphaValue = opacity
            if !isVisible { orderFrontRegardless() }
            invalidateShadow()
        case .border:
            surfaceView.showsContent = false
            ignoresMouseEvents = true
            hasShadow = false
            alphaValue = 1
            if !isVisible { orderFrontRegardless() }
            invalidateShadow()
        }
    }
}

/// Draws the captured frames plus the outline and the pin badge.
final class OverlaySurfaceView: NSView {
    weak var delegate: OverlayDelegate?

    private let contentLayer = CALayer()
    private let borderLayer = CALayer()
    private let badge = PinBadgeView(frame: NSRect(x: 0, y: 0, width: 22, height: 22))

    private var dragStart: NSPoint?
    private var didDrag = false
    private static let titleBarHeight: CGFloat = 30

    var showsContent = true {
        didSet {
            contentLayer.isHidden = !showsContent
            badge.isHidden = !showsContent || !badgeEnabled
            controlsLayer.isHidden = !showsContent || controlsRect == nil
        }
    }

    // While a window is streamed, macOS 26 swaps its close, minimize and zoom buttons
    // for a "being shared" badge. The copy draws the usual buttons back over it.
    private let controlsLayer = CALayer()
    private let buttonLayers = [CALayer(), CALayer(), CALayer()]
    private var controlsRect: CGRect?
    private var controlsInput: (badge: CGRect, buttons: [CGRect])?
    private var controlsSize: CGSize = .zero
    private var controlsDark = false
    private var framesSinceSample = 0
    private var hoverArea: NSTrackingArea?
    private var hoveringControls = false {
        didSet { if hoveringControls != oldValue { updateButtonColors() } }
    }

    private var badgeEnabled = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        let noAnimations: [String: CAAction] = [
            "contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "frame": NSNull(),
            "hidden": NSNull(), "borderColor": NSNull(), "borderWidth": NSNull(),
            "cornerRadius": NSNull(), "opacity": NSNull()
        ]
        contentLayer.actions = noAnimations
        contentLayer.contentsGravity = .resizeAspect
        contentLayer.masksToBounds = true
        contentLayer.cornerCurve = .continuous
        layer?.addSublayer(contentLayer)

        controlsLayer.actions = noAnimations
        controlsLayer.isHidden = true
        controlsLayer.cornerCurve = .continuous
        for button in buttonLayers {
            button.actions = noAnimations
            controlsLayer.addSublayer(button)
        }
        layer?.addSublayer(controlsLayer)

        borderLayer.actions = noAnimations
        borderLayer.cornerCurve = .continuous
        borderLayer.backgroundColor = NSColor.clear.cgColor
        layer?.addSublayer(borderLayer)

        badge.autoresizingMask = [.minXMargin, .minYMargin]
        badge.onClick = { [weak self] in self?.delegate?.overlayRequestsUnpin() }
        addSubview(badge)
        layoutBadge()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func display(surface: IOSurface) {
        contentLayer.contents = surface
        if let rect = controlsRect {
            if framesSinceSample == 0 { sampleTitleBarColor(surface, near: rect) }
            framesSinceSample = (framesSinceSample + 1) % 15
        }
    }

    /// `badge` and `buttons` are relative to the window's top-left corner.
    /// No badge: macOS shows the real buttons, so nothing is drawn.
    func setWindowControls(badge: CGRect?, buttons: [CGRect]) {
        guard let badge, buttons.count == 3, bounds.height > 0 else {
            controlsInput = nil
            if controlsRect != nil {
                controlsRect = nil
                controlsLayer.isHidden = true
                hoveringControls = false
            }
            return
        }
        controlsInput = (badge, buttons)
        controlsSize = bounds.size
        let height = bounds.height
        func flipped(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height) }
        let cover = buttons.reduce(flipped(badge)) { $0.union(flipped($1)) }.insetBy(dx: -2, dy: -2)
        let isNew = controlsRect == nil
        controlsRect = cover
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        controlsLayer.frame = cover
        controlsLayer.cornerRadius = cover.height / 2
        for (layer, button) in zip(buttonLayers, buttons.map(flipped)) {
            let d: CGFloat = min(13, button.width, button.height)
            layer.frame = CGRect(x: button.midX - d / 2 - cover.minX, y: button.midY - d / 2 - cover.minY, width: d, height: d)
            layer.cornerRadius = d / 2
        }
        controlsLayer.isHidden = !showsContent
        CATransaction.commit()
        if isNew {
            framesSinceSample = 0
            if let surface = contentLayer.contents as? IOSurface { sampleTitleBarColor(surface, near: cover) }
            updateButtonColors()
        }
    }

    /// Fills the cover with the title bar's own color, read from the copy just
    /// right of the badge.
    private func sampleTitleBarColor(_ surface: IOSurface, near rect: CGRect) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let sx = CGFloat(surface.width) / bounds.width
        let sy = CGFloat(surface.height) / bounds.height
        let px = Int((rect.maxX + 3) * sx)
        let py = Int((bounds.height - rect.midY) * sy)
        guard px >= 0, py >= 0, px < surface.width, py < surface.height else { return }
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        let pixel = surface.baseAddress.advanced(by: py * surface.bytesPerRow + px * 4)
            .assumingMemoryBound(to: UInt8.self)
        let b = CGFloat(pixel[0]) / 255, g = CGFloat(pixel[1]) / 255, r = CGFloat(pixel[2]) / 255
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        controlsLayer.backgroundColor = CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
        CATransaction.commit()
        let dark = 0.299 * r + 0.587 * g + 0.114 * b < 0.5
        if dark != controlsDark {
            controlsDark = dark
            updateButtonColors()
        }
    }

    private func updateButtonColors() {
        let colors: [CGColor]
        if hoveringControls {
            colors = [CGColor(srgbRed: 1.0, green: 0.37, blue: 0.34, alpha: 1),
                      CGColor(srgbRed: 1.0, green: 0.74, blue: 0.18, alpha: 1),
                      CGColor(srgbRed: 0.16, green: 0.78, blue: 0.25, alpha: 1)]
        } else {
            // Background windows show their buttons as plain grey dots.
            let grey = controlsDark ? CGColor(gray: 1, alpha: 0.22) : CGColor(gray: 0, alpha: 0.14)
            colors = [grey, grey, grey]
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (layer, color) in zip(buttonLayers, colors) { layer.backgroundColor = color }
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        hoveringControls = controlsRect?.contains(p) ?? false
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { hoveringControls = false }

    func applyStyle(borderEnabled: Bool, color: NSColor, width: CGFloat, radius: CGFloat, badgeEnabled: Bool) {
        self.badgeEnabled = badgeEnabled
        contentLayer.cornerRadius = radius
        borderLayer.cornerRadius = radius
        borderLayer.borderWidth = borderEnabled ? width : 0
        borderLayer.borderColor = color.cgColor
        badge.tint = color
        badge.isHidden = !showsContent || !badgeEnabled
    }

    override func layout() {
        super.layout()
        updateLayerFrames()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateLayerFrames()
    }

    private func updateLayerFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentLayer.frame = bounds
        borderLayer.frame = bounds
        CATransaction.commit()
        if let controlsInput, bounds.size != controlsSize {
            setWindowControls(badge: controlsInput.badge, buttons: controlsInput.buttons)
        }
        layoutBadge()
    }

    private func layoutBadge() {
        let size = badge.frame.size
        badge.setFrameOrigin(NSPoint(x: bounds.maxX - size.width - 8,
                                     y: bounds.maxY - size.height - 4))
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // A click is handled on mouse up, so it can be passed on to the real window
    // whole (its close button, a link, a text field...). Dragging the title bar
    // moves the window instead.
    private var downInTitleBar = false

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        didDrag = false
        downInTitleBar = p.y >= bounds.maxY - OverlaySurfaceView.titleBarHeight
        dragStart = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let now = NSEvent.mouseLocation
        let total = CGSize(width: now.x - start.x, height: now.y - start.y)
        guard didDrag || abs(total.width) > 3 || abs(total.height) > 3 else { return }
        if !didDrag {
            didDrag = true
            if downInTitleBar { delegate?.overlayDragBegan() }
        }
        guard downInTitleBar else { return }
        // Always measured from where the drag started, so the window stays exactly
        // under the pointer however many small moves there are.
        delegate?.overlayDragged(by: total)
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil; didDrag = false }
        guard let start = dragStart else { return }
        if !didDrag {
            delegate?.overlayClicked(at: NSEvent.mouseLocation)
        } else if downInTitleBar {
            let now = NSEvent.mouseLocation
            delegate?.overlayDragged(by: CGSize(width: now.x - start.x, height: now.y - start.y))
            delegate?.overlayDragEnded()
        } else {
            delegate?.overlayActivated()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = delegate?.overlayMenu() else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}

/// The little round pin in the corner of a pinned window. Hover turns it into an "unpin" button.
final class PinBadgeView: NSView {
    var onClick: (() -> Void)?
    var tint: NSColor = .systemOrange { didSet { needsDisplay = true } }
    private var hovering = false { didSet { needsDisplay = true } }
    private var tracking: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        toolTip = "Unpin this window"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self,
                                  userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
        (hovering ? NSColor.systemRed : tint).setFill()
        circle.fill()
        NSColor.white.withAlphaComponent(0.35).setStroke()
        circle.lineWidth = 1
        circle.stroke()

        let name = hovering ? "xmark" : "pin.fill"
        let config = NSImage.SymbolConfiguration(pointSize: 10, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        if let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) {
            let s = image.size
            let r = NSRect(x: bounds.midX - s.width / 2, y: bounds.midY - s.height / 2,
                           width: s.width, height: s.height)
            image.draw(in: r)
        }
    }
}
