import CoreGraphics
// In-memory stress cases. No connection to the installed app or the real mouse.
import Foundation

struct Sample: Codable {
    let ms: Int
    let x: Double
    let y: Double
    let dx: Double
    let dy: Double
    let actualX: Double
    let actualY: Double
    let expectedX: Double
    let expectedY: Double
    let issue: Bool
}
struct Probe: Codable {
    let name: String
    let left: Bool
    let top: Bool
    let smoothing: Bool
    let drag: Bool
    let parameter: Double
    let frames: [Sample]
    var missed: Bool { frames.contains(where: { $0.issue }) }
}
@main struct Stress {
    static let monitors = [
        Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 2056, height: 1329)),
        Monitor(id: 2, bounds: CGRect(x: 2056, y: 75, width: 1920, height: 1080)),
        Monitor(id: 3, bounds: CGRect(x: -1920, y: 52, width: 1920, height: 1080)),
    ]
    static let links = [
        Link(a: Edge(display: 1, side: .left), b: Edge(display: 3, side: .right), color: ""),
        Link(a: Edge(display: 1, side: .right), b: Edge(display: 2, side: .left), color: ""),
    ]
    static func trial(_ id: String, _ value: Double, _ left: Bool, _ top: Bool, _ smooth: Bool, _ drag: Bool)
        -> Probe
    {
        let dir = left ? -1.0 : 1.0
        let edge = left ? 0.0 : 2055.0
        let anchor = left ? -2.0 : 2056.0
        let y = top ? 0.0 : 1328.0
        let offset = left ? 52.0 : 75.0
        let reported = top ? offset : offset + 1079
        let goal = top ? offset : offset + 1078
        var map = PointerRouter(monitors: monitors, links: links, minimumSpeed: 0, smooth: smooth)!
        var elapsed = 0
        var trace = [Sample]()
        func step(
            _ x: Double, _ h: Double, _ dx: Double, _ dy: Double, _ expectedX: Double, _ expectedY: Double,
            dt: Int = 8
        ) {
            elapsed += dt
            let input = CGPoint(x: x, y: h)
            let stamp = UInt64(elapsed) * 1_000_000 + 1_000_000_000
            let movement = CGVector(dx: dx, dy: dy)
            let change = map.transition(to: input, timestamp: stamp, allowPrediction: !drag) { movement }
            let out = change ?? input
            func screen(_ x: Double) -> Int { x < 0 ? -1 : x >= 2056 ? 1 : 0 }
            let unexpected =
                screen(out.x) != screen(expectedX) || abs(out.y - expectedY) > 1 || abs(out.x - expectedX) > 1
            trace.append(
                Sample(
                    ms: elapsed, x: x, y: h, dx: dx, dy: dy, actualX: out.x, actualY: out.y,
                    expectedX: expectedX, expectedY: expectedY, issue: unexpected))
        }
        if id == "short" || id == "shortOverlap" {
            let h = id == "short" ? y : 975
            map.reset(at: CGPoint(x: edge - 2 * dir, y: h))
            // A small nonzero position change with a rounded-away device delta.
            for i in 1..<Int(2 / value) {
                let x = edge - dir * (2 - value * Double(i))
                step(x, h, 0, 0, x, h)
                if trace.last!.issue { break }
            }
        } else {
            map.reset(at: CGPoint(x: edge - 20 * dir, y: y))
            step(edge - 4 * dir, y, dir * 16, 0, edge - 4 * dir, y)
            let dy = id == "outward" ? (top ? -value : value) : 0
            let dt = id == "gap" ? Int(value) : 8
            // The system is assumed to have already constrained the sample
            // to the top or bottom of the neighbour. Sideways or outward
            // physical motion should not move the pointer inward.
            step(edge + dir * 4, reported, 8 * dir, dy, anchor, goal, dt: dt)
            switch id {
            case "afterGood":
                step(anchor + dir * 4, goal, 4 * dir, 0, anchor + dir * 4, goal)
                // Old coordinate goes against the direction of movement.
                step(edge, y, 5 * dir, 0, anchor + dir * 4, goal, dt: Int(value))
                step(anchor + dir * 12, goal, 8 * dir, 0, anchor + dir * 12, goal)
            case "jitter":
                let staleY = y + (top ? value : -value)
                step(edge, staleY, dir * 6, 0, anchor, goal)
                step(edge, staleY, dir * 6, 0, anchor, goal)
                step(anchor + dir * 8, goal, 8 * dir, 0, anchor + dir * 8, goal)
            case "burst":
                step(edge, y, dir * 6, 0, anchor, goal)
                step(edge, y, dir * 6, 0, anchor, goal, dt: Int(value) - 8)
                step(anchor + dir * 8, goal, 8 * dir, 0, anchor + dir * 8, goal)
            case "realReverse":
                step(edge - dir * 4, goal, -dir * 6, 0, left ? 0 : 2054, top ? 0 : 1327, dt: Int(value))
            case "realVertical":
                let v = top ? value : -value
                step(anchor + dir * 4, goal + v, dir * 4, v, anchor + dir * 4, goal + v)
            case "late":
                let displacement = top ? 30.0 : -30.0
                step(anchor + dir * 8, goal + displacement, dir * 8, 0, anchor + dir * 8, goal, dt: Int(value))
            default: break
            }
        }
        return Probe(
            name: id, left: left, top: top, smoothing: smooth, drag: drag, parameter: value, frames: trace)
    }
    static func main() throws {
        var all = [Probe]()
        let cases: [(String, [Double])] = [
            ("short", [0.03125, 0.0625, 0.125, 0.25, 0.5]),
            ("shortOverlap", [0.03125, 0.0625, 0.125, 0.25, 0.5]),
            ("outward", [0, 1, 2, 3, 4, 8]),
            ("afterGood", [1, 4, 8, 12, 16]),
            ("jitter", [0, 1, 2, 3, 4, 5]),
            ("burst", [16, 32, 40, 48, 49, 50, 51, 52, 64]),
            ("late", [8, 16, 19, 20, 21, 24, 32]),
            ("gap", [8, 16, 32, 48, 64, 79, 80, 81, 82, 100]),
            ("realReverse", [1, 8, 16, 32, 50, 80, 81]),
            ("realVertical", [2, 6, 8, 12, 24, 50]),
        ]
        for (id, parameters) in cases {
            for p in parameters {
                for left in [true, false] {
                    for top in [false, true] {
                        for smooth in [true, false] {
                            for drag in [false, true] {
                                all.append(trial(id, p, left, top, smooth, drag))
                            }
                        }
                    }
                }
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(all))
    }
}
