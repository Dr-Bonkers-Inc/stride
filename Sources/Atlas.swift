import SwiftUI

struct Projection {
    let frames: [Int: CGRect]
    let scale: CGFloat
    init(_ profile: Profile, size: CGSize, offsets: [Int: CGPoint], zoom: CGFloat, pan: CGSize) {
        let monitors = profile.monitors
        let gap = min(410, (monitors.map { $0.bounds.width }.min() ?? 1700) * 0.19)
        var raw = [Int: CGRect]()
        for m in monitors {
            let cols = Set(monitors.filter { $0.bounds.maxX <= m.bounds.minX }.map { $0.bounds.maxX }).count
            let rows = Set(monitors.filter { $0.bounds.maxY <= m.bounds.minY }.map { $0.bounds.maxY }).count
            let offset = offsets[m.id] ?? .zero
            raw[m.id] = m.bounds.offsetBy(
                dx: CGFloat(cols) * gap + offset.x, dy: CGFloat(rows) * gap + offset.y)
        }
        let box = raw.values.reduce(CGRect.null) { $0.union($1) }
        let ratio =
            max(0.00001, min((size.width - 72) / max(1, box.width), (size.height - 118) / max(1, box.height)))
            * zoom
        scale = ratio
        frames = raw.mapValues { r in
            CGRect(
                x: size.width / 2 + (r.minX - box.midX) * ratio + pan.width,
                y: size.height / 2 + (r.minY - box.midY) * ratio + pan.height + 3, width: r.width * ratio,
                height: r.height * ratio)
        }
    }
    func hit(_ p: CGPoint) -> (Int, Side?)? {
        for (id, r) in frames where r.insetBy(dx: -6, dy: -6).contains(p) {
            let distances: [(Side, CGFloat)] = [
                (.left, abs(p.x - r.minX)), (.top, abs(p.y - r.minY)), (.right, abs(r.maxX - p.x)),
                (.bottom, abs(r.maxY - p.y)),
            ]
            guard let nearest = distances.min(by: { $0.1 < $1.1 }) else { continue }
            return (id, nearest.1 <= min(14, min(r.width, r.height) * 0.22) ? nearest.0 : nil)
        }
        return nil
    }
    func edge(_ p: CGPoint) -> Edge? {
        guard let (id, side) = hit(p), let side else { return nil }
        return Edge(display: id, side: side)
    }
    func at(_ p: CGPoint, in profile: Profile) -> CGPoint? {
        guard let m = profile.monitors.first(where: { $0.bounds.contains(p) }), let r = frames[m.id] else {
            return nil
        }
        return CGPoint(x: r.minX + (p.x - m.bounds.minX) * scale, y: r.minY + (p.y - m.bounds.minY) * scale)
    }
}
final class PointerMarker: ObservableObject {
    @Published var location: CGPoint?
}
private struct LivePoint: View {
    @ObservedObject var marker: PointerMarker
    var projection: Projection
    var profile: Profile
    var body: some View {
        if let p = marker.location, let pt = projection.at(p, in: profile) {
            Image(systemName: "cursorarrow").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .black, radius: 1, y: 1).position(x: pt.x + 5, y: pt.y + 7).allowsHitTesting(
                    false)
        }
    }
}

struct Atlas: View {
    @ObservedObject var studio: Studio
    let marker: PointerMarker
    @State private var drag: DragGesture.Value?
    @State private var pinch: CGFloat = 1
    @State private var hovered: Edge?
    @State private var focused: Edge?
    @State private var notice: String?
    @Environment(\.colorScheme) var scheme
    private var hasOffsets: Bool { !(studio.workspace.offsets[studio.active.name] ?? [:]).isEmpty }
    private func perform(_ a: Edge, _ b: Edge) {
        focused = nil
        if a == b { return }
        guard let first = studio.active.freeEdge(a.display, a.side),
            let second = studio.active.freeEdge(b.display, b.side)
        else {
            notice = "That edge is full. Edit a route below to free up space."
            return
        }
        studio.propose(from: first, to: second)
    }
    private func clicked(_ edge: Edge) {
        if let focus = focused {
            perform(focus, edge)
            return
        }
        if let index = studio.active.links.firstIndex(where: { $0.a.intersects(edge) || $0.b.intersects(edge) })
        {
            studio.edit(index)
        } else {
            focused = edge
        }
    }
    private func finish(_ value: DragGesture.Value, _ projection: Projection) {
        drag = nil
        notice = nil
        guard studio.testingRoute == nil else { return }
        let far = hypot(value.translation.width, value.translation.height) > 3
        if let first = projection.edge(value.startLocation) {
            if far, let second = projection.edge(value.location) {
                perform(first, second)
            } else if !far {
                clicked(first)
            }
        } else if let (id, _) = projection.hit(value.startLocation) {
            focused = nil
            if far {
                studio.move(
                    id,
                    by: CGPoint(
                        x: value.translation.width / projection.scale,
                        y: value.translation.height / projection.scale))
            }
        } else {
            focused = nil
            if far {
                studio.pan = CGSize(
                    width: studio.pan.width + value.translation.width,
                    height: studio.pan.height + value.translation.height)
            }
        }
    }
    var body: some View {
        GeometryReader { geo in
            let p = Projection(
                studio.active, size: geo.size, offsets: studio.workspace.offsets[studio.active.name] ?? [:],
                zoom: studio.zoom * pinch, pan: studio.pan)
            ZStack(alignment: .topLeading) {
                art(p, geo.size)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let pt) = phase { hovered = p.edge(pt) } else { hovered = nil }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0).onChanged {
                            if studio.testingRoute == nil { drag = $0 }
                        }.onEnded { finish($0, p) }
                    )
                    .simultaneousGesture(
                        MagnificationGesture().onChanged { pinch = $0 }.onEnded {
                            studio.scale($0)
                            pinch = 1
                        })
                tools.padding(13)
                if let message = notice ?? (focused == nil ? nil : "Select another edge to connect") {
                    VStack {
                        Spacer()
                        Text(message).font(.system(size: 12, weight: .medium)).foregroundStyle(.white).padding(
                            .horizontal, 12
                        ).padding(.vertical, 6).background(Color.evergreen, in: Capsule())
                    }.frame(maxWidth: .infinity).padding(10)
                        .onTapGesture {
                            notice = nil
                            focused = nil
                        }
                }
            }
        }.background(Color.field)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.rule, lineWidth: 1))
            .onChange(of: studio.active) { _, _ in
                focused = nil
                hovered = nil
                notice = nil
            }
    }
    private var tools: some View {
        HStack(spacing: 6) {
            Button {
                studio.identify?()
            } label: {
                Label("Identify", systemImage: "number.square").font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 11).frame(height: 29)
            }.buttonStyle(.plain).disabled(!studio.compatible)
                .background(Color.paper, in: RoundedRectangle(cornerRadius: 7)).overlay(
                    RoundedRectangle(cornerRadius: 7).strokeBorder(Color.rule))
            Spacer()
            if hasOffsets {
                Button("Reset positions") { studio.resetPositions() }.buttonStyle(.plain).font(.caption)
            }
            HStack(spacing: 1) {
                SmallIcon("minus", "Zoom out") { studio.scale(1 / 1.2) }
                Button("Fit") { studio.fit() }.font(.system(size: 12, weight: .semibold)).buttonStyle(.plain)
                    .frame(width: 30)
                SmallIcon("plus", "Zoom in") { studio.scale(1.2) }
            }.padding(.horizontal, 2).background(Color.paper, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.rule))
        }
    }
    private func art(_ p: Projection, _ size: CGSize) -> some View {
        var frames = p.frames
        if let drag, let (id, side) = p.hit(drag.startLocation), side == nil {
            frames[id] = frames[id]?.offsetBy(dx: drag.translation.width, dy: drag.translation.height)
        } else if let drag, p.hit(drag.startLocation) == nil {
            frames = frames.mapValues { $0.offsetBy(dx: drag.translation.width, dy: drag.translation.height) }
        }
        let shown = frames
        let names = studio.deviceNames
        return ZStack(alignment: .topLeading) {
            Canvas { ctx, sz in
                var dots = Path()
                for x in stride(from: CGFloat(9), to: sz.width, by: 16) {
                    for y in stride(from: CGFloat(9), to: sz.height, by: 16) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                    }
                }
                ctx.fill(dots, with: .color(Color.subtle.opacity(scheme == .dark ? 0.26 : 0.18)))
            }
            .allowsHitTesting(false)
            ForEach(studio.active.monitors, id: \.id) { screen in
                if let r = shown[screen.id] {
                    let radius = min(10, min(r.width, r.height) * 0.08)
                    Landscape(style: screen.isMain ? 0 : 1 + max(0, screen.id - 2) % 3)
                        .clipShape(RoundedRectangle(cornerRadius: radius))
                        .overlay(
                            RoundedRectangle(cornerRadius: radius).strokeBorder(
                                Color(hex: "1D272E"), lineWidth: min(4, radius))
                        )
                        .overlay(alignment: .topLeading) {
                            if r.width > 58 && r.height > 42 {
                                Text("\(screen.id)").font(.system(size: 12, weight: .bold, design: .rounded))
                                    .frame(width: 22, height: 20).foregroundStyle(.white)
                                    .background(
                                        Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 5)
                                    ).padding(9)
                            }
                        }
                        .frame(width: r.width, height: r.height)
                        .shadow(color: .black.opacity(scheme == .dark ? 0.42 : 0.17), radius: 7, y: 5)
                        .position(x: r.midX, y: r.midY)
                    let descriptionBox = CGRect(x: r.minX, y: r.maxY + 7, width: r.width, height: 38)
                    if r.width >= 94 && !shown.values.contains(where: { $0.intersects(descriptionBox) }) {
                        VStack(spacing: 2) {
                            Text(names[screen.id] ?? screen.title).font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                            Text(screen.dimensions).font(.system(size: 11).monospacedDigit()).foregroundStyle(
                                Color.subtle)
                        }.frame(width: r.width).position(x: r.midX, y: r.maxY + 28)
                    }
                }
            }
            RouteLines(
                profile: studio.active, frames: shown, highlight: studio.testingRoute ?? studio.selectedRoute,
                test: studio.testingRoute == nil ? nil : studio.testPosition,
                selected: focused, hover: hovered, start: drag.flatMap { p.edge($0.startLocation) },
                end: drag?.location
            )
            .allowsHitTesting(false)
            if studio.workspace.preview && studio.testingRoute == nil && drag == nil && studio.compatible {
                LivePoint(marker: marker, projection: p, profile: studio.active)
            }
        }.frame(width: size.width, height: size.height)
    }
}

private struct RouteLines: View {
    let profile: Profile
    let frames: [Int: CGRect]
    let highlight: Int?
    let test: Double?
    let selected: Edge?
    let hover: Edge?
    let start: Edge?
    let end: CGPoint?
    private func bend(_ pt: CGPoint, _ side: Side, _ amount: CGFloat) -> CGPoint {
        switch side {
        case .top: return CGPoint(x: pt.x, y: pt.y - amount)
        case .right: return CGPoint(x: pt.x + amount, y: pt.y)
        case .bottom: return CGPoint(x: pt.x, y: pt.y + amount)
        case .left: return CGPoint(x: pt.x - amount, y: pt.y)
        }
    }
    private func pin(_ pt: CGPoint, _ color: Color, _ size: CGFloat, _ ctx: inout GraphicsContext) {
        let outer = CGRect(x: pt.x - size, y: pt.y - size, width: size * 2, height: size * 2)
        ctx.fill(Path(ellipseIn: outer), with: .color(.white))
        ctx.stroke(Path(ellipseIn: outer), with: .color(color), lineWidth: 2.5)
        if size > 6 { ctx.fill(Path(ellipseIn: outer.insetBy(dx: 4, dy: 4)), with: .color(color)) }
    }
    var body: some View {
        Canvas { ctx, _ in
            for (i, link) in profile.links.enumerated() {
                guard let first = frames[link.a.display], let second = frames[link.b.display] else { continue }
                let focus = highlight == i
                let t = focus ? test ?? 0.5 : 0.5
                let a = link.a.point(in: first, fraction: t)
                let b = link.b.point(in: second, fraction: link.inverted ? 1 - t : t)
                let color = Color(hex: link.color).opacity(highlight == nil || focus ? 1 : 0.38)
                let distance = hypot(a.x - b.x, a.y - b.y)
                let bow = min(90, max(12, distance * 0.5))
                var path = Path()
                path.move(to: a)
                if link.a.display == link.b.display {
                    if link.a.side.isVertical {
                        path.addCurve(
                            to: b,
                            control1: CGPoint(x: a.x + (link.a.side == .left ? -28 : 28), y: first.minY - 95),
                            control2: CGPoint(x: b.x + (link.b.side == .left ? -28 : 28), y: first.minY - 95))
                    } else {
                        path.addCurve(
                            to: b, control1: CGPoint(x: first.maxX + 95, y: a.y - 32),
                            control2: CGPoint(x: first.maxX + 95, y: b.y + 32))
                    }
                } else {
                    path.addCurve(
                        to: b, control1: bend(a, link.a.side, bow), control2: bend(b, link.b.side, bow))
                }
                ctx.stroke(path, with: .color(Color.paper.opacity(0.9)), lineWidth: 6)
                ctx.stroke(
                    path, with: .color(color), style: StrokeStyle(lineWidth: focus ? 3.5 : 2.5, lineCap: .round)
                )
                for (edge, r, point) in [(link.a, first, a), (link.b, second, b)] {
                    if !edge.whole {
                        for fraction in [0.0, 1.0] {
                            let limit = edge.point(in: r, fraction: fraction)
                            if hypot(limit.x - point.x, limit.y - point.y) > 11 {
                                pin(limit, color, 2.5, &ctx)
                            }
                        }
                    }
                    pin(point, color, focus ? 7 : 5, &ctx)
                }
            }
            for e in [selected, hover].compactMap({ $0 }) {
                guard let r = frames[e.display] else { continue }
                let centre = e.point(in: r, fraction: 0.5)
                let halo = CGRect(x: centre.x - 11, y: centre.y - 11, width: 22, height: 22)
                ctx.fill(Path(ellipseIn: halo), with: .color(Color.accentInk.opacity(0.18)))
                if !profile.links.contains(where: { $0.a.intersects(e) || $0.b.intersects(e) }) {
                    pin(centre, Color.accentInk, e == selected ? 7 : 5, &ctx)
                }
            }
            if let start, let end, let r = frames[start.display] {
                var p = Path()
                p.move(to: start.point(in: r, fraction: 0.5))
                p.addLine(to: end)
                ctx.stroke(p, with: .color(.accentInk), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            }
        }
    }
}
