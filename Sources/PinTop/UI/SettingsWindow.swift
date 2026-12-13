import AppKit
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, shortcuts, appearance, pinned, permissions, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .shortcuts: return "Shortcuts"
        case .appearance: return "Appearance"
        case .pinned: return "Pinned Windows"
        case .permissions: return "Permissions"
        case .about: return "About"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "How PinTop starts, sounds and behaves."
        case .shortcuts: return "Keys that pin windows from anywhere."
        case .appearance: return "How a pinned window looks while it floats."
        case .pinned: return "Everything that's on top right now."
        case .permissions: return "Two switches in System Settings and you're set."
        case .about: return "A tiny tool that keeps windows on top."
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .shortcuts: return "command"
        case .appearance: return "paintpalette.fill"
        case .pinned: return "pin.fill"
        case .permissions: return "lock.shield.fill"
        case .about: return "info.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .shortcuts: return .blue
        case .appearance: return .purple
        case .pinned: return Theme.orange
        case .permissions: return .green
        case .about: return .indigo
        }
    }
}

final class SettingsNavigation: ObservableObject {
    @Published var page: SettingsPage = .general
    @Published var showPicker = false

    /// "Choose a window to pin": PinTop's own list when Screen Recording is on,
    /// otherwise macOS's window picker, which needs no permission.
    func chooseWindow() {
        if Permissions.hasScreenRecording {
            showPicker = true
        } else {
            PinManager.shared.pickWithSystemPicker()
        }
    }
}

final class SettingsWindowController: NSObject {
    static let shared = SettingsWindowController()
    let nav = SettingsNavigation()
    private var window: NSWindow?

    func show(page: SettingsPage, openPicker: Bool = false) {
        nav.page = page
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if openPicker {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.nav.chooseWindow() }
        }
    }

    private func makeWindow() -> NSWindow {
        let root = SettingsRootView()
            .environmentObject(nav)
            .environmentObject(AppSettings.shared)
            .environmentObject(PinManager.shared)
        let window = SettingsWindowController.makeSettingsWindow(rootView: root)
        window.title = "PinTop Settings"
        window.isMovableByWindowBackground = true
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification,
                                               object: window, queue: .main) { [weak self] _ in
            self?.nav.showPicker = false
            HotKeyCenter.shared.isPaused = false
        }
        return window
    }

    static let windowSize = NSSize(width: 820, height: 600)

    /// Builds the Settings window at an exact size. Shared with snapshot mode.
    static func makeSettingsWindow<V: View>(rootView: V, forSnapshot: Bool = false) -> NSWindow {
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = []
        let rect = NSRect(origin: .zero, size: windowSize)
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        let window: NSWindow = forSnapshot
            ? RetinaSnapshotWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
            : NSWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentViewController = hosting
        window.setFrame(NSRect(origin: window.frame.origin, size: windowSize), display: false)
        return window
    }
}

// MARK: - Root

struct SettingsRootView: View {
    @EnvironmentObject var nav: SettingsNavigation

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
                .frame(width: 220)
                .frame(maxHeight: .infinity)
                .background(SidebarBackground())

            Divider()

            pageArea
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 820, maxWidth: .infinity, minHeight: 580, maxHeight: .infinity)
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: nav.page)
        .sheet(isPresented: $nav.showPicker) {
            WindowPickerView()
                .environmentObject(nav)
                .environmentObject(AppSettings.shared)
                .environmentObject(PinManager.shared)
        }
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHeader(page: nav.page)
            pageBody
        }
        .padding(.horizontal, 30)
        .padding(.top, 34)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(nav.page)
        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)), removal: .opacity))
    }

    /// Snapshots skip the scroll view: on macOS 26 its content isn't drawn into images.
    @ViewBuilder private var pageArea: some View {
        if SnapshotMode.isActive {
            // A fixed height keeps tall pages anchored at the top instead of centered.
            pageContent
                .frame(maxWidth: .infinity)
                .frame(height: SettingsWindowController.windowSize.height, alignment: .top)
                .clipped()
        } else {
            ScrollView { pageContent }
                .scrollIndicators(.automatic)
        }
    }

    @ViewBuilder private var pageBody: some View {
        switch nav.page {
        case .general: GeneralPage()
        case .shortcuts: ShortcutsPage()
        case .appearance: AppearancePage()
        case .pinned: PinnedPage()
        case .permissions: PermissionsPage()
        case .about: AboutPage()
        }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var nav: SettingsNavigation
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var manager: PinManager
    @State private var permissionsOK = Permissions.requiredGranted
    private let tick = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Identity
            HStack(spacing: 10) {
                BrandTile(size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("PinTop").font(.system(size: 15, weight: .bold))
                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 6, height: 6)
                        Text(statusText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 48)
            .padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(SettingsPage.allCases) { page in
                    SidebarItem(page: page,
                                selected: nav.page == page,
                                badge: badge(for: page),
                                warning: page == .permissions && !permissionsOK) {
                        nav.page = page
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Quick tip with the live shortcut
            if let shortcut = settings.shortcut(for: .togglePin) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    KeycapRow(keys: shortcut.keycaps, size: 12)
                    Text("Press it in any window to keep that window on top.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(12)
            }
        }
        .onReceive(tick) { _ in
            let ok = Permissions.requiredGranted
            if ok != permissionsOK { permissionsOK = ok }
        }
    }

    private func badge(for page: SettingsPage) -> Int? {
        page == .pinned && !manager.items.isEmpty ? manager.items.count : nil
    }

    private var statusColor: Color {
        if !permissionsOK { return .orange }
        return manager.items.isEmpty ? .green : Theme.orange
    }

    private var statusText: String {
        if !permissionsOK { return "Setup needed" }
        if manager.allHidden { return "Pins hidden" }
        switch manager.items.count {
        case 0: return "Ready"
        case 1: return "1 window pinned"
        default: return "\(manager.items.count) windows pinned"
        }
    }
}

struct SidebarItem: View {
    let page: SettingsPage
    let selected: Bool
    let badge: Int?
    let warning: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                IconTile(symbol: page.symbol, color: page.color, size: 22)
                Text(page.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                Spacer()
                if let badge {
                    Text("\(badge)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Theme.brand, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
                if warning {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 13))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(selected ? 0.1 : (hovering ? 0.05 : 0)))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.spring(response: 0.3), value: badge)
    }
}
