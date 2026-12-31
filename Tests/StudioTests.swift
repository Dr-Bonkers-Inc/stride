import AppKit
import Foundation

@main struct StudioTests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let screens = DesktopLayout.example
        let first = DesktopLayout.automatic(screens)
        precondition(first.links.count == 2 && first.valid)
        precondition(first.fits(screens.reversed()))
        let host = Studio(offline: true)
        let base = host.active
        host.toggle()
        precondition(!host.live && !host.workspace.enabled)
        host.toggle()
        precondition(host.live)
        host.switchTo(1)
        precondition(!host.live && !host.compatible)
        host.switchTo(0)
        precondition(host.live && host.compatible)
        host.editLayout(name: "Another layout", index: 0, copy: true, priority: 30)
        precondition(host.workspace.profiles.count == 3 && host.active.name == "Another layout")
        host.move(1, by: CGPoint(x: 48, y: -20))
        host.editLayout(name: "Office", index: 2, copy: false, priority: 40)
        precondition(host.workspace.offsets["Office"]?[1] == CGPoint(x: 48, y: -20))
        host.resetPositions()
        precondition(host.workspace.offsets["Office"] == nil)
        host.workspace.choose(for: [screens[0]])
        precondition(host.active.monitors.count == 1)
        host.workspace.choose(for: screens)
        precondition(host.active.name == "Office")
        host.removeLayout(2)
        precondition(host.active == base)
        host.editLayout(name: "New", index: nil, copy: false, priority: 12)
        precondition(host.active.name == "New")
        host.removeLayout(host.workspace.current)
        precondition(host.active == base)
        print("Layout lifecycle, priority, map offsets, toggling and offline pause passed.")

        let tall = Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 1728, height: 1440))
        let r1 = Monitor(id: 2, bounds: CGRect(x: 1728, y: 0, width: 1280, height: 720))
        let r2 = Monitor(id: 3, bounds: CGRect(x: 1728, y: 720, width: 1280, height: 720))
        let p = DesktopLayout.automatic([tall, r1, r2])
        precondition(p.links.count == 3 && p.valid)
        let halves = p.links.map(\.a).filter { $0.display == 1 }.sorted { $0.start < $1.start }
        precondition(
            halves.count == 2 && halves[0].start == 0 && halves[1].end == 1 && halves[0].end == halves[1].start)
        precondition(p.freeEdge(1, .right) == nil)
        for y in 0..<1440 {
            var route = PointerRouter(monitors: p.monitors, links: p.links, minimumSpeed: 0)!
            route.reset(at: CGPoint(x: 1720, y: y))
            guard
                let result = route.transition(to: CGPoint(x: 1730, y: y), movement: { CGVector(dx: 10, dy: 0) })
            else { fatalError("Dead row") }
            precondition((y < 720 ? r1 : r2).bounds.contains(result))
        }
        print("Multi-neighbour edge division and 1,440 simulated rows passed.")

        let original = host.active.links[0]
        precondition(host.active.problem(original) != nil)
        precondition(host.active.problem(original, editing: 0) == nil)
        var partial = original
        partial.a.end = 0.25
        partial.inverted = true
        host.commit(partial, index: 0)
        precondition(host.active.links[0].inverted)
        let free = host.active.freeEdge(partial.a.display, partial.a.side)!
        precondition(free.start == 0.25)
        var extra = Link(a: free, b: Edge(display: 1, side: .bottom), color: "#576BCD")
        host.commit(extra, index: nil)
        precondition(host.active.links.count == 3)
        host.undo(false)
        precondition(host.active.links.count == 2)
        host.undo(true)
        precondition(host.active.links.count == 3)
        host.removeRoute(2)
        host.undo(false)
        precondition(host.active.links.count == 3)
        extra.b = extra.a
        precondition(host.active.problem(extra, editing: 2) != nil)
        host.restoreAutomatic()
        precondition(host.active.links == base.links)
        for link in host.active.links {
            for i in 0...100 {
                let pts = link.location(Double(i) / 100, in: host.active)!
                precondition(host.active.monitor(link.a.display)!.bounds.contains(pts.0))
                precondition(host.active.monitor(link.b.display)!.bounds.contains(pts.1))
            }
        }
        let preview = Projection(
            host.active, size: CGSize(width: 750, height: 314), offsets: [:], zoom: 1, pan: .zero)
        for m in host.active.monitors {
            let r = preview.frames[m.id]!
            for side in Side.allCases {
                let half = Edge(display: m.id, side: side)
                precondition(preview.edge(half.point(in: r, fraction: 0.5)) == half)
            }
            precondition(preview.hit(CGPoint(x: r.midX, y: r.midY))?.0 == m.id)
        }
        print("Precise route ranges, collision checks, undo, redo, 202 previews and map hit tests passed.")

        var data = host.workspace
        data.pausedApps = ["org.example.paint"]
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("Setups.json")
        let previous = try JSONEncoder().encode(data)
        try previous.write(to: old)
        var restored = try Workspace.load(folder: root, screens: screens)
        precondition(restored == data)
        restored.threshold = 3
        try restored.save(folder: root)
        let reloaded = try Workspace.load(folder: root, screens: screens)
        let oldAgain = try Data(contentsOf: old)
        precondition(oldAgain == previous && reloaded.threshold == 3 && reloaded == restored)
        let broken = Data("invalid".utf8)
        try broken.write(to: root.appendingPathComponent("Workspace.json"))
        do {
            _ = try Workspace.load(folder: root, screens: screens)
            fatalError("Bad file accepted")
        } catch {}
        print("Local workspace migration, round-trip and damaged file protection passed.")
        var cycling = host.workspace
        let tallSide = Monitor(id: 2, bounds: CGRect(x: 1728, y: -300, width: 1080, height: 1920))
        let above = Monitor(id: 5, bounds: CGRect(x: 50, y: -900, width: 1440, height: 900))
        let below = Monitor(id: 6, bounds: CGRect(x: 250, y: 1117, width: 1280, height: 720))
        let arrangements = [
            [screens[0]], Array(screens.prefix(2)), [screens[0], screens[2]],
            [screens[0], above], [screens[0], below], [screens[0], tallSide], [tall, r1, r2],
        ]
        var steadyCount = 0
        for i in 0..<25 {
            for layout in arrangements {
                cycling.choose(for: layout)
                precondition(cycling.active.fits(layout) && cycling.valid)
                let selected = cycling.current
                cycling.choose(for: [])
                precondition(cycling.current == selected)
                let swapped = screens.reversed().enumerated().map {
                    Monitor(id: $0.offset + 47, bounds: $0.element.bounds)
                }
                cycling.choose(for: swapped)
                precondition(cycling.active == base)
                let restored = try JSONDecoder().decode(Workspace.self, from: JSONEncoder().encode(cycling))
                precondition(restored == cycling)
            }
            if i == 0 { steadyCount = cycling.profiles.count }
            precondition(cycling.profiles.count == steadyCount)
        }
        print("175 simulated desktop reconnects and save/load cycles passed.")
        let event = NSAppleEventDescriptor(
            eventClass: kCoreEventClass, eventID: kAEOpenApplication, targetDescriptor: nil,
            returnID: Int16(kAutoGenerateReturnID), transactionID: Int32(kAnyTransactionID))
        precondition(!LaunchPolicy.isLogin(event))
        event.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        precondition(LaunchPolicy.isLogin(event))
        print("Login marker and manual launch policy passed.")
    }
}
