import CoreGraphics
import Foundation

// No event taps or live mouse calls. This runs the current Swift PointerRouter
// with a small model of desktop geometry and event delivery.
struct Frame: Codable {
    let ms: Int
    let rawX, rawY, x, y: Double
    let warp: Bool
}
struct Trial: Codable {
    let test: String
    let left: Bool
    let top: Bool
    let period: Int
    let speed: Int
    let targetX, targetY: Double
    let frames: [Frame]
    let passed: Bool
}

@main
struct Simulator {
    static let screens = [
        Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 2056, height: 1329)),
        Monitor(id: 2, bounds: CGRect(x: 2056, y: 75, width: 1920, height: 1080)),
        Monitor(id: 3, bounds: CGRect(x: -1920, y: 52, width: 1920, height: 1080)),
    ]
    static let links = [
        Link(a: Edge(display: 1, side: .left), b: Edge(display: 3, side: .right), color: "#14866C"),
        Link(a: Edge(display: 1, side: .right), b: Edge(display: 2, side: .left), color: "#E96935"),
    ]
    static func simulate(_ test: String, left: Bool, top: Bool, period: Int, speed: Int, smooth: Bool) -> Trial
    {
        let mid = screens[0].bounds
        let side = screens[left ? 2 : 1].bounds
        let dir: Double = left ? -1 : 1
        let edge: Double = left ? 0 : mid.maxX - 1
        let dest: Double = left ? -2 : side.minX
        let y: Double = test == "middle" ? (top ? 150 : 950) : top ? mid.minY : mid.maxY - 1
        let cap: Double = top ? side.minY : side.maxY - 1
        let clipped: Double = top ? side.minY + 30 : side.maxY - 2
        let v = Double(speed)
        func height(_ source: Double) -> Double {
            min(side.maxY - 2, side.minY + (source * (side.height - 1) / (mid.height - 1)).rounded())
        }
        let goalY = height(y)
        var expectedX = dest
        var expectedY = goalY
        var ok = true
        var history = [Frame]()
        var clock = 0
        var point = CGPoint(x: edge - dir * (6 * v + 3), y: y)
        var engine = PointerRouter(monitors: screens, links: links, minimumSpeed: 0, smooth: smooth)!
        engine.reset(at: point)
        func step(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double = 0, drag: Bool = false) {
            clock += period
            let proposed = CGPoint(x: x, y: y)
            let t = UInt64(clock) * 1_000_000 + 1_000_000_000
            let d = CGVector(dx: dx, dy: dy)
            let routed = engine.transition(to: proposed, timestamp: t, allowPrediction: !drag) { d }
            point = routed ?? proposed
            history.append(Frame(ms: clock, rawX: x, rawY: y, x: point.x, y: point.y, warp: routed != nil))
        }
        func walk(_ delta: Double) {
            var x = point.x + delta
            if mid.contains(point) && !side.contains(CGPoint(x: x, y: point.y)) && (x - edge) * dir > 0 {
                x = edge
            }
            step(x, point.y, delta)
        }
        func close(_ x: Double, _ y: Double) -> Bool { abs(point.x - x) <= 1 && abs(point.y - y) <= 1 }
        switch test {
        case "stop", "pullback", "middle", "continuous":
            for _ in 0..<6 { walk(dir * v) }
            if test == "stop" || test == "pullback" {
                expectedX = edge - dir * 3
                expectedY = y
                ok = close(expectedX, y) && !history.contains(where: { $0.warp })
                if test == "pullback" {
                    for _ in 0..<3 { walk(-dir * v) }
                    expectedX -= dir * v * 3
                    ok = ok && close(expectedX, y)
                }
            } else {
                for _ in 0..<6 { walk(dir * v) }
                ok = side.contains(point) && abs(point.y - goalY) <= 1 && (point.x - edge) * dir > v
                expectedX = dest + dir * v
            }
        case "snap", "menu", "diagonal", "drag":
            step(edge - dir * 12, y, dir * v)
            step(edge - dir * 2, y, dir * 10)
            let raw = test == "menu" ? clipped : cap
            if test == "diagonal" { expectedY = height(raw) }
            step(edge + dir * 4, raw, dir * 6, test == "diagonal" ? raw - y : 0, drag: test == "drag")
            ok = close(dest, expectedY)
        case "reverse":
            point = CGPoint(x: dest + dir * 7, y: cap)
            engine.reset(at: point)
            step(dest + dir * 3, cap, -dir * 4)
            step(edge - dir * 3, cap, -dir * 7)
            ok = mid.contains(point) && abs(point.y - y) <= 1
            step(edge + dir * 4, cap, dir * 7)
            ok = ok && close(dest, goalY)
        case "queue1", "queue2", "queue3", "follow", "vertical":
            step(edge - dir * 3, y, dir * v)
            for _ in 0..<3 {
                if side.contains(point) { break }
                step(edge, y, dir * v)
            }
            ok = close(dest, goalY)
            if test == "vertical" || test == "follow" {
                let shift: Double = top ? 30 : -30
                expectedX = dest + dir * v
                expectedY += test == "vertical" ? shift : 0
                step(expectedX, goalY + shift, dir * v, test == "vertical" ? shift : 0)
                ok = ok && close(expectedX, expectedY)
            } else {
                let count = Int(String(test.last!))!
                for _ in 0..<count {
                    step(edge, y, dir * v)
                    ok = ok && close(dest, goalY)
                }
                expectedX = dest + dir * v
                step(expectedX, goalY, dir * v)
                ok = ok && close(expectedX, goalY)
            }
        default: fatalError("Unknown case")
        }
        return Trial(
            test: test, left: left, top: top, period: period, speed: speed, targetX: expectedX,
            targetY: expectedY, frames: history, passed: ok)
    }
    static func main() throws {
        let smooth = !CommandLine.arguments.contains("--precise")
        var records = [Trial]()
        for test in [
            "stop", "pullback", "continuous", "middle", "snap", "menu", "reverse", "queue1", "queue2", "queue3",
            "drag", "diagonal", "follow", "vertical",
        ] {
            for left in [true, false] {
                for top in [true, false] {
                    for period in [2, 4, 8, 16] {
                        for speed in [5, 8, 12, 17, 22, 31] {
                            records.append(
                                simulate(
                                    test, left: left, top: top, period: period, speed: speed, smooth: smooth))
                        }
                    }
                }
            }
        }
        let data = try JSONEncoder().encode(records)
        FileHandle.standardOutput.write(data)
    }
}
