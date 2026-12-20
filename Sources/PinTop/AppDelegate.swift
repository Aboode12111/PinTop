import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusBar = StatusBarController()
    private var cancellables: Set<AnyCancellable> = []
    private var registeredShortcuts: [ShortcutAction: KeyShortcut] = [:]
    private var snapshotRenderer: SnapshotRenderer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let directory = SnapshotMode.outputDirectory {
            let renderer = SnapshotRenderer(directory: directory)
            snapshotRenderer = renderer
            renderer.run()
            return
        }
        buildMainMenu()

        let hotKeys = HotKeyCenter.shared
        hotKeys.onAction = { action in
            switch action {
            case .togglePin: PinManager.shared.toggleFocusedWindow()
            case .unpinAll: PinManager.shared.unpinAll()
            case .toggleVisibility: PinManager.shared.toggleVisibility()
            }
        }
        registeredShortcuts = AppSettings.shared.shortcuts
        hotKeys.registerFromSettings()

        AppSettings.shared.changed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.reregisterIfNeeded() }
            .store(in: &cancellables)

        Log.debug("launched: accessibility \(Permissions.hasAccessibility), screen recording \(Permissions.hasScreenRecording), build \(Permissions.buildIdentity.prefix(12)), at \(Bundle.main.bundlePath)")
        let restartedForAccessibility = AccessibilityWatcher.consumeRestartFlag()
        PinManager.shared.start()
        statusBar.start()

        let settings = AppSettings.shared
        let runningFromDownload = !SnapshotMode.isActive && Self.isRunningFromDownload
        if runningFromDownload, askToOpenFromApplications() {
            NSApp.terminate(nil)
            return
        }
        if !Permissions.requiredGranted {
            if !SnapshotMode.isActive {
                // A switch left on from an older version looks allowed but doesn't
                // work. Clear it (once per version) so the one the person turns on is
                // for this version. A copy on the disk image leaves it alone: it
                // could belong to the copy in Applications.
                if !runningFromDownload {
                    Permissions.clearStaleEntryOncePerBuild(service: "Accessibility")
                }
                AccessibilityWatcher.shared.start()
            }
            SettingsWindowController.shared.show(page: .permissions)
        } else if restartedForAccessibility {
            SettingsWindowController.shared.show(page: .permissions)
            HUD.shared.show(symbol: "checkmark.circle.fill", title: "PinTop is ready",
                            subtitle: "Accessibility is on", tint: .systemGreen)
        } else if !settings.hasSeenWelcome {
            SettingsWindowController.shared.show(page: .shortcuts)
        }
        settings.hasSeenWelcome = true
    }

    /// Opened straight from the disk image (or from Downloads, which macOS runs
    /// from a hidden temporary place): permissions don't stick reliably there.
    static var isRunningFromDownload: Bool {
        let url = Bundle.main.bundleURL
        if url.path.contains("/AppTranslocation/") { return true }
        return (try? url.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true
    }

    /// Returns true when the person chooses to quit and open PinTop from Applications.
    private func askToOpenFromApplications() -> Bool {
        Log.debug("running from the download")
        let alert = NSAlert()
        alert.messageText = "Open PinTop from Applications"
        alert.informativeText = "PinTop is running straight from the download, so macOS may not keep its permissions. Drag PinTop into your Applications folder, then open it from there."
        alert.addButton(withTitle: "Quit PinTop")
        alert.addButton(withTitle: "Keep Using It Here")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Opening PinTop again (from Finder, Spotlight or Launchpad) shows Settings —
    /// the way back in when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindowController.shared.show(page: .general)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregisterAll()
        for item in PinManager.shared.items {
            PinManager.shared.unpin(windowID: item.id, silent: true)
        }
    }

    private func reregisterIfNeeded() {
        let current = AppSettings.shared.shortcuts
        guard current != registeredShortcuts else { return }
        registeredShortcuts = current
        HotKeyCenter.shared.registerFromSettings()
    }

    /// PinTop has no visible menu bar (it lives in the status bar), but a main menu
    /// still powers ⌘W, ⌘Q, ⌘, and copy/paste in the Settings window.
    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About PinTop", action: #selector(showAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit PinTop", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = window
        main.addItem(windowItem)

        NSApp.mainMenu = main
    }

    @objc private func showSettings() { SettingsWindowController.shared.show(page: .general) }
    @objc private func showAbout() { SettingsWindowController.shared.show(page: .about) }
}
