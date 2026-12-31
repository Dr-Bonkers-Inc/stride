import CoreGraphics
import Foundation

extension Side {
    var isVertical: Bool { self == .left || self == .right }
    var opposite: Side {
        switch self {
        case .left: return .right
        case .right: return .left
        case .top: return .bottom
        case .bottom: return .top
        }
    }
    var label: String { rawValue.capitalized }
}
extension Monitor {
    var dimensions: String { "\(Int(bounds.width)) × \(Int(bounds.height))" }
    var isMain: Bool { bounds.origin == .zero }
    var title: String { isMain ? "Main display" : "Display \(id)" }
}
extension Edge {
    var whole: Bool { start == 0 && end == 1 }
    var span: String {
        if whole { return "Full edge" }
        return String(format: "%.1f–%.1f%%", 100 * start, 100 * end).replacingOccurrences(of: ".0", with: "")
    }
    func intersects(_ b: Edge) -> Bool {
        display == b.display && side == b.side && min(end, b.end) - max(start, b.start) > 1e-9
    }
    func point(in r: CGRect, fraction: Double) -> CGPoint {
        let u = start + (end - start) * fraction
        switch side {
        case .left: return CGPoint(x: r.minX, y: r.minY + u * r.height)
        case .right: return CGPoint(x: r.maxX, y: r.minY + u * r.height)
        case .top: return CGPoint(x: r.minX + u * r.width, y: r.minY)
        case .bottom: return CGPoint(x: r.minX + u * r.width, y: r.maxY)
        }
    }
}
extension Link {
    // Work in display points, matching the router's integer endpoints.
    func location(_ t: Double, in profile: Profile) -> (CGPoint, CGPoint)? {
        guard let s = profile.monitor(a.display), let d = profile.monitor(b.display) else { return nil }
        func at(_ e: Edge, _ r: CGRect, _ f: Double) -> CGPoint {
            let b = CGRect(x: r.minX, y: r.minY, width: r.width - 1, height: r.height - 1)
            let p = e.point(in: b, fraction: f)
            return CGPoint(x: floor(p.x + 0.5), y: floor(p.y + 0.5))
        }
        let p = at(a, s.bounds, t)
        let along = a.side.isVertical ? p.y - s.bounds.minY : p.x - s.bounds.minX
        let full = (a.side.isVertical ? s.bounds.height : s.bounds.width) - 1
        let phase = max(0, min(1, (along / full - a.start) / (a.end - a.start)))
        let q = at(b, d.bounds, inverted ? 1 - phase : phase)
        return (p, CGPoint(x: min(q.x, d.bounds.maxX - 2), y: min(q.y, d.bounds.maxY - 2)))
    }
}
extension Profile {
    func monitor(_ id: Int) -> Monitor? { monitors.first { $0.id == id } }
    func fits(_ screens: [Monitor]) -> Bool {
        !screens.isEmpty && monitors.count == screens.count
            && monitors.allSatisfy { m in screens.contains { $0.bounds == m.bounds } }
    }
    func problem(_ link: Link, editing: Int? = nil) -> String? {
        if link.a.intersects(link.b) { return "Choose two separate edge ranges." }
        for edge in [link.a, link.b] {
            guard let m = monitor(edge.display) else { return "This display is missing from the layout." }
            let length = edge.side.isVertical ? m.bounds.height : m.bounds.width
            if edge.start < 0 || edge.end > 1 || (edge.end - edge.start) * (length - 1) < 0.999999 {
                return "The range needs at least one point between its ends."
            }
            if let match = links.indices.first(where: { i in
                i != editing && (edge.intersects(links[i].a) || edge.intersects(links[i].b))
            }) {
                return
                    "\(m.title)’s \(edge.side.rawValue) edge overlaps route \(match+1). Shorten one of the ranges."
            }
        }
        return nil
    }
    func freeEdge(_ display: Int, _ side: Side, excluding: Int? = nil) -> Edge? {
        let occupied = links.indices.filter { $0 != excluding }.flatMap { [links[$0].a, links[$0].b] }
            .filter { $0.display == display && $0.side == side }.sorted { $0.start < $1.start }
        var best: Edge?
        var pos = 0.0
        for stop in occupied + [Edge(display: display, side: side, start: 1, end: 1)] {
            if stop.start - pos > (best.map { $0.end - $0.start } ?? 0) {
                best = Edge(display: display, side: side, start: pos, end: stop.start)
            }
            pos = max(pos, stop.end)
        }
        return best
    }
    var valid: Bool {
        !name.isEmpty && !monitors.isEmpty && Set(monitors.map(\.id)).count == monitors.count
            && monitors.allSatisfy { m in monitors.filter { $0.bounds == m.bounds }.count == 1 }
            && monitors.allSatisfy {
                $0.bounds.width > 1 && $0.bounds.height > 1 && $0.bounds.width < 1e6 && $0.bounds.height < 1e6
                    && abs($0.bounds.minX) < 1e7 && abs($0.bounds.minY) < 1e7
            } && links.indices.allSatisfy { problem(links[$0], editing: $0) == nil }
    }
}
enum DesktopLayout {
    static let swatches = ["#14866C", "#E96935", "#576BCD", "#AF5480", "#117AA4", "#BB8B29"]
    static func capture() -> [Monitor] {
        var n: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &n) == .success, n > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(n))
        let capacity = n
        guard CGGetActiveDisplayList(capacity, &ids, &n) == .success else { return [] }
        var result = [Monitor]()
        for id in [CGMainDisplayID()] + Array(ids.prefix(Int(n)))
        where id != kCGNullDirectDisplay && CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay {
            let rect = CGDisplayBounds(id)
            if rect.width > 1 && rect.height > 1 && !result.contains(where: { $0.bounds == rect }) {
                result.append(Monitor(id: result.count + 1, bounds: rect))
            }
        }
        return result
    }
    // Find touching boundaries. If two neighbours occupy the
    // same side, divide that side at the gap between their overlap intervals.
    static func automatic(_ screens: [Monitor], name: String = "My desk") -> Profile {
        struct Joint {
            var a, b: Edge
            var from, to: CGFloat
        }
        var joints = [Joint]()
        for m in screens {
            for n in screens where n.id != m.id {
                let r = m.bounds
                let s = n.bounds
                let side: Side
                if r.maxX == s.minX {
                    side = .right
                } else if r.maxY == s.minY {
                    side = .bottom
                } else {
                    continue
                }
                let low = side.isVertical ? max(r.minY, s.minY) : max(r.minX, s.minX)
                let high = side.isVertical ? min(r.maxY, s.maxY) : min(r.maxX, s.maxX)
                guard high - low >= 2 else { continue }
                joints.append(
                    Joint(
                        a: Edge(display: m.id, side: side), b: Edge(display: n.id, side: side.opposite),
                        from: low, to: high))
            }
        }
        // A half-point division assigns each physical row to one neighbour.
        joints.sort { $0.from < $1.from }
        for screen in screens {
            for side in Side.allCases {
                let match = Edge(display: screen.id, side: side)
                let indices = joints.indices.filter { joints[$0].a == match || joints[$0].b == match }
                guard indices.count > 1 else { continue }
                let origin = side.isVertical ? screen.bounds.minY : screen.bounds.minX
                let span = (side.isVertical ? screen.bounds.height : screen.bounds.width) - 1
                var start = 0.0
                for (k, i) in indices.enumerated() {
                    let end =
                        k + 1 < indices.count
                        ? ((joints[i].to + joints[indices[k + 1]].from - 1) / 2 - origin) / span : 1
                    let edge = Edge(display: screen.id, side: side, start: start, end: end)
                    if joints[i].a == match { joints[i].a = edge } else { joints[i].b = edge }
                    start = end
                }
            }
        }
        joints.sort { a, b in
            let m = screens.first { $0.id == a.a.display }!.bounds
            let n = screens.first { $0.id == b.a.display }!.bounds
            return m.minX == n.minX ? m.minY < n.minY : m.minX < n.minX
        }
        let links = joints.enumerated().map {
            Link(a: $0.element.a, b: $0.element.b, color: swatches[$0.offset % swatches.count])
        }
        return Profile(name: name, monitors: screens, links: links)
    }
    static let example: [Monitor] = [
        Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 1728, height: 1117)),
        Monitor(id: 2, bounds: CGRect(x: -1440, y: 155, width: 1440, height: 900)),
        Monitor(id: 3, bounds: CGRect(x: 1728, y: 48, width: 1920, height: 1080)),
    ]
}

struct Workspace: Codable, Equatable {
    var profiles: [Profile]
    var current = 0
    var offsets: [String: [Int: CGPoint]] = [:]
    var priority: [String: Int] = [:]
    var enabled = false
    var alwaysOnTop = false
    var dragging = true
    var smoothCrossings: Bool? = true
    var preview = true
    var threshold: Double = 0
    var pausedApps: [String] = []
    var active: Profile {
        get { profiles[current] }
        set { profiles[current] = newValue }
    }
    var valid: Bool {
        profiles.indices.contains(current) && Set(profiles.map(\.name)).count == profiles.count
            && profiles.allSatisfy(\.valid) && (0...100).contains(threshold)
    }
    func unique(_ base: String) -> String {
        var n = 1
        var next = base
        while profiles.contains(where: { $0.name == next }) {
            n += 1
            next = "\(base) \(n)"
        }
        return next
    }
    mutating func choose(for screens: [Monitor]) {
        guard !screens.isEmpty, !active.fits(screens) else { return }
        let matches = profiles.indices.filter { profiles[$0].fits(screens) }
        if let i = matches.max(by: { (priority[profiles[$0].name] ?? 10) < (priority[profiles[$1].name] ?? 10) }
        ) {
            current = i
        } else {
            let name = unique(screens.count == 1 ? "Single display" : "\(screens.count) displays")
            profiles.append(DesktopLayout.automatic(screens, name: name))
            current = profiles.count - 1
        }
    }
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Application Support/Stride")
    }
    static func load(folder: URL, screens: [Monitor]) throws -> Workspace {
        let v2 = folder.appendingPathComponent("Workspace.json")
        let v1 = folder.appendingPathComponent("Setups.json")
        for file in [v2, v1] where FileManager.default.fileExists(atPath: file.path) {
            var w = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: file))
            guard w.valid else { throw CocoaError(.fileReadCorruptFile) }
            if file == v1 {
                for i in w.profiles.indices {
                    for j in w.profiles[i].links.indices {
                        w.profiles[i].links[j].color = DesktopLayout.swatches[j % DesktopLayout.swatches.count]
                    }
                }
            }
            w.choose(for: screens)
            return w
        }
        return Workspace(profiles: [DesktopLayout.automatic(screens)])
    }
    func save(folder: URL) throws {
        guard valid else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: folder.appendingPathComponent("Workspace.json"), options: .atomic)
    }
}
