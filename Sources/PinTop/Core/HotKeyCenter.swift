import AppKit
import Carbon.HIToolbox

/// Registers system-wide hot keys with the Carbon Event Manager.
/// This API needs no special permission and keeps working while other apps are active.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: ShortcutAction] = [:]
    private var handlerRef: EventHandlerRef?
    private let signature: OSType = 0x50_49_4E_54 // "PINT"

    /// Called on the main thread when a registered shortcut is pressed.
    var onAction: ((ShortcutAction) -> Void)?

    /// Actions whose shortcut macOS refused (already taken by another app, or not allowed).
    private(set) var failedActions: Set<ShortcutAction> = []

    /// While the user records a new shortcut we stop listening, so pressing the
    /// current combination records it instead of firing it.
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused { unregisterAll() } else { registerFromSettings() }
        }
    }

    private init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &hotKeyID)
            guard status == noErr else { return status }
            let center = Unmanaged<HotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
            center.fire(id: hotKeyID.id)
            return noErr
        }, 1, &spec, selfPtr, &handlerRef)
    }

    func registerFromSettings() {
        unregisterAll()
        guard !isPaused else { return }
        failedActions = []
        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let shortcut = AppSettings.shared.shortcut(for: action) else { continue }
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: signature, id: id)
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, hotKeyID,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs[id] = ref
                actions[id] = action
            } else {
                failedActions.insert(action)
            }
        }
    }

    func unregisterAll() {
        for (_, ref) in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        actions.removeAll()
    }

    private func fire(id: UInt32) {
        guard let action = actions[id] else { return }
        DispatchQueue.main.async { [weak self] in self?.onAction?(action) }
    }
}
