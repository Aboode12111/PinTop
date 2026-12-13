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
    func overlayDragged(by delta: CGSize)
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
        }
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
    }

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
        dragStart = NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let now = NSEvent.mouseLocation
        let delta = CGSize(width: now.x - start.x, height: now.y - start.y)
        guard didDrag || abs(delta.width) > 3 || abs(delta.height) > 3 else { return }
        didDrag = true
        guard downInTitleBar else { return }
        dragStart = now
        delegate?.overlayDragged(by: delta)
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragStart = nil; didDrag = false }
        guard dragStart != nil else { return }
        if !didDrag {
            delegate?.overlayClicked(at: NSEvent.mouseLocation)
        } else if downInTitleBar {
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
