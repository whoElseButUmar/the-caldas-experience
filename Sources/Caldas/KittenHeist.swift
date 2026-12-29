import Foundation

// The kittens stay in their original left/right order. At the turn the
// pursuer takes the arrow and becomes the leader for the return trip.
struct KittenHeist {
    enum Phase { case approach, crouch, pounce, run, faceOff, steal, escape, drop, done }
    let floor: Perch
    let scale: CGFloat
    let pair: Bool
    let chase: Bool
    let firstHer: Bool
    let direction: CGFloat
    let pickup: CGFloat
    let outward: CGFloat
    let home: CGFloat
    let target: CGPoint
    let height: CGFloat
    private(set) var phase = Phase.approach
    private(set) var since: Double
    private(set) var elapsed = 0.0
    private(set) var caught = false
    private(set) var dropped: CGPoint?
    private let crest: CGFloat
    private var vaulted = false
    private var lap = 0
    private var returning: Bool { phase == .run && lap == 1 }
    private var lift: CGFloat = 0
    private var settled: Double?
    var finished: Bool { phase == .done }
    var belongsToHer: Bool { phase == .escape || (chase && phase == .drop) ? !firstHer : firstHer }

    init(
        now: Double, frame: CGRect, scale s: CGFloat, pointer: CGPoint, his: CGPoint, hers: CGPoint?,
        amelia: Bool, chase requested: Bool
    ) {
        since = now
        let ground = Perch.floor(frame, s)
        floor = ground
        scale = s
        let width = (ground.right - ground.left) / s
        pair = hers != nil && width >= 235
        chase = requested && pair
        let sheIsRight = (hers?.x ?? his.x) >= his.x
        firstHer = chase ? (pointer.x < frame.midX) == sheIsRight : amelia
        let d: CGFloat = pair ? (firstHer == sheIsRight ? 1 : -1) : (pointer.x < frame.midX ? 1 : -1)
        direction = d
        let size: CGFloat = firstHer ? 0.923 : 1
        let start = d > 0 ? ground.left : ground.right
        let margin: CGFloat = pair ? 146 : 0
        let runway = min(chase ? 145 : 96, max(0, width - margin))
        let offset = min(width - runway, max(margin, (pointer.x - start) * d / s - 62 * size))
        pickup = start + d * offset * s
        outward = d > 0 ? ground.right : ground.left
        home = start + (chase ? 0 : d * margin * s)
        crest = max(0, frame.height - 154 * s)
        height = min(
            max(0, frame.maxY - ground.y - 134 * s),
            max(0, pointer.y - ground.y - 71 * s * size))
        target = CGPoint(
            x: pickup + d * 62 * s * size,
            y: max(ground.y + 39 * s, min(frame.maxY - 65 * s, pointer.y)))
    }

    private mutating func begin(_ next: Phase, now: Double) {
        vaulted = false
        phase = next
        since = now
        elapsed = 0
        settled = nil
    }

    private mutating func ready(_ condition: Bool, now: Double, delay: Double) -> Bool {
        if !condition {
            settled = nil
            return false
        }
        if settled == nil { settled = now }
        return now - (settled ?? now) >= delay
    }

    mutating func plan(now: Double, him: inout Wander, her: inout Wander) -> Invitations {
        elapsed = now - since
        let lead = firstHer ? her : him
        let other = firstHer ? him : her
        let x = lead.feet.x
        let y = other.feet.x
        let d = direction
        let s = scale
        let gap = (x - y) * d / s
        let grounded = !lead.inFlight && !lead.onWindow
        let bothReady = grounded && (!pair || (!other.inFlight && !other.onWindow))
        if (phase == .run || phase == .escape) && elapsed > 0.22 && !vaulted && bothReady {
            let second = phase == .escape
            let from = second ? y : x
            let to = second || returning ? home : outward
            let distance = abs(to - from)
            if distance > 101 * s && crest > 36 * s {
                let rise = crest * (returning || second ? 0.78 : 0.55)
                let landing = from + (to - from) * min(0.88, 448 * s / distance)
                if firstHer != second { her.pounce(height: rise, toward: landing) }
                else { him.pounce(height: rise, toward: landing) }
                vaulted = true
            }
        }
        switch phase {
        case .approach:
            let close = abs(x - pickup) < 1.5 * s && (!pair || abs(gap - 146) < 3)
            if ready(bothReady && close, now: now, delay: 0.57) { begin(.crouch, now: now) }
        case .crouch:
            if elapsed > 0.26 {
                if height > 8 * s {
                    if firstHer { her.pounce(height: height) } else { him.pounce(height: height) }
                    begin(.pounce, now: now)
                } else {
                    caught = true
                    begin(.run, now: now)
                }
            }
        case .pounce:
            let previous = lift
            lift = (lead.feet.y - floor.y) / max(1, height)
            if lift >= 0.98 || (previous > 0 && lift < previous) || grounded { caught = true }
            if grounded { begin(.run, now: now) }
        case .run:
            if ready(bothReady && abs(x - (returning ? home : outward)) < 2 * s
                     && (!chase || gap < 195), now: now, delay: 0.42) {
                if !chase && lap < 2 {
                    lap += 1
                    begin(.run, now: now)
                } else {
                    begin(chase ? .faceOff : .drop, now: now)
                }
            }
        case .faceOff:
            if ready(bothReady && abs(gap - 138) < 3, now: now, delay: 0.78) {
                begin(.steal, now: now)
            }
        case .steal:
            if elapsed > 0.52 { begin(.escape, now: now) }
        case .escape:
            if bothReady && abs(y - home) < 2 * s && gap < 195 { begin(.drop, now: now) }
        case .drop:
            if elapsed > 1.24 { begin(.done, now: now) }
        case .done: break
        }

        var a = pickup
        var b = pickup - d * 146 * s
        var facing = d
        var otherFacing = d
        var pace: CGFloat = 305
        switch phase {
        case .approach, .crouch, .pounce:
            // Wait for the kitten in front to clear a path.
            if pair {
                if (pickup - x) * d > 0 {
                    b = d * min(d * b, d * x - 135 * s)
                } else {
                    a = d * max(d * a, d * y + 135 * s)
                }
            }
        case .run, .faceOff, .steal:
            a = returning ? home : outward
            if returning { facing = -d }
            if pair && !chase {
                b = home - d * 146 * s
                if !returning { b = d * min(d * b, d * x - 136 * s) }
            }
            if chase {
                let space: CGFloat = phase == .run ? 179 : 138
                b = phase == .run && (elapsed < 0.18 || gap <= space) ? y : x - d * space * s
                if phase != .run { facing = -d }
            }
            pace = phase == .run ? 272 : 89
        case .escape, .drop, .done:
            if chase {
                b = home
                a = elapsed < 0.29 || gap <= 178 ? x : y + d * 178 * s
                facing = -d
                otherFacing = -d
                pace = 298
            } else {
                a = outward
            }
        }
        let runner = MeetingPoint(ledge: floor, x: a, speed: pace, facing: Float(facing))
        let rival = MeetingPoint(ledge: floor, x: b, speed: pace + 26, facing: Float(otherFacing))
        var plans = Invitations()
        plans.scale = s
        plans.roaming = true
        plans.his = firstHer ? (pair ? rival : nil) : runner
        plans.hers = firstHer ? runner : (pair ? rival : nil)
        return plans
    }

    func gesture(her: Bool) -> ((inout Pose) -> Void)? {
        let first = her == firstHer
        guard first || pair else { return nil }
        let t = Float(elapsed)
        let d = Float(direction)
        return { p in
            p.sit = 0
            p.lie = 0
            p.pupil = first ? 0.56 : 0.62
            p.tip += 0.16 * sin(14 * p.t)
            let still = 1 - ease(p.run / 0.24)
            if phase != .pounce || !first {
                let reversed =
                    phase == .escape || (first && returning) || (phase == .drop && chase)
                    || (first && (phase == .faceOff || phase == .steal))
                let side = reversed ? -d : d
                p.yaw += (side * 1.41 - p.yaw) * still
                p.turn *= 0.16
                p.pitch = -0.03
            }
            if caught && her == belongsToHer { p.mouth = 0.23 }
            switch phase {
            case .approach, .crouch:
                let low = target.y - floor.y < 50 * scale
                p.pitch = (height > 8 * scale ? -0.45 : low ? 0.45 : 0) * still
                p.duck = (low ? 0.63 : 0.18) * still
                if phase == .crouch && first {
                    p.neckReach = 0.52
                    if height <= 8 * scale { p.mouth = 0.63 * ease(t * 8) }
                }
            case .pounce:
                if first {
                    p.mouth = caught ? 0.23 : 0.73 * ease(Float(lift - 0.65) / 0.29)
                } else {
                    p.pitch = -0.58 * Float(lift)
                }
            case .faceOff:
                if !first {
                    p.duck += 0.38 * still
                    p.ear = 0.31
                }
            case .steal:
                let swipe = window(t, 0, 0.44, 0.17)
                if first {
                    p.mouth = 0.22 + 0.46 * swipe
                    p.lid = window(t, 0.17, 0.41, 0.1)
                    p.tilt = 0.17 * d * swipe
                } else {
                    p.neckReach = 0.97 * swipe
                    p.mouth = 0.62 * swipe + 0.21 * ease((t - 0.31) / 0.18)
                    let paw = V(0, 0.94, 0.97) * swipe
                    if d > 0 { p.left = paw } else { p.rightPaw = paw }
                }
            case .drop:
                if her == belongsToHer {
                    p.mouth = window(t, 0.04, 0.42, 0.14) * 0.6
                    p.pitch = 0.44 * window(t, 0, 1.2, 0.34)
                    p.duck = window(t, 0, 1.1, 0.32) * 0.58
                }
            case .run, .escape:
                if her == belongsToHer {
                    p.tilt += 0.24 * still * sin(6 * t)
                    p.ear += 0.21 * still
                }
            case .done: break
            }
        }
    }

    func mouth(_ cat: Motion) -> CGPoint {
        let pose = cat.pose
        let jaw = point(pose.skeleton()[Part.head.rawValue], pose.bitePoint)
        let unit = 40 * scale * (pose.amelia ? 0.923 : 1)
        return CGPoint(
            x: cat.feet.x + CGFloat(jaw.x) * unit,
            y: cat.feet.y + CGFloat(jaw.y * cos(0.185) - jaw.z * sin(0.185)) * unit + 0.4 * scale)
    }

    mutating func arrow(him: Motion, her: Motion) -> CGPoint {
        if let dropped { return dropped }
        guard caught else { return target }
        var p = mouth(belongsToHer ? her : him)
        if phase == .steal {
            let q = mouth(firstHer ? him : her)
            let u = CGFloat(ease(Float((elapsed - 0.13) / 0.23)))
            p.x += (q.x - p.x) * u
            p.y += (q.y - p.y) * u + 5 * scale * sin(.pi * u)
        }
        if phase == .drop && elapsed > 0.26 { dropped = p }
        return p
    }
}
