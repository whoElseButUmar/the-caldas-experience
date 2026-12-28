import Foundation

struct WindowBite {
    let id: UInt32
    let point: CGPoint
    let inward: CGFloat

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
                    let mark = CGRect(x: x - 31 * s, y: p.y - 31 * s, width: 62 * s, height: 62 * s)
                    if !windows.prefix(i).contains(where: { $0.rect.intersects(mark) }) {
                        return Self(id: w.id, point: p, inward: side)
                    }
                }
            }
        }
        return nil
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

    init(now: Double, frame: CGRect, scale s: CGFloat, pointer: CGPoint, bite: WindowBite?) {
        start = now
        self.frame = frame
        scale = s
        self.bite = bite
        let p = bite?.point ?? pointer
        let side: CGFloat = p.x < frame.midX ? 1 : -1
        let preferred = bite?.inward ?? side
        let approach = p.x - preferred * 46 * s
        let d = (frame.minX + 61 * s...frame.maxX - 61 * s).contains(approach) ? preferred : -preferred
        facing = d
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
        CGPoint(x: feet.x + facing * 46 * scale, y: feet.y + 55 * scale)
    }

    mutating func steer(now: Double, duck: Ducky) -> DuckFlight? {
        if contact == nil && now - start >= 0.55 && abs(duck.feet.x - pickup.x) < 2 * scale
            && abs(duck.feet.y - pickup.y) < 2 * scale && abs(duck.pose.yaw - Float(facing) * 1.12) < 0.09
        {
            contact = now + 0.24
        }
        let t = contact.map { now - $0 } ?? -1
        guard t < 1.88 else { return nil }
        let u = min(1, max(0, (t - 0.06) / 1.22))
        let k = u * u * (3 - 2 * u)
        let p = CGPoint(
            x: pickup.x + k * (destination.x - pickup.x),
            y: pickup.y + k * (destination.y - pickup.y) + 20 * scale * sin(.pi * u))
        let nip = max(0, 1 - abs(t + 0.13) * 7)
        let release = max(0, 1 - abs(t - 1.52) * 7)
        let gulp = bite == nil ? 0 : max(0, 1 - abs(t - 0.64) * 3.5)
        let dx = pickup.x - duck.feet.x
        let heading: CGFloat = contact == nil && abs(dx) > 86 * scale ? (dx > 0 ? 1 : -1) : facing
        return DuckFlight(
            feet: p, yaw: Float(heading) * 1.12,
            bill: Float(nip + (bite == nil ? release : 0)) * 0.78, gulp: Float(gulp))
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
