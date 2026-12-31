import CoreGraphics
import Foundation

// Pure router tests. Never creates a tap or moves the real pointer.
@main
struct EngineTest {
    static let monitors = [
        Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 2056, height: 1329)),
        Monitor(id: 2, bounds: CGRect(x: 2056, y: 75, width: 1920, height: 1080)),
        Monitor(id: 3, bounds: CGRect(x: -1920, y: 52, width: 1920, height: 1080)),
    ]
    static let links = [
        Link(a: Edge(display: 1, side: .left), b: Edge(display: 3, side: .right), color: "#14866C"),
        Link(a: Edge(display: 1, side: .right), b: Edge(display: 2, side: .left), color: "#E96935"),
    ]

    static func router(links: [Link] = links, speed: Double = 0) -> PointerRouter {
        var map = PointerRouter(monitors: monitors, links: links, minimumSpeed: speed)!
        map.reset(at: CGPoint(x: 20, y: 20))
        return map
    }

    static func expect(
        _ map: inout PointerRouter, x: Double, y: Double, dx: Double = 0, dy: Double = 0,
        _ expected: CGPoint?, line: Int = #line
    ) {
        let actual = map.transition(to: CGPoint(x: x, y: y)) { CGVector(dx: dx, dy: dy) }
        precondition(
            actual == expected, "Line \(line): \(String(describing: actual)) vs \(String(describing: expected))"
        )
    }

    static func main() {
        // Touching a shared edge and crossing it are separate events.
        var map = router()
        expect(&map, x: 0, y: 661, dx: -1, nil)
        expect(&map, x: -0.5, y: 661, dx: -1, nil)
        expect(&map, x: -1, y: 661, dx: -1, CGPoint(x: -2, y: 589))
        expect(&map, x: -1, y: 661, dx: 1, nil)
        expect(&map, x: -0.5, y: 661, dx: 1, CGPoint(x: 0, y: 750))
        expect(&map, x: 2055, y: 661, dx: 1, nil)
        expect(&map, x: 2055.5, y: 661, dx: 1, nil)
        expect(&map, x: 2056, y: 661, dx: 1, CGPoint(x: 2056, y: 612))
        expect(&map, x: 2056, y: 661, dx: -1, nil)
        expect(&map, x: 2055.5, y: 661, dx: -1, CGPoint(x: 2054, y: 721))
        for overshoot in [1.0, 7, 25, 80] {
            map = router()
            expect(&map, x: 2055 + overshoot, y: 661, dx: 90, CGPoint(x: 2056, y: 612))
            expect(&map, x: 2056 - overshoot, y: 661, dx: -90, CGPoint(x: 2054, y: 721))
            expect(&map, x: -overshoot, y: 661, dx: -90, CGPoint(x: -2, y: 589))
            expect(&map, x: -1 + overshoot, y: 661, dx: 90, CGPoint(x: 0, y: 750))
        }
        map = router()
        expect(&map, x: 2055, y: 1270, dx: 4, nil)
        expect(&map, x: 2055, y: 1270, dx: 4, nil)
        expect(&map, x: 2055, y: 1270, dx: 4, CGPoint(x: 2056, y: 1107))
        map = router()
        expect(&map, x: 0, y: 15, dx: -4, nil)
        expect(&map, x: 0, y: 15, dx: -4, nil)
        expect(&map, x: 0, y: 15, dx: -4, CGPoint(x: -2, y: 64))
        map = router()
        expect(&map, x: 0, y: 664, dx: -1, nil)
        expect(&map, x: 0, y: 664, dy: 2, nil)
        expect(&map, x: 0, y: 664, dx: -1, nil)
        expect(&map, x: -1, y: 664, dx: 0, CGPoint(x: -2, y: 592))
        map = router()
        _ = map.transition(to: CGPoint(x: 12, y: 23)) { fatalError("interior delta read") }
        expect(&map, x: 2055, y: 301, dx: -2, nil)
        expect(&map, x: 2055, y: 301, dy: -4, nil)
        expect(&map, x: 100, y: 0, dy: -5, nil)
        expect(&map, x: 0, y: 664, nil)
        map = router(speed: 4)
        expect(&map, x: -1, y: 664, dx: -3, nil)
        map = router(speed: 4)
        expect(&map, x: -1, y: 664, dx: -4, CGPoint(x: -2, y: 592))
        map.reset(at: nil)
        expect(&map, x: 2056, y: 75, dx: -6, nil)
        expect(&map, x: 2055, y: 75, dx: -6, CGPoint(x: 2054, y: 0))
        let turn = Link(
            a: Edge(display: 1, side: .left, start: 0.25, end: 0.75),
            b: Edge(display: 2, side: .top), color: "", inverted: true)
        map = router(links: [turn])
        expect(&map, x: 0, y: 331, dx: -1, nil)
        expect(&map, x: -1, y: 332, dx: -1, CGPoint(x: 3974, y: 75))
        expect(&map, x: 3974, y: 74, dy: -1, CGPoint(x: 0, y: 332))
        expect(&map, x: -1, y: 996, dx: -1, CGPoint(x: 2056, y: 75))
        let same = Link(a: Edge(display: 1, side: .bottom), b: Edge(display: 2, side: .bottom), color: "")
        map = router(links: [same])
        expect(&map, x: 0, y: 1329, dy: 5, CGPoint(x: 2056, y: 1153))
        expect(&map, x: 2056, y: 1154, dy: 3, nil)
        expect(&map, x: 2056, y: 1154, dy: 5, nil)
        expect(&map, x: 2056, y: 1152, dy: -2, nil)
        expect(&map, x: 2056, y: 1155, dy: 3, CGPoint(x: 0, y: 1327))
        let wrap = Link(a: Edge(display: 1, side: .top), b: Edge(display: 1, side: .bottom), color: "")
        map = router(links: [wrap])
        expect(&map, x: 1024, y: -1, dy: -1, CGPoint(x: 1024, y: 1327))
        expect(&map, x: 1024, y: 1328, dy: -1, nil)
        expect(&map, x: 1024, y: 1329, dy: 1, CGPoint(x: 1024, y: 0))
        precondition(PointerRouter(monitors: [], links: links, minimumSpeed: 0) == nil)
        precondition(PointerRouter(monitors: monitors, links: [], minimumSpeed: 0) == nil)
        precondition(PointerRouter(monitors: monitors + [monitors[0]], links: links, minimumSpeed: 0) == nil)
        var invalid = turn
        invalid.a.end = 0.2
        precondition(PointerRouter(monitors: monitors, links: [invalid], minimumSpeed: 0) == nil)

        // Fast, consistent motion gets the receiving height on the last
        // source sample. Braking, older samples, slow steps, drags (timestamp
        // zero), and an explicit opt-out all retain ordinary boundary timing.
        func predict(_ xs: [Double], enabled: Bool = true, dt: UInt64 = 8_000_000) -> CGPoint? {
            var r = PointerRouter(monitors: monitors, links: links, minimumSpeed: 0, smooth: enabled)!
            r.reset(at: CGPoint(x: xs[0], y: 975))
            var clock: UInt64 = dt
            for i in 1..<xs.count {
                let result = r.transition(to: CGPoint(x: xs[i], y: 975), timestamp: clock) {
                    CGVector(dx: xs[i] - xs[i - 1], dy: 0)
                }
                if let result { return result }
                clock += dt
            }
            return nil
        }
        let swipe: [Double] = [47, 37, 27, 17, 7]
        precondition(predict(swipe) == CGPoint(x: -2, y: 844))
        precondition(predict(swipe, enabled: false) == nil)
        precondition(predict(swipe, dt: 0) == nil)
        precondition(predict(swipe, dt: 50_000_000) == nil)
        precondition(predict([33, 23, 13, 6, 1]) == nil)
        precondition(predict([9, 7, 5, 3, 1]) == nil)
        precondition(predict([19, 12, 5, 9, 2]) == nil)
        precondition(predict([270, 220, 170, 120, 70, 34]) == nil)
        precondition(predict([2010, 2020, 2030, 2040, 2050]) == CGPoint(x: 2056, y: 867))
        precondition(predict([-46, -36, -26, -16, -6]) == CGPoint(x: 0, y: 1136))
        precondition(predict([2101, 2091, 2081, 2071, 2061]) == CGPoint(x: 2054, y: 1108))

        // Sub-point motion in both directions, including overhangs.
        // At an overhang the OS may report no more motion after contact.
        for direction in [-1.0, 1.0] {
            let edge = direction < 0 ? 0.0 : 2055.0
            let arrival = direction < 0 ? -2.0 : 2056.0
            let origin = direction < 0 ? 52.0 : 75.0
            for y in [36.0, 970.0, 1240.0] {
                let destination = CGPoint(x: arrival, y: origin + (y * 1079 / 1328).rounded())
                for step in [0.0625, 0.125, 0.25, 0.5, 1.0] {
                    for style in 0...2 {
                        map = router()
                        map.reset(at: CGPoint(x: edge - 2 * direction, y: y))
                        var result: CGPoint?
                        for n in 1...Int(3 / step) {
                            let dx = style == 0 ? 0.0 : (style == 1 && n % 4 != 0 ? 0 : direction)
                            let offset = y == 970 ? Double(n) * step - 2 : min(0, Double(n) * step - 2)
                            let location = CGPoint(x: edge + direction * offset, y: y)
                            result = map.transition(to: location, timestamp: UInt64(n) * 30_000_000) {
                                CGVector(dx: dx, dy: 0)
                            }
                            if result != nil { break }
                        }
                        precondition(result == destination)
                    }
                }
                // Vertical-only sliding and retreat cannot initiate a link.
                map = router()
                map.reset(at: CGPoint(x: edge, y: y))
                for n in 0...6 { expect(&map, x: edge, y: y + Double(n), dy: 1, nil) }
                expect(&map, x: edge - direction * 0.5, y: y + 6, dx: -direction, nil)
                map = router(speed: 2)
                map.reset(at: CGPoint(x: edge - direction * 0.25, y: y))
                expect(&map, x: edge, y: y, dx: 1 * direction, nil)
            }
        }
        print("90 slow approaches, parallel movement, retreat and configured threshold tests passed.")

        // Sweep every logical row on both edges of the central display.
        for y in 0...1328 {
            for left in [true, false] {
                map = router()
                let x = left ? -3.0 : 2058.0
                let dest = map.transition(to: CGPoint(x: x, y: Double(y))) {
                    CGVector(dx: left ? -1 : 1, dy: 0)
                }!
                precondition(monitors[left ? 2 : 1].bounds.contains(dest))
                let source = map.transition(to: CGPoint(x: left ? 3 : 2051, y: dest.y)) {
                    CGVector(dx: left ? 1 : -1, dy: 0)
                }!
                precondition(source.x == (left ? 0 : 2054) && abs(source.y - Double(y)) <= 1)
            }
        }
        print("PointerRouter tests passed, including 2,658 round trips.")
        benchmark()
    }

    static func benchmark() {
        let count = 1_000_000
        var map = router()
        let start = DispatchTime.now().uptimeNanoseconds
        var crossings = 0
        for i in 0..<count {
            let phase = i % 200
            let p: CGPoint
            if phase == 0 {
                p = CGPoint(x: -1, y: 664)
            } else if phase == 100 {
                p = CGPoint(x: 0, y: 592)
            } else if phase < 100 {
                p = CGPoint(x: -1 - min(phase, 100 - phase), y: 592)
            } else {
                p = CGPoint(x: min(phase - 100, 200 - phase), y: 664)
            }
            if map.transition(to: p, movement: { CGVector(dx: (51...150).contains(phase) ? 1 : -1, dy: 0) })
                != nil
            {
                crossings += 1
            }
        }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        precondition(crossings == count / 100)
        print(
            "Synthetic mapping only: \(count) moves, \(crossings) transitions, \(Double(elapsed) / 1e6) ms total. Excludes event delivery and pointer warps."
        )
    }
}
