import CoreGraphics
import Foundation

@main
struct GeometrySweep {
    static func main() {
        let a = Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 2056, height: 1329))
        let b = Monitor(id: 2, bounds: CGRect(x: 2056, y: 75, width: 1920, height: 1080))
        let c = Monitor(id: 3, bounds: CGRect(x: -1920, y: 52, width: 1920, height: 1080))
        let top = Monitor(id: 4, bounds: CGRect(x: -56, y: -1920, width: 1080, height: 1920))
        let bottom = Monitor(id: 5, bounds: CGRect(x: 400, y: 1329, width: 1600, height: 900))
        let screens = [a, b, c, top, bottom]
        var tested = 0
        var misses = 0
        var outside = 0
        var wrong = 0
        // Generate the reference coordinate independently from desktop bounds.
        for source in screens {
            for dest in screens where source.id != dest.id {
                for from in Side.allCases {
                    for to in Side.allCases {
                        for reverse in [false, true] {
                            let link = Link(
                                a: Edge(display: source.id, side: from), b: Edge(display: dest.id, side: to),
                                color: "#14866C", inverted: reverse)
                            var router = PointerRouter(monitors: screens, links: [link], minimumSpeed: 0)!
                            let s = source.bounds
                            let d = dest.bounds
                            let len = Int((from == .left || from == .right ? s.height : s.width) - 1)
                            let limit = (to == .left || to == .right ? d.height : d.width) - 1
                            for k in 0...len {
                                router.reset(at: CGPoint(x: s.midX, y: s.midY))
                                let p: CGPoint
                                let v: CGVector
                                switch from {
                                case .left:
                                    p = CGPoint(x: s.minX - 3, y: s.minY + CGFloat(k))
                                    v = CGVector(dx: -4, dy: 0)
                                case .right:
                                    p = CGPoint(x: s.maxX + 3, y: s.minY + CGFloat(k))
                                    v = CGVector(dx: 4, dy: 0)
                                case .top:
                                    p = CGPoint(x: s.minX + CGFloat(k), y: s.minY - 3)
                                    v = CGVector(dx: 0, dy: -4)
                                case .bottom:
                                    p = CGPoint(x: s.minX + CGFloat(k), y: s.maxY + 3)
                                    v = CGVector(dx: 0, dy: 4)
                                }
                                tested += 1
                                guard let got = router.transition(to: p, movement: { v }) else {
                                    misses += 1
                                    continue
                                }
                                if !d.contains(got) { outside += 1 }
                                let t = CGFloat(reverse ? len - k : k) / CGFloat(len)
                                let along = (to == .left || to == .right ? got.y - d.minY : got.x - d.minX)
                                let onLine: Bool
                                switch to {
                                case .left: onLine = got.x == d.minX
                                case .right: onLine = got.x == d.maxX - 2
                                case .top: onLine = got.y == d.minY
                                case .bottom: onLine = got.y == d.maxY - 2
                                }
                                if !onLine || abs(along - t * limit) > 1.00001 { wrong += 1 }
                            }
                        }
                    }
                }
            }
        }
        print("Full edges:", tested, "misses", misses, "outside", outside, "wrong", wrong)
        precondition(misses + outside + wrong == 0)
        var attempts = 0
        var failures = 0
        var samples = [String]()
        for n in [767, 899, 1079, 1328, 1439, 1919, 2159] {
            let screen = Monitor(id: 1, bounds: CGRect(x: 0, y: 0, width: 2056, height: n + 1))
            var count = 0
            for k in 1..<n {
                for isStart in [true, false] {
                    let split = Double(k) / Double(n)
                    let e = Edge(display: 1, side: .right, start: isStart ? split : 0, end: isStart ? 1 : split)
                    let link = Link(a: e, b: Edge(display: 2, side: .left), color: "#117AA4")
                    var router = PointerRouter(monitors: [screen, b], links: [link], minimumSpeed: 0)!
                    router.reset(at: CGPoint(x: 2051, y: k))
                    let q = router.transition(to: CGPoint(x: 2060, y: k)) { CGVector(dx: 9, dy: 0) }
                    attempts += 1
                    if q == nil {
                        failures += 1
                        count += 1
                        if n == 1328 && samples.count < 4 {
                            samples.append("\(isStart ? "start" : "end") \(k)")
                        }
                    }
                }
            }
            print("Height", n + 1, "missed endpoints", count, "/", 2 * (n - 1))
        }
        print("Partial link probes:", attempts, "misses:", failures, "examples:", samples)
        if CommandLine.arguments.contains("--strict") { precondition(failures == 0) }
    }
}
