import Foundation

enum Mess: CaseIterable {
    case scratches, poop, puddle, hole, crumbs, yarn

    var hint: String {
        switch self {
        case .scratches: return "Wipe both sets of scratches"
        case .poop: return "Scoop into the bucket"
        case .puddle: return "Dab the drops"
        case .hole: return "Push the soil into the hole"
        case .crumbs: return "Sweep into the dustpan"
        case .yarn: return "Circle the yarn to wind it"
        }
    }

    // Let the first claw stroke or the landing of the pile happen in 3D.
    // A desktop mark takes over at that point and stays where it landed.
    static func deposit(_ m: Motion) -> (Mess, CGPoint)? {
        let t = m.elapsed
        switch m.antic {
        case .scratch where t >= 0.97: return (.scratches, CGPoint(x: 0, y: 54))
        case .poop where t >= 2.92: return (.poop, CGPoint(x: -49.64, y: 7))
        case .wet where t >= 0.86: return (.puddle, CGPoint(x: 39, y: 1))
        case .dig where t >= 1.03: return (.hole, CGPoint(x: -39, y: -3))
        default: break
        }
        switch m.action {
        case .snack where t >= 2.35: return (.crumbs, CGPoint(x: 24, y: 0))
        case .yarn where t >= 11.66: return (.yarn, CGPoint(x: CGFloat(m.pose.prop.x) * 40, y: 6))
        default: return nil
        }
    }
}

struct Mark {
    var kind: Mess
    var center: CGPoint
    var scale: CGFloat
    var cleared: UInt32 = 0
    var progress: CGFloat = 0
    static let drops = [
        CGPoint(x: -18, y: 6), CGPoint(x: 2, y: -1), CGPoint(x: 18, y: 9), CGPoint(x: 20, y: -9),
        CGPoint(x: -17, y: -10),
    ]

    var radius: CGFloat { kind == .poop ? 17 : 35 }
    func local(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - center.x) / scale, y: (p.y - center.y) / scale)
    }
    func touches(_ p: CGPoint) -> Bool {
        let q = local(p)
        return abs(q.x) <= radius && abs(q.y) <= (kind == .scratches ? 31 : 19)
    }
    func direction(in frame: CGRect) -> CGFloat {
        frame.maxX - center.x > 114 * scale ? 1 : -1
    }
    func isClean(_ i: Int) -> Bool { cleared & (1 << i) != 0 }
    mutating func fit(in frame: CGRect) {
        let box = frame.insetBy(dx: radius * scale, dy: (kind == .scratches ? 25 : 17) * scale)
        center.x = min(box.maxX, max(box.minX, center.x))
        center.y = min(box.maxY, max(box.minY, center.y))
    }
}

struct Cleaning {
    var point: CGPoint
    var direction: CGFloat
    var loaded = false
    var angle: CGFloat = 0
    var soilSide = 0
    var bucket: CGPoint { CGPoint(x: direction * 81, y: 0) }

    // Test the entire path between samples, even for a fast swipe.
    mutating func move(_ q: CGPoint, on mark: inout Mark) -> Bool {
        let dx = q.x - point.x
        let dy = q.y - point.y
        let squared = dx * dx + dy * dy
        let previous = point
        func crosses(_ p: CGPoint, _ radius: CGFloat) -> Bool {
            let f = max(0, min(1, ((p.x - previous.x) * dx + (p.y - previous.y) * dy) / max(squared, 0.001)))
            return hypot(previous.x + dx * f - p.x, previous.y + dy * f - p.y) <= radius
        }
        point = q
        if squared > 0.2 { angle = 0.29 * max(-1, min(1, dx / 5)) }
        switch mark.kind {
        case .scratches:
            for i in 0..<24 {
                let y = CGFloat(i % 12) * 3.6 - 19.8
                let x = (i < 12 ? -1.0 : 1.0) * (20 + 0.15 * y)
                if crosses(CGPoint(x: x, y: y), 17) { mark.cleared |= 1 << i }
            }
            return mark.cleared == 0xFFFFFF
        case .poop:
            if !loaded { loaded = crosses(.zero, 17) }
            return loaded && crosses(bucket, 22)
        case .puddle:
            for (i, drop) in Mark.drops.enumerated() where crosses(drop, 15) { mark.cleared |= 1 << i }
            return mark.cleared == 31
        case .hole:
            if !loaded {
                for side in [-1, 1] where !mark.isClean(side < 0 ? 0 : 1) {
                    if crosses(CGPoint(x: CGFloat(side) * 26, y: 2), 13) {
                        loaded = true
                        soilSide = side
                        break
                    }
                }
            }
            if loaded && crosses(.zero, 12) && dx * CGFloat(soilSide) < 0 {
                mark.cleared |= soilSide < 0 ? 1 : 2
                loaded = false
            }
            return mark.cleared == 3
        case .crumbs:
            let x = direction * (mark.progress * 88 - 14)
            if crosses(CGPoint(x: x, y: 0), 24) && dx * direction > 0 {
                mark.progress = max(mark.progress, (q.x * direction + 14) / 88)
            }
            return mark.progress >= 0.92
        case .yarn:
            let radius = hypot(q.x, q.y)
            if radius > 7 && radius < 62 && hypot(previous.x, previous.y) > 7 {
                let turn = atan2(previous.x * q.y - previous.y * q.x, previous.x * q.x + previous.y * q.y)
                if abs(turn) < 1.9 { mark.progress += abs(turn) / (2 * CGFloat.pi) }
            }
            return mark.progress >= 0.92
        }
    }
}
