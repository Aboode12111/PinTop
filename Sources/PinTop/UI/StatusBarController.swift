import AppKit
import Combine

/// The pin icon in the menu bar and its menu.
final class StatusBarController: NSObject, NSMenuDelegate {
    private var item: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    func start() {
        updateVisibility()
        AppSettings.shared.changed
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateVisibility() }
            .store(in: &cancellables)
        PinManager.shared.$items
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in self?.updateIcon(count: items.count) }
            .store(in: &cancellables)
        PinManager.shared.$allHidden
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateIcon(count: PinManager.shared.count) }
            .store(in: &cancellables)
    }

    private func updateVisibility() {
        if AppSettings.shared.showMenuBarIcon {
            guard item == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            self.item = item
            updateIcon(count: PinManager.shared.count)
        } else if let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    private func updateIcon(count: Int) {
        guard let button = item?.button else { return }
        let hidden = PinManager.shared.allHidden
        let name = count == 0 ? "pin" : (hidden ? "pin.slash" : "pin.fill")
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "PinTop")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageLeading
        button.title = count > 0 ? " \(count)" : ""
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        button.toolTip = count == 0 ? "PinTop" : "PinTop — \(count) pinned"
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let settings = AppSettings.shared
        let manager = PinManager.shared

        let pinItem = ClosureMenuItem(title: "Pin / Unpin Current Window", symbol: "pin") {
            // Let the menu close and focus return to the previous app first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { manager.toggleFocusedWindow() }
        }
        decorate(pinItem, with: settings.shortcut(for: .togglePin))
        menu.addItem(pinItem)

        menu.addItem(ClosureMenuItem(title: "Choose a Window to Pin…", symbol: "macwindow.on.rectangle") {
            if Permissions.hasScreenRecording {
                SettingsWindowController.shared.show(page: .pinned, openPicker: true)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { manager.pickWithSystemPicker() }
            }
        })

        menu.addItem(.separator())

        if manager.items.isEmpty {
            let empty = NSMenuItem(title: "No pinned windows", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            let header = NSMenuItem(title: "Pinned Windows", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for pinned in manager.items {
                let row = NSMenuItem(title: pinned.title, action: nil, keyEquivalent: "")
                if let icon = pinned.icon?.copy() as? NSImage {
                    icon.size = NSSize(width: 16, height: 16)
                    row.image = icon
                }
                let sub = NSMenu()
                let id = pinned.id
                sub.addItem(ClosureMenuItem(title: "Bring to Front", symbol: "macwindow") { manager.focus(windowID: id) })
                sub.addItem(ClosureMenuItem(title: "Unpin", symbol: "pin.slash") { manager.unpin(windowID: id) })
                row.submenu = sub
                menu.addItem(row)
            }
            menu.addItem(.separator())
            let hide = ClosureMenuItem(title: manager.allHidden ? "Show Pinned Windows" : "Hide Pinned Windows",
                                       symbol: manager.allHidden ? "eye" : "eye.slash") { manager.toggleVisibility() }
            decorate(hide, with: settings.shortcut(for: .toggleVisibility))
            menu.addItem(hide)
            let all = ClosureMenuItem(title: "Unpin All", symbol: "pin.slash") { manager.unpinAll() }
            decorate(all, with: settings.shortcut(for: .unpinAll))
            menu.addItem(all)
        }

        if !Permissions.requiredGranted {
            menu.addItem(.separator())
            let warn = ClosureMenuItem(title: "Finish Setup — Permissions Needed", symbol: "exclamationmark.triangle.fill") {
                SettingsWindowController.shared.show(page: .permissions)
            }
            menu.addItem(warn)
        }

        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: "Settings…", symbol: "gearshape", keyEquivalent: ",") {
            SettingsWindowController.shared.show(page: .general)
        })
        menu.addItem(ClosureMenuItem(title: "Quit PinTop", symbol: "power", keyEquivalent: "q") {
            NSApp.terminate(nil)
        })
    }

    /// Shows the global shortcut next to a menu item (for display only).
    private func decorate(_ item: NSMenuItem, with shortcut: KeyShortcut?) {
        guard let shortcut, !shortcut.menuKeyEquivalent.isEmpty else { return }
        item.keyEquivalent = shortcut.menuKeyEquivalent
        item.keyEquivalentModifierMask = shortcut.menuModifierMask
    }
}
