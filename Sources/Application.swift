import AppKit
import SwiftUI

private final class Command: NSMenuItem {
    private var block: (() -> Void)?
    init(_ title: String, key: String = "", _ perform: @escaping () -> Void) {
        super.init(title: title, action: #selector(call), keyEquivalent: key)
        target = self
        block = perform
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func call() { block?() }
}

// The routing engine and status item live for the full session. The editor,
// graphics and pointer preview exist only while someone is looking at the map.
final class StrideApp: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let studio = Studio()
    private var item: NSStatusItem!
    private var editor: NSWindow?
    private var badges = [NSWindow]()
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var lastMarkerTime: TimeInterval = 0
    private var sleeping = false
    private var redrawTask: DispatchWorkItem?
    private let marker = PointerMarker()
    private var pauseState = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        let quiet = LaunchPolicy.isLogin(NSAppleEventManager.shared().currentAppleEvent)
        attachMenus()
        studio.onRefresh = { [weak self] in self?.refresh() }
        studio.onPreviewChange = { [weak self] in self?.updateMarker() }
        studio.identify = { [weak self] in self?.flashNumbers() }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(
            self, selector: #selector(focus), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        studio.apply()
        studio.save()
        if !quiet { show() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows present: Bool) -> Bool {
        if !LaunchPolicy.isLogin(NSAppleEventManager.shared().currentAppleEvent) { show() }
        return false
    }
    func applicationDidBecomeActive(_ notification: Notification) { studio.reviewAccess() }
    func applicationWillTerminate(_ notification: Notification) {
        redrawTask?.cancel()
        clearMarker()
        studio.engine.stop()
        studio.save()
    }
    @objc private func focus() {
        if !sleeping && pauseState != studio.pausedByApp { studio.apply() }
    }
    @objc private func sleep() {
        sleeping = true
        redrawTask?.cancel()
        studio.sleep()
        clearMarker()
    }
    @objc private func wake() {
        sleeping = false
        changed()
    }
    @objc private func changed() {
        guard !sleeping else { return }
        redrawTask?.cancel()
        studio.engine.stop()
        let next = DispatchWorkItem { [weak self] in
            self?.studio.scan()
            self?.updateMarker()
        }
        redrawTask = next
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: next)
    }
    private func show(_ page: Page? = nil) {
        if let page, studio.sheet == nil { studio.show(page) }
        if editor == nil {
            let visible = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1080, height: 780)
            let size = CGSize(
                width: max(860, min(1080, visible.width - 70)), height: max(560, min(710, visible.height - 95)))
            let window = NSWindow(
                contentRect: CGRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.title = "Stride"
            window.isRestorable = false
            window.contentMinSize = CGSize(width: 860, height: 560)
            window.delegate = self
            window.contentView = NSHostingView(rootView: Home(studio: studio, marker: marker))
            window.setContentSize(size)
            window.center()
            window.setFrameAutosaveName("StrideWorkspace2")
            editor = window
        }
        editor?.level = studio.workspace.alwaysOnTop ? .floating : .normal
        editor?.deminiaturize(nil)
        editor?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateMarker()
    }
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === editor else { return }
        clearMarker()
        studio.sheet = nil
        studio.testingRoute = nil
        studio.selectedRoute = nil
        editor = nil
    }
    func windowDidChangeOcclusionState(_ notification: Notification) { updateMarker() }
    private func refresh() {
        guard let item else { return }
        pauseState = studio.pausedByApp
        let symbol = studio.live ? "cursorarrow.motionlines" : "cursorarrow"
        item.button?.image =
            NSImage(systemSymbolName: symbol, accessibilityDescription: "Stride")
            ?? NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "Stride")
        item.button?.toolTip = "Stride · " + studio.status
        editor?.level = studio.workspace.alwaysOnTop ? .floating : .normal
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let info = NSMenuItem(title: studio.active.name + " · " + studio.status, action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(.separator())
        menu.addItem(Command("Open Stride") { [weak self] in self?.show(.map) })
        let title = studio.workspace.enabled ? "Pause routes" : "Enable routes"
        menu.addItem(Command(title) { [weak self] in self?.toggle() })
        let identify = Command("Identify displays") { [weak self] in self?.flashNumbers() }
        identify.isEnabled = studio.compatible
        menu.addItem(identify)
        menu.addItem(Command("Settings…") { [weak self] in self?.show(.settings) })
        menu.addItem(.separator())
        menu.addItem(Command("Quit Stride", key: "q") { NSApp.terminate(nil) })
    }
    private func toggle() {
        if !studio.permitted && !studio.workspace.enabled {
            show(.settings)
            return
        }
        studio.toggle()
    }
    private func attachMenus() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let status = NSMenu()
        status.delegate = self
        status.autoenablesItems = false
        item.menu = status
        let main = NSMenu()
        func group(_ name: String) -> NSMenu {
            let m = NSMenu(title: name)
            main.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = m
            return m
        }
        let app = group("Stride")
        app.addItem(Command("Settings…", key: ",") { [weak self] in self?.show(.settings) })
        app.addItem(Command("Pause or Resume", key: "e") { [weak self] in self?.toggle() })
        app.addItem(.separator())
        app.addItem(Command("Quit Stride", key: "q") { NSApp.terminate(nil) })
        let layout = group("Layout")
        layout.addItem(
            Command("New Layout…", key: "n") { [weak self] in
                guard let self, self.studio.sheet == nil else { return }
                self.show(.map)
                self.studio.sheet = .layout(nil, false)
            })
        layout.addItem(Command("Identify Displays", key: "i") { [weak self] in self?.flashNumbers() })
        let edit = group("Edit")
        edit.addItem(Command("Undo", key: "z") { [weak self] in self?.undo(false) })
        let redo = Command("Redo", key: "z") { [weak self] in self?.undo(true) }
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        for (title, action, key) in [
            ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
            ("Select All", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        let view = group("View")
        view.addItem(Command("Display Map", key: "1") { [weak self] in self?.show(.map) })
        view.addItem(Command("Fit Map", key: "0") { [weak self] in self?.studio.fit() })
        view.addItem(Command("Zoom In", key: "=") { [weak self] in self?.studio.scale(1.2) })
        view.addItem(Command("Zoom Out", key: "-") { [weak self] in self?.studio.scale(1 / 1.2) })
        view.addItem(Command("Close", key: "w") { NSApp.keyWindow?.performClose(nil) })
        NSApp.mainMenu = main
    }
    func undo(_ forward: Bool) {
        if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
            if forward { text.undoManager?.redo() } else { text.undoManager?.undo() }
        } else {
            studio.undo(forward)
        }
    }
    func updateMarker() {
        guard let editor, editor.isVisible, editor.occlusionState.contains(.visible),
            studio.workspace.preview, studio.page == .map, studio.testingRoute == nil,
            !sleeping, studio.compatible
        else {
            clearMarker()
            return
        }
        guard localMonitor == nil else { return }
        let events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
        ]
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            self?.track(event)
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            self?.track(event)
        }
        marker.location = CGEvent(source: nil)?.location
    }
    private func track(_ event: NSEvent) {
        guard event.timestamp - lastMarkerTime >= 1.0 / 30 else { return }
        lastMarkerTime = event.timestamp
        marker.location = event.cgEvent?.location
    }
    private func clearMarker() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        marker.location = nil
    }
    private func flashNumbers() {
        guard studio.compatible else { return }
        badges.forEach { $0.orderOut(nil) }
        badges.removeAll()
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
                let m = studio.active.monitors.first(where: { $0.bounds == CGDisplayBounds(number) })
            else { continue }
            let rect = CGRect(x: screen.frame.midX - 114, y: screen.frame.midY - 65, width: 228, height: 130)
            let tag = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
            tag.level = .statusBar
            tag.backgroundColor = .clear
            tag.isOpaque = false
            tag.hasShadow = true
            tag.ignoresMouseEvents = true
            tag.isReleasedWhenClosed = false
            tag.contentView = NSHostingView(
                rootView:
                    VStack(spacing: 6) {
                        Text("\(m.id)").font(.system(size: 54, weight: .bold, design: .rounded))
                        Text(m.dimensions).font(.headline)
                    }
                    .frame(width: 228, height: 130).foregroundStyle(.white).background(
                        Color.evergreen, in: RoundedRectangle(cornerRadius: 24)))
            tag.orderFrontRegardless()
            badges.append(tag)
        }
        let batch = badges
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            batch.forEach { $0.orderOut(nil) }
            self?.badges.removeAll { batch.contains($0) }
        }
    }
}
