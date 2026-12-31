import CoreGraphics
import Foundation

// Deliberately dissimilar dimensions and timings from the fixed three-screen
// fixtures. Validate exact contact, reversals, old packets and real diagonals.
@main
struct SafetyTest {
    static func main() {
        var checks = 0
        var errors = 0
        func check(_ ok: Bool, _ label: String) {
            if !ok {
                if errors < 5 { print("Failed:", label) }
                errors += 1
            }
            checks += 1
        }
        for lead in [true, false] {
            for (h, neighbourH, offset) in [
                (1440, 900, 197), (2160, 1080, 390), (1117, 864, 0), (1680, 1080, 600),
            ] {
                let source = Monitor(id: 10, bounds: CGRect(x: 0, y: 0, width: 2560, height: h))
                for left in [true, false] {
                    let sign: Double = left ? -1 : 1
                    let edge: Double = left ? 0 : 2559
                    let landing: Double = left ? -2 : 2560
                    let other = Monitor(
                        id: 99,
                        bounds: CGRect(x: left ? -1920 : 2560, y: offset, width: 1920, height: neighbourH))
                    let link = Link(
                        a: Edge(display: 10, side: left ? .left : .right),
                        b: Edge(display: 99, side: left ? .right : .left), color: "#14866C")
                    var m = PointerRouter(
                        monitors: [source, other], links: [link], minimumSpeed: 0, smooth: lead)!
                    var now: UInt64 = 1_000_000_000
                    func step(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double = 0, _ dt: Int = 7)
                        -> CGPoint
                    {
                        now += UInt64(dt) * 1_000_000
                        let p = CGPoint(x: x, y: y)
                        return m.transition(to: p, timestamp: now) { CGVector(dx: dx, dy: dy) } ?? p
                    }
                    for upper in [true, false] {
                        let y = upper ? 0.0 : Double(h - 1)
                        let cap = Double(upper ? offset : offset + neighbourH - 1)
                        let dest = upper ? cap : cap - 1
                        if abs(y - cap) < 8 { continue }
                        let from = edge - 3 * sign
                        for dt in [1, 6, 13, 19, 31, 47, 73, 95] {
                            for dy in [0.0, 1, 2, 7, 13] {
                                m.reset(at: CGPoint(x: edge - 20 * sign, y: y))
                                _ = step(from, y, 17 * sign)
                                let q = step(edge + 5 * sign, cap, 8 * sign, upper ? -dy : dy, dt)
                                check(q == CGPoint(x: landing, y: dest), "outward push")
                                let first = step(landing + 9 * sign, dest, 9 * sign)
                                check(first == CGPoint(x: landing + 9 * sign, y: dest), "fresh sample")
                                let old = step(edge, y, 4 * sign, 0, 21)
                                check(old == first, "out-of-order position")
                                let vertical = step(
                                    first.x + 4 * sign, dest + (upper ? 12 : -12), 4 * sign, upper ? 12 : -12)
                                check(vertical.y == dest + (upper ? 12 : -12), "vertical intent")
                                let moved = step(edge, y, 4 * sign, 0, 160)
                                check(moved == CGPoint(x: edge, y: y), "expired departure")
                            }
                        }
                        // Even with the same rounded coordinate for many events,
                        // the last fraction of a point is still on the source.
                        for pieces in [3, 9, 13, 25, 63] {
                            m.reset(at: CGPoint(x: edge - sign, y: y))
                            for n in 1..<pieces {
                                let x = edge - sign * (1 - Double(n) / Double(pieces))
                                let p = step(x, y, 0, 0, 17)
                                check(p == CGPoint(x: x, y: y), "fractional stop")
                            }
                            check(step(edge, y, 0) == CGPoint(x: landing, y: dest), "contact")
                        }
                    }
                }
            }
        }
        print("Additional layout and safety checks:", checks, "failures:", errors)
        if errors != 0 { exit(1) }
    }
}
