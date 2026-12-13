import AppKit
import SwiftUI

struct AppearancePage: View {
    @EnvironmentObject var settings: AppSettings
    @State private var previewInUse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 10) {
                LivePreview(inUse: previewInUse)
                Picker("", selection: $previewInUse) {
                    Text("Floating in the background").tag(false)
                    Text("While you use it").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 360)
            }
            .frame(maxWidth: .infinity)

            SectionLabel("Outline")
            Card {
                ToggleRow(symbol: "square.dashed", color: Color(hex: settings.borderColorHex),
                          title: "Colored outline",
                          subtitle: "Makes it easy to spot which windows are pinned.",
                          isOn: $settings.showBorder)
                if settings.showBorder {
                    RowDivider()
                    SettingRow(symbol: "paintbrush.fill", color: .purple, title: "Color") {
                        ColorSwatches()
                    }
                    RowDivider()
                    SettingRow(symbol: "lineweight", color: .gray, title: "Thickness") {
                        SliderWithValue(value: $settings.borderWidth, range: 1...6, step: 0.5) {
                            String(format: "%.1f pt", $0)
                        }
                    }
                    RowDivider()
                    SettingRow(symbol: "app", color: .teal, title: "Corner roundness",
                               subtitle: "Match your macOS window corners.") {
                        SliderWithValue(value: $settings.cornerRadius, range: 0...26, step: 1) {
                            "\(Int($0)) pt"
                        }
                    }
                    RowDivider()
                    ToggleRow(symbol: "hand.point.up.left.fill", color: .blue,
                              title: "Keep the outline while you use it",
                              subtitle: "Shows the outline on the real window too.",
                              isOn: $settings.borderWhileFocused)
                }
            }

            SectionLabel("Window")
            Card {
                ToggleRow(symbol: "pin.circle.fill", color: Theme.orange,
                          title: "Pin badge",
                          subtitle: "A small pin in the corner. Hover it and click to unpin.",
                          isOn: $settings.showBadge)
                RowDivider()
                SettingRow(symbol: "circle.lefthalf.filled", color: .indigo,
                           title: "Opacity in the background",
                           subtitle: "Lower it to see what's behind a pinned window.") {
                    SliderWithValue(value: $settings.inactiveOpacity, range: 0.25...1, step: 0.05) {
                        "\(Int(($0 * 100).rounded()))%"
                    }
                }
            }

            HStack {
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.35)) { settings.resetAppearance() }
                } label: {
                    Label("Restore Defaults", systemImage: "arrow.counterclockwise")
                }
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Controls

struct SliderWithValue: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        HStack(spacing: 10) {
            // No `step:` here: on macOS that draws a tick mark per step.
            Slider(value: Binding(get: { value },
                                  set: { value = min(range.upperBound, max(range.lowerBound, ($0 / step).rounded() * step)) }),
                   in: range)
                .frame(width: 150)
                .controlSize(.small)
                .tint(Theme.orange)
            Text(format(value))
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
    }
}

struct ColorSwatches: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 7) {
            ForEach(AppSettings.borderPresets, id: \.self) { hex in
                let selected = settings.borderColorHex.uppercased() == hex.uppercased()
                Button {
                    withAnimation(.spring(response: 0.25)) { settings.borderColorHex = hex }
                } label: {
                    Circle()
                        .fill(Color(hex: hex).gradient)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(.white.opacity(selected ? 1 : 0), lineWidth: 2))
                        .overlay(Circle().strokeBorder(Color(hex: hex).opacity(selected ? 1 : 0), lineWidth: 1)
                                    .padding(-3))
                        .scaleEffect(selected ? 1.1 : 1)
                }
                .buttonStyle(.plain)
                .help(hex)
            }
            AnyColorButton()
        }
    }
}

/// A round rainbow swatch that opens the macOS color picker for any other color.
struct AnyColorButton: View {
    @EnvironmentObject var settings: AppSettings

    private var isCustom: Bool {
        !AppSettings.borderPresets.contains { $0.uppercased() == settings.borderColorHex.uppercased() }
    }

    var body: some View {
        Button {
            ColorPanelBridge.shared.open(with: settings.borderColor) { color in
                settings.borderColorHex = color.hexString
            }
        } label: {
            ZStack {
                Circle()
                    .fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                                          center: .center))
                    .frame(width: 20, height: 20)
                if isCustom {
                    Circle()
                        .fill(Color(hex: settings.borderColorHex))
                        .frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 1)
                }
            }
            .overlay(Circle().strokeBorder(Color(hex: settings.borderColorHex).opacity(isCustom ? 1 : 0), lineWidth: 1)
                        .padding(-3))
        }
        .buttonStyle(.plain)
        .help("Pick any color")
    }
}

/// Routes the shared macOS color panel's changes to a closure.
final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()
    private var onChange: ((NSColor) -> Void)?

    func open(with color: NSColor, onChange: @escaping (NSColor) -> Void) {
        self.onChange = onChange
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.color = color
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        onChange?(sender.color)
    }
}

// MARK: - Live preview

/// A tiny desktop that shows exactly how pinned windows will look. Drag the pinned window around.
struct LivePreview: View {
    @EnvironmentObject var settings: AppSettings
    let inUse: Bool
    @State private var offset: CGSize = .zero
    @GestureState private var drag: CGSize = .zero
    @State private var float = false

    private let size = CGSize(width: 530, height: 230)
    private var accent: Color { Color(hex: settings.borderColorHex) }
    private var scaledRadius: CGFloat { CGFloat(settings.cornerRadius) * 0.6 }

    var body: some View {
        ZStack {
            // Wallpaper
            LinearGradient(colors: [Color(hex: "#3B2A6B"), Color(hex: "#C2477A"), Color(hex: "#F49A5B")],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(.white.opacity(0.10))
                .frame(width: 260, height: 260)
                .blur(radius: 30)
                .offset(x: -170, y: -70)

            // A normal window, sitting "behind"
            MockWindow(title: "Notes", accent: .yellow, lines: 6, radius: scaledRadius, focused: !inUse)
                .frame(width: 270, height: 170)
                .offset(x: -100, y: 10)

            // The pinned window
            pinnedWindow
                .frame(width: 230, height: 140)
                .offset(x: 112 + offset.width + drag.width,
                        y: -8 + offset.height + drag.height + (float && !inUse ? -3 : 0))
                .gesture(
                    DragGesture()
                        .updating($drag) { v, state, _ in state = v.translation }
                        .onEnded { v in
                            offset.width = clamp(offset.width + v.translation.width, -300, 20)
                            offset.height = clamp(offset.height + v.translation.height, -50, 50)
                        }
                )
                .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: float)

            // Hint
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Label("Drag the pinned window", systemImage: "hand.draw")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.25), in: Capsule())
                        .padding(10)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        .onAppear { float = true }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: inUse)
        .animation(.easeOut(duration: 0.2), value: settings.borderColorHex)
    }

    private var pinnedWindow: some View {
        let showOutline = settings.showBorder && (!inUse || settings.borderWhileFocused)
        return MockWindow(title: "Video Call", accent: .blue, lines: 0, radius: scaledRadius, focused: inUse, showsVideo: true)
            .opacity(inUse ? 1 : settings.inactiveOpacity)
            .overlay(
                RoundedRectangle(cornerRadius: scaledRadius, style: .continuous)
                    .strokeBorder(accent, lineWidth: showOutline ? CGFloat(settings.borderWidth) * 0.8 : 0)
            )
            .overlay(alignment: .topTrailing) {
                if settings.showBadge && !inUse {
                    Circle()
                        .fill(accent.gradient)
                        .frame(width: 15, height: 15)
                        .overlay(Image(systemName: "pin.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(.white))
                        .padding(.top, 4)
                        .padding(.trailing, 6)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .shadow(color: .black.opacity(0.35), radius: inUse ? 8 : 16, y: inUse ? 4 : 10)
    }

    private func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(max(v, lo), hi) }
}

struct MockWindow: View {
    let title: String
    let accent: Color
    let lines: Int
    let radius: CGFloat
    var focused = true
    var showsVideo = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ForEach([Color.red, .yellow, .green], id: \.self) { c in
                    Circle().fill(focused ? c.opacity(0.9) : Color.gray.opacity(0.4)).frame(width: 7, height: 7)
                }
                Spacer()
                Text(title).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Color.clear.frame(width: 31, height: 1)
            }
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Color(nsColor: .windowBackgroundColor))

            ZStack {
                Color(nsColor: .textBackgroundColor)
                if showsVideo {
                    HStack(spacing: 5) {
                        person(.orange, "person.fill")
                        person(.teal, "person.fill")
                    }
                    .padding(6)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(0..<lines, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.primary.opacity(i == 0 ? 0.25 : 0.1))
                                .frame(width: i == 0 ? 90 : CGFloat(160 + (i * 37) % 70), height: i == 0 ? 7 : 5)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private func person(_ color: Color, _ symbol: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(color.opacity(0.35).gradient)
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(.white.opacity(0.85))
        }
    }
}
