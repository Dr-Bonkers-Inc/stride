import CoreGraphics
import Foundation

// Pure coordinate replays for a taller centre screen and two shorter neighbours.
// This file never creates event taps, observes the desktop or moves the pointer.
@main
struct CornerTest {
    static let monitors = [
        Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 2056, height: 1329)),
        Monitor(id: 2, bounds: CGRect(x: 2056, y: 75, width: 1920, height: 1080)),
        Monitor(id: 3, bounds: CGRect(x: -1920, y: 52, width: 1920, height: 1080)),
    ]
    static let links = [
        Link(a: Edge(display: 1, side: .left), b: Edge(display: 3, side: .right), color: "#14866C"),
        Link(a: Edge(display: 1, side: .right), b: Edge(display: 2, side: .left), color: "#E96935"),
    ]
    static func main() {
        var checks = 0
        var errors = 0
        func check(_ actual: CGPoint, _ expected: CGPoint, _ name: String) {
            checks += 1
            if actual != expected {
                if errors < 8 { print(name, "expected", expected, "got", actual) }
                errors += 1
            }
        }
        for left in [true, false] {
            let sign: Double = left ? -1 : 1
            let edge: Double = left ? 0 : 2055
            let arrival: Double = left ? -2 : 2056
            let top: Double = left ? 52 : 75
            let bottom = top + 1079
            func mapped(_ y: Double) -> CGPoint {
                let height = min(bottom - 1, top + (floor(y) * 1079 / 1328).rounded())
                return CGPoint(x: arrival, y: height)
            }
            for smooth in [false, true] {
                for drag in [false, true] {
                    var map = PointerRouter(monitors: monitors, links: links, minimumSpeed: 0, smooth: smooth)!
                    var time: UInt64 = 1_000_000_000
                    func step(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double = 0, ms: UInt64 = 8)
                        -> CGPoint
                    {
                        time += ms * 1_000_000
                        let p = CGPoint(x: x, y: y)
                        return map.transition(to: p, timestamp: time, allowPrediction: !drag) {
                            CGVector(dx: dx, dy: dy)
                        } ?? p
                    }
                    func approach(_ y: Double) {
                        map.reset(at: CGPoint(x: edge - 18 * sign, y: y))
                        _ = step(edge - 3 * sign, y, 15 * sign)
                    }
                    for y in [0.0, 0.5, 1, 3, 12, 22, 1328, 1328.5, 1327, 1324, 1311, 1250] {
                        let atTop = y < top
                        let clipped = atTop ? top : bottom
                        let wanted = mapped(y)
                        let crossingX = edge + 4 * sign
                        approach(y)
                        check(step(crossingX, y, 7 * sign), wanted, "plain")
                        for reported in [clipped, clipped + (atTop ? 30 : -1), atTop ? 39 : bottom - 14] {
                            for interval: UInt64 in [1, 8, 16, 32, 64] {
                                approach(y)
                                check(step(crossingX, reported, 7 * sign, 0, ms: interval), wanted, "clipped")
                                approach(y)
                                check(
                                    step(edge, reported, 3 * sign, 0, ms: interval), wanted,
                                    "clipped at contact")
                            }
                            approach(y)
                            check(
                                step(crossingX, reported, 7 * sign, reported - y), mapped(reported),
                                "real diagonal")
                            approach(y)
                            check(
                                step(crossingX, reported, 7 * sign, 0, ms: 620), mapped(reported),
                                "stale source")
                        }
                        // A delayed source point must not arm a second transfer.
                        approach(y)
                        for _ in 1...3 { _ = step(edge, y, 7 * sign) }
                        check(step(edge, y, 7 * sign), wanted, "queued source")
                        let nextX = arrival + 6 * sign
                        check(step(nextX, wanted.y, 6 * sign), CGPoint(x: nextX, y: wanted.y), "continued")
                        approach(y)
                        _ = step(crossingX, y, 7 * sign)
                        check(
                            step(nextX, clipped + (atTop ? 30 : -30), 6 * sign), CGPoint(x: nextX, y: wanted.y),
                            "late height")
                        approach(y)
                        _ = step(crossingX, y, 7 * sign)
                        let dy: Double = atTop ? 30 : -30
                        check(
                            step(nextX, wanted.y + dy, 6 * sign, dy), CGPoint(x: nextX, y: wanted.y + dy),
                            "post-cross diagonal")
                        // A genuine reversal is never swallowed, even inside 20 ms.
                        approach(y)
                        _ = step(crossingX, y, 7 * sign)
                        let centre = step(edge - 5 * sign, wanted.y, -8 * sign)
                        let expectedMainY = min(1327, ((wanted.y - top) * 1328 / 1079).rounded())
                        check(centre, CGPoint(x: left ? 0 : 2054, y: expectedMainY), "real return")
                        check(step(crossingX, clipped, 7 * sign), mapped(expectedMainY), "immediate recross")
                        // No automatic early crossing at overhangs. A stop
                        // seven points short should preserve the intended screen.
                        map.reset(at: CGPoint(x: edge - 47 * sign, y: y))
                        var last = CGPoint.zero
                        for d in [37.0, 27, 17, 7] { last = step(edge - d * sign, y, 10 * sign) }
                        check(last, CGPoint(x: edge - 7 * sign, y: y), "overhang precision")
                        check(step(edge, y, 10 * sign), wanted, "clipped overshoot")
                        for _ in 1...3 {
                            check(step(edge, y, 10 * sign), wanted, "repeated old sample")
                        }
                        check(
                            step(nextX, wanted.y, 6 * sign), CGPoint(x: nextX, y: wanted.y),
                            "queue clears on arrival")
                        approach(y)
                        _ = step(crossingX, y, 7 * sign)
                        check(step(edge, y, 7 * sign, 0, ms: 100), CGPoint(x: edge, y: y), "delayed reposition")
                        approach(y)
                        _ = step(crossingX, y, 7 * sign)
                        _ = step(nextX, wanted.y, 6 * sign)
                        // Even after one good movement, an old edge coordinate
                        // in the opposite direction from the device is stale.
                        check(
                            step(edge, y, 7 * sign), CGPoint(x: nextX, y: wanted.y),
                            "late departure after arrival")
                        check(
                            step(nextX + 6 * sign, wanted.y, 6 * sign),
                            CGPoint(x: nextX + 6 * sign, y: wanted.y), "keep progress")
                        check(
                            step(edge - 5 * sign, wanted.y, -17 * sign),
                            CGPoint(x: left ? 0 : 2054, y: expectedMainY), "reverse after late sample")
                        approach(y)
                        _ = step(crossingX, y, 7 * sign)
                        _ = step(nextX, wanted.y, 6 * sign)
                        check(
                            step(edge, y, 7 * sign, 0, ms: 100), CGPoint(x: edge, y: y),
                            "expiry after confirmed arrival")
                    }
                    // A real approach within the shared area keeps relative height.
                    for row in Int(top)...Int(bottom) {
                        let y = Double(row)
                        approach(y)
                        check(step(edge + 4 * sign, y, 7 * sign), mapped(y), "ordinary")
                    }
                }
            }
        }
        print("Corner and control checks:", checks, "failures:", errors)
        if errors != 0 { exit(1) }
    }
}
