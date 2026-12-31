import SwiftUI

// The artwork is drawn in normalised coordinates and adapts to portrait screens.
struct Landscape: View {
    let style: Int
    var body: some View {
        Canvas { context, size in
            let styles = [
                ["FFBC73", "FFE9B5", "FFF4CA", "ED9954", "D36640", "993E35", "572C38"],
                ["85BBDB", "D7EBE7", "FCF1D7", "76A4B0", "47798F", "285567", "183947"],
                ["B8D4AB", "FBEEC1", "FFF4C2", "94AD83", "548675", "256055", "143C3C"],
                ["B5A0E3", "FFD6AF", "FFE8CE", "A48ABA", "795F99", "483E6C", "282547"],
            ]
            let c = styles[style % 4].map { Color(hex: $0) }
            let w = size.width
            let h = size.height
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: w * x, y: h * y) }
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(Gradient(colors: [c[0], c[1]]), startPoint: .zero, endPoint: pt(0, 0.73)))
            let sunX = [0.68, 0.34, 0.74, 0.63][style % 4]
            let sunY = [0.34, 0.4, 0.28, 0.37][style % 4]
            let radius = min(w, h) * 0.125
            let center = pt(sunX, sunY)
            func orb(_ r: Double) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
            }
            context.fill(
                orb(radius * 2.8),
                with: .radialGradient(
                    Gradient(colors: [c[2].opacity(0.42), c[2].opacity(0)]), center: center,
                    startRadius: radius, endRadius: radius * 2.8))
            context.fill(orb(radius), with: .color(c[2]))
            // Wind-swept cloud streaks.
            for k in 0..<6 {
                let x = Double((k * 31 + style * 17) % 120) / 100 - 0.14
                let y = 0.11 + Double((k * 7 + style * 13) % 31) / 100
                var cloud = Path()
                cloud.move(to: pt(x, y))
                cloud.addQuadCurve(to: pt(x + 0.34, y), control: pt(x + 0.21, y - 0.022))
                cloud.closeSubpath()
                context.fill(cloud, with: .color(.white.opacity(0.28)))
            }
            // Four seeded ridge lines form the landscape for each display.
            let ridges: [[[Double]]] = [
                [
                    [0.46, 0.4, 0.47, 0.56, 0.48, 0.44, 0.48, 0.52, 0.4],
                    [0.44, 0.51, 0.6, 0.69, 0.66, 0.58, 0.59, 0.54, 0.56],
                    [0.58, 0.65, 0.69, 0.78, 0.84, 0.8, 0.74, 0.66, 0.59],
                    [0.83, 0.76, 0.81, 0.86, 0.93, 0.89, 0.79, 0.7, 0.66],
                ],
                [
                    [0.39, 0.52, 0.48, 0.56, 0.48, 0.3, 0.47, 0.43, 0.56],
                    [0.47, 0.57, 0.65, 0.61, 0.51, 0.56, 0.52, 0.49, 0.46],
                    [0.6, 0.63, 0.68, 0.75, 0.71, 0.67, 0.64, 0.6, 0.65],
                    [0.69, 0.74, 0.77, 0.86, 0.91, 0.85, 0.74, 0.73, 0.69],
                ],
                [
                    [0.36, 0.4, 0.46, 0.55, 0.49, 0.43, 0.45, 0.44, 0.38],
                    [0.42, 0.47, 0.55, 0.57, 0.64, 0.58, 0.52, 0.54, 0.5],
                    [0.58, 0.56, 0.62, 0.68, 0.72, 0.73, 0.71, 0.65, 0.59],
                    [0.6, 0.66, 0.75, 0.8, 0.86, 0.9, 0.83, 0.77, 0.7],
                ],
            ]
            for (layer, values) in ridges[style % 3].enumerated() {
                var ridge = Path()
                ridge.move(to: pt(0, 1))
                var seed = UInt64(111 + layer * 177 + style * 19)
                let count = 140
                for i in 0...count {
                    let f = Double(i) / Double(count)
                    let z = f * Double(values.count - 1)
                    let k = min(Int(z), values.count - 2)
                    let t = z - Double(k)
                    let blend = style == 1 ? t : t * t * (3 - 2 * t)
                    seed = seed &* 1_664_525 &+ 1_013_904_223
                    let rough = Double((seed >> 8) % 1000) / 1000
                    let y = values[k] + (values[k + 1] - values[k]) * blend + (rough - 0.5) * 0.018
                    ridge.addLine(to: pt(f, y))
                    if style > 0 && layer >= 2 && rough > 0.40 {
                        let height = 0.01 + 0.095 * (rough - 0.4) * Double(layer - 1)
                        ridge.addLine(to: pt(f + 0.005, y - height))
                        ridge.addLine(to: pt(f + 0.011, y))
                    }
                }
                ridge.addLine(to: pt(1, 1))
                ridge.closeSubpath()
                context.fill(ridge, with: .color(c[3 + layer]))
            }
            for k in 0...2 {
                let x = style == 0 ? 0.32 : 0.57
                let origin = pt(x + 0.055 * Double(k), 0.22 + Double(k % 2) * 0.045)
                let r = min(w, h) / 35
                var bird = Path()
                bird.move(to: CGPoint(x: origin.x - r, y: origin.y))
                bird.addQuadCurve(
                    to: CGPoint(x: origin.x, y: origin.y + r * 0.55),
                    control: CGPoint(x: origin.x - r * 0.2, y: origin.y))
                bird.addQuadCurve(
                    to: CGPoint(x: origin.x + r, y: origin.y),
                    control: CGPoint(x: origin.x + r * 0.28, y: origin.y))
                context.stroke(bird, with: .color(c[6].opacity(0.65)), lineWidth: 0.85)
            }
        }
        .accessibilityHidden(true)
    }
}
