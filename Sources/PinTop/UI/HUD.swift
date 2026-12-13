import AppKit
import SwiftUI

/// The small floating toast that confirms pin / unpin, near the top of the screen.
final class HUD {
    static let shared = HUD()

    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private let model = HUDModel()

    private init() {}

    func show(icon: NSImage? = nil, symbol: String, title: String, subtitle: String?, tint: NSColor) {
        guard AppSettings.shared.showHUD else { return }
        model.icon = icon
        model.symbol = symbol
        model.title = title
        model.subtitle = subtitle
        model.tint = Color(nsColor: tint)
        model.pulse += 1

        let panel = self.panel ?? makePanel()
        self.panel = panel
        position(panel)
        if !panel.isVisible || panel.alphaValue < 1 {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                panel.animator().alphaValue = 1
            }
        }
        model.visible = true

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private func hide() {
        guard let panel else { return }
        model.visible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.model.visible == false else { return }
            self.panel?.orderOut(nil)
        })
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 90),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: HUDView(model: model))
        host.frame = panel.contentLayoutRect
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        return panel
    }

    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.maxY - size.height - 12))
    }
}

final class HUDModel: ObservableObject {
    @Published var icon: NSImage?
    @Published var symbol = "pin.fill"
    @Published var title = ""
    @Published var subtitle: String?
    @Published var tint: Color = .orange
    @Published var visible = false
    @Published var pulse = 0
}

struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if let icon = model.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 34, height: 34)
                } else {
                    Circle()
                        .fill(model.tint.gradient)
                        .frame(width: 34, height: 34)
                        .overlay(
                            Image(systemName: model.symbol)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                        )
                }
                if model.icon != nil {
                    Circle()
                        .fill(model.tint.gradient)
                        .frame(width: 18, height: 18)
                        .overlay(
                            Image(systemName: model.symbol)
                                .font(.system(size: 8.5, weight: .heavy))
                                .foregroundStyle(.white)
                        )
                        .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 1.5))
                        .offset(x: 4, y: 4)
                }
            }
            .scaleEffect(model.visible ? 1 : 0.6)
            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: model.pulse)

            VStack(alignment: .leading, spacing: 2) {
                Text(model.title)
                    .font(.system(size: 13.5, weight: .semibold))
                if let subtitle = model.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: 300, alignment: .leading)
        }
        .padding(.leading, 12)
        .padding(.trailing, 20)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
        .scaleEffect(model.visible ? 1 : 0.92)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: model.visible)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
