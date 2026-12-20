import AppKit
import SwiftUI

struct PermissionsPage: View {
    @State private var accessibility = Permissions.hasAccessibility
    @State private var screen = Permissions.hasScreenRecording
    @State private var askedForScreen = false
    @State private var askedForAccessibility = false
    @ObservedObject private var watcher = AccessibilityWatcher.shared
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// Only Accessibility is required; Screen Recording just makes pinning instant.
    private var ready: Bool { accessibility }

    /// What to tell someone who switched a permission on but PinTop can't use it yet.
    private var restartHint: (title: String, detail: String)? {
        if watcher.needsRestart && !accessibility {
            return ("Accessibility is on", "Restart PinTop to start using it.")
        }
        if askedForAccessibility && !accessibility {
            return ("Switched it on already?",
                    "PinTop notices in a few seconds. If it still says Needed, select PinTop in the list, click the minus button, then click Allow Accessibility again.")
        }
        if askedForScreen && !screen {
            return ("Switched it on already?", "macOS applies Screen Recording after PinTop restarts.")
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            progress

            PermissionCard(
                label: "Required",
                symbol: "accessibility",
                color: .blue,
                title: "Accessibility",
                why: "Lets PinTop find the window you're using, follow it when it moves, and bring it forward when you click.",
                granted: accessibility,
                actionTitle: "Allow Accessibility…",
                action: {
                    askedForAccessibility = true
                    Permissions.requestAccessibility()
                },
                openSettings: { Permissions.openAccessibilitySettings() }
            )

            PermissionCard(
                label: "Optional",
                symbol: "rectangle.dashed.badge.record",
                color: .pink,
                title: "Screen Recording",
                why: "Lets the shortcut pin the window you're using right away. Without it, you choose the window in macOS's own window picker each time. Nothing is ever saved or sent anywhere.",
                granted: screen,
                optional: true,
                actionTitle: "Allow Screen Recording…",
                action: {
                    askedForScreen = true
                    Permissions.requestScreenRecording()
                },
                openSettings: { Permissions.openScreenRecordingSettings() }
            )

            if let hint = restartHint {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hint.title)
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(hint.detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Restart PinTop") { watcher.restartNow() }
                }
                .padding(12)
                .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.secondary)
                Text("PinTop runs fully on your Mac. It has no network code and never stores what it shows.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: ready)
        .animation(.easeOut(duration: 0.2), value: askedForScreen)
        .animation(.easeOut(duration: 0.2), value: askedForAccessibility)
        .animation(.easeOut(duration: 0.2), value: watcher.needsRestart)
        .onReceive(tick) { _ in
            let a = Permissions.hasAccessibility
            let s = Permissions.hasScreenRecording
            if a != accessibility {
                Log.debug("accessibility now \(a)")
                accessibility = a
            }
            if s != screen { screen = s }
        }
    }

    private var progress: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: ready ? 1 : 0.08)
                    .stroke(ready ? AnyShapeStyle(Color.green) : AnyShapeStyle(Theme.brand),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: ready ? "checkmark" : "lock.fill")
                    .font(.system(size: ready ? 16 : 14, weight: .bold))
                    .foregroundStyle(ready ? AnyShapeStyle(Color.green) : AnyShapeStyle(Theme.brand))
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(ready ? "You're all set" : "One step to go")
                    .font(.system(size: 15, weight: .semibold))
                Text(!ready
                     ? "Click Allow Accessibility, then switch PinTop on. After each update, macOS asks for this again."
                     : screen
                     ? "Click any window and press your pin shortcut."
                     : "Press your pin shortcut, then pick the window in macOS's picker.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ready ? Color.green.opacity(0.1) : Theme.orange.opacity(0.08))
        )
    }
}

struct PermissionCard: View {
    let label: String
    let symbol: String
    let color: Color
    let title: String
    let why: String
    let granted: Bool
    var optional = false
    let actionTitle: String
    let action: () -> Void
    let openSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: symbol, color: color, size: 38)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(label)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    if granted {
                        StatusPill(text: "Allowed", symbol: "checkmark", color: .green)
                            .transition(.scale.combined(with: .opacity))
                    } else if optional {
                        StatusPill(text: "Off", symbol: "minus", color: .gray)
                    } else {
                        StatusPill(text: "Needed", symbol: "exclamationmark", color: .orange)
                    }
                }
                Text(why)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if granted {
                        Button("Open in System Settings", action: openSettings)
                            .controlSize(.small)
                    } else if optional {
                        Button(actionTitle, action: action)
                            .controlSize(.small)
                        Text("Then switch PinTop on in the list.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        Button(actionTitle, action: action)
                            .buttonStyle(BrandButtonStyle())
                        Text("Then switch PinTop on in the list.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(granted ? Color.green.opacity(0.35) : Theme.cardStroke)
        )
    }
}
