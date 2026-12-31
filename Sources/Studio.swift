import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable {
    case map = "Display map"
    case motion = "Movement"
    case exclusions = "App rules"
    case settings = "Settings"
    case guide = "Guide"
    var icon: String {
        switch self {
        case .map: return "display.2"
        case .motion: return "waveform.path"
        case .exclusions: return "app.badge"
        case .settings: return "gearshape"
        case .guide: return "book"
        }
    }
}

enum StudioSheet: Identifiable {
    case link(Int?, Link)
    case layout(Int?, Bool)
    case removeLayout(Int)
    case automatic
    var id: String {
        switch self {
        case .link(let index, _): return "link-\(index ?? -1)"
        case .layout(let index, let copy): return "layout-\(index ?? -1)-\(copy)"
        case .removeLayout(let index): return "remove-\(index)"
        case .automatic: return "automatic"
        }
    }
}

final class Studio: ObservableObject {
    @Published var workspace: Workspace
    @Published var page: Page = .map { didSet { onPreviewChange?() } }
    @Published var sheet: StudioSheet?
    @Published var screens: [Monitor]
    @Published var warning: String?
    @Published var selectedRoute: Int?
    @Published var testingRoute: Int? { didSet { onPreviewChange?() } }
    @Published var testPosition: Double = 0.15
    @Published var zoom: CGFloat = 1
    @Published var pan: CGSize = .zero
    @Published private(set) var live = false
    @Published private(set) var permitted = false
    @Published private(set) var status = "Paused"
    @Published private(set) var login = false
    @Published private(set) var waitingForLogin = false
    @Published var undoList = [[Link]]()
    @Published var redoList = [[Link]]()
    let engine = PointerEngine()
    let offline: Bool
    var storageEnabled = true
    var active: Profile { workspace.active }
    var compatible: Bool { active.fits(screens) }
    var pausedByApp: Bool {
        guard !offline, !workspace.pausedApps.isEmpty,
            let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        else { return false }
        return workspace.pausedApps.contains(id)
    }
    var onRefresh: (() -> Void)?
    var identify: (() -> Void)?
    var onPreviewChange: (() -> Void)?
    var deviceNames: [Int: String] {
        if offline { return [1: "MacBook Pro", 2: "Studio Display", 3: "Desk monitor"] }
        var names: [Int: String] = [:]
        if compatible {
            for screen in NSScreen.screens {
                guard let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32,
                    let mon = active.monitors.first(where: { $0.bounds == CGDisplayBounds(n) })
                else { continue }
                names[mon.id] = screen.localizedName
            }
        }
        return names
    }
    func title(_ id: Int) -> String { active.monitor(id)?.title ?? "Display \(id)" }
    init(offline: Bool = false) {
        self.offline = offline
        let current = offline ? DesktopLayout.example : DesktopLayout.capture()
        screens = current
        let first = DesktopLayout.automatic(current, name: offline ? "Studio desk" : "My desk")
        if offline {
            let compact = DesktopLayout.automatic(Array(current.prefix(2)), name: "Home office")
            workspace = Workspace(profiles: [first, compact], enabled: true)
            permitted = true
            live = true
            status = "Active"
        } else {
            do { workspace = try Workspace.load(folder: Workspace.folder, screens: current) } catch {
                workspace = Workspace(profiles: [first])
                storageEnabled = false
                warning =
                    "Couldn’t load the saved workspace. Changes are temporary to protect the existing file."
            }
            permitted = AXIsProcessTrusted()
        }
        engine.onFailure = { [weak self] in
            guard let self else { return }
            self.workspace.enabled = false
            self.apply()
            self.warning = "macOS stopped forwarding movement. Enable Stride to retry."
        }
        refreshLogin()
    }
    func save() {
        guard !offline, storageEnabled, !active.monitors.isEmpty else { return }
        do { try workspace.save(folder: Workspace.folder) } catch {
            warning = "Couldn’t save your changes. " + error.localizedDescription
        }
    }
    func refreshLogin() {
        guard !offline else { return }
        let state = SMAppService.mainApp.status
        login = state == .enabled || state == .requiresApproval
        waitingForLogin = state == .requiresApproval
    }
    func changeLogin(_ flag: Bool) {
        guard !offline else {
            login = flag
            return
        }
        do {
            if flag { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { warning = "Couldn’t change the login setting. " + error.localizedDescription }
        refreshLogin()
        if waitingForLogin { SMAppService.openSystemSettingsLoginItems() }
    }
    func apply() {
        engine.stop()
        live = false
        if !offline { permitted = AXIsProcessTrusted() }
        if !workspace.enabled {
            status = "Paused"
        } else if !compatible {
            status = "Layout offline"
        } else if active.links.isEmpty {
            status = "No routes"
        } else if pausedByApp {
            status = "App rule"
        } else if !permitted {
            status = "Permission needed"
        } else if offline
            || engine.start(
                monitors: active.monitors, links: active.links, minimumSpeed: workspace.threshold,
                allowDrag: workspace.dragging, smooth: workspace.smoothCrossings ?? true)
        {
            live = true
            status = "Active"
        } else {
            status = "Input unavailable"
        }
        onRefresh?()
    }
    func sleep() {
        engine.stop()
        live = false
        status = "Sleeping"
        onRefresh?()
    }
    func reviewAccess() {
        guard !offline else { return }
        if permitted != AXIsProcessTrusted() || (status == "Input unavailable" && permitted) { apply() }
        refreshLogin()
    }
    func toggle() {
        if !permitted && !workspace.enabled && !offline {
            page = .settings
            return
        }
        workspace.enabled.toggle()
        save()
        apply()
    }
    func askPermission() {
        guard !offline else { return }
        workspace.enabled = true
        save()
        apply()
        if !permitted {
            let opt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([opt: true] as CFDictionary)
            NSWorkspace.shared.open(
                URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }
    func scan() {
        guard !offline else { return }
        let current = DesktopLayout.capture()
        if current == screens, compatible {
            apply()
            return
        }
        if screens != current { sheet = nil }
        screens = current
        if !current.isEmpty {
            if active.monitors.isEmpty {
                workspace.profiles[workspace.current] = DesktopLayout.automatic(current)
            }
            workspace.choose(for: current)
        }
        resetCanvas()
    }
    func show(_ section: Page) {
        if section != .map { testingRoute = nil }
        page = section
    }
    func switchTo(_ index: Int) {
        guard workspace.profiles.indices.contains(index) else { return }
        workspace.current = index
        page = .map
        resetCanvas()
    }
    func resetCanvas() {
        testingRoute = nil
        selectedRoute = nil
        undoList = []
        redoList = []
        fit()
        save()
        apply()
    }
    func fit() {
        zoom = 1
        pan = .zero
    }
    func scale(_ by: CGFloat) { zoom = max(0.45, min(4, zoom * by)) }
    func move(_ id: Int, by shift: CGPoint) {
        let name = active.name
        var offsets = workspace.offsets[name] ?? [:]
        let old = offsets[id] ?? .zero
        offsets[id] = CGPoint(x: round(old.x + shift.x), y: round(old.y + shift.y))
        workspace.offsets[name] = offsets
        save()
    }
    func resetPositions() {
        workspace.offsets[active.name] = nil
        fit()
        save()
    }
    func editLayout(name: String, index: Int?, copy: Bool, priority: Int) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 48 else { return }
        if let i = index, workspace.profiles.indices.contains(i) {
            let old = workspace.profiles[i].name
            guard old == trimmed && !copy || workspace.unique(trimmed) == trimmed else { return }
            let offset = workspace.offsets[old]
            if copy {
                var item = workspace.profiles[i]
                item.name = trimmed
                workspace.profiles.append(item)
                workspace.current = workspace.profiles.count - 1
            } else {
                workspace.profiles[i].name = trimmed
                workspace.offsets.removeValue(forKey: old)
                workspace.priority.removeValue(forKey: old)
            }
            workspace.offsets[trimmed] = offset
        } else {
            guard !screens.isEmpty, workspace.unique(trimmed) == trimmed else { return }
            workspace.profiles.append(DesktopLayout.automatic(screens, name: trimmed))
            workspace.current = workspace.profiles.count - 1
        }
        workspace.priority[trimmed] = priority
        sheet = nil
        page = .map
        resetCanvas()
    }
    func removeLayout(_ i: Int) {
        guard workspace.profiles.count > 1, workspace.profiles.indices.contains(i) else { return }
        let old = workspace.profiles[i].name
        workspace.profiles.remove(at: i)
        workspace.priority[old] = nil
        workspace.offsets[old] = nil
        if workspace.current > i {
            workspace.current -= 1
        } else if workspace.current == i {
            workspace.current = 0
            workspace.choose(for: screens)
        }
        sheet = nil
        page = .map
        resetCanvas()
    }
    func updateLinks(_ links: [Link], remember: Bool = true) {
        if remember && active.links != links {
            undoList = Array((undoList + [active.links]).suffix(64))
            redoList = []
        }
        testingRoute = nil
        selectedRoute = nil
        workspace.profiles[workspace.current].links = links
        save()
        apply()
    }
    func undo(_ forward: Bool) {
        guard sheet == nil, page == .map else { return }
        if forward {
            guard let edits = redoList.popLast() else { return }
            undoList.append(active.links)
            updateLinks(edits, remember: false)
        } else {
            guard let edits = undoList.popLast() else { return }
            redoList.append(active.links)
            updateLinks(edits, remember: false)
        }
    }
    func edit(_ index: Int) {
        guard active.links.indices.contains(index) else { return }
        sheet = .link(index, active.links[index])
    }
    func propose(from: Edge? = nil, to: Edge? = nil) {
        let order: [Side] = [.right, .left, .bottom, .top]
        let available = active.monitors.flatMap { m in order.compactMap { active.freeEdge(m.id, $0) } }
        guard let a = from ?? available.first else {
            warning = "All edges are in use. Shorten an existing route to make room."
            return
        }
        let b =
            to ?? available.first { $0.display != a.display && $0.side == a.side.opposite } ?? available.first {
                $0.display != a.display
            } ?? available.first { !$0.intersects(a) }
        guard let b else {
            warning = "Choose two free edge sections."
            return
        }
        let hue =
            DesktopLayout.swatches.first { hex in !active.links.contains { $0.color == hex } }
            ?? DesktopLayout.swatches[active.links.count % DesktopLayout.swatches.count]
        sheet = .link(nil, Link(a: a, b: b, color: hue))
    }
    func commit(_ route: Link, index: Int?) {
        if let error = active.problem(route, editing: index) {
            warning = error
            return
        }
        var next = active.links
        if let index {
            guard next.indices.contains(index) else { return }
            next[index] = route
        } else {
            next.append(route)
        }
        updateLinks(next)
        sheet = nil
    }
    func removeRoute(_ index: Int) {
        var links = active.links
        guard links.indices.contains(index) else { return }
        links.remove(at: index)
        updateLinks(links)
        sheet = nil
    }
    func restoreAutomatic() {
        updateLinks(DesktopLayout.automatic(active.monitors).links)
        sheet = nil
    }
    func addRule() {
        guard !offline else { return }
        let pick = NSOpenPanel()
        pick.directoryURL = URL(fileURLWithPath: "/Applications")
        pick.allowedContentTypes = [.applicationBundle]
        guard pick.runModal() == .OK, let url = pick.url, let id = Bundle(url: url)?.bundleIdentifier,
            id != Bundle.main.bundleIdentifier, !workspace.pausedApps.contains(id)
        else { return }
        workspace.pausedApps.append(id)
        save()
        apply()
    }
}
