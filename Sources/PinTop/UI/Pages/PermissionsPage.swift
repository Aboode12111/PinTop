import AppKit
import SwiftUI

struct PermissionsPage: View {
    @State private var accessibility = Permissions.hasAccessibility
    @State private var screen = Permissions.hasScreenRecording
    @State private var askedForScreen = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var grantedCount: Int { (accessibility ? 1 : 0) + (screen ? 1 : 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            progress

            PermissionCard(
                step: 1,
                symbol: "accessibility",
                color: .blue,
                title: "Accessibility",
                why: "Lets PinTop find the window you're using, follow it when it moves, and bring it forward when you click.",
                granted: accessibility,
                actionTitle: "Allow Accessibility…",
                action: { Permissions.requestAccessibility() },
                openSettings: { Permissions.openAccessibilitySettings() }
            )

            PermissionCard(
                step: 2,
                symbol: "rectangle.dashed.badge.record",
                color: .pink,
                title: "Screen Recording",
                why: "Lets PinTop draw a live copy of the pinned window above other apps. Nothing is saved or sent anywhere.",
                granted: screen,
                actionTitle: "Allow Screen Recording…",
                action: {
                    askedForScreen = true
                    Permissions.requestScreenRecording()
                },
                openSettings: { Permissions.openScreenRecordingSettings() }
            )

            if askedForScreen && !screen {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Switched it on already?")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("macOS applies Screen Recording after PinTop restarts.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Restart PinTop") { Permissions.relaunch() }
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
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: grantedCount)
        .animation(.easeOut(duration: 0.2), value: askedForScreen)
        .onReceive(tick) { _ in
            let a = Permissions.hasAccessibility
            let s = Permissions.hasScreenRecording
            if a != accessibility { accessibility = a }
            if s != screen { screen = s }
        }
    }

    private var progress: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(grantedCount) / 2)
                    .stroke(grantedCount == 2 ? AnyShapeStyle(Color.green) : AnyShapeStyle(Theme.brand),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if grantedCount == 2 {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text("\(grantedCount)/2")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(grantedCount == 2 ? "You're all set" : "Almost ready")
                    .font(.system(size: 15, weight: .semibold))
                Text(grantedCount == 2
                     ? "Click any window and press your pin shortcut."
                     : "Turn on PinTop in the two places below. It takes about 20 seconds.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(grantedCount == 2 ? Color.green.opacity(0.1) : Theme.orange.opacity(0.08))
        )
    }
}

struct PermissionCard: View {
    let step: Int
    let symbol: String
    let color: Color
    let title: String
    let why: String
    let granted: Bool
    let actionTitle: String
    let action: () -> Void
    let openSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: symbol, color: color, size: 38)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Step \(step)")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    if granted {
                        StatusPill(text: "Allowed", symbol: "checkmark", color: .green)
                            .transition(.scale.combined(with: .opacity))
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
