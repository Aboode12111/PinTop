import AppKit
import SwiftUI

struct AboutPage: View {
    @EnvironmentObject var nav: SettingsNavigation
    @State private var spin = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Version \(v) (\(b))"
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Group {
                    if let icon = NSApp.applicationIconImage {
                        Image(nsImage: icon).resizable().frame(width: 96, height: 96)
                    } else {
                        BrandTile(size: 80)
                    }
                }
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(.spring(response: 0.9, dampingFraction: 0.6), value: spin)
                .onTapGesture { spin.toggle() }
                .help("Click me")

                Text("PinTop").font(.system(size: 24, weight: .bold))
                Text(version).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.orange.opacity(0.14), Theme.pink.opacity(0.10)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )

            SectionLabel("How it works")
                .frame(maxWidth: .infinity, alignment: .leading)
            Card {
                fact("camera.metering.center.weighted", .pink, "A live copy floats on top",
                     "macOS doesn't let apps change other apps' windows directly, so PinTop shows a live, full-quality copy above everything.")
                RowDivider()
                fact("cursorarrow.click.2", .blue, "Click it to use it",
                     "Clicking the floating copy brings the real window forward. Drag its title bar to move it.")
                RowDivider()
                fact("pin.slash.fill", .gray, "Unpins itself",
                     "Close the window or quit the app and PinTop lets go automatically.")
            }

            HStack(spacing: 10) {
                Button {
                    nav.page = .shortcuts
                } label: { Label("Shortcuts", systemImage: "command") }
                Button {
                    nav.page = .permissions
                } label: { Label("Permissions", systemImage: "lock.shield") }
                Spacer()
                Button(role: .destructive) {
                    NSApp.terminate(nil)
                } label: { Label("Quit PinTop", systemImage: "power") }
            }
        }
    }

    private func fact(_ symbol: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        SettingRow(symbol: symbol, color: color, title: title, subtitle: detail) { EmptyView() }
    }
}
