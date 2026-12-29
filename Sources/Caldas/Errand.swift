import Foundation

struct WindowBite {
    let id: UInt32
    let point: CGPoint
    let inward: CGFloat

    func crop(_ scale: CGFloat) -> CGRect {
        CGRect(x: point.x - (inward < 0 ? 112 * scale : 0), y: point.y - 72 * scale,
               width: 112 * scale, height: 144 * scale)
    }

    func carry(bill: CGPoint, feet: CGPoint, frame: CGRect, scale s: CGFloat, age: Double) -> CGPoint {
        let original = crop(s)
        let k = CGFloat(ease(Float(age / 0.36)))
        let x = bill.x + (bill.x - feet.x) * 1.19
        // Swing the piece under the bill instead of across Ducky’s eyes when he turns.
        let turn = max(0, 1 - abs(bill.x - feet.x) / (46 * s))
        let dest = min(frame.maxX - 56 * s, max(frame.minX + 56 * s, x))
        let y = min(frame.maxY - 72 * s, max(frame.minY + 72 * s, bill.y - (16 + 64 * turn) * s))
        return CGPoint(x: original.midX + k * (dest - original.midX), y: original.midY + k * (y - original.midY))
    }

    func returning(from p: CGPoint, scale s: CGFloat, elapsed: Double) -> CGPoint? {
        let u = elapsed / 0.56
        guard u < 1 else { return nil }
        let k = CGFloat(u * u * (3 - 2 * u))
        let home = crop(s)
        return CGPoint(x: p.x + k * (home.midX - p.x), y: p.y + k * (home.midY - p.y))
    }

    static func find(_ windows: [Ledges.Window], in frame: CGRect, scale s: CGFloat, from feet: CGPoint) -> Self? {
        for (i, w) in windows.enumerated() {
            let r = w.rect.intersection(frame)
            guard r.height > max(125, 92 * s), r.width > max(160, 80 * s) else { continue }
            let sides: [CGFloat] = feet.x < r.midX ? [1, -1] : [-1, 1]
            for side in sides {
                let x = side > 0 ? w.rect.minX : w.rect.maxX
                guard x >= frame.minX, x <= frame.maxX else { continue }
                for offset: CGFloat in [0.5, 0.33, 0.67] {
                    let p = CGPoint(x: x, y: r.minY + offset * r.height)
                    guard p.y >= frame.minY + 65 * s, p.y <= frame.maxY - 70 * s else { continue }
                    let edge = Self(id: w.id, point: p, inward: side)
                    let mark = edge.crop(s)
                    guard r.contains(mark) else { continue }
                    if !windows.prefix(i).contains(where: { $0.rect.intersects(mark) }) {
                        return edge
                    }
                }
            }
        }
        return nil
    }
}

// Pick a destination only when a leg ends. A close pursuit sends the thief
// away from the player, with increasingly long pauses to make a catch possible.
struct Getaway {
    let frame: CGRect
    let scale: CGFloat
    private var leg = 0
    private var nextTurn = 0.0
    private var arrived: Double?
    private var lastDodge = -10.0
    private(set) var goal = CGPoint.zero
    private(set) var taunting = false
    private var horizontal: CGFloat = 1

    init(frame: CGRect, scale: CGFloat) {
        self.frame = frame
        self.scale = scale
    }

    mutating func steer(_ t: Double, from p: CGPoint, pursuer: CGPoint?) -> CGPoint {
        let dx = min(frame.width * 0.43, 128 * scale)
        let dy = min(frame.height * 0.43, 135 * scale)
        let room = frame.insetBy(dx: dx, dy: dy)
        let near = pursuer.map { hypot($0.x - p.x, $0.y - p.y) < 158 * scale } ?? false
        let dodge = near && t - lastDodge > 2.7 && t < 14
        if hypot(goal.x - p.x, goal.y - p.y) < 38 * scale && arrived == nil { arrived = t }
        taunting = arrived != nil
        let pause = t < 8 ? 0.36 : t < 17 ? 0.83 : 1.85
        if leg == 0 || t >= nextTurn || dodge || t - (arrived ?? t) >= pause {
            if dodge { lastDodge = t }
            if leg == 0 { horizontal = p.x < frame.midX ? 1 : -1 }
            if leg > 0 && leg % 3 != 2 { horizontal *= -1 }
            if dodge, let pursuer { horizontal = pursuer.x < p.x ? 1 : -1 }
            let high = leg % 2 == 0
            let fraction: CGFloat = leg % 3 == 1 ? 0.34 : 0.49
            goal = CGPoint(x: room.midX + horizontal * room.width * fraction,
                           y: room.midY + (high ? 1 : -1) * room.height * 0.47)
            if abs(goal.y - p.y) < room.height * 0.28 { goal.y = 2 * room.midY - goal.y }
            nextTurn = t + min(6.2, max(2.7, Double(hypot(goal.x - p.x, goal.y - p.y) / (245 * scale)) + pause))
            arrived = nil
            taunting = false
            leg += 1
        }
        return CGPoint(x: goal.x, y: goal.y + (taunting ? 5 : 25) * scale * sin(t * 2.76))
    }
}

// Ducky flies under the same acceleration and height limits as his regular
// tricks. Contact starts only once his bill has reached the target.
struct Errand {
    let start: Double
    let frame: CGRect
    let scale: CGFloat
    let bite: WindowBite?
    let facing: CGFloat
    let pickup: CGPoint
    let destination: CGPoint
    private(set) var contact: Double?
    private var route: Getaway
    private var projection: CGFloat

    init(now: Double, frame: CGRect, scale s: CGFloat, pointer: CGPoint, bite: WindowBite?) {
        start = now
        route = Getaway(frame: frame, scale: s)
        self.frame = frame
        scale = s
        self.bite = bite
        let p = bite?.point ?? pointer
        let side: CGFloat = p.x < frame.midX ? 1 : -1
        let preferred = bite?.inward ?? side
        let approach = p.x - preferred * 46 * s
        let d = (frame.minX + 61 * s...frame.maxX - 61 * s).contains(approach) ? preferred : -preferred
        facing = d
        projection = d
        let x = min(frame.maxX - 61 * s, max(frame.minX + 61 * s, p.x - d * 46 * s))
        let y = min(frame.maxY - 119 * s, max(frame.minY + 6 * s, p.y - 55 * s))
        pickup = CGPoint(x: x, y: y)
        let travel = bite == nil ? min(185, 138 * s) : 76 * s
        let escape = bite == nil || abs(p.x - frame.midX) > frame.width / 2 - 195 * s ? side : -d
        destination = CGPoint(
            x: min(frame.maxX - 64 * s, max(frame.minX + 64 * s, x + escape * travel)),
            y: y + (p.y > frame.midY ? -1 : 1) * min(43 * s, 58))
    }

    func bill(_ feet: CGPoint) -> CGPoint {
        CGPoint(x: feet.x + projection * 46 * scale, y: feet.y + 55 * scale)
    }

    mutating func steer(now: Double, duck: Ducky, pursuer: CGPoint? = nil) -> DuckFlight? {
        if contact == nil && now - start >= 0.55 && abs(duck.feet.x - pickup.x) < 2 * scale
            && abs(duck.feet.y - pickup.y) < 2 * scale && abs(duck.pose.yaw - Float(facing) * 1.12) < 0.09
        {
            contact = now + 0.24
        }
        let t = contact.map { now - $0 } ?? -1
        if t >= 1.5 {
            let goal = route.steer(t - 1.5, from: duck.feet, pursuer: pursuer)
            projection = CGFloat(sin(duck.pose.yaw)) / sin(1.12)
            let yaw: Float = abs(goal.x - duck.feet.x) < 20 * scale
                ? duck.pose.yaw : (goal.x > duck.feet.x ? 1.12 : -1.12)
            return DuckFlight(feet: goal, yaw: yaw, bill: route.taunting ? 0.36 : 0.16,
                              gulp: route.taunting ? 0.49 : 0)
        }
        let u = min(1, max(0, (t - 0.06) / 1.22))
        let k = u * u * (3 - 2 * u)
        let p = CGPoint(
            x: pickup.x + k * (destination.x - pickup.x),
            y: pickup.y + k * (destination.y - pickup.y) + 20 * scale * sin(.pi * u))
        let nip = max(0, 1 - abs(t + 0.13) * 7)
        let gulp = bite == nil ? 0 : max(0, 1 - abs(t - 0.64) * 3.5)
        let dx = pickup.x - duck.feet.x
        let heading: CGFloat = contact == nil && abs(dx) > 86 * scale ? (dx > 0 ? 1 : -1) : facing
        return DuckFlight(
            feet: p, yaw: Float(heading) * 1.12,
            bill: Float(nip) * 0.78 + (t >= 0 ? 0.16 : 0), gulp: Float(gulp))
    }
}

struct PointerCarry {
    private(set) var expected: CGPoint

    func stillIdle(_ p: CGPoint) -> Bool {
        abs(p.x - expected.x) < 1 && abs(p.y - expected.y) < 1
    }

    // Never enqueue movement. Recheck the live pointer and buttons immediately
    // before each small move, including the first one after the approach.
    mutating func move(
        to p: CGPoint, in frame: CGRect, live: CGPoint, busy: Bool, descending: Bool = false,
        warp: (CGPoint) -> Bool
    ) -> Bool {
        let step = hypot(p.x - expected.x, p.y - expected.y)
        let falling = descending && p.y < expected.y && abs(p.x - expected.x) <= 18
        guard !busy, stillIdle(live), frame.insetBy(dx: 8, dy: 8).contains(p),
            step <= (falling ? 72 : 18)
        else { return false }
        let next = CGPoint(x: p.x.rounded(), y: p.y.rounded())
        guard next == expected || warp(next) else { return false }
        expected = next
        return true
    }
}
