import AppKit
import MetalKit
import SwiftUI
import Carbon.HIToolbox
import Combine

final class Desk {
    let window: NSWindow, view: MTKView, renderer: Renderer
    private var token: NSObjectProtocol?

    init?(_ screen: NSScreen, _ s: TreeSettings) {
        guard let r = Renderer(s) else { return nil }
        renderer = r
        r.insets = (screen.frame.maxY - screen.visibleFrame.maxY, screen.visibleFrame.minY - screen.frame.minY)
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Above the wallpaper, below the desktop icons.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = false; window.backgroundColor = .clear; window.hasShadow = false
        view = MTKView(frame: NSRect(origin: .zero, size: screen.frame.size), device: r.device)
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = s.fps
        view.delegate = r
        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.orderFront(nil)
        // Rest whenever something covers the whole desktop.
        token = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            self?.rest()
        }
        // A window that starts out covered may never get a change notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.rest() }
    }
    private func rest() { if view.delegate != nil { view.isPaused = !window.occlusionState.contains(.visible) } }
    func close() {
        if let token { NotificationCenter.default.removeObserver(token) }
        view.isPaused = true; view.delegate = nil; window.close()
    }
}

final class App: NSObject, NSApplicationDelegate {
    let store = Store()
    var desks = [Desk](), item: NSStatusItem!, panel: NSPanel?
    var hotKey: EventHotKeyRef?, hotKeyStatus: OSStatus = -1
    private var iconsHidden = false

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self; item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.toolTip = "Ginkgo: click for controls, right-click to show or hide the tree"
        store.onChange = { [weak self] old, new in self?.changed(old, new) }
        NotificationCenter.default.addObserver(self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        registerHotKey()
        rebuild(); icon(); applyDesktopIcons()
        if !CommandLine.arguments.contains("--quiet") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.showPanel() } }
    }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows f: Bool) -> Bool { showPanel(); return false }
    func applicationWillTerminate(_ n: Notification) {
        // Never quit while someone's desktop icons are still hidden.
        if iconsHidden { setDesktopIconsVisible(true) }
    }

    @objc func rebuild() {
        desks.forEach { $0.close() }; desks = []
        guard store.s.isOn else { return }
        let screens = store.s.allDisplays ? NSScreen.screens : Array(NSScreen.screens.prefix(1))
        desks = screens.compactMap { Desk($0, store.s) }
    }
    func changed(_ old: TreeSettings, _ new: TreeSettings) {
        if old.isOn != new.isOn || old.allDisplays != new.allDisplays { rebuild(); icon() }
        if old.isOn != new.isOn || old.hideIcons != new.hideIcons { applyDesktopIcons() }
        guard old.isOn == new.isOn, old.allDisplays == new.allDisplays else { return }
        for d in desks { d.renderer.settings = new; d.view.preferredFramesPerSecond = new.fps }
    }
    /// Shows or hides every icon and folder on the desktop (position and contents are untouched,
    /// macOS just stops drawing the desktop layer; Finder remembers where everything was).
    func applyDesktopIcons() {
        setDesktopIconsVisible(!(store.s.isOn && store.s.hideIcons))
    }
    private func setDesktopIconsVisible(_ visible: Bool) {
        guard visible == iconsHidden else { return } // already in the desired state
        iconsHidden = !visible
        let defaults = Process()
        defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        defaults.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", visible ? "true" : "false"]
        try? defaults.run(); defaults.waitUntilExit()
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        relaunch.arguments = ["Finder"]
        try? relaunch.run()
    }
    func icon() {
        let i = NSImage(systemSymbolName: store.s.isOn ? "tree.fill" : "tree", accessibilityDescription: "Ginkgo")
        i?.isTemplate = true; item.button?.image = i
    }
    @objc func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp { store.s.isOn.toggle(); return }
        if let p = panel, p.isVisible { p.orderOut(nil) } else { showPanel() }
    }
    func showPanel() {
        if panel == nil {
            let host = NSHostingController(rootView: ControlCentre(store: store))
            host.sizingOptions = .preferredContentSize
            let p = NSPanel(contentViewController: host)
            p.styleMask = [.titled, .closable, .utilityWindow, .nonactivatingPanel]
            p.title = "Ginkgo"; p.level = .floating; p.isFloatingPanel = true; p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false; p.collectionBehavior = [.moveToActiveSpace]
            panel = p
        }
        guard let p = panel else { return }
        p.layoutIfNeeded()
        if let b = item.button?.window, let scr = b.screen ?? NSScreen.main {
            let v = scr.visibleFrame, f = p.frame
            let x = min(max(b.frame.midX - f.width / 2, v.minX + 8), v.maxX - f.width - 8)
            p.setFrameTopLeftPoint(NSPoint(x: x, y: v.maxY - 6))
        }
        p.makeKeyAndOrderFront(nil)
    }
    func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            guard let ctx else { return noErr }
            Unmanaged<App>.fromOpaque(ctx).takeUnretainedValue().store.s.isOn.toggle(); return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        hotKeyStatus = RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x474B474F, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }
}

func writePNG(_ i: CGImage, _ path: String) {
    try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}

// Developer checks: Ginkgo --snapshot out.png width height scale seconds [settings JSON overrides]
let args = CommandLine.arguments
if args.count >= 7, args[1] == "--snapshot" {
    var s = TreeSettings()
    if args.count > 7, let base = try? JSONEncoder().encode(s), var o = (try? JSONSerialization.jsonObject(with: base)) as? [String: Any],
       let add = (try? JSONSerialization.jsonObject(with: Data(args[7].utf8))) as? [String: Any] {
        o.merge(add) { $1 }
        if let d = try? JSONSerialization.data(withJSONObject: o), let v = try? JSONDecoder().decode(TreeSettings.self, from: d) { s = v } else { print("bad overrides") }
    }
    if let r = Renderer(s), let i = r.snapshot(Int(args[3])!, Int(args[4])!, scale: CGFloat(Double(args[5])!), seconds: Float(args[6])!) {
        var out = i
        // See-through renders are shown over a sample wallpaper.
        if s.backdrop < 1, let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
           let g = CGGradient(colorsSpace: nil, colors: [CGColor(red: 0.10, green: 0.16, blue: 0.30, alpha: 1), CGColor(red: 0.45, green: 0.55, blue: 0.70, alpha: 1)] as CFArray, locations: nil) {
            c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: i.height), options: [])
            c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); out = c.makeImage() ?? i
        }
        writePNG(out, args[2]); exit(0)
    }
    exit(1)
}
// Ginkgo --selfcheck folder: exercises the real windows and controls, then restores your settings.
@MainActor func selfCheck(_ a: App, _ dir: String) async {
    let saved = a.store.s, hadSaved = UserDefaults.standard.data(forKey: Store.key) != nil
    func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    func cpu() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }
    func shot(_ name: String) {
        // An app may always capture its own windows.
        for (w, n) in [(a.panel as NSWindow?, "panel-"), (a.desks.first?.window, "desk-")] {
            guard let w, let i = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(w.windowNumber), [.boundsIgnoreFraming]) else { continue }
            writePNG(i, dir + "/" + n + name)
        }
        print(name, "panel frame:", a.panel?.frame ?? .zero)
    }
    a.store.s = TreeSettings(); await wait(1.5)
    print("displays:", a.desks.count, "desktop visible:", a.desks.map { $0.window.occlusionState.contains(.visible) }, "panel:", a.panel?.frame ?? .zero)
    shot("on.png")
    print("paused on its own:", a.desks.map { $0.view.isPaused }, "icon:", a.item.button?.image != nil, "icon frame:", a.item.button?.window?.frame ?? .zero, "shortcut status:", a.hotKeyStatus)
    a.desks.forEach { $0.view.isPaused = false } // measure the working cost even if windows cover the desktop
    let f0 = a.desks.first?.renderer.frames ?? 0, c0 = cpu(), t0 = CACurrentMediaTime()
    await wait(8)
    let dt = CACurrentMediaTime() - t0
    print(String(format: "running: %.1f fps, %.1f%% of one core", Double((a.desks.first?.renderer.frames ?? 0) - f0) / dt, (cpu() - c0) / dt * 100))
    a.store.s.isOn = false; await wait(0.5)
    print("off: tree windows =", a.desks.count); shot("off.png")
    let c1 = cpu(); await wait(3); print(String(format: "off: %.1f%% of one core", (cpu() - c1) / 3 * 100))
    a.store.s.isOn = true; a.store.s.palette = .custom; a.store.s.charSet = .custom; a.store.s.cell = 14; a.desks.forEach { $0.view.isPaused = false }; await wait(1.5)
    print("on again: tree windows =", a.desks.count, "frames =", a.desks.first?.renderer.frames ?? 0, "saved:", UserDefaults.standard.data(forKey: Store.key) != nil)
    shot("custom.png")
    a.store.s = saved
    if !hadSaved { UserDefaults.standard.removeObject(forKey: Store.key) }
    exit(0)
}
let app = NSApplication.shared, delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
if args.count == 3, args[1] == "--selfcheck" { Task { @MainActor in try? await Task.sleep(nanoseconds: 1_000_000_000); await selfCheck(delegate, args[2]) } }
app.run()
