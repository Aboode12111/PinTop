// Full end-to-end check of PinTop on a real Mac (GitHub's macOS 26 machine).
// Drives it like a person: real mouse clicks, real key presses, macOS's own
// window picker. Phase "picker": Accessibility only (the usual setup).
// Phase "leftover": Screen Recording also left on from an older PinTop; it must
// make no difference (every pin still goes through macOS's window picker).
import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError

setvbuf(stdout, nil, _IONBF, 0)
let appPath = CommandLine.arguments[1]
let phase = CommandLine.arguments[2]
let dir = "/tmp/e2e"
let logPath = "\(dir)/pintop-\(phase).log"
var failures: [String] = []
var notes: [String] = []
var alerts = 0
var shotIndex = 0

// MARK: Helpers

func wait(_ t: Double) { RunLoop.current.run(until: Date().addingTimeInterval(t)) }
@discardableResult func sh(_ cmd: String) -> String {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", cmd]
    let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
    try? p.run(); p.waitUntilExit()
    return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
}
func shot(_ name: String) {
    shotIndex += 1
    sh("screencapture -x \(dir)/\(phase)-\(String(format: "%02d", shotIndex))-\(name).png")
}
func check(_ ok: Bool, _ what: String) {
    print("   \(ok ? "PASS" : "FAIL")  \(what)")
    if !ok { failures.append(what) }
}
func step(_ title: String) { print("\n-- \(title)") }

func attr(_ el: AXUIElement, _ a: String) -> CFTypeRef? {
    var v: CFTypeRef?; AXUIElementCopyAttributeValue(el, a as CFString, &v); return v
}
func frame(_ el: AXUIElement) -> CGRect? {
    guard let p = attr(el, kAXPositionAttribute), let s = attr(el, kAXSizeAttribute) else { return nil }
    var pt = CGPoint.zero, sz = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &pt); AXValueGetValue(s as! AXValue, .cgSize, &sz)
    return CGRect(origin: pt, size: sz)
}
func setFrame(_ el: AXUIElement, _ r: CGRect) {
    var p = r.origin, s = r.size
    AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &s)!)
    AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
    AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &s)!)
}
func windows(_ pid: pid_t) -> [AXUIElement] {
    (attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement]) ?? []
}
func title(_ el: AXUIElement) -> String { (attr(el, kAXTitleAttribute) as? String) ?? "" }
func wid(_ el: AXUIElement) -> CGWindowID { var id: CGWindowID = 0; _ = _AXUIElementGetWindow(el, &id); return id }
func pid(_ bundle: String) -> pid_t? {
    NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.processIdentifier
}
func frontmost() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }

func post(_ type: CGEventType, _ p: CGPoint, _ button: CGMouseButton = .left) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: button)?.post(tap: .cghidEventTap)
}
func move(_ p: CGPoint) { post(.mouseMoved, p) }
func click(_ p: CGPoint) {
    move(p); usleep(150_000)
    post(.leftMouseDown, p); usleep(70_000); post(.leftMouseUp, p)
}
func rightClick(_ p: CGPoint) {
    move(p); usleep(150_000)
    post(.rightMouseDown, p, .right); usleep(70_000); post(.rightMouseUp, p, .right)
}
func drag(from a: CGPoint, by d: CGSize) {
    move(a); usleep(150_000)
    post(.leftMouseDown, a); usleep(100_000)
    for i in 1...12 {
        let t = CGFloat(i) / 12
        post(.leftMouseDragged, CGPoint(x: a.x + d.width * t, y: a.y + d.height * t)); usleep(25_000)
    }
    let end = CGPoint(x: a.x + d.width, y: a.y + d.height)
    usleep(100_000); post(.leftMouseUp, end)
}
enum Mod { case ctrl, opt, shift, cmd }
func press(_ code: CGKeyCode, _ mods: [Mod] = []) {
    let src = CGEventSource(stateID: .hidSystemState)
    var flags: CGEventFlags = []
    let modKeys: [(Mod, CGKeyCode, CGEventFlags)] = [(.ctrl, 59, .maskControl), (.opt, 58, .maskAlternate),
                                                     (.shift, 56, .maskShift), (.cmd, 55, .maskCommand)]
    func key(_ c: CGKeyCode, _ down: Bool) {
        let e = CGEvent(keyboardEventSource: src, virtualKey: c, keyDown: down)
        e?.flags = flags; e?.post(tap: .cghidEventTap); usleep(30_000)
    }
    for (m, c, f) in modKeys where mods.contains(m) { flags.insert(f); key(c, true) }
    key(code, true); key(code, false)
    for (m, c, f) in modKeys.reversed() where mods.contains(m) { flags.remove(f); key(c, false) }
}
let P: CGKeyCode = 35, H: CGKeyCode = 4, O: CGKeyCode = 31, W: CGKeyCode = 13
let escape: CGKeyCode = 53, down: CGKeyCode = 125, up: CGKeyCode = 126, returnKey: CGKeyCode = 36
func pinShortcut() { press(P, [.ctrl, .opt]) }
func type(_ text: String) {
    let codes: [Character: CGKeyCode] = ["h": 4, "e": 14, "l": 37, "o": 31, " ": 49]
    for ch in text { if let c = codes[ch] { press(c) } }
}

struct Win { let id: CGWindowID; let owner: String; let pid: pid_t; let bounds: CGRect; let layer: Int; let alpha: Double }
func onScreen() -> [Win] {
    let list = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []
    return list.compactMap { info in
        guard let b = info[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b),
              let id = info[kCGWindowNumber as String] as? CGWindowID else { return nil }
        return Win(id: id, owner: info[kCGWindowOwnerName as String] as? String ?? "?",
                   pid: info[kCGWindowOwnerPID as String] as? pid_t ?? 0, bounds: r,
                   layer: info[kCGWindowLayer as String] as? Int ?? 0, alpha: info[kCGWindowAlpha as String] as? Double ?? 1)
    }
}
func close(_ a: CGRect, _ b: CGRect, _ tol: CGFloat = 3) -> Bool {
    abs(a.minX - b.minX) <= tol && abs(a.minY - b.minY) <= tol && abs(a.width - b.width) <= tol && abs(a.height - b.height) <= tol
}
var pinTopPID: pid_t = 0
/// PinTop's floating window that sits exactly over `r`, if it is on screen.
func overlay(over r: CGRect) -> Win? {
    onScreen().first { $0.pid == pinTopPID && $0.layer != 0 && $0.alpha > 0.01 && close($0.bounds, r) }
}
/// Front-to-back owners at a point, ignoring the Dock's and menu bar's see-through layers.
func stack(at p: CGPoint) -> [String] {
    onScreen().filter { $0.bounds.contains(p) && $0.layer < 20 && $0.alpha > 0.01 }.map { "\($0.owner)(L\($0.layer))" }
}
func log() -> String { (try? String(contentsOfFile: logPath, encoding: .utf8)) ?? "" }
var logMark = 0
func markLog() { logMark = log().count }
func newLog() -> String { String(log().dropFirst(logMark)) }
/// The latest state PinTop reported for a pinned window: mirror, border or hidden.
func mode(_ id: CGWindowID) -> String {
    let lines = log().split(separator: "\n").filter { $0.contains("window \(id) now ") }
    return lines.last.map { String($0.split(separator: " ").last ?? "") } ?? "none"
}
func sharingBadge(_ pid: pid_t) -> Bool {
    onScreen().contains { $0.pid == pid && $0.bounds.width < 100 && $0.bounds.height < 30 }
}
func textOf(_ el: AXUIElement, depth: Int = 0) -> String? {
    if (attr(el, kAXRoleAttribute) as? String) == kAXTextAreaRole { return attr(el, kAXValueAttribute) as? String }
    guard depth < 8, let kids = attr(el, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
    for k in kids { if let t = textOf(k, depth: depth + 1) { return t } }
    return nil
}
func labels(_ el: AXUIElement, depth: Int = 0) -> [String] {
    var out: [String] = []
    for a in [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute, kAXHelpAttribute] {
        if let s = attr(el, a) as? String, !s.isEmpty { out.append(s) }
    }
    if depth < 5, let kids = attr(el, kAXChildrenAttribute) as? [AXUIElement] {
        for k in kids { out += labels(k, depth: depth + 1) }
    }
    return out
}
/// Finds buttons in PinTop's windows whose text includes `label`.
func buttons(_ label: String) -> [AXUIElement] {
    var found: [AXUIElement] = []
    func walk(_ el: AXUIElement, _ depth: Int) {
        if (attr(el, kAXRoleAttribute) as? String) == kAXButtonRole, labels(el).contains(where: { $0.contains(label) }) {
            found.append(el); return
        }
        guard depth < 40, let kids = attr(el, kAXChildrenAttribute) as? [AXUIElement] else { return }
        for k in kids { walk(k, depth + 1) }
    }
    for w in windows(pinTopPID) { walk(w, 0) }
    return found
}
func pressButton(_ label: String) -> Bool {
    guard let b = buttons(label).first else { print("   (button \"\(label)\" not found)"); return false }
    return AXUIElementPerformAction(b, kAXPressAction as CFString) == .success
}
func cpuAndMemory() -> (cpu: Double, mb: Double) {
    var cpus: [Double] = []
    var rss = 0.0
    for _ in 0..<5 {
        let out = sh("ps -o %cpu=,rss= -p \(pinTopPID)").split(whereSeparator: { $0 == " " || $0 == "\n" }).compactMap { Double($0) }
        if out.count == 2 { cpus.append(out[0]); rss = out[1] / 1024 }
        wait(1)
    }
    return (cpus.isEmpty ? -1 : cpus.reduce(0, +) / Double(cpus.count), rss)
}

// MARK: Setup

print("==== PinTop full check: \(phase) ====")
print("test helper may control the Mac: \(AXIsProcessTrusted())")
sh("mkdir -p \(dir); echo 'First document' > \(dir)/doc1.txt; echo 'Second document' > \(dir)/doc2.txt")
sh("killall TextEdit 2>/dev/null; killall PinTop 2>/dev/null; true"); wait(1)
sh("defaults write com.apple.TextEdit NSShowAppCentricOpenPanelInsteadOfUntitledFile -bool false")
sh("defaults write com.apple.TextEdit ApplePersistenceIgnoreState -bool true")
sh("defaults write app.pintop.PinTop hasSeenWelcome -bool true")
sh("open -a TextEdit \(dir)/doc1.txt \(dir)/doc2.txt"); wait(3)
sh("open \(dir)"); wait(2.5)

guard let te = pid("com.apple.TextEdit"), let fi = pid("com.apple.finder"),
      let doc1 = windows(te).first(where: { title($0).contains("doc1") }),
      let doc2 = windows(te).first(where: { title($0).contains("doc2") }),
      let finderWin = windows(fi).first(where: { title($0) == "e2e" }) else {
    print("setup failed: TextEdit windows \(pid("com.apple.TextEdit").map { windows($0).map(title) } ?? [])"); exit(1)
}
let doc1Frame = CGRect(x: 60, y: 110, width: 420, height: 320)
let doc2Frame = CGRect(x: 540, y: 110, width: 420, height: 320)
setFrame(doc1, doc1Frame); setFrame(doc2, doc2Frame)
setFrame(finderWin, CGRect(x: 200, y: 330, width: 620, height: 340))
wait(0.6)
let doc1ID = wid(doc1), doc2ID = wid(doc2)
let overlap1 = CGPoint(x: 340, y: 400)      // in doc1 and Finder
let overlap2 = CGPoint(x: 680, y: 400)      // in doc2 and Finder
let finderSpot = CGPoint(x: 510, y: 640)    // only Finder
/// macOS 26 asks apps that use Screen Recording to confirm now and then
/// ("...requesting to bypass the system private window picker"). A person
/// clicks Allow once; the test does the same.
func answerSystemAlert() {
    let known: Set<String> = ["PinTop", "TextEdit", "Finder", "Dock", "Window Server", "Control Center",
                              "SystemUIServer", "Spotlight", "Wallpaper", "Notification Center", "WindowManager"]
    for w in onScreen() where !known.contains(w.owner) && w.layer > 0
        && (200...340).contains(w.bounds.width) && (250...460).contains(w.bounds.height) {
        print("   (system window from \(w.owner) at \(w.bounds))")
        let app = AXUIElementCreateApplication(w.pid)
        var found: AXUIElement?
        func walk(_ el: AXUIElement, _ d: Int) {
            if found != nil { return }
            if (attr(el, kAXRoleAttribute) as? String) == kAXButtonRole, (attr(el, kAXTitleAttribute) as? String) == "Allow" { found = el; return }
            guard d < 12, let kids = attr(el, kAXChildrenAttribute) as? [AXUIElement] else { return }
            for k in kids { walk(k, d + 1) }
        }
        for win in (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(win, 0) }
        if let found {
            AXUIElementPerformAction(found, kAXPressAction as CFString)
            print("   (pressed Allow on macOS's alert)")
        } else {
            // The alert's Allow button sits 63 points above its bottom edge.
            click(CGPoint(x: w.bounds.midX, y: w.bounds.maxY - 63))
            print("   (clicked where Allow is on macOS's alert)")
        }
        notes.append("macOS asked to confirm Screen Recording use (\(w.owner)); clicked Allow")
        alerts += 1
        wait(1.2)
        shot("after-alert")
    }
}
func useFinder() { answerSystemAlert(); click(finderSpot); wait(1.2); answerSystemAlert() }
func center(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }
print("doc1 window \(doc1ID) \(frame(doc1)!), doc2 window \(doc2ID) \(frame(doc2)!)")

FileManager.default.createFile(atPath: logPath, contents: nil)
sh("open --env PINTOP_DEBUG=\(logPath) \(appPath)"); wait(3.5)
pinTopPID = pid("app.pintop.PinTop") ?? 0
print("PinTop pid \(pinTopPID)")
shot("launched")
check(pinTopPID != 0, "PinTop starts")
let leftover = phase == "leftover"
check(log().contains("accessibility true"), "PinTop has Accessibility")
check(!log().contains("screen recording"), "PinTop no longer checks Screen Recording")
struct Item { let bounds: CGRect }
var statusItem: Item? {
    let app = AXUIElementCreateApplication(pinTopPID)
    guard let bar = attr(app, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID(),
          let items = attr(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement],
          let first = items.first, let r = frame(first) else { return nil }
    return Item(bounds: r)
}
print("   menu bar icon at \(statusItem?.bounds as Any)")
check(statusItem != nil, "PinTop's pin icon is in the menu bar")

/// Pins `win` the way a person does: click it, press ⌃⌥P, and pick it in
/// macOS's window picker.
func pin(_ win: AXUIElement, _ r: CGRect, label: String) {
    answerSystemAlert()
    click(CGPoint(x: r.midX, y: r.minY + 70)); wait(0.8)
    markLog()
    pinShortcut(); wait(2)
    pickInSystemPicker(r, label: label)
}
func pickInSystemPicker(_ r: CGRect, label: String) {
    shot("\(label)-picker")
    move(CGPoint(x: r.midX - 60, y: r.midY - 40)); wait(1)
    move(center(r)); wait(0.8)
    click(center(r)); wait(2.2)
}

// MARK: Steps

step("1. Pin doc1 with Control-Option-P")
pin(doc1, doc1Frame, label: "pin1")
shot("pinned-doc1")
check(newLog().contains("system picker presented"), "opens macOS's window picker")
check(mode(doc1ID) != "none", "doc1 is pinned")

step("2. Switch to Finder: doc1 floats above it")
useFinder()
shot("finder-active")
print("   active: \(frontmost()), stack: \(stack(at: overlap1)), state: \(mode(doc1ID))")
check(frontmost() == "Finder", "Finder is active")
check(stack(at: overlap1).first?.hasPrefix("PinTop") == true && mode(doc1ID) == "mirror", "doc1's live copy is on top of Finder")
let busy = cpuAndMemory()
print(String(format: "   PinTop while showing a live copy: %.1f%% CPU, %.0f MB memory", busy.cpu, busy.mb))
notes.append(String(format: "live copy showing: %.1f%% CPU, %.0f MB", busy.cpu, busy.mb))

step("3. Move and resize doc1 while it's in the background")
setFrame(doc1, CGRect(x: 90, y: 130, width: 380, height: 300)); wait(1)
let moved = frame(doc1)!
print("   doc1 now \(moved), copy: \(overlay(over: moved)?.bounds as Any)")
check(overlay(over: moved) != nil, "the copy follows the window's new place and size")
setFrame(doc1, doc1Frame); wait(1)
check(overlay(over: doc1Frame) != nil, "and follows it back")

step("4. Click the copy, then type")
click(overlap1); wait(1.5)
shot("clicked-copy")
let focusedTitle = (attr(AXUIElementCreateApplication(te), kAXFocusedWindowAttribute)).map { title($0 as! AXUIElement) } ?? ""
print("   active: \(frontmost()), focused window: \(focusedTitle), state: \(mode(doc1ID))")
check(frontmost() == "TextEdit" && focusedTitle.contains("doc1"), "one click brings the real doc1 forward")
check(!sharingBadge(te), "doc1 shows its own close, minimize and zoom buttons")
type(" hello"); wait(0.8)
let text = textOf(doc1) ?? ""
print("   doc1 text: \(text.debugDescription)")
check(text.contains("hello"), "typing goes into doc1")

step("5. Drag the copy by its title bar")
useFinder()
drag(from: CGPoint(x: doc1Frame.midX, y: doc1Frame.minY + 14), by: CGSize(width: 50, height: 30)); wait(1)
let dragged = frame(doc1)!
print("   doc1 now \(dragged)")
check(abs(dragged.minX - (doc1Frame.minX + 50)) <= 2 && abs(dragged.minY - (doc1Frame.minY + 30)) <= 2, "dragging the copy moves the real window, staying under the pointer")
check(overlay(over: dragged) != nil, "the copy stays on it")
setFrame(doc1, doc1Frame); wait(1)

step("6. Hide and show pinned windows with Control-Option-H")
press(H, [.ctrl, .opt]); wait(1.2)
shot("hidden")
check(overlay(over: doc1Frame) == nil, "Control-Option-H hides the copy")
press(H, [.ctrl, .opt]); wait(1.2)
check(overlay(over: doc1Frame) != nil && mode(doc1ID) == "mirror", "pressing it again brings it back")

step("7. Minimize doc1, then bring it back")
AXUIElementSetAttributeValue(doc1, kAXMinimizedAttribute as CFString, kCFBooleanTrue); wait(1.5)
check(overlay(over: doc1Frame) == nil, "no copy while doc1 is minimized")
AXUIElementSetAttributeValue(doc1, kAXMinimizedAttribute as CFString, kCFBooleanFalse); wait(1.5)
useFinder()
check(overlay(over: doc1Frame) != nil && mode(doc1ID) == "mirror", "the copy returns after un-minimizing")

step("8. Hide TextEdit (Command-H), then show it")
NSRunningApplication(processIdentifier: te)?.hide(); wait(1.5)
check(overlay(over: doc1Frame) == nil, "no copy while its app is hidden")
NSRunningApplication(processIdentifier: te)?.unhide(); wait(1)
useFinder()
check(overlay(over: doc1Frame) != nil && mode(doc1ID) == "mirror", "the copy returns when the app shows again")

step("9. Pin a second window")
pin(doc2, doc2Frame, label: "pin2")
useFinder()
shot("two-pinned")
print("   doc1: \(mode(doc1ID)), doc2: \(mode(doc2ID))")
check(overlay(over: doc1Frame) != nil && overlay(over: doc2Frame) != nil, "both windows float above Finder")
if let item = statusItem {
    click(CGPoint(x: item.bounds.midX, y: item.bounds.midY)); wait(1)
    shot("menu-bar-menu")
    press(escape); wait(0.5)
}

step("10. Right-click a copy")
rightClick(overlap1); wait(1)
shot("right-click-menu")
let menuShown = onScreen().contains { $0.pid == pinTopPID && $0.layer >= 100 }
check(menuShown, "right-click shows PinTop's menu")
press(escape); wait(0.6)

step("11. Unpin all with Control-Option-Shift-P")
markLog()
press(P, [.ctrl, .opt, .shift]); wait(1.2)
check(overlay(over: doc1Frame) == nil && overlay(over: doc2Frame) == nil, "both copies are gone")
check(newLog().contains("system picker off"), "macOS's screen-sharing icon leaves the menu bar")
shot("unpinned-all")

step("12. Pin doc1, then press Control-Option-P in it to unpin")
pin(doc1, doc1Frame, label: "pin3")
useFinder()
check(mode(doc1ID) == "mirror", "doc1 pinned again")
click(overlap1); wait(1.2)
pinShortcut(); wait(1.2)
useFinder()
check(overlay(over: doc1Frame) == nil, "the shortcut in a pinned window unpins it")

step("13. Unpin with the pin badge on the copy")
pin(doc1, doc1Frame, label: "pin4")
useFinder()
let badgePoint = CGPoint(x: doc1Frame.maxX - 19, y: doc1Frame.minY + 15)
move(CGPoint(x: badgePoint.x - 30, y: badgePoint.y + 10)); wait(0.3)
move(badgePoint); wait(0.6)
shot("badge-hover")
click(badgePoint); wait(1.2)
check(overlay(over: doc1Frame) == nil, "clicking the pin badge unpins")

step("14. Close a pinned window with the copy's close button")
var closePoint = CGPoint(x: doc2Frame.minX + 20, y: doc2Frame.minY + 16)
click(CGPoint(x: doc2Frame.midX, y: doc2Frame.minY + 70)); wait(0.8)
if let b = attr(doc2, kAXCloseButtonAttribute), CFGetTypeID(b) == AXUIElementGetTypeID(), let r = frame(b as! AXUIElement) {
    closePoint = center(r)
}
pin(doc2, doc2Frame, label: "pin5")
useFinder()
check(mode(doc2ID) == "mirror", "doc2 pinned")
move(CGPoint(x: closePoint.x + 25, y: closePoint.y + 3)); wait(0.3)
move(closePoint); wait(0.6)
shot("close-hover")
click(closePoint); wait(2)
shot("after-close")
check(!windows(te).contains { title($0).contains("doc2") }, "one click on the copy's close button closes doc2")
check(overlay(over: doc2Frame) == nil, "and its copy goes away")

step("15. Quit the app of a pinned window")
pin(doc1, doc1Frame, label: "pin6")
useFinder()
check(mode(doc1ID) == "mirror", "doc1 pinned")
kill(te, SIGKILL); wait(2)
check(overlay(over: doc1Frame) == nil, "the copy goes away when its app quits")
check(pid("app.pintop.PinTop") == pinTopPID, "PinTop keeps running")

if !leftover {
    step("16. Settings window: every page")
    sh("open \(appPath)"); wait(2)
    shot("settings-general")
    check(onScreen().contains { $0.pid == pinTopPID && $0.layer == 0 && $0.bounds.width > 700 }, "opening PinTop again shows Settings")
    for page in ["Shortcuts", "Appearance", "Pinned Windows", "Permissions", "About", "General"] {
        let ok = pressButton(page); wait(0.8)
        shot("settings-\(page.replacingOccurrences(of: " ", with: "-").lowercased())")
        check(ok, "Settings page \(page) opens")
        if page == "Permissions" {
            check(buttons("Screen Recording").isEmpty, "the Permissions page has no Screen Recording option")
        }
    }

    step("17. Change the pin shortcut to Control-Option-O")
    _ = pressButton("Shortcuts"); wait(0.8)
    let recorders = buttons("Click to record a new shortcut")
    print("   shortcut fields found: \(recorders.count)")
    if let first = recorders.first {
        AXUIElementPerformAction(first, kAXPressAction as CFString); wait(0.6)
        press(O, [.ctrl, .opt]); wait(0.8)
        shot("shortcut-recorded")
        let stored = sh("defaults read app.pintop.PinTop shortcut.togglePin 2>/dev/null")
        check(!stored.isEmpty && !stored.contains("does not exist"), "the new shortcut is saved")
        press(W, [.cmd]); wait(0.8)
        sh("open -a TextEdit \(dir)/doc1.txt"); wait(2.5)
        markLog()
        press(O, [.ctrl, .opt]); wait(2)
        shot("new-shortcut-picker")
        check(newLog().contains("system picker presented"), "Control-Option-O now starts pinning")
        press(escape); wait(1)
        if !newLog().contains("picker cancelled") {
            let screenW = NSScreen.screens.first?.frame.width ?? 1024
            click(CGPoint(x: screenW - 76, y: 30)); wait(1)
        }
        check(newLog().contains("picker cancelled"), "cancelling the window picker works")
        sh("open \(appPath)"); wait(1.5)
        _ = pressButton("Shortcuts"); wait(0.8)
        check(pressButton("Restore Defaults"), "Restore Defaults works")
        wait(0.8)
        press(W, [.cmd]); wait(0.8)
    } else {
        check(false, "shortcut fields can be found")
    }

    let idle = cpuAndMemory()
    print(String(format: "   PinTop with nothing pinned: %.1f%% CPU, %.0f MB memory", idle.cpu, idle.mb))
    notes.append(String(format: "nothing pinned: %.1f%% CPU, %.0f MB", idle.cpu, idle.mb))
} else {
    step("16. Menu bar: Choose a Window to Pin…")
    sh("open -a TextEdit \(dir)/doc2.txt"); wait(2.5)
    let te2 = pid("com.apple.TextEdit") ?? 0
    if let d2 = windows(te2).first(where: { title($0).contains("doc2") }) { setFrame(d2, doc2Frame); wait(0.8) }
    let f2 = windows(te2).first { title($0).contains("doc2") }.flatMap(frame) ?? .zero
    print("   doc2 at \(f2)")
    if let item = statusItem {
        markLog()
        click(CGPoint(x: item.bounds.midX, y: item.bounds.midY)); wait(0.8)
        shot("menu-choose")
        press(down); press(returnKey); wait(2)
        check(newLog().contains("system picker presented"), "the menu item opens macOS's window picker")
        pickInSystemPicker(f2, label: "menu")
        useFinder()
        shot("picked-from-menu")
        check(overlay(over: f2) != nil, "the window picked there floats above Finder")
    } else {
        check(false, "menu bar icon found")
    }
}

step("Quit PinTop from the menu bar")
if let item = statusItem {
    click(CGPoint(x: item.bounds.midX, y: item.bounds.midY)); wait(0.8)
    press(up); press(returnKey); wait(2)
}
check(pid("app.pintop.PinTop") == nil, "Quit PinTop quits it")
check(!onScreen().contains { $0.pid == pinTopPID }, "nothing of PinTop is left on screen")
let crashes = sh("ls ~/Library/Logs/DiagnosticReports/ 2>/dev/null | grep -i pintop")
check(crashes.isEmpty, "no crash reports")
sh("killall TextEdit 2>/dev/null; true")

check(alerts == 0, "macOS never asked to confirm Screen Recording")
print("\n==== \(phase): \(failures.isEmpty ? "ALL PASSED" : "FAILED: \(failures.joined(separator: "; "))") ====")
for n in notes { print("   note: \(n)") }
print("---- PinTop log ----")
print(log())
exit(failures.isEmpty ? 0 : 1)
