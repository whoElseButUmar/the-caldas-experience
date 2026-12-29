import Foundation
#if !WINDOWS_PORT
import simd
#endif

struct FinPose {
    var time: Float = 0
    var phase: Float = 0
    var effort: Float = 0
    var yaw: Float = 0
    var pitch: Float = 0
    var bank: Float = 0
    var spread: Float = 0
    var breath: Float = 0
    var paddle: Float = 0
    var brake: Float = 0
    var trail: Float = 0
    var gulp: Float = 0
}

extension FinPose {
    // Project the mouth through the same pitch, yaw and roll as the mesh.
    var snout: SIMD2<Float> {
        let x = -58.8 * cos(pitch) + 24.2 * sin(pitch)
        let y = -58.8 * sin(pitch) - 24.2 * cos(pitch)
        return SIMD2(x * cos(yaw), y * cos(bank * 0.25) + x * sin(yaw) * sin(bank * 0.25))
    }
}

// The fish and kitten share screen positions, never animation clocks.
// Distances in the simulation are in points at the default pet size.
struct Encounter {
    let offset: SIMD2<Float>
    let rush: Float
    let display: Float
    let curious: Bool
}

struct Finnegan {
    enum Activity: CaseIterable {
        case forage, cruise, drift, surface, rest, inspect, display, visit, circle, tease, flee, shadow, toy, doze

        var courting: Bool {
            switch self {
            case .visit, .circle, .tease, .shadow, .doze: return true
            default: return false
            }
        }

        var requiresCat: Bool { courting || self == .toy || self == .flee }
    }
    private typealias XY = SIMD2<Float>
    private(set) var activity = Activity.visit
    private(set) var pose = FinPose()
    private(set) var center = CGPoint.zero
    private var position = XY.zero, velocity = XY.zero, destination = XY.zero
    private var last: Double?
    private var space = CGRect.zero
    private var size: CGFloat = 0
    private var age: Float = 0, duration: Float = 6
    private var refractory: Float = 0, interest: Float = 0, nextVisit: Float = 15
    private var side: Float = 1, heading: Float = 0
    private var angular: Float = 0
    private var coastClock: Float = 0
    private var breathing: Float = 0
    private var tempo: Float = 1
    private var pitchRate: Float = 0
    private var gapeRate: Float = 0
    private var briskUntil: Double = 0
    var brisk: Bool { (last ?? 0) < briskUntil }
    private var peckAge: Float = 0
    private var airIn: Float = 32
    private var surfaceAge: Float = 0
    private var attentionPoint = XY.zero
    private var command: Activity?
    private var heardAntic: UInt?
    private var watchedToy: UInt?
    private var previousPointer = XY.zero
    var resting: Bool { activity == .rest || activity == .doze }
    var settled: Bool { resting && length(velocity) < 12 && abs(angular) < 0.15 }
    var courting: Bool { activity.courting }
    mutating func request(_ choice: Activity) { command = choice }

    private mutating func start(_ next: Activity, _ seconds: Float) {
        activity = next
        age = 0
        surfaceAge = 0
        peckAge = 0
        duration = seconds
        if courting { nextVisit = Float.random(in: 13...26) }
    }

    mutating func step(
        now: Double, frame: CGRect, scale: CGFloat, pointer: CGPoint, cat: Motion?, companion: Motion? = nil,
        duck: CGPoint? = nil, friend: CGPoint? = nil, reduced: Bool, followPointer: Bool = false
    ) -> Encounter? {
        let dt = min(0.085, max(0, Float(now - (last ?? now))))
        last = now
        func local(_ p: CGPoint) -> XY { XY(Float((p.x - frame.minX) / scale), Float((p.y - frame.minY) / scale)) }
        let bounds = local(CGPoint(x: frame.maxX, y: frame.maxY))
        let low = simd_min(bounds * 0.5, XY(78, 59))
        let high = bounds - low
        func inside(_ q: XY) -> XY { simd_clamp(q, low, high) }
        let feet = cat.map { local($0.feet) } ?? bounds * 0.5
        let cursor = local(pointer)
        let nap = cat.map { $0.pose.lie > 0.7 || $0.state == .asleep || $0.state == .dreaming } ?? false
        let reset = frame != space || scale != size
        if reset {
            size = scale
            space = frame
            side = feet.x > bounds.x * 0.5 ? -1 : 1
            position = cat == nil ? inside(bounds * XY(0.68, 0.55)) : inside(feet + XY(222 * side, 161))
            velocity = .zero
            angular = 0
            tempo = 1
            pitchRate = 0
            gapeRate = 0
            heading = side > 0 ? 0 : -.pi
            pose = FinPose(yaw: heading)
            previousPointer = cursor
            if cat != nil { start(.visit, 6) }
        }
        if cat == nil {
            if command?.requiresCat == true { command = nil }
            if reset || activity.requiresCat {
                // Keep the current velocity and fin phase as the fish swims away.
                let across: Float = position.x > bounds.x * 0.5 ? 0.25 : 0.75
                destination = inside(bounds * XY(across, 0.48))
                start(.cruise, 5)
            }
            heardAntic = nil
            watchedToy = nil
        }
        defer {
            center = CGPoint(
                x: frame.minX + CGFloat(position.x) * scale, y: frame.minY + CGFloat(position.y) * scale)
            previousPointer = cursor
        }
        if reduced {
            if reset, cat != nil { position = inside(feet + XY(side * 155, 95)) }
            velocity = .zero
            command = nil
            return nil
        }
        age += dt
        airIn -= dt * (1 + pose.effort + pose.spread * 1.6)
        if cat != nil { nextVisit -= dt }
        refractory -= dt
        interest -= dt
        let delta = position - feet
        let near = cat != nil && length(delta) < 242
        let toy = cat.map { $0.pose.toy != nil && $0.pose.propSize > 0.2 } ?? false
        let pointerNearby = length(cursor - position) < 110 && length(cursor - previousPointer) > 0.8
        let nose = position + pose.snout
        var alarm = false
        if let cat, near, !nap, refractory <= 0 {
            let noisy = cat.antic == .sneeze || cat.antic == .scratch || cat.antic == .bunny
            alarm = noisy && cat.elapsed > 0.55 && cat.elapsed < 1.15
            alarm = alarm || cat.pose.airborne > 0.25 || cat.pose.jump > 0.25 || cat.pose.run > 0.61
            if max(cat.pose.left.y, cat.pose.rightPaw.y) > 0.15 {
                // Use the rig's actual paw transforms so a swat can miss.
                let bones = cat.pose.skeleton()
                for paw in [Part.pawL, .pawR] {
                    let tip = point(bones[paw.rawValue], .zero)
                    let q = feet + XY(tip.x, tip.y * cos(0.185) - tip.z * sin(0.185)) * 40
                    if tip.y > 0.66 && min(length(q - nose), length(q - position)) < 57 { alarm = true }
                }
            }
        }

        var threat = feet
        if let companion, !alarm, refractory <= 0 {
            let other = local(companion.feet)
            let p = companion.pose
            if length(position - other) < 156 && p.lie < 0.2 {
                if p.jump > 0.32 || p.run > 0.69 || p.airborne > 0.3 { alarm = true }
                if max(p.left.y, p.rightPaw.y) > 0.22 {
                    let bones = p.skeleton()
                    for paw in [Part.pawL, .pawR] {
                        let tip = point(bones[paw.rawValue], .zero)
                        let q = other + XY(tip.x, tip.y * cos(0.185) - tip.z * sin(0.185)) * 36.92
                        if min(length(q - nose), length(q - position)) < 54 { alarm = true }
                    }
                }
                if alarm { threat = other }
            }
        }

        let duckNearby = duck != nil && !alarm && refractory <= 0
        if let duck, duckNearby {
            threat = local(duck)
            alarm = true
        }
        if let choice = command {
            command = nil
            side = feet.x > bounds.x * 0.5 ? -1 : 1
            destination = position
            let crossing = length(bounds) / 148 + 2
            start(choice, choice == .visit || choice == .circle ? max(9, crossing) : 5)
            if choice == .surface || choice == .rest { duration = max(5, bounds.y / 88 + 2) }
            interest = 4
            refractory = 1.1
        } else if alarm && refractory <= 0 && (length(nose - threat) < 154 || length(position - threat) < (duckNearby ? 218 : 152)) {
            side = position.x > threat.x ? 1 : -1
            if abs(inside(position + XY(side * 144, 0)).x - position.x) < 70 { side = -side }
            destination = inside(position + XY(side * 209, 107))
            start(.flee, 1.32)
            refractory = duckNearby ? 1.68 : 3.5
        } else if let cat, toy && watchedToy != cat.playID && activity != .flee {
            watchedToy = cat.playID
            start(.toy, 4.6)
        } else if let cat, near, let trick = cat.antic, heardAntic != cat.playID, activity != .flee,
            cat.elapsed > 0.64
        {
            heardAntic = cat.playID
            switch trick {
            case .wet, .dig:
                let x: Float = trick == .wet ? 39 : -39
                attentionPoint = feet + XY(x, 0)
                destination = inside(feet + XY(x + side * 64, 50))
                start(.inspect, 3)
            case .wink, .chirp, .back:
                destination = position
                start(.display, 2.6)
            case .dream, .nod:
                start(.doze, 4.7)
            case .crab, .tail, .tumble: start(.circle, 4.1)
            case .peek, .tiptoe, .headbutt: start(.tease, 3.6)
            default: break
            }
        } else if nap && near && courting && !resting {
            start(.doze, 7)
        } else if pointerNearby && !courting && interest <= 0 && activity != .flee && !resting {
            interest = 15
            attentionPoint = cursor
            destination = inside(cursor + XY(cursor.x < position.x ? 76 : -76, 24))
            start(.inspect, 2.4)
        } else if age >= duration {
            if activity == .flee {
                destination = position
                start(.display, 1.8)
            } else if activity == .visit && near {
                start([Activity.circle, .tease, .shadow].randomElement()!, 4)
            } else if activity == .surface {
                destination = inside(position + XY(-cos(pose.yaw) * 87, -68))
                start(.drift, 2.8)
            } else if airIn <= 0 {
                destination = inside(position + XY(-cos(pose.yaw) * 147, high.y))
                start(.surface, bounds.y / 87 + 3)
            } else if activity == .inspect {
                destination = position
                start(.drift, 2.5)
            } else if cat != nil && nextVisit <= 0 {
                side = feet.x > bounds.x * 0.5 ? -1 : 1
                start(nap ? .doze : .visit, 8)
            } else {
                destination = XY(Float.random(in: low.x...high.x), Float.random(in: low.y...high.y))
                let next = [Activity.cruise, .forage, .rest, cat == nil ? .forage : .shadow, .cruise, .drift]
                    .randomElement()!
                if next == .drift { destination = position }
                if next == .forage { destination = inside(position + XY(-cos(pose.yaw) * 112, -83)) }
                start(next, Float.random(in: 4.1...7.5))
            }
        }

        var goal = destination
        var speed: Float = 112
        var face: Float?
        switch activity {
        case .surface:
            goal.y = high.y
            if high.y - position.y < 13 && surfaceAge == 0 {
                destination.x = position.x
                surfaceAge = 0.001
            }
            if surfaceAge > 0 {
                surfaceAge += dt
                if surfaceAge > 0.55 { airIn = 35 + 6 * sin(pose.time) }
                duration = age + 1.41 - surfaceAge
            }
            speed = 145
        case .forage:
            speed = 91
            if length(position - destination) < 14 || peckAge > 0 {
                peckAge += dt
                goal.y -= 13 * window(peckAge, 0.06, 0.65, 0.23) + 8 * window(peckAge, 1.0, 1.46, 0.21)
            }
        case .rest:
            goal.y = low.y + 5
            speed = 103
        case .drift: speed = 25
        case .visit, .tease, .shadow, .doze, .circle:
            if feet.x + side * 115 < low.x || feet.x + side * 115 > high.x {
                side = feet.x > bounds.x * 0.5 ? -1 : 1
            }
            speed = 158
            let wave = sin(age * 1.86)
            if activity == .doze {
                goal = feet + XY(side * 131, 61)
                speed = 87
            } else if activity == .tease {
                goal = feet + XY(side * (138 + 45 * wave), 91 + 32 * wave)
                speed = 212
            } else if activity == .circle {
                goal = feet + XY(side * 164 * cos(age * 1.57), 135 + 52 * abs(sin(age * 1.57)))
            } else if activity == .shadow {
                goal = feet + XY(side * 179, 122 + 21 * wave)
            } else {
                goal = feet + XY(side * (108 + 10 * wave), 92 + 15 * cos(age * 1.9))
            }
            if length(goal - position) < 77 && activity != .circle { face = feet.x }
        case .toy:
            if let cat, toy {
                let prop = feet + XY(cat.pose.prop.x, cat.pose.prop.y) * 40
                goal = prop + XY(side * 82, 57)
                face = prop.x
            } else {
                goal = feet + XY(side * 139, 135)
            }
        case .flee: speed = 326
        case .inspect: face = attentionPoint.x
        case .display: face = near ? feet.x : cursor.x
        case .cruise: break
        }
        let t = pose.time
        if let friend, activity != .flee {
            let d = local(friend)
            goal = inside(d + XY(118 * sin(t * 1.5), 164 + 15 * cos(t * 2)))
            face = d.x
            speed = 177
        }
        if followPointer && !reduced {
            goal = inside(cursor + XY(cursor.x < position.x ? 52 : -52, 14))
            face = cursor.x
            speed = 188
        }
        // Small buoyancy corrections and a shallow arc during long traversals.
        let bob = XY(3 * sin(t * 1.3) + 2 * cos(t * 0.7), 4 * cos(t * 1.8) + 1.8 * sin(t * 0.6))
        goal += bob * (resting ? 0.18 : (activity == .surface ? 0 : 1))
        if activity == .cruise {
            goal.y += min(63, length(goal - position) * 0.16) * sin(1.32 * age)
        }
        // When both kittens are watching, arc over their ears on the way
        // past. Steer early enough to keep the fins clear of their faces.
        if let companion, cat != nil {
            let nextX = position.x + velocity.x * 0.38
            for base in [feet, local(companion.feet)] {
                let across = min(abs(nextX - base.x), abs(goal.x - base.x))
                let close = ease((178 - across) / 84)
                if base.y < position.y && base.y + 154 <= high.y {
                    goal.y += max(0, base.y + 154 - goal.y) * close
                }
            }
        }
        let gap = inside(goal) - position
        let distance = length(gap)
        let dx = (face ?? (position.x + gap.x)) - position.x
        if abs(dx) > 22 { heading = dx > 0 ? -.pi : 0 }
        let dart = activity == .flee
        let still = resting && distance < 24
        let speedNow = length(velocity)
        let turn = heading - pose.yaw
        let maxTurn: Float = dart ? 5.56 : 4.65
        let steering = limit(turn * 6.4, -maxTurn, maxTurn)
        angular += (steering - angular) * (1 - exp(-dt * (dart ? 17 : 11)))
        pose.yaw = limit(pose.yaw + angular * dt, -.pi, 0)
        let alignment = max(0.075, cos(heading - pose.yaw))
        let facing: Float = face == nil || distance > 96 ? alignment : 1

        // The fish pushes for a few beats, then loses speed to drag.
        // Near the target the pectorals take over and the tail relaxes.
        let glide = 1 - exp(-dt * 6)
        coastClock = (coastClock + dt * (3.24 + 0.44 * sin(t * 1.3) + 0.52 * pose.effort)).truncatingRemainder(
            dividingBy: 2 * .pi)
        let burst = dart ? 1 : ease((cos(coastClock) + 0.65) * 0.85)
        let cruise = limit((distance - 20) / 77)
        let stroke = 1 - cruise * (1 - burst) * 0.37
        let desired = gap * (min(speed * stroke, distance * 2.5) / max(1, distance)) * facing
        let push = desired - velocity
        let braking = limit((speedNow - length(desired)) / 65)
        let thrust: Float = dart ? 1180 : 260 + burst * 174 + braking * 110
        velocity += push * min(1, thrust * dt / max(1, length(push)))
        velocity *= exp(-dt * (0.20 + 0.38 * braking))
        let next = position + velocity * dt
        position = inside(next)
        if next.x != position.x { velocity.x = 0 }
        if next.y != position.y { velocity.y = 0 }
        let drive = limit(length(velocity) / 190) * (0.37 + 0.63 * burst)
        let effort = limit(drive + abs(angular) * 0.07 + limit(length(push) / 300) * 0.17)
        let display = activity == .display ? window(age, 0, duration, 0.47) : 0
        let spread: Float = display * (0.92 + 0.08 * sin(t * 4)) + (activity == .tease ? 0.48 : 0)
        pose.bank += (angular * 0.166 - pose.bank) * (1 - exp(-dt * 10))
        pose.trail += (pose.bank - pose.trail) * (1 - exp(-dt * 4.7))
        pose.brake += (braking - pose.brake) * glide
        pose.effort += (effort - pose.effort) * glide
        let fan: Float = friend != nil && !dart ? 0.45 + 0.42 * sin(t * 4) : 0
        pose.spread += (max(spread, fan) - pose.spread) * glide
        let level = limit(length(velocity) / 72)
        var pitch = -0.09 - 0.27 * level - limit(velocity.y * 0.004, -0.42, 0.49)
        if activity == .surface { pitch = -0.74 - 0.07 * window(surfaceAge, 0.12, 1.12, 0.28) }
        if activity == .inspect { pitch = limit((position.y - attentionPoint.y) * 0.006 - 0.34, -0.55, 0.025) }
        let peck = window(peckAge, 0.08, 0.67, 0.17) + window(peckAge, 1.02, 1.48, 0.16)
        if activity == .forage { pitch = -0.17 + 0.23 * peck }
        if still { pitch = -0.34 }
        let aim = limit(pitch + 0.034 * sin(t * 1.8), -0.83, 0.065)
        pose.pitch = JointResponse(dt, 13).follow(pose.pitch, aim, &pitchRate, speed: 3.4)
        // Keep the fin beats and gill cycle moving as he drifts to rest.
        let rest = resting ? ease((32 - distance) / 19) * (1 - ease(speedNow / 54)) : 0
        tempo += (1 - 0.65 * rest - tempo) * (1 - exp(-dt * (resting ? 4 : 9)))
        let beat = 1.86 * tempo + 14.3 * pose.effort
        pose.phase = (pose.phase + dt * beat).truncatingRemainder(dividingBy: 2 * .pi)
        // Preserve independent cycles through a rest, a turn and a burst.
        let paddleRate = tempo * (17.8 + 2.6 * cos(1.3 * t) + 7 * pose.brake + abs(angular))
        pose.paddle = (pose.paddle + dt * paddleRate).truncatingRemainder(dividingBy: 2 * .pi)
        pose.time = (pose.time + dt * tempo).truncatingRemainder(dividingBy: 20 * .pi)
        breathing = (breathing + dt * (1.96 + 2.24 * tempo + pose.effort * 3.1)).truncatingRemainder(
            dividingBy: 2 * .pi)
        pose.breath = 0.50 + 0.48 * sin(breathing)
        let gape = window(surfaceAge, 0.29, 0.91, 0.22) + 0.51 * peck
        pose.gulp = limit(JointResponse(dt, 33).follow(pose.gulp, gape, &gapeRate, speed: 8))
        if !reduced && (length(velocity) > 75 || abs(angular) > 0.85 || pose.effort > 0.53) {
            briskUntil = now + 0.24
        }
        let relative = position - feet
        guard cat != nil, length(relative) < 270 && !nap else { return nil }
        let focus = position + pose.snout
        return Encounter(
            offset: focus - feet, rush: pose.effort, display: pose.spread, curious: courting || activity == .toy)
    }
}
