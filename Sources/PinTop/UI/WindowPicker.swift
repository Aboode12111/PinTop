import AppKit
import ScreenCaptureKit
import SwiftUI

/// Loads the list of open windows with small live thumbnails.
final class WindowPickerModel: ObservableObject {
    struct Entry: Identifiable {
        let id: CGWindowID
        let pid: pid_t
        let title: String
        let appName: String
        let icon: NSImage?
        let window: SCWindow
        var thumbnail: NSImage?
    }

    @Published var entries: [Entry] = []
    @Published var loading = true
    @Published var failed = false

    private static let ignoredBundles: Set<String> = [
        "com.apple.dock", "com.apple.WindowManager", "com.apple.controlcenter",
        "com.apple.notificationcenterui", "com.apple.Spotlight", "com.apple.systemuiserver"
    ]

    func load() {
        loading = true
        failed = false
        let ownPID = ProcessInfo.processInfo.processIdentifier
        SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { [weak self] content, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                guard let content else {
                    self.loading = false
                    self.failed = true
                    return
                }
                // Front-to-back order, as the window server stacks them.
                let order = PinManager.frontToBackOrder()
                let windows = content.windows.filter { w in
                    guard let app = w.owningApplication,
                          app.processID != ownPID,
                          w.windowLayer == 0,
                          w.isOnScreen,
                          w.frame.width >= 120, w.frame.height >= 80,
                          !WindowPickerModel.ignoredBundles.contains(app.bundleIdentifier) else { return false }
                    return true
                }
                .sorted { (order[$0.windowID] ?? Int.max) < (order[$1.windowID] ?? Int.max) }

                self.entries = windows.map { w in
                    let app = w.owningApplication
                    let running = app.flatMap { NSRunningApplication(processIdentifier: $0.processID) }
                    return Entry(id: w.windowID,
                                 pid: app?.processID ?? 0,
                                 title: (w.title?.isEmpty == false ? w.title! : (app?.applicationName ?? "Window")),
                                 appName: app?.applicationName ?? "",
                                 icon: running?.icon,
                                 window: w,
                                 thumbnail: nil)
                }
                self.loading = false
                self.loadThumbnails()
            }
        }
    }

    private func loadThumbnails() {
        for entry in entries {
            let w = entry.window
            let maxSide: CGFloat = 420
            let scale = min(maxSide / max(w.frame.width, 1), maxSide / max(w.frame.height, 1), 2)
            let config = SCStreamConfiguration()
            config.width = max(2, Int(w.frame.width * scale))
            config.height = max(2, Int(w.frame.height * scale))
            config.showsCursor = false
            config.scalesToFit = true
            config.ignoreShadowsSingleWindow = true
            let filter = SCContentFilter(desktopIndependentWindow: w)
            let id = entry.id
            SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { [weak self] image, _ in
                guard let image else { return }
                let ns = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
                DispatchQueue.main.async {
                    guard let self, let i = self.entries.firstIndex(where: { $0.id == id }) else { return }
                    withAnimation(.easeOut(duration: 0.25)) { self.entries[i].thumbnail = ns }
                }
            }
        }
    }
}

struct WindowPickerView: View {
    @EnvironmentObject var manager: PinManager
    @EnvironmentObject var nav: SettingsNavigation
    @StateObject private var model = WindowPickerModel()
    @State private var query = ""

    private var filtered: [WindowPickerModel.Entry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return model.entries }
        return model.entries.filter { $0.title.lowercased().contains(q) || $0.appName.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .frame(width: 700, height: 520)
        .onAppear {
            if Permissions.hasScreenRecording { model.load() } else { model.loading = false }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            BrandTile(size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Choose a window to pin").font(.system(size: 15, weight: .semibold))
                Text("It will float on top of everything else.").font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search windows", text: $query)
                    .textFieldStyle(.plain)
                    .frame(width: 150)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Button("Done") { nav.showPicker = false }
                .keyboardShortcut(.cancelAction)
        }
        .padding(16)
    }

    @ViewBuilder private var content: some View {
        if !Permissions.hasScreenRecording {
            message(symbol: "macwindow.on.rectangle",
                    title: "Pick the window with macOS",
                    detail: "Point at the window you want and click Share This Window.",
                    button: "Choose a Window…") {
                nav.showPicker = false
                PinManager.shared.pickWithSystemPicker()
            }
        } else if model.loading {
            VStack(spacing: 10) {
                ProgressView()
                Text("Finding windows…").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.failed || model.entries.isEmpty {
            message(symbol: "macwindow.badge.plus",
                    title: "No windows found",
                    detail: "Open the app you want to pin, then try again.",
                    button: "Refresh") { model.load() }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 240), spacing: 14)], spacing: 14) {
                    ForEach(filtered) { entry in
                        WindowCard(entry: entry, pinned: manager.isPinned(entry.id)) {
                            manager.pin(windowID: entry.id, pid: entry.pid)
                            nav.showPicker = false
                            nav.page = .pinned
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private func message(symbol: String, title: String, detail: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34))
                .foregroundStyle(Theme.brand)
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
            Button(button, action: action)
                .buttonStyle(BrandButtonStyle())
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct WindowCard: View {
    let entry: WindowPickerModel.Entry
    let pinned: Bool
    let onPick: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: { if !pinned { onPick() } }) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                    if let thumb = entry.thumbnail {
                        Image(nsImage: thumb)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .padding(8)
                            .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                            .transition(.opacity)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    if hovering && !pinned {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.black.opacity(0.28))
                        Label("Pin on Top", systemImage: "pin.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.brand, in: Capsule())
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                    if pinned {
                        VStack {
                            HStack {
                                Spacer()
                                StatusPill(text: "Pinned", symbol: "pin.fill", color: Theme.orange)
                                    .background(.regularMaterial, in: Capsule())
                                    .padding(8)
                            }
                            Spacer()
                        }
                    }
                }
                .frame(height: 130)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(hovering && !pinned ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Color.primary.opacity(0.08)),
                                      lineWidth: hovering && !pinned ? 2 : 1)
                )

                HStack(spacing: 8) {
                    if let icon = entry.icon {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.title)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(entry.appName)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
            .scaleEffect(hovering && !pinned ? 1.02 : 1)
            .opacity(pinned ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { hovering = h } }
    }
}
