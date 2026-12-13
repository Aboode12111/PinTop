import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Theme

enum Theme {
    static let orange = Color(hex: "#FF8A3D")
    static let pink = Color(hex: "#FF3D77")
    static let brand = LinearGradient(colors: [orange, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let cardFill = Color.primary.opacity(0.045)
    static let cardStroke = Color.primary.opacity(0.08)
}

extension Color {
    init(hex: String) {
        self.init(nsColor: NSColor(hex: hex) ?? .systemOrange)
    }
}

// MARK: - Building blocks

/// Rounded colored square with a white SF Symbol, like System Settings.
struct IconTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 26

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(color.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .shadow(color: color.opacity(0.25), radius: 2, y: 1)
    }
}

struct BrandTile: View {
    var size: CGFloat = 34
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Theme.brand)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "pin.fill")
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(35))
            )
            .shadow(color: Theme.pink.opacity(0.35), radius: size * 0.18, y: size * 0.06)
    }
}

struct PageHeader: View {
    let page: SettingsPage

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: page.symbol, color: page.color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(page.title)
                    .font(.system(size: 22, weight: .bold))
                Text(page.subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.bottom, 6)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
            .padding(.top, 6)
    }
}

/// A grouped card of rows.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.cardStroke))
    }
}

struct RowDivider: View {
    var body: some View {
        Divider().padding(.leading, 52)
    }
}

/// Icon + title + subtitle on the left, any control on the right.
struct SettingRow<Trailing: View>: View {
    let symbol: String
    let color: Color
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

struct ToggleRow: View {
    let symbol: String
    let color: Color
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(symbol: symbol, color: color, title: title, subtitle: subtitle) {
            Toggle("", isOn: $isOn.animation(.easeInOut(duration: 0.2)))
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
    }
}

/// Little colored capsule, e.g. "Allowed" / "Needed".
struct StatusPill: View {
    let text: String
    let symbol: String
    let color: Color
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold))
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(color.opacity(0.14), in: Capsule())
    }
}

/// A primary button filled with the brand gradient.
struct BrandButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.brand, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .shadow(color: Theme.pink.opacity(configuration.isPressed ? 0.1 : 0.3), radius: 6, y: 2)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Keycaps

struct Keycap: View {
    let text: String
    var size: CGFloat = 13
    var highlighted = false

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .foregroundStyle(highlighted ? Color.white : Color.primary)
            .frame(minWidth: size * 1.9, minHeight: size * 1.9)
            .padding(.horizontal, text.count > 1 ? size * 0.45 : 0)
            .background(
                RoundedRectangle(cornerRadius: size * 0.42, style: .continuous)
                    .fill(highlighted ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color(nsColor: .controlBackgroundColor)))
                    .shadow(color: .black.opacity(0.18), radius: 0, y: size * 0.1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.42, style: .continuous)
                    .strokeBorder(Color.primary.opacity(highlighted ? 0 : 0.14))
            )
    }
}

struct KeycapRow: View {
    let keys: [String]
    var size: CGFloat = 13
    var highlighted = false
    var body: some View {
        HStack(spacing: size * 0.3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Keycap(text: key, size: size, highlighted: highlighted)
            }
        }
    }
}

// MARK: - Shortcut recorder

/// Click, then press a key combination. Esc cancels, ⌫ clears.
struct ShortcutRecorder: View {
    let action: ShortcutAction
    @EnvironmentObject var settings: AppSettings

    @State private var recording = false
    @State private var liveModifiers: NSEvent.ModifierFlags = []
    @State private var monitor: Any?
    @State private var message: String?
    @State private var hovering = false
    @State private var shake: CGFloat = 0

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                if settings.shortcut(for: action) != nil, !recording, hovering {
                    Button {
                        settings.setShortcut(nil, for: action)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Remove shortcut")
                    .transition(.opacity.combined(with: .scale))
                }
                Button(action: toggle) { field }
                    .buttonStyle(.plain)
                    .modifier(ShakeEffect(amount: shake))
            }
            if let message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .transition(.opacity)
            } else if HotKeyCenter.shared.failedActions.contains(action), !recording {
                Text("Another app is using this shortcut")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .onDisappear { stop() }
    }

    private var field: some View {
        HStack(spacing: 4) {
            if recording {
                let mods = KeyShortcut.symbols(for: liveModifiers)
                if mods.isEmpty {
                    Image(systemName: "record.circle")
                        .foregroundStyle(Theme.pink)
                        .symbolEffect(.pulse, options: .repeating)
                    Text("Type shortcut…")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                } else {
                    KeycapRow(keys: mods + ["…"], size: 11.5, highlighted: true)
                }
            } else if let shortcut = settings.shortcut(for: action) {
                KeycapRow(keys: shortcut.keycaps, size: 11.5)
            } else {
                Text("Click to set")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 132, minHeight: 30)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(recording ? Theme.pink.opacity(0.08) : Color.primary.opacity(hovering ? 0.07 : 0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(recording ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.primary.opacity(0.1)),
                              lineWidth: recording ? 2 : 1)
        )
        .contentShape(Rectangle())
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: recording)
        .help(recording ? "Press Esc to cancel, Delete to clear" : "Click to record a new shortcut")
    }

    private func toggle() {
        recording ? stop() : start()
    }

    private func start() {
        message = nil
        recording = true
        liveModifiers = []
        HotKeyCenter.shared.isPaused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            handle(event)
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            HotKeyCenter.shared.isPaused = false
        }
        liveModifiers = []
    }

    private func handle(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.type == .flagsChanged {
            withAnimation(.easeOut(duration: 0.1)) { liveModifiers = mods }
            return
        }
        if mods.isEmpty && Int(event.keyCode) == kVK_Escape {
            stop()
            return
        }
        if mods.isEmpty && (Int(event.keyCode) == kVK_Delete || Int(event.keyCode) == kVK_ForwardDelete) {
            settings.setShortcut(nil, for: action)
            stop()
            return
        }
        guard let shortcut = KeyShortcut(event: event) else { return }
        guard shortcut.isValidGlobalHotKey else {
            withAnimation { message = "Include ⌘ or ⌃ — macOS needs one of them" }
            withAnimation(.linear(duration: 0.35)) { shake += 1 }
            return
        }
        withAnimation { message = nil }
        settings.setShortcut(shortcut, for: action)
        stop()
    }
}

struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(amount * .pi * 4), y: 0))
    }
}

// MARK: - AppKit bridges

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .sidebar
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .followsWindowActiveState
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}
