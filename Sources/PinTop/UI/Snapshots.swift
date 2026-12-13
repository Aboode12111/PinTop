import AppKit
import SwiftUI

/// `PinTop --snapshots <folder>` draws every Settings page (light and dark) to PNG
/// files and quits. Used by the build to keep the README screenshots current.
/// It draws the app's own views, so it needs no Screen Recording permission.
enum SnapshotMode {
    static let outputDirectory: URL? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshots"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }()

    static var isActive: Bool { outputDirectory != nil }
}

/// Reports a Retina scale so text and symbols are drawn sharp even on a 1x display.
final class RetinaSnapshotWindow: NSWindow {
    override var backingScaleFactor: CGFloat { 2 }
}

final class SnapshotRenderer {
    private let directory: URL
    private var jobs: [(SettingsPage, NSAppearance.Name)] = []
    private var window: NSWindow?

    init(directory: URL) {
        self.directory = directory
    }

    func run() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        PinManager.shared.loadDemoItems()
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            for page in SettingsPage.allCases {
                jobs.append((page, appearance))
            }
        }
        next()
    }

    private func next() {
        window?.orderOut(nil)
        window = nil
        guard !jobs.isEmpty else {
            NSApp.terminate(nil)
            return
        }
        let (page, appearanceName) = jobs.removeFirst()

        let nav = SettingsNavigation()
        nav.page = page
        let root = SettingsRootView()
            .environmentObject(nav)
            .environmentObject(AppSettings.shared)
            .environmentObject(PinManager.shared)
        let hosting = NSHostingController(rootView: root)

        let window = RetinaSnapshotWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 580),
                                          styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                          backing: .buffered,
                                          defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearanceName)
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 820, height: 580))
        window.setFrameOrigin(NSPoint(x: 60, y: 60))
        window.orderFrontRegardless()
        self.window = window

        let suffix = appearanceName == .darkAqua ? "dark" : "light"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.capture(window, name: "settings-\(page.rawValue)-\(suffix)")
            self?.next()
        }
    }

    private func capture(_ window: NSWindow, name: String) {
        // The frame view includes the title bar buttons; fall back to the content.
        guard let view = window.contentView?.superview ?? window.contentView else { return }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        let url = directory.appendingPathComponent(name + ".png")
        try? data.write(to: url)
        print("snapshot: \(url.lastPathComponent) \(rep.pixelsWide)x\(rep.pixelsHigh)")
    }
}

/// The sidebar's background. Snapshots use a solid color because the
/// see-through sidebar material can't be drawn into an image.
struct SidebarBackground: View {
    var body: some View {
        if SnapshotMode.isActive {
            Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0.165, green: 0.153, blue: 0.184, alpha: 1)
                    : NSColor(srgbRed: 0.925, green: 0.918, blue: 0.937, alpha: 1)
            })
        } else {
            VisualEffectBackground(material: .sidebar)
        }
    }
}
