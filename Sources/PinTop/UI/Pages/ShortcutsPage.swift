import AppKit
import SwiftUI

struct ShortcutsPage: View {
    @EnvironmentObject var settings: AppSettings
    @State private var tried = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            hero

            SectionLabel("Global shortcuts")
            Card {
                ForEach(Array(ShortcutAction.allCases.enumerated()), id: \.element) { index, action in
                    if index > 0 { RowDivider() }
                    SettingRow(symbol: action.symbol, color: color(for: action),
                               title: action.title, subtitle: action.subtitle) {
                        ShortcutRecorder(action: action)
                    }
                }
            }

            HStack(alignment: .top, spacing: 10) {
                tip(symbol: "keyboard", text: "Click a shortcut, then press new keys. Esc cancels, Delete clears it.")
                tip(symbol: "exclamationmark.bubble", text: "Use ⌘ or ⌃ in each shortcut. macOS ignores ones made of only ⌥ and ⇧.")
            }
            .padding(.top, 4)

            HStack {
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.3)) { settings.resetShortcuts() }
                } label: {
                    Label("Restore Defaults", systemImage: "arrow.counterclockwise")
                }
                .controlSize(.regular)
            }
            .padding(.top, 4)
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            if let s = settings.shortcut(for: .togglePin) {
                KeycapRow(keys: s.keycaps, size: 22, highlighted: true)
                    .shadow(color: Theme.pink.opacity(0.25), radius: 12, y: 6)
                    .scaleEffect(tried ? 1.06 : 1)
                    .animation(.spring(response: 0.25, dampingFraction: 0.5), value: tried)
            } else {
                Text("No pin shortcut yet")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 3) {
                Text("Your pin key")
                    .font(.system(size: 14, weight: .semibold))
                Text(Permissions.hasScreenRecording
                     ? "Click any window, then press it. That window now floats above everything else."
                     : "Press it, then pick the window in macOS's picker. That window now floats above everything else.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.orange.opacity(0.14), Theme.pink.opacity(0.12)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                // Soft dotted texture
                Canvas { ctx, size in
                    let step: CGFloat = 14
                    var y: CGFloat = 7
                    while y < size.height {
                        var x: CGFloat = 7
                        while x < size.width {
                            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.6, height: 1.6)),
                                     with: .color(.primary.opacity(0.07)))
                            x += step
                        }
                        y += step
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.pink.opacity(0.2)))
        .onHover { tried = $0 }
    }

    private func tip(symbol: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func color(for action: ShortcutAction) -> Color {
        switch action {
        case .togglePin: return Theme.orange
        case .unpinAll: return .red
        case .toggleVisibility: return .blue
        }
    }
}
