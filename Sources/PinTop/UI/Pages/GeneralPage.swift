import AppKit
import SwiftUI

struct GeneralPage: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Startup")
            Card {
                ToggleRow(symbol: "power", color: .green,
                          title: "Open PinTop when you log in",
                          subtitle: "So your shortcut is always ready.",
                          isOn: Binding(get: { settings.launchAtLogin },
                                        set: { settings.launchAtLogin = $0 }))
                if let error = settings.launchAtLoginError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                RowDivider()
                ToggleRow(symbol: "menubar.rectangle", color: .blue,
                          title: "Show icon in the menu bar",
                          subtitle: "Hidden? Open PinTop again from Applications to get back here.",
                          isOn: $settings.showMenuBarIcon)
            }

            SectionLabel("Feedback")
            Card {
                ToggleRow(symbol: "rectangle.inset.topright.filled", color: .indigo,
                          title: "Show a message on screen",
                          subtitle: "A small toast confirms each pin and unpin.",
                          isOn: $settings.showHUD)
                RowDivider()
                ToggleRow(symbol: "speaker.wave.2.fill", color: .pink,
                          title: "Play a sound",
                          isOn: $settings.playSound)
                if settings.playSound {
                    RowDivider()
                    SettingRow(symbol: "music.note", color: .pink.opacity(0.8), title: "Sound") {
                        HStack(spacing: 8) {
                            Picker("", selection: $settings.soundName) {
                                ForEach(AppSettings.sounds, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                            .frame(width: 130)
                            Button {
                                NSSound(named: NSSound.Name(settings.soundName))?.play()
                            } label: {
                                Image(systemName: "play.circle.fill").font(.system(size: 18))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.brand)
                            .help("Preview sound")
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }

            SectionLabel("Behavior")
            Card {
                SettingRow(symbol: "square.stack.3d.up.fill", color: Theme.orange,
                           title: "Float level",
                           subtitle: settings.floatLevel == .standard
                               ? "Above normal windows. Menus and the Dock stay on top."
                               : "Above the Dock and menus too.") {
                    Picker("", selection: $settings.floatLevel) {
                        ForEach(FloatLevel.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 230)
                }
                RowDivider()
                ToggleRow(symbol: "rectangle.3.group.fill", color: .teal,
                          title: "Follow me to every desktop",
                          subtitle: "Pinned windows appear on all Spaces, not just their own.",
                          isOn: $settings.followAcrossSpaces)
                RowDivider()
                SettingRow(symbol: "speedometer", color: .mint,
                           title: "Smoothness",
                           subtitle: "Higher is smoother for video; lower saves battery.") {
                    Picker("", selection: $settings.frameRate) {
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
                        Text("120 fps").tag(120)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 230)
                }
            }

            HowItWorksStrip()
                .padding(.top, 8)
        }
    }
}

/// Three-step explainer shown at the bottom of General.
struct HowItWorksStrip: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 10) {
            stepKeys
            chevron
            step(2, "macwindow.on.rectangle", "Pick the window", "Any app, in macOS's window picker.")
            chevron
            step(3, "pin.fill", "It stays on top", "Click it to use it. Press the shortcut in it to let go.")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Theme.orange.opacity(0.12), Theme.pink.opacity(0.10)],
                                     startPoint: .leading, endPoint: .trailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.pink.opacity(0.18)))
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.tertiary)
    }

    private var stepKeys: some View {
        VStack(spacing: 6) {
            if let s = settings.shortcut(for: .togglePin) {
                KeycapRow(keys: s.keycaps, size: 11, highlighted: true)
                    .frame(height: 26)
            } else {
                Image(systemName: "command").font(.system(size: 18)).frame(height: 26)
            }
            Text("Press the shortcut").font(.system(size: 12, weight: .semibold))
            Text("From anywhere.").font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func step(_ n: Int, _ symbol: String, _ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.brand)
                .frame(height: 26)
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}
