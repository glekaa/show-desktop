// show-desktop: one hot key hides every visible app, the next press brings the same apps back.
// Purely event-driven, needs no permissions.
//
//   --log          print timings and decisions
//   --check KEYS   explain a hot key such as "opt+cmd+d" and exit
//   --hotkey KEYS  use this hot key instead of the saved one
//
// SIGUSR1 does the same as the hot key.
import AppKit
import Carbon.HIToolbox

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments
func option(_ name: String) -> String? {
    arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
}

func log(_ message: @autoclosure () -> String) {
    if arguments.contains("--log") { print(String(format: "%.3f", Date().timeIntervalSince1970), message()) }
}

func fail(_ message: String) -> Never {
    fputs(message + "\n", stderr)
    // A clean exit: launchd does not restart us in a loop.
    exit(arguments.contains("--check") ? 1 : 0)
}

// MARK: Hot key

struct HotKey {
    var code: UInt32 = 0, modifiers: UInt32 = 0, name = ""

    static let modifierNames: [(names: [String], symbol: String, mask: Int)] = [
        (["fn", "globe"], "fn+", Int(kEventKeyModifierFnMask)),
        (["ctrl", "control", "⌃"], "⌃", controlKey),
        (["opt", "option", "alt", "⌥"], "⌥", optionKey),
        (["shift", "⇧"], "⇧", shiftKey),
        (["cmd", "command", "⌘"], "⌘", cmdKey),
    ]
    // Positions on the keyboard, so the hot key works in every layout.
    static let keys: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F,
        "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
        "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R,
        "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
        "y": kVK_ANSI_Y, "z": kVK_ANSI_Z, "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3,
        "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "`": kVK_ANSI_Grave, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "[": kVK_ANSI_LeftBracket,
        "]": kVK_ANSI_RightBracket, ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, "\\": kVK_ANSI_Backslash,
        ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash,
        "space": kVK_Space, "tab": kVK_Tab, "esc": kVK_Escape, "return": kVK_Return, "delete": kVK_Delete,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
        "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7,
        "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12, "f13": kVK_F13,
        "f14": kVK_F14, "f15": kVK_F15, "f16": kVK_F16, "f17": kVK_F17, "f18": kVK_F18, "f19": kVK_F19,
    ]

    init?(_ text: String) {
        for part in text.lowercased().split(separator: "+").map(String.init) {
            if let modifier = Self.modifierNames.first(where: { $0.names.contains(part) }) {
                modifiers |= UInt32(modifier.mask)
            } else if let key = Self.keys[part], name.isEmpty {
                code = UInt32(key)
                name = part.uppercased()
            } else {
                return nil
            }
        }
        // A bare letter would swallow typing.
        guard !name.isEmpty, modifiers & ~UInt32(shiftKey) != 0 || name.hasPrefix("F") && name.count > 1 else { return nil }
        name = Self.modifierNames.filter { modifiers & UInt32($0.mask) != 0 }.map(\.symbol).joined() + name
    }

    /// Whether macOS itself has this combination switched on (Settings → Keyboard → Shortcuts).
    var usedBySystem: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return all.contains {
            $0[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && $0[kHISymbolicHotKeyCode as String] as? UInt32 == code
                && $0[kHISymbolicHotKeyModifiers as String] as? UInt32 == modifiers
        }
    }
}

let keys = option("--check") ?? option("--hotkey")
    ?? UserDefaults(suiteName: "local.show-desktop")?.string(forKey: "hotkey") ?? "opt+cmd+d"
guard let hotKey = HotKey(keys) else { fail("Unknown hot key '\(keys)'. Example: opt+cmd+d") }
if arguments.contains("--check") {
    print(hotKey.name + (hotKey.usedBySystem ? " (warning: macOS itself already uses this shortcut)" : ""))
    exit(0)
}

// MARK: Windows and Spaces

let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
func symbol<T>(_ name: String, as type: T.Type) -> T {
    guard let pointer = dlsym(skyLight, name) else { fail("This version of macOS has no \(name)") }
    return unsafeBitCast(pointer, to: type)
}
let connection = symbol("SLSMainConnectionID", as: (@convention(c) () -> Int32).self)()
let activeSpace = symbol("SLSGetActiveSpace", as: (@convention(c) (Int32) -> UInt64).self)
let spaceType = symbol("SLSSpaceGetType", as: (@convention(c) (Int32, UInt64) -> Int32).self)
let copySpaces = symbol("SLSCopySpacesForWindows", as: (@convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?).self)
let fullScreenSpace: Int32 = 4
var inFullScreen: Bool { spaceType(connection, activeSpace(connection)) == fullScreenSpace }
let currentProcess = symbol("SLPSGetCurrentProcess", as: (@convention(c) (UnsafeMutablePointer<UInt64>) -> Int32).self)
let setFrontProcess = symbol("_SLPSSetFrontProcessWithOptions", as: (@convention(c) (UnsafePointer<UInt64>, UInt32, UInt32) -> Int32).self)

/// An app with the frames of its ordinary windows, to know which apps overlap.
struct Item {
    let app: NSRunningApplication
    var frames: [CGRect] = []
    var together = true // no windows of other apps in between
}

/// Apps with windows on screen, or in any Space, front to back.
func apps(_ option: CGWindowListOption, where matches: ([String: Any]) -> Bool = { _ in true }) -> [Item] {
    var items: [Item] = []
    for window in CGWindowListCopyWindowInfo([option, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] {
        // Ordinary and floating windows, but no Dock, menus or overlays.
        guard let layer = window[kCGWindowLayer as String] as? Int32, (0..<CGWindowLevelForKey(.dockWindow)).contains(layer),
              window[kCGWindowAlpha as String] as? Double ?? 1 > 0.05,
              let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds), frame.width >= 40, frame.height >= 40,
              let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(), matches(window) else { continue }
        var index = items.firstIndex { $0.app.processIdentifier == pid }
        // `isHidden` can still be true for an app that is back already, so trust the window on screen.
        if index == nil, let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy != .prohibited,
           option == .optionOnScreenOnly || !app.isHidden {
            index = items.count
            items.append(Item(app: app))
        }
        if let index, layer == 0 {
            var item = items[index]
            // Floating windows are listed first; the place of an app is that of its ordinary windows.
            if item.frames.isEmpty { items.append(items.remove(at: index)); item = items.last! }
            if !item.frames.isEmpty, items.last!.app != item.app { item.together = false }
            item.frames.append(frame)
            items[items.firstIndex { $0.app == item.app }!] = item
        }
    }
    return items
}

func spaces(of window: [String: Any]) -> [UInt64] {
    copySpaces(connection, 7, [window[kCGWindowNumber as String] as? Int ?? 0] as CFArray)?.takeRetainedValue() as? [UInt64] ?? []
}

/// What the user sees now. Leaving a full-screen Space reveals the desktop, so its windows count too.
func visibleApps() -> [Item] {
    guard inFullScreen else { return apps(.optionOnScreenOnly) }
    let current = activeSpace(connection)
    return apps(.optionAll) { spaces(of: $0).contains { $0 == current || spaceType(connection, $0) != fullScreenSpace } }
}

// MARK: Hiding

let workspace = NSWorkspace.shared
let me = NSRunningApplication.current

/// macOS leaves a full-screen Space when a window on the desktop becomes key.
/// This one is always there for that: a single invisible point.
final class Anchor: NSWindow {
    override var canBecomeKey: Bool { true }

    /// Moves to the desktop in use, so that this is the one macOS returns to.
    func settle() {
        guard !inFullScreen else { return }
        orderOut(nil)
        orderFrontRegardless()
    }
}

/// Apps hidden by the last press and not brought back by anyone since, front to back.
var hidden: [Item] = []
var previous: NSRunningApplication?
/// Apps on their way back, and the ones among them already told to unhide.
var returning: [Item] = []
var told = Set<pid_t>()
var lastHide = DispatchTime(uptimeNanoseconds: 0), lastReturn = lastHide
var menuBarWatch: NSKeyValueObservation?
var pendingReturn: DispatchWorkItem?
var spaceLeft: (() -> Void)? // what to do once macOS has left the full-screen Space

/// Windows on screen mean "show the desktop"; an empty desktop means "undo the last press".
func toggle() {
    if let pending = pendingReturn { // Pressed three times at once: stay on the desktop.
        pending.cancel()
        pendingReturn = nil
        return
    }
    if !returning.isEmpty { // Pressed again before everything was back.
        let all = returning
        returning = []
        return hide(all, keepPrevious: true)
    }
    let new = visibleApps().filter { item in !hidden.contains { $0.app == item.app } }
    if !new.isEmpty { return hide(new) }
    guard !hidden.isEmpty else { return }
    // A Finder without windows that was active for less than about 0.1 s opens a new window.
    let earliest = lastHide + 0.15
    guard DispatchTime.now() < earliest else { return bringBack() }
    let pending = DispatchWorkItem(block: bringBack)
    pendingReturn = pending
    DispatchQueue.main.asyncAfter(deadline: earliest, execute: pending)
}

func hide(_ items: [Item], keepPrevious: Bool = false) {
    let front = workspace.frontmostApplication
    if !keepPrevious { previous = front == me ? nil : front }
    // As in Windows, the next press undoes only this one: what earlier presses hid stays hidden.
    // Apps that did not obey an earlier press are kept, or they would count as new every time.
    hidden = items + hidden.filter { !$0.app.isHidden }
    spaceLeft = nil
    log("hide \(items.map { $0.app.localizedName ?? "?" }), active: \(previous?.localizedName ?? "none")")

    lastHide = .now()
    guard inFullScreen else { return hideLast(items) }
    // Clear the desktop at once and go there; the full-screen app hides when it is out of sight.
    let here = apps(.optionOnScreenOnly).map(\.app)
    items.filter { !here.contains($0.app) }.forEach { $0.app.hide() }
    spaceLeft = { hideLast(items.filter { here.contains($0.app) }) }
    becomeFront()
    anchor.makeKeyAndOrderFront(nil)
}

func hideLast(_ items: [Item]) {
    lastHide = .now()
    // WindowServer never hides the last ordinary app, and activates another one when the owner of the
    // menu bar hides. So first pass the menu bar to an app without windows: normally the Finder.
    // Not to one with windows in another Space, or macOS would switch there.
    let standIns = workspace.runningApplications.filter { app in
        app.activationPolicy == .regular && !app.isHidden && app != me && !hidden.contains { $0.app == app }
            && apps(.optionAll) { $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && !spaces(of: $0).isEmpty }.isEmpty
    }
    let hideAll = { items.forEach { $0.app.hide() } }
    if let standIn = standIns.first(where: { $0.bundleIdentifier == "com.apple.finder" }) ?? standIns.first {
        if !standIn.isActive { standIn.activate() }
        hideAll()
    } else {
        // Nobody else is left: be that app ourselves until the windows return.
        log("standing in")
        // The menu bar changes hands only when another app is active first.
        if me.isActive { items.first?.app.activate() }
        app.setActivationPolicy(.regular)
        menuBarWatch = me.observe(\.ownsMenuBar) { me, _ in
            guard me.ownsMenuBar else { return }
            menuBarWatch = nil
            hideAll()
        }
        becomeFront()
        if me.ownsMenuBar, menuBarWatch != nil { // already ours, so nothing will change
            menuBarWatch = nil
            hideAll()
        }
    }
}

func spaceChanged() {
    let action = spaceLeft
    spaceLeft = nil
    if let action {
        action()
    } else if inFullScreen, !hidden.isEmpty, DispatchTime.now() < lastHide + 1 {
        // The key was pressed while macOS was still entering this Space.
        let all = hidden
        hidden = []
        hide(all, keepPrevious: true)
    }
}

/// An ordinary app gets an icon in the Dock, unless the Dock cannot find its file. It looks first at the
/// path LaunchServices keeps for apps that were moved at launch, so point that one nowhere.
/// Should this stop working in some macOS, the icon is back while we stand in, and nothing else changes.
func stayOutOfDock() {
    let library = dlopen("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices", RTLD_NOW)
    guard let current = dlsym(library, "_LSGetCurrentApplicationASN"), let set = dlsym(library, "_LSSetApplicationInformationItem"),
          let key = dlsym(library, "_kLSLaunchBeforeTranslocationLaunchBundlePathKey"),
          let us = unsafeBitCast(current, to: (@convention(c) () -> Unmanaged<CFTypeRef>?).self)()?.takeUnretainedValue() else { return }
    typealias SetItem = @convention(c) (Int32, CFTypeRef, CFString, CFTypeRef, OpaquePointer?) -> Int32
    _ = unsafeBitCast(set, to: SetItem.self)(-2, us, key.load(as: CFString.self), "/nonexistent" as CFString, nil)
}

func becomeFront() {
    var process: UInt64 = 0
    _ = currentProcess(&process)
    _ = setFrontProcess(&process, 0, 0x200) // as if the user switched to us
}

func bringBack() {
    pendingReturn?.cancel()
    pendingReturn = nil
    menuBarWatch = nil
    returning = hidden
    hidden = []
    told = []
    lastReturn = .now()
    log("bring back \(returning.map { $0.app.localizedName ?? "?" })")
    // The app that was active goes first: it covers the rest and is what the user waits for.
    let front = previous.flatMap { $0.isTerminated ? nil : $0 } ?? returning.first?.app
    if let front {
        if returning.contains(where: { $0.app == front }) { front.unhide() }
        front.activate()
        told.insert(front.processIdentifier)
        // Still on the way out of its full-screen Space: macOS finishes that first, so go back afterwards.
        if spaceLeft != nil {
            spaceLeft = { if DispatchTime.now() < lastReturn + 1 { front.activate() } }
        }
    }
    unhideNext()
}

/// Windows of an inactive app come back right under the topmost window. So the topmost app returns
/// first and the others from back to front, each waiting for the apps it used to cover. Apps that
/// do not overlap return together.
func unhideNext() {
    guard !returning.isEmpty else { return }
    let shown = apps(.optionOnScreenOnly).map(\.app)
    let late = DispatchTime.now() > lastReturn + 0.3 // An app is stuck: do not hold up the others.
    let top = returning.firstIndex { !$0.frames.isEmpty } ?? 0
    for (index, item) in returning.enumerated() where !told.contains(item.app.processIdentifier) {
        let waits = index > top && returning.enumerated().contains { other, below in
            (other == top || other > index) && !shown.contains(below.app) && !below.app.isTerminated
                && item.frames.contains { frame in below.frames.contains(where: frame.intersects) }
        }
        if late || !waits {
            item.app.unhide()
            told.insert(item.app.processIdentifier)
        }
    }
    if !late, !returning.allSatisfy({ shown.contains($0.app) || $0.app.isTerminated }) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.002, execute: unhideNext)
    } else {
        log("all back")
        // Its first window kept the others in front; the rest of its windows belong next to it.
        if let item = returning.first(where: { $0.app == previous }), item.together, item.frames.count > 1, item.app.isActive {
            item.app.activate(options: .activateAllWindows)
        } else if let previous, returning.contains(where: { $0.app == previous }), !shown.contains(previous) {
            // macOS did not follow the app to its full-screen Space: it was too busy leaving it.
            becomeFront()
            previous.activate()
        }
        returning = []
        previous = nil
        app.setActivationPolicy(.accessory)
    }
}

// MARK: Events

final class Delegate: NSObject, NSApplicationDelegate {
    /// If our icon shows up in the Dock after all (see stayOutOfDock), a click on it brings the windows back.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hidden.isEmpty { bringBack() }
        return false
    }

    @objc func spaceDidChange() {
        anchor.settle()
        spaceChanged()
    }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
stayOutOfDock()

let anchor = Anchor(contentRect: CGRect(x: 0, y: 0, width: 1, height: 1), styleMask: .borderless, backing: .buffered, defer: false)
anchor.alphaValue = 0
anchor.ignoresMouseEvents = true
anchor.collectionBehavior = [.managed, .ignoresCycle, .fullScreenNone]
anchor.settle()
workspace.notificationCenter.addObserver(delegate, selector: #selector(Delegate.spaceDidChange),
                                         name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)

// An app the user brought back is no longer ours: if they hide it later, it stays hidden.
workspace.notificationCenter.addObserver(forName: NSWorkspace.didUnhideApplicationNotification, object: nil, queue: .main) { note in
    guard DispatchTime.now() > lastReturn + 0.5,
          let shown = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
    hidden.removeAll { $0.app == shown }
    log("\(shown.localizedName ?? "?") was brought back by the user")
    if app.activationPolicy() == .regular { app.setActivationPolicy(.accessory) }
}

var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
    log("press, \(Int((GetCurrentEventTime() - GetEventTime(event)) * 1000)) ms after the key event")
    toggle()
    return noErr
}, 1, &pressed, nil, nil)
var reference: EventHotKeyRef?
let status = RegisterEventHotKey(hotKey.code, hotKey.modifiers, EventHotKeyID(signature: 0x5344_4b54, id: 1),
                                 GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &reference)
guard status == noErr else { fail("\(hotKey.name) is already taken by another program (\(status))") }

func onSignal(_ number: Int32, _ action: @escaping () -> Void) -> DispatchSourceSignal {
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler(handler: action)
    source.resume()
    return source
}
let toggleSignal = onSignal(SIGUSR1, toggle)
// Never leave apps hidden behind when stopped.
let terminateSignal = onSignal(SIGTERM) {
    (hidden + returning).forEach { $0.app.unhide() }
    previous?.activate()
    exit(0)
}

log("ready: \(hotKey.name)")
app.run()
