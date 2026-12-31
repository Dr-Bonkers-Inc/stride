import CoreGraphics
import Foundation

// All coordinates are Quartz display points (top-left origin), including Retina screens.
extension Side {
    fileprivate var vertical: Bool { self == .left || self == .right }

    fileprivate func distanceInside(_ p: CGPoint, _ rect: CGRect) -> CGFloat {
        switch self {
        case .left: return p.x - rect.minX
        case .right: return rect.maxX - 1 - p.x
        case .top: return p.y - rect.minY
        case .bottom: return rect.maxY - 1 - p.y
        }
    }

    fileprivate func outward(_ movement: CGVector) -> CGFloat {
        switch self {
        case .left: return -movement.dx
        case .right: return movement.dx
        case .top: return -movement.dy
        case .bottom: return movement.dy
        }
    }

    fileprivate func position(in rect: CGRect, along: CGFloat, inset: CGFloat) -> CGPoint {
        switch self {
        case .left: return CGPoint(x: rect.minX + inset, y: along)
        case .right: return CGPoint(x: rect.maxX - 1 - inset, y: along)
        case .top: return CGPoint(x: along, y: rect.minY + inset)
        case .bottom: return CGPoint(x: along, y: rect.maxY - 1 - inset)
        }
    }
}

// Compile each link in both directions once. The transfer is an affine map of
// edge coordinates, so no screen enumeration, sorting, or division per move.
private struct Crossing {
    let side: Side
    let first: CGFloat
    let last: CGFloat
    let destination: Int
    let arrival: Side
    let origin: CGFloat
    let scale: CGFloat
    let sharedBorder: Bool

    init?(
        from: Edge, in source: CGRect, to: Edge, in target: CGRect,
        destination: Int, reversed: Bool
    ) {
        func interval(_ edge: Edge, _ bounds: CGRect) -> (CGFloat, CGFloat)? {
            guard edge.start >= 0, edge.start < edge.end, edge.end <= 1 else { return nil }
            let start = edge.side.vertical ? bounds.minY : bounds.minX
            let length = (edge.side.vertical ? bounds.height : bounds.width) - 1
            // Editor coordinates are whole desktop points. Restoring a
            // normalised endpoint may put it just past its intended row
            // (e.g. 25 / 1328 * 1328). Only remove round-off noise.
            func coordinate(_ fraction: Double) -> CGFloat {
                let value = fraction * length
                let nearest = value.rounded()
                return start + (abs(value - nearest) < 1e-8 ? nearest : value)
            }
            return (coordinate(edge.start), coordinate(edge.end))
        }
        guard let (a, b) = interval(from, source), let (c, d) = interval(to, target),
            b > a, d > c
        else { return nil }
        // Only anticipate horizontal swipes across physically adjacent,
        // full-height, non-reversed links. Other links keep exact contact.
        let horizontalPair =
            (from.side == .left && to.side == .right && source.minX == target.maxX)
            || (from.side == .right && to.side == .left && source.maxX == target.minX)
        sharedBorder =
            horizontalPair && !reversed && from.start == 0 && from.end == 1
            && to.start == 0 && to.end == 1
        side = from.side
        first = a
        last = b
        self.destination = destination
        arrival = to.side
        origin = reversed ? d : c
        scale = (reversed ? c - d : d - c) / (b - a)
    }
}

struct PointerRouter {
    private struct Screen {
        let bounds: CGRect
        var crossings: [Crossing] = []
    }

    private let screens: [Screen]
    private let threshold: CGFloat
    private var current: Int?
    private var blockedArrival: Side?
    private var touching: Side?
    private var contactDistance: CGFloat = 0
    private var outwardPushes = 0
    private var lastPosition: CGPoint?
    private var lastTime: UInt64 = 0
    private static let sampleWindow: UInt64 = 20_000_000
    private static let approachWindow: UInt64 = 80_000_000
    private static let clippedApproachWindow: UInt64 = 120_000_000

    // Some input queues deliver old coordinates even after a correct step
    // on the new screen. This state expires relative to the original crossing.
    private struct Departure {
        let side: Side
        let time: UInt64
        let sourceX: CGFloat
        let sourceY: CGFloat
        var arrived = false
        static let expiry: UInt64 = 80_000_000
        static let firstStepWindow: UInt64 = 40_000_000

        func correction(
            _ p: CGPoint, previous: CGPoint, bounds: CGRect,
            delta: CGVector, age: UInt64
        ) -> CGPoint? {
            let forward = side.outward(delta)
            guard forward >= 0, abs(delta.dy) <= 1,
                abs(p.y - previous.y) >= 8
            else { return nil }

            // A position back at the old edge contradicts continuing forward
            // input. Keep the latest good point, including any progress since
            // landing. A genuine reversal always goes through normal routing.
            if abs(p.x - sourceX) <= 1, abs(p.y - sourceY) <= 8,
                !bounds.contains(p), forward > 0 || !arrived
            {
                return previous
            }
            // Before the first good sample only, accept forward movement on
            // the new display but reject a height jump unsupported by input.
            if !arrived, age <= Self.firstStepWindow, forward > 0,
                bounds.contains(p), (p.x - previous.x) * delta.dx >= 0
            {
                return CGPoint(x: p.x, y: previous.y)
            }
            return nil
        }
    }
    private var overhangExit: Departure?
    private var lastStep: CGFloat = 0
    private var previousStep: CGFloat = 0
    private let smooth: Bool
    private static let leadLimit: CGFloat = 32

    init?(monitors: [Monitor], links: [Link], minimumSpeed: Double, smooth: Bool = true) {
        self.smooth = smooth
        var prepared = [Screen]()
        var indices = [Int: Int]()
        for monitor in monitors {
            let r = monitor.bounds
            guard r.minX.isFinite, r.minY.isFinite, r.maxX.isFinite, r.maxY.isFinite,
                r.size.width >= 2, r.size.height >= 2, indices[monitor.id] == nil
            else { return nil }
            indices[monitor.id] = prepared.count
            prepared.append(Screen(bounds: r))
        }
        for link in links {
            guard let a = indices[link.a.display], let b = indices[link.b.display],
                link.a != link.b,
                let forward = Crossing(
                    from: link.a, in: prepared[a].bounds,
                    to: link.b, in: prepared[b].bounds,
                    destination: b, reversed: link.inverted),
                let back = Crossing(
                    from: link.b, in: prepared[b].bounds,
                    to: link.a, in: prepared[a].bounds,
                    destination: a, reversed: link.inverted)
            else { return nil }
            prepared[a].crossings.append(forward)
            prepared[b].crossings.append(back)
        }
        guard !links.isEmpty, minimumSpeed.isFinite else { return nil }
        screens = prepared
        threshold = max(0, minimumSpeed)
    }

    mutating func reset(at point: CGPoint?) {
        blockedArrival = nil
        touching = nil
        outwardPushes = 0
        lastPosition = point
        overhangExit = nil
        lastTime = 0
        lastStep = 0
        previousStep = 0
        if let p = point {
            current = screens.firstIndex { $0.bounds.contains(p) }
        } else {
            current = nil
        }
    }

    // A nonescaping closure keeps both CGEvent delta reads off the common path.
    mutating func transition(
        to p: CGPoint, timestamp: UInt64 = 0, allowPrediction: Bool = true, movement: () -> CGVector
    ) -> CGPoint? {
        guard let index = current else {
            reset(at: p)
            return nil
        }
        let bounds = screens[index].bounds
        let previous = lastPosition
        let elapsed = timestamp &- lastTime
        let hasHistory = lastTime != 0 && timestamp != 0
        let freshApproach = hasHistory && elapsed <= Self.approachWindow
        let recent = freshApproach && elapsed <= Self.sampleWindow
        lastTime = timestamp
        let exit = overhangExit
        overhangExit = nil
        lastPosition = p

        if var exit, let previous, timestamp != 0, exit.time != 0,
            timestamp &- exit.time <= Departure.expiry,
            abs(p.x - exit.sourceX) <= 150
        {
            let d = movement()
            if let corrected = exit.correction(
                p, previous: previous, bounds: bounds,
                delta: d, age: timestamp &- exit.time)
            {
                overhangExit = exit
                lastPosition = corrected
                return corrected
            }
            // Continue recognising only old departure packets after
            // confirming arrival. Never extend the original expiry.
            if bounds.contains(p), exit.side.outward(d) >= 0, abs(d.dy) <= 1,
                abs(p.y - previous.y) < 8
            {
                exit.arrived = true
                overhangExit = exit
            }
        }
        // For sustained swipes, transfer on the final sample of the source
        // display. This avoids first revealing the unadjusted position on the
        // other screen. Do not predict slow, braking, reversed or stale motion.
        var lead: CGFloat = 0
        if smooth, allowPrediction, recent, let previous {
            let step = p.x - previous.x
            if abs(step) > 150 {
                previousStep = 0
                lastStep = 0
            } else {
                if abs(step) >= 4, abs(p.y - previous.y) < abs(step) * 0.65,
                    step * lastStep > 0, step * previousStep > 0,
                    abs(lastStep) >= 3, abs(previousStep) >= 3,
                    abs(step) >= 0.72 * abs(lastStep), abs(lastStep) >= 0.65 * abs(previousStep)
                {
                    lead = min(Self.leadLimit, abs(step), 1.4 * abs(lastStep))
                }
                previousStep = lastStep
                lastStep = step
            }
        } else {
            lastStep = 0
            previousStep = 0
        }
        let margin = max(1, lead)
        if p.x > bounds.minX + margin, p.x < bounds.maxX - 1 - margin,
            p.y > bounds.minY + 1, p.y < bounds.maxY - 2
        {
            blockedArrival = nil
            touching = nil
            return nil
        }

        // Desktop coordinates may be fractional. Resolve which side of a
        // shared edge the event lies on in whole Quartz points.
        let q = CGPoint(x: p.x.rounded(.towardZero), y: p.y.rounded(.towardZero))
        let delta = movement()
        var winner: Crossing?
        var fastest: CGFloat = 0
        var distance: CGFloat = 0
        var advance = false
        var sourceAlong: CGFloat = 0
        for candidate in screens[index].crossings {
            let side = candidate.side
            guard side != blockedArrival else { continue }
            let inside = side.distanceInside(q, bounds)
            // A large discontinuity is normally a system reposition, not a swipe.
            let target = screens[candidate.destination].bounds
            // Where there is no native neighbour, the OS already stops
            // the pointer. Wait for the actual edge so corner controls stay
            // reachable. Keep the smooth handoff in the shared span.
            let anticipate =
                candidate.sharedBorder && lead > 0 && inside >= 0 && inside <= lead
                && p.y >= target.minY && p.y < target.maxY
                && abs(candidate.origin + (q.y - candidate.first) * candidate.scale - q.y) > 2
                && (side == .left ? lastStep < 0 : lastStep > 0)
            guard inside <= 1 || anticipate, inside >= -150 else { continue }
            // A slow movement can change the actual pointer location by
            // less than a point even when the integer delta reports zero.
            // Use fractional progress only next to this edge, never for
            // a large reposition or deliberate nonzero speed threshold.
            let rawSpeed = side.outward(delta)
            let exactDistance = side.distanceInside(p, bounds)
            let progress = previous.map { side.distanceInside($0, bounds) - exactDistance } ?? 0
            let creeping =
                threshold == 0 && rawSpeed >= 0 && rawSpeed <= 1
                && progress > 0 && progress <= 1 && inside <= 0
            let speed = creeping ? max(rawSpeed, progress) : rawSpeed

            // The main screen may be taller than the receiving screen. At
            // an overhang macOS clips further outward motion entirely.
            // A confirmed slow approach to the limit is already sufficient.
            let overhang = candidate.sharedBorder && (p.y < target.minY || p.y >= target.maxY)
            // When the pointer has advanced up to a hard stop and there is
            // leftover horizontal motion, use it instead of requiring two
            // more pushes. Mere contact is still handled by the normal guard.
            let hitStop = progress > 0 && rawSpeed > progress + 0.5
            let atLimit = (creeping || hitStop) && exactDistance <= 0 && overhang
            let pressed =
                threshold == 0 && rawSpeed > 0 && rawSpeed <= 1
                && touching == side && contactDistance == exactDistance
                && exactDistance <= 0 && progress == 0
            guard speed > fastest, speed >= threshold else { continue }
            var along = side.vertical ? q.y : q.x
            var projected = false
            // Near the top or bottom, Quartz may already have clamped Y
            // to the shorter screen. A push out of the desktop cannot explain
            // an inward jump. Check the direction, not just the delta size.
            if candidate.sharedBorder, let previous, bounds.contains(previous),
                hasHistory, elapsed <= Self.clippedApproachWindow,
                exactDistance <= 0 || anticipate
            {
                let fromEdge = side.distanceInside(previous, bounds)
                let fromAbove = previous.y < target.minY && p.y - previous.y >= 8
                let fromBelow = previous.y >= target.maxY && previous.y - p.y >= 8
                let contradicted = (fromAbove && delta.dy <= 1) || (fromBelow && delta.dy >= -1)
                let atCap =
                    (fromAbove && abs(p.y - target.minY) <= 1)
                    || (fromBelow && abs(p.y - (target.maxY - 1)) <= 1)
                // Only use older evidence at an exact cap after a short,
                // uninterrupted push from within a few points of the seam.
                if contradicted, fromEdge <= 150,
                    freshApproach || (fromEdge <= 8 && atCap && rawSpeed > 0)
                {
                    let sourceY = min(bounds.maxY - 1, max(bounds.minY, previous.y + delta.dy))
                    along = sourceY.rounded(.towardZero)
                    projected = true
                }
            }
            guard along >= candidate.first, along <= candidate.last else { continue }
            winner = candidate
            sourceAlong = along
            fastest = speed
            distance = inside
            advance = anticipate || atLimit || pressed || projected
        }
        guard let link = winner else {
            // Rounded-away samples at a pinned edge should not erase the
            // previous push. Moving back or sliding along it still cancels.
            if let side = touching, p == previous, delta.dx == 0, delta.dy == 0,
                side.distanceInside(p, bounds) == contactDistance
            {
                return nil
            }
            touching = nil
            if !bounds.contains(q) {
                reset(at: p)
            } else if let side = blockedArrival, side.distanceInside(q, bounds) > 0 {
                blockedArrival = nil
            }
            return nil
        }

        // For a fast landing on a clamped edge retain the original guard
        // against stray touches. True crossings do not wait for a timer.
        if distance >= 0 && !advance {
            // Fractional motion inside the same logical pixel is progress,
            // not repeated pressure against a stationary boundary.
            let separation = link.side.distanceInside(p, bounds)
            if touching == link.side && separation == contactDistance {
                outwardPushes += 1
            } else {
                touching = link.side
                contactDistance = separation
                outwardPushes = 0
            }
            guard outwardPushes >= 2 else { return nil }
        }
        touching = nil
        let target = screens[link.destination].bounds
        if link.sharedBorder && (sourceAlong < target.minY || sourceAlong >= target.maxY) {
            let sourceX = link.side == .left ? bounds.minX : bounds.maxX - 1
            overhangExit = Departure(side: link.side, time: timestamp, sourceX: sourceX, sourceY: sourceAlong)
        }
        let mapped = link.origin + (sourceAlong - link.first) * link.scale
        // Leave a one-point safety margin at the trailing edges to keep
        // rounding from immediately returning a landing to the prior display.
        let landing = floor(mapped + 0.5)
        var result = link.arrival.position(in: target, along: landing, inset: 0)
        result.x = min(result.x, target.maxX - 2)
        result.y = min(result.y, target.maxY - 2)
        current = link.destination
        lastPosition = result
        lastStep = 0
        previousStep = 0
        blockedArrival = link.arrival.outward(delta) > 0 ? link.arrival : nil
        return result == p ? nil : result
    }
}

// Only the event thread touches the map while the tap is live. Its run loop
// sleeps between mouse events and is independent of menu tracking and redraws.
private final class MotionTap {
    private var map: PointerRouter
    private let allowDrag: Bool
    private var port: CFMachPort?
    private var loop: CFRunLoop?
    private let ready = DispatchSemaphore(value: 0)
    private var retried = false
    // Keep this source alive for the event thread. A warp must never
    // suppress the physical mouse samples following a display crossing.
    private var sourceForWarps: CGEventSource?

    init(map: PointerRouter, allowDrag: Bool) {
        self.map = map
        self.allowDrag = allowDrag
    }

    func start(onExit: @escaping () -> Void) -> Bool {
        let thread = Thread { [self] in
            run()
            DispatchQueue.main.async(execute: onExit)
        }
        thread.name = "Stride movement"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return port != nil
    }

    func stop() {
        guard let port, let loop else { return }
        // Invalidate immediately so a subsequent start can't leave two taps active.
        CFMachPortInvalidate(port)
        CFRunLoopStop(loop)
    }

    private func run() {
        let events: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<MotionTap>.fromOpaque(context).takeUnretainedValue()
            return tap.receive(type, event)
        }
        guard
            let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap,
                options: .defaultTap, eventsOfInterest: mask,
                callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        else {
            ready.signal()
            return
        }
        let runLoop = CFRunLoopGetCurrent()!
        loop = runLoop
        port = tap
        sourceForWarps = CGEventSource(stateID: .combinedSessionState)
        sourceForWarps?.localEventsSuppressionInterval = 0
        map.reset(at: CGEvent(source: sourceForWarps)?.location)
        CFRunLoopAddSource(runLoop, source, .defaultMode)
        ready.signal()
        // userInfo is unretained. Keep the context alive even if the app
        // releases this session while the last event is being delivered.
        withExtendedLifetime(self) { CFRunLoopRun() }
        CFMachPortInvalidate(tap)
        CFRunLoopRemoveSource(runLoop, source, .defaultMode)
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Recover one transient timeout, but respect intentional user disables.
            if type == .tapDisabledByTimeout, !retried, let port, CFMachPortIsValid(port) {
                retried = true
                map.reset(at: nil)
                CGEvent.tapEnable(tap: port, enable: true)
                if CGEvent.tapIsEnabled(tap: port) { return nil }
            }
            CFRunLoopStop(CFRunLoopGetCurrent())
            return nil
        }
        retried = false
        let original = Unmanaged.passUnretained(event)
        if !allowDrag && type != .mouseMoved {
            map.reset(at: nil)
            return original
        }
        let p = event.location
        guard
            let target = map.transition(
                to: p, timestamp: event.timestamp,
                allowPrediction: type == .mouseMoved,
                movement: {
                    CGVector(
                        dx: CGFloat(event.getIntegerValueField(.mouseEventDeltaX)),
                        dy: CGFloat(event.getIntegerValueField(.mouseEventDeltaY)))
                })
        else { return original }

        // Move the actual pointer and keep the original event's drag/button
        // identity. Reconnect immediately after a warp, before returning
        // the event, so hardware input continues at its ordinary rate.
        if CGWarpMouseCursorPosition(target) == .success {
            _ = CGAssociateMouseAndMouseCursorPosition(1)
            event.location = target
        } else {
            map.reset(at: p)
        }
        return original
    }
}

final class PointerEngine {
    private var tap: MotionTap?
    var onFailure: (() -> Void)?

    @discardableResult
    func start(monitors: [Monitor], links: [Link], minimumSpeed: Double, allowDrag: Bool, smooth: Bool = true)
        -> Bool
    {
        stop()
        guard
            let layout = PointerRouter(
                monitors: monitors, links: links, minimumSpeed: minimumSpeed, smooth: smooth)
        else { return false }
        let session = MotionTap(map: layout, allowDrag: allowDrag)
        guard
            session.start(onExit: { [weak self, weak session] in
                guard let self, let session, self.tap === session else { return }
                self.tap = nil
                self.onFailure?()
            })
        else { return false }
        tap = session
        return true
    }

    func stop() {
        tap?.stop()
        tap = nil
    }

    deinit { stop() }
}
