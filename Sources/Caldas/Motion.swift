#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
#if !WINDOWS_PORT
import simd
#endif

func limit(_ x: Float, _ lo: Float = 0, _ hi: Float = 1) -> Float { min(hi, max(lo, x)) }
func window(_ t: Float, _ start: Float, _ end: Float, _ ramp: Float) -> Float {
    ease((t - start) / ramp) * ease((end - t) / ramp)
}
func angleDifference(_ a: Float, _ b: Float) -> Float { atan2(sin(a - b), cos(a - b)) }

enum Behavior: String, CaseIterable {
    case curious, listening, sniffing, blinking, washing, kneading, yawning, loaf, dreaming, asleep
    case walk, trot, dash, stalking, pouncing, skid, shaking, spinning, looking, petting, startled
    case reaching, stretching, swatting, doubleTap, crouch, dragging, shakingOff, edge, catching, playing
}

struct Motion {
    private(set) var feet = CGPoint.zero
    private(set) var pose = Pose()
    private(set) var idle: Float = 0
    private(set) var state = Behavior.curious
    private(set) var action: Play?
    private(set) var clock: Float = 0
    private(set) var elapsed: Float = 0
    private(set) var playID: UInt = 0
    private var previousTime: Double?
    private var last = V.zero, velocity = V.zero, filtered = V.zero
    private var lastFrame = CGRect.zero
    private var lastSize: CGFloat = 0
    private var leftSide = false, below = false
    private var button = false, locked = false
    private var pressed: Float = 0, lastClick: Float = -10
    private var distanceHeld: Float = 0
    private var gait: Float = 0, wake: Float = 10
    private var event: Behavior = .curious
    private var eventTime: Float = 10, eventDuration: Float = 0
    private var rotationSum: Float = 0, reversals: Float = 0, horizontal: Float = 0
    private var turnTime: Float = 0, spinSign: Float = 1
    private var variant = 0
    private var frozen = V.zero
    private var wheel: Float = 0
    private var side: Float = 1
    private var attention: Float = 0
    private var touch: Float = 0
    private var steering = V.zero
    private var toyTarget = V.zero
    private var ball: Float = -0.97
    private var rollSpeed: Float = 2.84
    private var ballSpin: Float = 0
    private var bounce: Float = 0
    private var chaseVelocity = V.zero
    private var quiet: Float = 0
    private var groundSpeed: Float = 0
    private var braking = false
    private var anticSide: Float = 1
    private(set) var antic: Antic?
    private var automatic = false
    private let spontaneous: Bool
    private var deck = [Antic]()
    private var lastAntic: Antic?
    private var nextPause: Float = 2.6, cooldown: Float = 0, napLength: Float = 47
    private var wheelHint: Float = 0, dartHint: Float = 0, pottyCooldown: Float = 0
    private var dynamics = Dynamics()
    private var momentum = KittenMomentum()
    private var lastStep: Float?
    var brisk: Bool {
        groundSpeed > 0.35 || abs(headingRate) > 0.64 || pose.jump > 0.01
            || length_squared(momentum.foreLeft) + length_squared(momentum.foreRight) > 0.48
            || length_squared(momentum.neck) > 0.72 || length_squared(momentum.body) > 0.36
    }
    private var supports = [Float?](repeating: nil, count: 4)
    private var headingRate: Float = 0
    private var paired = false
    private var releaseAge: Float = 2
    private var releaseHeading: Float = 0

    mutating func placeHead(_ delta: V) { pose.contact = delta }

    // Retain a print through speed changes. Let go as soon as the paw lifts
    // or turns across the walking axis. Keep corrections within wrist reach.
    private mutating func plantFeet(_ displacement: V, dt: Float) {
        let forward = V(sin(pose.yaw), -cos(pose.yaw), 0)
        let travel = dot(displacement, forward)
        let straight =
            pose.moving > 0.98 && pose.sit < 0.015 && pose.lie < 0.015
            && pose.jump < 0.01 && pose.airborne == 0 && abs(pose.bend) < 0.15
            && travel > 0 && travel < 0.74 && action == nil && antic == nil
        for i in 0..<4 {
            let (position, down) = straight ? pose.sole(i) : (Float(0), false)
            if down {
                let anchor = supports[i].map { $0 - travel } ?? position
                let correction = limit(anchor - position, -0.155, 0.155)
                supports[i] = position + correction
                pose.toeCorrection[i] = correction
            } else {
                supports[i] = nil
                pose.toeCorrection[i] *= exp(-dt * 40)
            }
        }
    }
    private struct Print {
        var anchor: V?
        var lift: Float = 0
        var offset = V.zero
    }
    private var prints = [Print](repeating: Print(), count: 4)

    // A turn moves a planted paw in two dimensions. Keep its ground point
    // through the turn, then lift and replace it before the leg overextends.
    private mutating func plantTurningFeet(_ delta: V, dt: Float) {
        let enabled =
            (paired || releaseAge < 1.5) && pose.airborne == 0 && pose.jump < 0.02
            && abs(pose.roll) < 0.12 && pose.nest < 0.9
        guard enabled else {
            let fade = exp(-dt * 16)
            for i in 0..<4 {
                prints[i] = Print()
                pose.footholds[i] *= fade
            }
            return
        }
        let previous = pose.footholds
        for i in 0..<4 { pose.footholds[i] = .zero }
        let bones = pose.skeleton()
        let inverse = rotation(-pose.yaw, up)
        for (i, part) in [Part.pawL, .pawR, .footL, .footR].enumerated() {
            let foot = point(bones[part.rawValue], .zero)
            // Let a swinging paw carry the remaining correction off the floor.
            // Dropping it on the first frame of lift made the toes jump.
            guard foot.y < 0.154, i >= 2 || pose.nest < 0.04 else {
                prints[i] = Print()
                pose.footholds[i] = previous[i] * exp(-dt * 24)
                continue
            }
            let anchor = prints[i].anchor.map { $0 - delta }
                ?? foot + point(rotation(pose.yaw, up), previous[i])
            var error = anchor - foot
            error.y = 0
            let reach: Float = i == 0 || i == 3 ? 0.135 : 0.197
            let release = releaseAge > 0.76 + 0.12 * Float(i) && !paired
            if (length(error) > reach || (release && length(error) > 0.025)) && prints[i].lift == 0 {
                prints[i].lift = 1
                prints[i].offset = error * min(1, reach / length(error))
            }
            // Keep the takeoff offset fixed for the whole step. Reapplying
            // the easing to last frame's offset caused frame-rate dependent slip.
            let lift = prints[i].lift
            let offset = lift > 0 ? prints[i].offset * ease(lift) : error
            prints[i].anchor = foot + offset
            prints[i].lift = max(0, lift - dt * 6.5)
            pose.footholds[i] = point(inverse, offset) + up * (0.113 * sin(.pi * lift))
        }
    }

    private(set) var previousDepth: Float = 0
    private(set) var depthDecay: Float = 0

    mutating func setClearance(_ depth: Float) {
        pose.clearance = depth
    }

    private var biteOffset = V.zero
    var allowsMoreMesses = true
    var encounter: Encounter?
    private var watching: Float = 0
    private var swipeTime: Float = 4
    private var pawSide: Float = 1
    private var thanks: Float = 0
    mutating func cleanedUp() { thanks = 0.86 }

    private let amelia: Bool
    init(spontaneous: Bool = true, amelia: Bool = false) {
        self.spontaneous = spontaneous
        self.amelia = amelia
        if amelia { clock = 1.89 }
    }

    mutating func performAntic(_ item: Antic) {
        play(nil)
        antic = item
        anticSide = side
        lastAntic = item
        if item == .poop { pottyCooldown = 240 }
    }

    private mutating func schedule(_ dt: Float, interrupted: Bool, reduced: Bool, canBite: Bool, allowNew: Bool) {
        cooldown = max(0, cooldown - dt)
        pottyCooldown = max(0, pottyCooldown - dt)
        wheelHint = max(0, wheelHint - dt)
        dartHint = max(0, dartHint - dt)
        if let current = antic {
            if elapsed >= current.duration || (automatic && interrupted) || reduced {
                antic = nil
                if automatic && !interrupted { idle = 6.44 } else { idle = 0 }
                cooldown = Float.random(in: 5...11)
                nextPause = Float.random(in: 1.8...3.29)
                automatic = false
            }
            return
        }
        guard allowNew, spontaneous, !reduced, action == nil, !interrupted else { return }
        if idle > napLength {
            napLength = Float.random(in: 39...77)
            wake = 0
            idle = 0
        }
        guard idle >= nextPause, idle < 3.4, cooldown == 0 else { return }
        // Draw without replacement. A quick dart or scroll can move a matching
        // reaction to the front, but each still runs only once per deck.
        let previous = lastAntic
        let canPoop = pottyCooldown == 0
        func available(_ item: Antic) -> Bool {
            if !allowsMoreMesses {
                switch item {
                case .scratch, .poop, .wet, .dig: return false
                default: break
                }
            }
            return item != previous && (item != .nibble || canBite) && (item != .poop || canPoop)
        }
        // A remaining trick may be out of reach at a screen edge.
        if !deck.contains(where: available) { deck = Antic.allCases.shuffled() }
        let eligible = deck.filter(available)
        guard var chosen = eligible.first else { return }
        if dartHint > 0 && eligible.contains(.nibble) { chosen = .nibble }
        if wheelHint > 0 && eligible.contains(.scratch) { chosen = .scratch }
        deck.removeAll { $0 == chosen }
        performAntic(chosen)
        automatic = true
    }

    mutating func play(_ choice: Play?) {
        playID &+= 1
        antic = nil
        automatic = false
        cooldown = 6
        action = choice
        ball = -0.97
        rollSpeed = 2.84
        ballSpin = 0
        bounce = 0
        elapsed = 0
        eventTime = 10
        idle = 0
    }

    mutating func scroll(_ distance: Float) {
        wheelHint = 5
        wheel = limit(wheel + distance * 0.012, -1, 1)
        idle = 0
    }

    private mutating func trigger(_ kind: Behavior, _ time: Float) {
        event = kind
        eventDuration = time
        eventTime = 0
    }

    mutating func update(
        pointer: CGPoint, frame: CGRect, scale s: CGFloat, time: Double, reduced: Bool,
        down: Bool = false, hold: Bool = false, inspect: Bool = false, route: WanderStep? = nil,
        pairedFollow: Bool = false,
        pointerGame: Bool = false, gesture: ((inout Pose) -> Void)? = nil
    ) {
        let reset = previousTime == nil || lastFrame != frame || s != lastSize
        let dt = limit(Float(time - (previousTime ?? time - 1.0 / 60)), 0.001, 0.085)
        clock += dt
        if clock > 9000 { clock -= 2 * Float.pi * 1000 }
        eventTime += dt
        elapsed += dt
        wake += dt
        previousTime = time
        lastFrame = frame
        lastSize = s
        let pos = V(Float(pointer.x), Float(pointer.y), 0)
        // In free roam only a direct interaction should interrupt a nap or
        // affect his gait. Ordinary typing, scrolling and distant clicks can continue.
        let roaming = route != nil
        let focus = !roaming || hold || down || action != nil && action != .nap
        let delta = reset || !focus ? V.zero : pos - last
        let v = delta / dt
        let speed = length(v)
        let units = Float(s)
        let move = length(delta) > 0.34
        if move || reset || roaming { last = pos }
        quiet = speed > 19 || reset ? 0 : quiet + dt
        let previous = length(filtered)
        let old = velocity
        velocity = v
        filtered = blend(filtered, v, 1 - exp(-dt * 27))
        let pace = length(filtered)
        let oldIdle = idle
        idle = move || down || hold || reset || abs(wheel) > 0.1 ? 0 : idle + dt
        let together = route?.social == true
        if paired && !together && route?.active == false && !focus {
            releaseAge = 0
            releaseHeading = pose.yaw
            quiet = 0.65
        }
        paired = together
        releaseAge = reset || together || focus || route?.active == true ? 2 : releaseAge + dt
        if route?.awake == true {
            idle = 0
            quiet = 0
        }
        if let act = action, elapsed > act.duration || (act == .nap && speed > 44 && elapsed > 0.54) {
            if act == .nap { wake = 0 }
            action = nil
            idle = 0
        }
        if oldIdle > 2.2 && idle == 0 {
            variant = (variant + 1) % 3
            if oldIdle > 11 && !roaming { wake = 0 }
        }
        if reset || move || down || hold { braking = false }
        if reset {
            leftSide = false
            below = false
            filtered = .zero
            frozen = pos
            locked = false
        }
        if pointer.x > frame.maxX - 146 * s { leftSide = true }
        if pointer.x < frame.maxX - 179 * s { leftSide = false }
        if pointer.y > frame.maxY - 151 * s { below = true }
        if pointer.y < frame.maxY - 180 * s { below = false }
        if roaming {
            leftSide = false
            below = false
        }
        if down && !button {
            trigger(clock - lastClick < 0.32 ? .doubleTap : .swatting, 0.52)
            lastClick = clock
            pressed = 0
            distanceHeld = 0
        }
        if down {
            pressed += dt
            distanceHeld += length(delta)
        }
        if !down && button && pressed > 0.31 { trigger(distanceHeld > 32 ? .pouncing : .reaching, 0.71) }
        button = down
        turnTime += dt
        if speed > 85 && length(old) > 85 {
            let angle = atan2(old.x * v.y - old.y * v.x, dot(old, v))
            if abs(angle) < 1.45 { rotationSum += angle }
            if abs(v.x) > 108 && v.x * horizontal < 0 { reversals += 1 }
            if abs(v.x) > 108 { horizontal = v.x }
        }
        rotationSum *= exp(-dt * 0.94)
        reversals *= exp(-dt * 1.8)
        if turnTime > 1.1 && !down {
            if abs(rotationSum) > 3.8 {
                spinSign = rotationSum > 0 ? -1 : 1
                trigger(.spinning, 0.92)
                rotationSum = 0
                turnTime = 0
            } else if reversals > 2.1 {
                trigger(.shaking, 0.84)
                reversals = 0
                turnTime = 0
            } else if previous > 500 && speed < 48 {
                braking = true
                turnTime = 0
            } else if speed > 2350 && previous < 285 && !reset {
                trigger(.startled, 0.49)
                turnTime = 0
            }
        }

        let current = V(Float(feet.x), Float(feet.y), 0) - biteOffset
        let fromCat = (pos - current) / units
        let onCat = abs(fromCat.x) < 40 && fromCat.y > 9 && fromCat.y < 102
        if !pairedFollow && !reset && antic == nil && onCat && speed < 315 && move && !down {
            touch = 0.38
        } else {
            touch = max(0, touch - dt)
        }
        let anchor = (hold || touch > 0) && !reset
        if anchor && !locked { frozen = current }
        locked = anchor
        // The eyes can follow a tiny movement without moving the whole kitten.
        // When it does give chase, preserve velocity through direction changes.
        let trailing = ease((pace - 132) / 613)
        let offset: Float = (leftSide ? -1 : 1) * 58
        var goal = pos + V(offset * (1 - trailing), below ? -136 : 13, 0) * units
        let xPad = min(Float(frame.width) / 2, (roaming ? 132 : 140) * units)
        let yPad = min(Float(frame.height) - 20, 138 * units)
        let minX = Float(frame.minX) + xPad
        let maxX = Float(frame.maxX) - xPad
        let minY = Float(frame.minY) + (roaming ? 0 : 17) * units
        let maxY = Float(frame.maxY) - (roaming ? min(yPad, 131 * units) : yPad)
        if pairedFollow && !roaming {
            // Move the pair as a unit at screen edges. Both still look at
            // the real pointer, even when the midpoint has to move inward.
            let halfGap = min(76 * units, (maxX - minX) * 0.5)
            let midpoint = limit(pos.x, minX + halfGap, maxX - halfGap)
            goal.x = midpoint + (amelia ? halfGap : -halfGap)
        }
        if anchor { goal = frozen }
        if let antic, !automatic && antic != .nibble && !reset { goal = current }
        var location: V
        if let route {
            location = V(Float(route.feet.x), Float(route.feet.y), 0)
            chaseVelocity = .zero
            braking = false
        } else {
            goal.x = limit(goal.x, minX, maxX)
            goal.y = limit(goal.y, minY, maxY)
            if length(goal - current) < 4 * units && length(chaseVelocity) < 13 && !reset && !anchor {
                goal = current
            }
            let previousVelocity = chaseVelocity
            let frequency: Float = 36 - 8 * trailing
            let decay = exp(-dt * frequency)
            let error = current - goal
            let tangent = chaseVelocity + frequency * error
            location = goal + (error + dt * tangent) * decay
            chaseVelocity = (chaseVelocity - frequency * dt * tangent) * decay
            // Limit pursuit speed so each paw can finish its push against the floor.
            let speedLimit: Float = 40 * units * 13.6
            if length(location - current) > speedLimit * dt {
                location = current + norm(location - current) * speedLimit * dt
                chaseVelocity = norm(location - current) * speedLimit
            }
            // Keep the weight of the previous stride when the pointer reverses.
            // Close to the target the positioning spring handles the final stop.
            let deltaVelocity = chaseVelocity - previousVelocity
            let drive = 3950 * units * dt
            if length(deltaVelocity) > drive && length(error) > 22 * units && antic == nil {
                chaseVelocity = previousVelocity + norm(deltaVelocity) * drive
                location = current + (previousVelocity + chaseVelocity) * (0.5 * dt)
            }
            if reset || reduced || anchor || length(current - goal) < 0.12 {
                location = goal
                chaseVelocity = .zero
            }
            location.x = limit(location.x, minX, maxX)
            location.y = limit(location.y, minY, maxY)
        }
        feet = CGPoint(x: Double(location.x), y: Double(location.y))
        var relative = (pos - location) / units
        if let route, !focus {
            side = route.direction
            let interest = 1 - ease((length(relative - V(0, 53, 0)) - 76) / 92)
            relative = blend(V(side * 33, 53, 0), relative, interest)
        } else if abs(relative.x) > 7 {
            side = relative.x > 0 ? 1 : -1
        }
        let bodyUnit = 40 * units * (amelia ? 0.923 : 1)
        let displacement = (location - current) / bodyUnit
        let speedOnGround: Float =
            route.map { $0.speed / bodyUnit } ?? (anchor || reset ? 0 : length(displacement) / dt)
        if reset || anchor { groundSpeed = 0 }
        groundSpeed += (speedOnGround - groundSpeed) * (1 - exp(-dt * 19))
        // A flick can end long before the kitten arrives. Brake at his
        // destination, while he still has momentum to carry into the slide.
        if braking && length(goal - location) < 12 * units {
            if groundSpeed > 2 { trigger(.skid, 0.47) }
            braking = false
        }
        let travel = ease((groundSpeed - 0.034) / 0.393)
        let trot = ease((groundSpeed - 2.24) / 2.64)
        let bound = ease((groundSpeed - 5.6) / 4.6)
        let run = 0.295 + 0.347 * trot + 0.358 * bound
        let stride: Float = 1.03 + 0.86 * ease(groundSpeed / 1.83) + 0.54 * trot + 1.51 * bound
        let advance = 2 * Float.pi * dt * min(4.17, speedOnGround / stride)
        gait += advance
        gait.formTruncatingRemainder(dividingBy: 2 * Float.pi)
        let t = reduced ? 0 : clock
        var p = Pose(t: t)
        p.breath = 0.75 * sin(t * 3.27 + 0.31 * sin(0.77 * t)) + 0.19 * sin(t * 6.54 - 0.45)
        p.phase = gait
        p.strideLength = stride
        p.sit = (1 - travel) * ease((quiet - 0.12) / 0.37)
        p.run = run * travel
        p.pitch = below ? -0.295 : -0.193
        p.yaw = side * 0.44
        if travel > 0.01 && speedOnGround > 0.02 {
            let heading = route.map { $0.direction * 1.49 } ?? atan2(displacement.x, -displacement.y)
            p.yaw += angleDifference(heading, p.yaw) * travel
            p.pitch = -0.048 + 0.096 * bound
        }
        let headingError = angleDifference(p.yaw, pose.yaw)
        let bank = limit(headingError * 0.93, -1, 1) * travel
        p.turn = side * 0.139 * (1 - travel) + bank * 0.47
        p.bend = bank
        p.balance = 0.51 * bank + 0.29 * sin(gait) * travel * (1 - bound)
        p.tilt = -0.094 * bank
        p.wind = -limit(filtered.x / 1080, -1, 1)
        p.tailDrag = 0.084 * p.wind - 0.49 * bank
        p.ear = p.run * 0.243
        p.pupil = 0.325 + 0.112 * p.run
        let targetX = limit(relative.x * 0.0021, -0.157, 0.157)
        let targetY = limit((relative.y - 46) * 0.0018, -0.138, 0.161)
        p.gaze = V(limit((1 - travel) * targetX + bank * 0.153, -0.183, 0.183), targetY * (1 - travel), 0)
        // Short orienting saccades arrive before the head and shoulders turn.
        let glance = t.truncatingRemainder(dividingBy: 6.91)
        let glanceWeight = window(glance, 1.54, 1.96, 0.071) - window(glance, 4.24, 4.91, 0.095)
        p.gaze.x += 0.042 * glanceWeight * (1 - travel)
        p.gaze.y += 0.034 * glanceWeight * (1 - travel)
        let blinkClock = t + 0.43 * sin(t * 0.871) + 0.32 * sin(0.623 * t)
        let blink = blinkClock.truncatingRemainder(dividingBy: 4.08)
        p.lid = window(blink, 1.15, 1.36, 0.089) * (1 - 0.74 * p.run)
        let earTime = t.truncatingRemainder(dividingBy: 5.73)
        p.flick = 0.219 * sin(26 * t) * window(earTime, 0.19, 0.52, 0.108)
        p.flick -= 0.127 * glanceWeight
        // Lead a glance with the eyes. The head follows more slowly while
        // walking and settles on the target as the kitten accelerates.
        let walk = travel * (1 - trot)
        let orient = walk * glanceWeight
        p.turn += walk * 0.042 * sin(gait - 0.75)
        p.tilt += walk * 0.033 * sin(gait + 0.6)
        p.gaze.y += walk * (0.019 * sin(2 * gait - 1.44) - 0.038 * window(gait, 3.1, 4.38, 0.35))
        p.gaze.x -= side * 0.082 * orient
        p.turn -= side * 0.162 * orient
        p.pitch += travel * (0.021 * sin(2 * gait - 1.29) + bound * 0.044 * sin(gait - 0.73))
        p.ear += 0.057 * bound * sin(gait - 1.31)
        attention = max(0, attention - dt)
        if pace > 470 {
            attention = 1.85
            dartHint = 5
        }
        p.wag = attention * 0.271
        p.tip = sin(14 * t) * window(earTime, 3.91, 4.65, 0.28)
        p.weight = 0.24 * sin(t * 1.39) * (1 - travel)
        state = bound > 0.5 ? .dash : trot > 0.5 ? .trot : groundSpeed > 0.35 ? .walk : .stalking
        if pace < 80 && idle < 0.25 { p.tilt = -side * 0.052 }
        let canBite = pos.y > minY + 55 * units && pos.y < maxY + 27 * units && pos.x > minX && pos.x < maxX
        schedule(
            dt, interrupted: move || down || hold || reset || anchor || abs(wheel) > 0.1 || travel > 0.16,
            reduced: reduced, canBite: canBite && !roaming && !pairedFollow,
            allowNew: route?.napAge == nil && route?.awake != true && encounter?.curious != true)

        if let napAge = route?.napAge {
            rest(&p, at: 6.5 + napAge)
        } else if idle > 0.18 && travel < 0.15 && antic == nil {
            rest(&p, at: idle)
        }
        if !roaming && (leftSide || below || pointer.x < frame.minX + 35 || pointer.y < frame.minY + 25) {
            if idle < 1.22 && travel < 0.4 {
                state = .edge
                p.tilt = side * 0.27
                p.pitch = below ? -0.32 : 0.18
            }
        }
        if wake < 1.4 {
            state = .stretching
            let w = window(wake, 0, 1.4, 0.32) * (1 - travel)
            p.stretch = w
            p.lid = max(p.lid, w * 0.71)
            p.sit *= 1 - w
            p.wag = 1
        }
        if abs(wheel) > 0.08 {
            state = .looking
            p.pitch = -wheel * 0.35
            p.gaze.y = wheel * 0.23
            p.flick += sin(t * 34) * wheel * 0.36
            p.wag = 1.35
            wheel *= exp(-dt * 4.2)
        }
        if eventTime < eventDuration { react(&p) }
        if down && pressed > 0.22 {
            if distanceHeld > 25 {
                state = .dragging
                p.duck = 0.56 * (1 - travel)
                p.ear = 0.41
                p.wag = 0.92
                p.left = V(0, 0.165, 0.39) * (1 - travel)
            } else {
                state = .crouch
                p.sit = 0
                p.duck = 0.89
                p.tilt = 0.037 * sin(t * 22)
                p.yaw += sin(t * 20) * 0.094
                p.wag = 1.95
                p.pupil = 0.53
            }
        }
        if anchor {
            p.sit = 1
            p.yaw = limit(relative.x * 0.0037, -1.18, 1.18)
            p.turn = limit(relative.x * 0.004, -0.57, 0.57)
            p.pitch = limit((46 - relative.y) * 0.005, -0.48, 0.31)
            state = .looking
            p.gaze = V(limit(relative.x * 0.002, -0.159, 0.159), limit((relative.y - 62) * 0.002, -0.151, 0.151), 0)
            if onCat || touch > 0 {
                state = .petting
                snuggle(&p)
                p.tilt += limit(relative.x * 0.011, -0.36, 0.36)
                p.flick = sin(t * 12) * 0.118
            } else if abs(relative.x) < 89 && relative.y > 50 && relative.y < 155 {
                p.boxing = 0.76
                p.rightPaw = V(0.08, 0.19, 0.11)
                state = .reaching
            }
        }
        if let action {
            let input = anchor ? V(relative.x / 65, (relative.y - 65) / 62, 1) : filtered / 660
            steering = blend(steering, V(limit(input.x, -1, 1), limit(input.y, -1, 1), 0), 1 - exp(-dt * 12))
            toyTarget = V(limit(relative.x / 45, -1.65, 1.65), limit(relative.y / 40, 0.36, 3.28), 1.33)
            if action == .yarn {
                if down && pressed <= dt {
                    rollSpeed = ball < 0 ? 4.6 : -4.6
                    bounce = 0.29
                }
                rollSpeed = limit(rollSpeed + dt * steering.x * 10, -5, 5)
                ball += rollSpeed * dt
                if abs(ball) > 1.2 {
                    rollSpeed = ball > 0 ? -2.67 : 2.67
                    ball = limit(ball, -1.2, 1.2)
                    bounce = 0.14
                }
                if abs(rollSpeed) < 0.6 { rollSpeed = ball > 0 ? -1.74 : 1.74 }
                ballSpin -= rollSpeed * dt * 4.24
                bounce = max(0, bounce - dt * 0.67)
            }
            perform(action, &p, at: elapsed)
        }
        if let antic {
            state = .playing
            antic.animate(&p, time: elapsed, side: anticSide)
        }
        if anchor && inspect {
            p.yaw = limit(relative.x / 96, -3.14, 3.14)
            p.turn = 0
            p.tilt = 0
            p.lid = 0
            p.gaze = .zero
            p.pitch = limit((36 - relative.y) / 264, -0.57, 0.31)
        }
        if antic != nil || action != nil || (anchor && !inspect) || eventTime < eventDuration || down || wake < 1.4
        {
            p.poise = 0
        } else if state == .washing || state == .kneading || state == .shakingOff
            || state == .loaf || state == .asleep || state == .dreaming
        {
            p.poise = 0
        }
        if state == .yawning { p.poise = 0.19 * p.yawn }
        if let route, action == nil && antic == nil && !anchor && !down {
            route.pose(&p)
            if route.airborne {
                state = .pouncing
            } else if route.stretch > 0 {
                state = .stretching
            } else if route.lookDown > 0 {
                state = .looking
            }
        }
        swipeTime += dt
        if let fish = encounter, gesture == nil, !reduced, !down, !hold, !anchor, action == nil, antic == nil,
            route?.napAge == nil, route?.airborne != true, route?.active != true || travel > 0.2,
            eventTime >= eventDuration, p.lie < 0.15, p.wash < 0.1, p.yawn < 0.12, wake > 1.4
        {
            watching += dt
            let x = fish.offset.x
            let y = fish.offset.y - 67
            let dir: Float = x < 0 ? -1 : 1
            let focus = ease(watching * 4) * (1 - ease((length(fish.offset) - 175) / 100))
            let still = focus * (1 - travel)
            p.gaze = blend(p.gaze, V(limit(x * 0.002, -0.16, 0.16), limit(y * 0.003, -0.14, 0.15), 0), focus)
            p.pitch += (limit(-y * 0.005, -0.43, 0.26) - p.pitch) * focus
            p.yaw += (limit(x * 0.009, -0.88, 0.88) - p.yaw) * still
            p.turn += limit(x * 0.005, -0.36, 0.36) * still
            p.tilt += dir * (0.14 * sin(watching * 2.1) + 0.18 * fish.display) * still
            p.pupil += focus * (0.11 + 0.21 * fish.rush)
            p.tip += focus * 0.49 * sin(t * 8)
            p.neckReach += 0.10 * still
            if travel < 0.13 {
                state = .looking
                if fish.display > 0.44 {
                    p.lid = max(p.lid, window(watching.truncatingRemainder(dividingBy: 2.4), 0.6, 1.35, 0.29))
                    p.flick += 0.17 * sin(watching * 16)
                } else if fish.rush > 0.63 {
                    p.duck += 0.26 * still
                    p.mouth = max(p.mouth, 0.21 * max(0, sin(26 * t)))
                }
                if watching > 0.48 && swipeTime > 2.7 && abs(x) < 86 && abs(y) < 32 && fish.curious {
                    swipeTime = 0
                    pawSide = dir
                }
                let reach = window(swipeTime, 0.04, 0.84, 0.27)
                if reach > 0 {
                    state = .reaching
                    p.weight = -pawSide * reach * 0.52
                    let paw = V(pawSide * 0.41, limit(1.25 + y / 65, 0.82, 1.44), 0.52) * reach
                    if pawSide > 0 { p.rightPaw = paw } else { p.left = paw }
                    p.mouth = max(p.mouth, reach * 0.23)
                }
            }
        } else {
            watching = 0
        }
        if thanks > 0 {
            thanks = max(0, thanks - dt)
            if antic == nil && action == nil {
                let slowBlink = window(thanks, 0.17, 0.81, 0.23)
                p.lid = max(p.lid, 0.94 * slowBlink)
                p.tilt += 0.145 * slowBlink
                p.tip += 0.61 * sin(9 * thanks)
            }
        }
        if releaseAge < 1.45 {
            let follow = ease((releaseAge - (amelia ? 0.29 : 0.11)) / 1.07)
            p.sit = 1
            p.yaw = releaseHeading + angleDifference(p.yaw, releaseHeading) * follow
            p.turn *= follow
        }
        if !reduced && (pointerGame || route?.airborne != true) { gesture?(&p) }
        if together && route?.pivot == nil && p.lie < 0.02 && pose.lie < 0.02 && p.jump < 0.01 {
            // Take the weight off the hips before turning, and stay up
            // through the last walking step even if the partner has sat down.
            let angle = abs(angleDifference(p.yaw, pose.yaw))
            p.sit *= 1 - ease((angle - 0.24) / 0.55)
            if speedOnGround > 0.09 { p.sit = 0 }
        }
        if together && !reset && p.lie < 0.02 && pose.lie < 0.02 && p.nest == 0 && p.jump < 0.01 {
            // Transfer weight onto the forepaws before lifting the haunches.
            // Ease down more slowly than the push into a run.
            let rate: Float = p.sit > pose.sit ? 3.8 : (p.run > 0.4 ? 10 : 6.3)
            let weight = 1 - exp(-dt * (p.sit > pose.sit ? 10.7 : 16))
            let cap = rate * dt / weight
            p.sit = limit(p.sit, pose.sit - cap, pose.sit + cap)
        }
        if let route, let u = route.pivot, !reduced {
            let first = window(u, 0, 0.57, 0.24)
            let second = window(u, 0.41, 1.0, 0.25)
            let arc = window(u, 0, 1, 0.33)
            p.sit = 0
            p.yaw = route.direction * 1.43
            p.turn = route.direction * 0.31 * arc
            p.duck = 0.28 * arc
            p.crouchRear = 0.15 * arc
            p.left = V(-0.055, 0.158, 0.104) * (route.direction < 0 ? first : second)
            p.rightPaw = V(0.055, 0.158, 0.104) * (route.direction > 0 ? first : second)
            p.weight = route.direction * (second - first) * 0.71
            p.tailDrag = -route.direction * 0.41 * arc
        }
        // An in-place chase or a lap has its own clock. Transfer its step
        // distance instead of restarting the feet at the new clock's phase.
        if p.phase != gait && p.run > 0 {
            let step = lastStep.map { angleDifference(p.phase, $0) } ?? advance
            lastStep = p.phase
            gait = (pose.phase + limit(step, 0, 27 * dt)).truncatingRemainder(dividingBy: 2 * .pi)
        } else {
            lastStep = nil
        }
        p.phase = gait

        // Turn the eyes and neck before the body. Limit angular acceleration
        // during a reversal so the hindquarters can follow the shoulders.
        if roaming && !reset && !reduced && action == nil && antic == nil && route?.airborne != true && !anchor {
            let error = angleDifference(p.yaw, pose.yaw)
            let walking = route?.pivot == nil ? 5.3 + 2.1 * p.run : 7.6
            let speed = together ? walking - (walking - 1.36) * pose.sit : walking
            let goal = limit((together ? 9 - 3 * pose.sit : 9) * error, -speed, speed)
            let acceleration: Float = 33 + 12 * p.run
            headingRate += limit(goal - headingRate, -acceleration * dt, acceleration * dt)
            if together { headingRate = limit(headingRate, -speed, speed) }
            let step = limit(headingRate * dt, min(0, error), max(0, error))
            let lead = limit((error - step) * 0.48, -0.39, 0.39) * (1 - p.lie)
            p.turn += lead
            p.gaze.x += 0.17 * lead
            p.bend += 0.36 * lead
            p.yaw = pose.yaw + step
        } else if !reset && !reduced {
            let error = angleDifference(p.yaw, pose.yaw)
            let turning = state == .spinning || antic == .tail
            let speed: Float = turning ? 13.7 : (p.run > 0.6 ? 10.2 : 7.6)
            let acceleration: Float = turning ? 87 : 48
            let desired = limit(error * 12, -speed, speed)
            headingRate += limit(desired - headingRate, -acceleration * dt, acceleration * dt)
            p.yaw = pose.yaw + headingRate * dt
        } else {
            headingRate = 0
        }
        pose.contact *= together ? 0 : exp(-dt * 6)
        if reduced {
            pose = Pose(yaw: side * 0.34, lid: p.lie > 0.91 ? 1 : 0, sit: 1 - p.lie, lie: p.lie)
            pose.toy = p.toy
            pose.prop = p.prop
        } else if reset {
            pose = p
        } else {
            let blend = 0.29 + 0.71 * ease(releaseAge / 0.81)
            let yaw = pose.yaw + angleDifference(p.yaw, pose.yaw) * blend
            pose.yaw = atan2(sin(yaw), cos(yaw))
            pose.approach(p, dt: dt * blend, momentum: &momentum)
        }
        pose.amelia = amelia
        plantFeet(displacement, dt: dt)
        previousDepth = reset || reduced ? 0 : pose.clearance
        depthDecay = previousDepth == 0 ? 0 : exp(-dt * 12)
        pose.clearance = 0
        plantTurningFeet(V(displacement.x, 0, 0), dt: dt)
        pose.bowInMouth = !reduced && p.bowInMouth
        if reset || reduced {
            dynamics = Dynamics()
            momentum = KittenMomentum()
            lastStep = nil
        }
        if !reduced { dynamics.update(&pose, speed: groundSpeed, dt: dt) }
        let bite = antic?.biteWeight(elapsed) ?? 0
        if reset || reduced {
            biteOffset = .zero
        } else if bite > 0 {
            // Align the open jaw to the pointer using the actual head transform.
            let head = pose.skeleton()[Part.head.rawValue]
            let jaw = point(head, pose.bitePoint)
            let projected = V(jaw.x, jaw.y * cos(0.185) - jaw.z * sin(0.185) + 0.01, 0)
            let reach = pos - location - projected * (40 * units)
            let target = norm(reach) * min(length(reach), 118 * units) * bite
            let change = target - biteOffset
            biteOffset += norm(change) * min(length(change), dt * 460 * units)
        } else {
            biteOffset *= exp(-dt * 14)
            if length(biteOffset) < 0.01 { biteOffset = .zero }
        }
        var shown = location + biteOffset
        shown.x = limit(shown.x, minX, maxX)
        shown.y = limit(shown.y, minY, maxY)
        biteOffset = shown - location
        feet = CGPoint(x: Double(shown.x), y: Double(shown.y))
    }

    private func snuggle(_ p: inout Pose) {
        p.lid = 0.96
        p.pitch = -0.248 + 0.048 * sin(p.t * 5.1)
        p.tilt = 0.16 * sin(p.t * 3.39)
        p.turn = 0.184 * sin(p.t * 3.02)
        p.breath = sin(p.t * 3.54) * 0.79 + 0.095 * sin(p.t * 26)
        p.ear = 0.31
        p.wag = 0.21
        p.neckReach = 0.35
        p.weight = 0.67 * sin(p.t * 3.15 - 0.25)
    }

    private mutating func rest(_ p: inout Pose, at i: Float) {
        state = .curious
        let dir: Float = variant == 1 ? -1 : 1
        let a = i + 0.094 * Float(variant)
        let inquisitive = window(a, 0.27, 1.5, 0.35)
        p.tilt = 0.145 * side * inquisitive
        p.neckReach = 0.41 * inquisitive
        let lookUp = window(a, 1.06, 3.61, 0.41)
        p.turn -= side * 0.442 * lookUp
        p.weight += side * inquisitive * 0.41
        if a < 0.53 {
            p.turn += side * 0.119 * inquisitive
            p.pupil += 0.079 * inquisitive
            p.flick = 0.19 * sin((i - 0.18) * 9)
        } else if a < 1.01 {
            state = .sniffing
            let lean = window(a, 0.53, 1.01, 0.17)
            p.neckReach += 0.49 * lean
            p.pitch += (0.149 + 0.029 * sin(a * 32)) * lean
            p.duck = 0.34 * lean
        } else if a < 2.19 {
            // A brief head cant and upward glance, followed by stillness.
            state = .listening
            p.flick += 0.173 * sin(a * 19) * window(a, 1.13, 1.49, 0.102)
            p.tilt = 0.394 * dir * window(a, 1.07, 2.19, 0.32)
            p.pitch = -0.144 * lookUp
            p.gaze = V(-dir * 0.082, 0.133, 0)
            p.weight = 0.57 * dir * lookUp
            p.ear = 0.044
            if variant == 2 {
                let listen = window(a, 1.01, 2.19, 0.433)
                p.yaw += side * 1.129 * listen
                p.turn *= 1 - listen
                p.pitch -= 0.382 * listen
                p.tilt *= 1 - listen
            }
        } else if a < 3.42 {
            state = .blinking
            p.lid = max(p.lid, window(a, 2.25, 3.12, 0.379))
            p.pitch = -0.191 * lookUp + 0.126 * p.lid
            p.gaze *= (1 - lookUp)
        } else if a < 6.46 {
            let w = window(a, 3.42, 6.46, 0.41)
            if variant == 0 {
                state = .washing
                p.wash = w
                p.weight = 0.83 * w
                p.tilt = 0.147 * w
                p.turn = -0.283 * w
                p.pitch = 0.245 * w
                p.lid = 0.64 * w
                p.ear = 0.104 * w
                p.groomStroke(at: a - 3.66, rate: 1.86, strength: w)
            } else if variant == 1 {
                state = .kneading
                let alternating = sin(a * 8.16 + 0.33 * sin(a * 2.41))
                p.sit = 1 - 0.37 * w
                p.duck = 0.49 * w
                p.left = V(0, max(0, 0.146 * alternating), 0.183 + 0.064 * alternating) * w
                p.rightPaw = V(0, max(0, -0.146 * alternating), 0.183 - 0.064 * alternating) * w
                p.weight = alternating * w
                p.tilt = 0.068 * alternating * w
                p.lid = 0.412 * w
            } else {
                state = .shakingOff
                let shake = window(a, 3.61, 4.53, 0.28)
                p.turn = 0.341 * sin(21 * a) * shake
                p.flick = 0.241 * sin(24 * a) * shake
                p.lid = window(a, 3.76, 4.51, 0.18)
                p.noseLick((a - 4.99) / 0.42, side: dir)
                p.wag = 0.88 * shake
                p.tilt = 0.19 * window(a, 4.67, 5.92, 0.34)
            }
        } else if i < 8.68 {
            state = .yawning
            p.yawnAndSettle((i - 6.46) / 2.22, side: dir)
        } else {
            state = .loaf
            let lie = ease((i - 8.68) / 1.64)
            p.lie = lie
            p.sit = 1 - lie
            p.curl = ease((i - 10.23) / 1.47)
            p.flank = lie * dir
            p.tilt = dir * (0.17 * lie + 0.172 * p.curl)
            p.turn = -0.267 * p.curl - side * 0.339 * lie
            p.pitch = -0.104 * lie
            p.lid = max(p.lid, ease((i - 10.15) / 1.48))
            p.breath = sin(p.t * 2.43 + 0.233 * sin(p.t * 0.7))
            p.tip *= 1 - p.curl
            p.gaze *= 1 - lie
            if i > 11.6 {
                state = .asleep
                let d = (i - 11.6).truncatingRemainder(dividingBy: 18.6)
                if d > 6 && d < 8 {
                    state = .dreaming
                    let twitch = window(d, 6.01, 6.44, 0.14) + 0.57 * window(d, 7.25, 7.83, 0.149)
                    p.flick = 0.173 * sin(d * 23) * twitch
                    p.left = V(0, 0.046, 0.05) * sin(d * 15) * twitch
                    p.tip = sin(13 * d) * twitch
                    p.mouth = 0.096 * twitch
                } else {
                    p.flick = 0
                }
            }
        }
    }

    private mutating func react(_ p: inout Pose) {
        let a = eventTime / eventDuration
        let w = sin(a * Float.pi)
        state = event
        switch event {
        case .swatting, .doubleTap:
            let second = event == .doubleTap && a >= 0.5
            let step = event == .swatting ? a : (a * 2).truncatingRemainder(dividingBy: 1)
            let power = window(step, 0, 0.96, 0.297)
            let pawSide = second ? -side : side
            let reach = ease((step - 0.11) / 0.37) * ease((1 - step) / 0.4)
            let lift = sin(.pi * step) * power
            let paw = V(pawSide * 0.209 * power, 0.416 * lift, 0.521 * reach)
            if pawSide < 0 { p.left = paw } else { p.rightPaw = paw }
            p.pitch += 0.204 * power
            p.weight = -pawSide * power
            p.neckReach = 0.44 * reach
            p.pupil = 0.446
            p.flick = 0.147 * power
            if event == .doubleTap {
                p.jump = w * 0.263
                p.mouth = power * 0.29
            }
        case .skid:
            p.duck = w
            p.ear = 0.8 * w
            p.pitch = -0.25 * w
            p.left = V(0, 0, 0.36 * w)
            p.rightPaw = p.left
            p.wag = 2 * w
        case .shaking:
            p.turn = sin(23 * eventTime) * 0.52
            p.tilt = 0.18 * cos(23 * eventTime)
            p.left = V(-0.22, 0.62, 0.48) * max(0, sin(16 * eventTime))
            p.rightPaw = V(0.22, 0.62, 0.48) * max(0, -sin(16 * eventTime))
            p.pupil = 0.53
            p.wag = 1.7
        case .spinning:
            p.yaw = spinSign * ease(a) * 2 * Float.pi
            p.jump = 0.54 * w
            p.sit = 0
            p.swirl = w
        case .startled:
            p.sit *= 1 - w
            p.spring(seconds: eventTime - 0.035, height: 0.47, forward: 0.12, lead: -side)
            p.ear = w
            p.pupil = 0.56
            p.mouth = 0.53 * w
        case .reaching, .pouncing:
            let effort = limit(distanceHeld / 285)
            let height: Float = event == .pouncing ? 0.63 + 0.22 * effort : 0.5
            p.run = 0
            p.sit = 0
            p.spring(seconds: eventTime - 0.055, height: height, forward: 0.59 + effort * 0.4, lead: side)
        default: break
        }
    }

    private mutating func perform(_ act: Play, _ p: inout Pose, at a: Float) {
        let t = p.t
        let w = window(a, 0, act.duration, 0.33)
        state = .playing
        let moving = p.run
        let phase = p.phase
        let breath = p.breath
        p = Pose(t: t, yaw: -0.21, pitch: -0.177, pupil: 0.395, phase: phase, breath: breath, wag: 0.431)
        let beat = (a + 0.12 * sin(1.54 * a)).truncatingRemainder(dividingBy: 2.4)
        let swipe = window(beat, 1.08, 1.78, 0.28)
        p.tip = sin(t * 14.1) * window(beat, 0.56, 1.11, 0.158)
        switch act {
        case .pet:
            snuggle(&p)
            state = .petting
        case .highFive:
            p.rightPaw = V(0.42, 1.43, 0.51) * w
            p.tilt = -w * 0.24
            p.mouth = swipe * 0.37
        case .jump:
            p.sit = 0
            let intent = sin(1.81 * (t - a))
            let first = 0.61 + 0.056 * intent
            let second = 0.916 - 0.042 * intent
            let followUp = 1.46 + 0.092 * intent
            let again = a > 1.03
            let takeoff: Float = again ? followUp : 0.327
            p.sit = 1 - w
            p.yaw = -0.52 - 0.19 * intent
            p.gaze.y = 0.138 * window(a, 0, takeoff + 0.3, 0.22)
            p.spring(
                seconds: a - takeoff, height: again ? second : first,
                forward: again ? 0.28 : 0.12, lead: again ? side : -side)
        case .dance:
            p.boxing = w
            p.tilt = 0.18 * sin(7 * a)
            p.left = V(-0.17, 0.21 + 0.21 * sin(a * 7), 0)
            p.rightPaw = V(0.17, 0.21 - 0.21 * sin(a * 7), 0)
            p.pitch = -0.195
            p.mouth = 0.5 * swipe
        case .roll:
            // Flop onto the side, fold the paws in, then tuck and sit up.
            let flop = window(a, 0.294, 2.25, 0.571)
            p.sit = 1 - w
            p.lie = 0.876 * w
            p.flank = w
            p.roll = -0.91 * flop
            p.tilt = 1.04 * flop
            p.turn = -0.688 * flop
            p.pitch = 0.525 * flop
            p.yaw = 0.92 * w
            p.wag = 0.117
            p.lid = window(a, 0.401, 0.925, 0.21)
            p.left = V(0.152, -0.068, -0.354) * flop
            p.rightPaw = V(-0.145, 0.148, -0.152) * flop
            p.gaze = V(-0.038, 0.026, 0) * flop
        case .nap: rest(&p, at: 6.5 + a)
        case .snack:
            p.toy = act
            p.duck = window(a, 0.37, 2.92, 0.6)
            p.prop = V(-0.2, 0.14 + 0.768 * ease((a - 0.6) / 0.93), 1.28)
            p.pitch = 0.39 * p.duck
            p.propSize = 1 - ease((a - 1.39) / 1.26)
            let chew = a * 15.7 + 0.38 * sin(a * 6.3)
            let eating = window(a, 1.07, 2.93, 0.36)
            p.mouth = (0.13 + 0.54 * ease(0.5 - 0.5 * cos(chew))) * eating
            p.pitch += 0.048 * sin(chew - 0.57) * eating
            p.lid = window(a, 1.47, 3.29, 0.35)
            p.noseLick((a - 2.83) / 0.54, side: side)
            p.turn -= 0.239 * p.lick
            p.pitch -= 0.198 * p.lick
            p.tilt = 0.13 * sin(7 * a)
        case .feather, .butterfly, .laser, .yarn:
            p.toy = act
            p.propSize = w
            var x: Float = locked ? toyTarget.x : 1.13 * sin(a * 2.03) + 0.41 * steering.x
            let sign: Float = x > 0 ? 1 : -1
            let y: Float = locked ? toyTarget.y : 1.93 + 0.48 * cos(a * 3.15) + 0.36 * steering.y
            p.pitch = -0.23 * cos(a * 3.15)
            let active = min(1, swipe + 0.34 * moving + (button ? 0.74 : 0))
            p.gaze = V(limit(0.133 * x, -0.177, 0.177), 0.133 * cos(a * 3.15), 0)
            p.pupil = 0.345 + 0.103 * active
            p.weight = 0.43 * x - 0.78 * sign * active
            p.turn = 0.38 * x
            p.tilt = 0.13 * x
            p.yaw = 0.338 * x
            switch act {
            case .yarn:
                x = ball
                p.prop = V(x, 0.237 + bounce, 1.098)
                p.spin = ballSpin
                p.duck = 0.61
                p.pitch = 0.387
                p.turn = x * 0.35
                p.yaw = 0.31 * x
                p.weight = -x * 0.64
                p.neckReach = 0.74
                p.gaze = V(0.13 * x, -0.117, 0)
                let paw = V(0.457 * x, 0.126 + bounce, 0.372) * ease(abs(x) * 3.33)
                if x < 0 { p.left = paw } else { p.rightPaw = paw }
            case .laser:
                let q = floor(a * 2.2)
                x = locked ? toyTarget.x : limit(1.18 * sin(37 * q + 1) + steering.x * 0.78, -1.79, 1.79)
                p.prop = V(x, 0.067, 1.58 + 0.23 * cos(q * 7.4))
                p.pitch = 0.38
                p.turn = x * 0.43
                p.yaw = 0.56 * x
                p.sit = 0
                p.duck = 0.81
                p.jump = 0.38 * active
                p.wag = 1.12
                p.weight = x * 0.45
                p.gaze = V(limit(0.187 * x, -0.17, 0.17), -0.163, 0)
                p.left = V(-0.17, 0.14, 0.51) * active
                p.rightPaw = V(0.19, 0.12, 0.441) * active
            default:
                if act == .feather {
                    p.prop = V(1.26 * x, min(3.21, locked ? y : y + 0.91 * exp(-x * x * 6) + 0.19), 1.24)
                    p.spin = 0.67 * sin(a * 6)
                    p.boxing = 0.57 + 0.3 * active
                } else {
                    p.prop = V(
                        x * 1.22, locked ? y : min(3.28, y + 0.51 + 0.42 * exp(-x * x * 8) + 0.11 * sin(a * 9)),
                        1.21)
                    p.jump = 0.59 * active
                    p.boxing = 0.34 * active
                }
                p.pitch = limit((1.86 - p.prop.y) * 0.42, -0.44, 0.31)
                p.gaze.y = limit((p.prop.y - 1.85) * 0.21, -0.18, 0.18)
                let height = limit((p.prop.y - 0.35) * 0.511, 0.135, 1.126)
                let paw = V(sign * 0.226, height, 0.367) * active
                p.ear = 0.191 * active
                if sign < 0 { p.left = paw } else { p.rightPaw = paw }
            }
            if active > 0.55 { state = .catching }
        }
    }
}

extension Pose {
    // Lead with the jaw, then trace the lip and bring the tip back inside.
    mutating func noseLick(_ u: Float, side: Float) {
        guard u > 0 && u < 1 else { return }
        mouth = max(mouth, 0.26 * ease(u / 0.22) * ease((1 - u) / 0.23))
        lick = ease((u - 0.08) / 0.33) * ease((0.92 - u) / 0.31)
        scoop = window(u, 0.29, 0.87, 0.24)
        sweep = side * (0.106 - 0.171 * ease((u - 0.22) / 0.55))
    }

    mutating func yawnAndSettle(_ u: Float, side: Float) {
        // The head rises on the inhale. The tongue cups as the jaw reaches
        // its widest point and relaxes before the eyes reopen.
        let start = t - 2.22 * u
        let rate = 0.034 * sin(1.72 * start)
        let inhale = ease(u / 0.43) * ease((0.87 - u) / 0.35)
        let wide = ease((u - 0.16) / (0.36 + rate)) * ease((0.76 - u) / (0.18 - rate))
        mouth = 0.18 * window(u, 0.026, 0.79, 0.2) + (0.78 + 0.04 * sin(16 * u)) * wide
        yawn = ease((u - 0.26) / 0.34) * ease((0.735 - u) / 0.14)
        lid = max(lid, ease((u - 0.06) / 0.21) * ease((0.94 - u) / 0.28))
        pitch -= 0.32 * inhale + 0.144 * wide
        pitch += 0.092 * window(u, 0.7, 0.99, 0.13)
        tilt += side * (0.08 + rate) * inhale
        neckReach += 0.36 * inhale
        ear += 0.41 * wide
        breath += 0.86 * inhale - 0.54 * window(u, 0.65, 0.98, 0.13)
        noseLick((u - 0.766) / 0.233, side: side)
    }

    mutating func groomStroke(at seconds: Float, rate: Float, strength: Float) {
        guard seconds > 0 else { return }
        // Derive a stable rhythm from the start of this bout. Leave a small
        // breathing pause every few strokes without random noise per frame.
        let start = t - seconds
        let cycles = seconds * rate * (1 + 0.071 * sin(start * 1.72))
        let burst = (cycles + 0.069 * sin(cycles * 3.1)).truncatingRemainder(dividingBy: 3.41)
        let u = burst.truncatingRemainder(dividingBy: 1)
        guard burst < 3 else { return }
        let strength = strength * (0.967 + 0.033 * sin(start + 2.4 * floor(burst)))
        let dip = ease(u / 0.31) * ease((0.95 - u) / 0.52) * strength
        mouth = 0.32 * window(u, 0, 0.86, 0.205) * strength
        lick = ease((u - 0.1) / 0.24) * ease((0.8 - u) / 0.285) * strength
        scoop = window(u, 0.27, 0.9, 0.31) * strength
        sweep = 0.062 * sin(start + 2.9 * floor(burst)) * lick
        pitch += 0.146 * dip - 0.05 * scoop
        turn += 0.47 * sweep
        lid = max(lid, 0.9 * dip)
        neckReach += 0.36 * dip
        weight += 0.113 * dip
    }

    // With the same gravity a high jump takes longer. The forepaws reach
    // on the way down and the hindquarters absorb the landing a beat later.
    mutating func spring(seconds: Float, height: Float, forward: Float, lead: Float) {
        let power = sqrt(height)
        let duration = 0.528 * power
        let u = limit(seconds / duration)
        let coil = window(seconds, -0.29 * power, 0.045, 0.12 * power)
        let land = seconds - duration
        let frontLoad = window(land, -0.035, 0.238, 0.095)
        let rearLoad = window(land, 0.014, 0.281, 0.112)
        let arc = 4 * u * (1 - u)
        jump = height * arc
        duck = max(duck, power * (0.71 * coil + 0.91 * frontLoad))
        crouchRear = max(crouchRear, power * (0.64 * coil + 0.49 * rearLoad))
        pitch += 0.093 * coil - 0.15 * power * arc + 0.15 * frontLoad
        neckReach += 0.55 * forward * arc
        lid = max(lid, 0.29 * frontLoad)
        let vertical = power * (1 - 2 * u)
        flightPose(u, vertical: vertical, forward: forward, lead: lead, power: power)
    }

    mutating func flightPose(_ u: Float, vertical: Float, forward: Float, lead: Float, power: Float) {
        let arc = 4 * u * (1 - u)
        let tuck = window(u, 0, 0.75, 0.26)
        let reach = window(u, 0.36, 1, 0.214)
        let push = window(u, 0, 0.51, 0.19)
        let rearFold = window(u, 0.26, 1, 0.32)
        let height = 0.41 * tuck * power
        let stride = (0.34 * reach - 0.12 * push) * forward
        let offset = lead * reach * 0.049
        left += V(-0.07 * arc, height - offset, stride + offset)
        rightPaw += V(0.07 * arc, height + offset, stride - offset)
        let rear = V(0, 0.27 * rearFold, 0.12 * rearFold - 0.23 * push) * power
        backL += rear + V(0, 0.018, 0.04) * (lead * arc)
        backR += rear - V(0, 0.018, 0.04) * (lead * arc)
        leapPitch = -0.31 * vertical * arc
        arch += 0.43 * rearFold * power
        ear += 0.31 * arc * power
        tailDrag -= 0.67 * arc * power
        weight += lead * 0.12 * reach
    }

    mutating func approach(_ v: Pose, dt: Float, momentum: inout KittenMomentum) {
        let torso = JointResponse(dt, 21)
        let neck = JointResponse(dt, 34)
        let paws = JointResponse(dt, 44)
        let k = 1 - exp(-dt * 16)
        let quick = 1 - exp(-dt * 38)
        let shift = 1 - exp(-dt * 10.7)
        let look = 1 - exp(-dt * 23.4)
        func to(_ a: Float, _ b: Float, _ weight: Float) -> Float { a + (b - a) * weight }
        t = v.t
        nest = to(nest, v.nest, shift)
        greeting = to(greeting, v.greeting, 1 - exp(-dt * 5))
        embrace = to(embrace, v.embrace, 1 - exp(-dt * 3.8))
        phase = v.phase
        breath = to(breath, v.breath, look)
        spin = v.spin
        roll = torso.follow(roll, roll + angleDifference(v.roll, roll), &momentum.roll, speed: 5.8)
        roll = atan2(sin(roll), cos(roll))
        let head = neck.follow(V(turn, pitch, tilt), V(v.turn, v.pitch, v.tilt), &momentum.neck, speed: 8.4)
        turn = head.x
        pitch = head.y
        tilt = head.z
        gaze = blend(gaze, v.gaze, quick)
        pupil = to(pupil, v.pupil, 1 - exp(-dt * 6.1))
        lid = to(lid, v.lid, quick)
        ear = to(ear, v.ear, k)
        flick = to(flick, v.flick, quick)
        wind = to(wind, v.wind, k)
        jump = momentum.landing.follow(jump, to(jump, v.jump, quick), dt: dt, gravity: 38)
        leapPitch = to(leapPitch, v.leapPitch, quick)
        airborne = v.airborne
        poise = to(poise, v.poise, 1 - exp(-dt * 6.3))
        let support = torso.follow(V(sit, lie, boxing), V(v.sit, v.lie, v.boxing), &momentum.body, speed: 6.3)
        sit = limit(support.x)
        lie = limit(support.y)
        boxing = limit(support.z)
        strideLength = to(strideLength, v.strideLength, quick)
        bend = to(bend, v.bend, k)
        balance = to(balance, v.balance, shift)
        if tailRest < 0 { tailRest = max(sit, lie) }
        let resting = max(v.sit, v.lie)
        tailRest = to(tailRest, resting, 1 - exp(-dt * (resting > tailRest ? 5.4 : 9.1)))
        tip = to(tip, v.tip, look)
        neckReach = to(neckReach, v.neckReach, k)
        weight = to(weight, v.weight, shift)
        flank = to(flank, v.flank, shift)
        run = limit(neck.follow(run, v.run, &momentum.run, speed: 6.4))
        duck = to(duck, v.duck, k)
        curl = to(curl, v.curl, k)
        stretch = to(stretch, v.stretch, k)
        wag = to(wag, v.wag, k)
        swirl = to(swirl, v.swirl, k)
        tailDrag = to(tailDrag, v.tailDrag, 1 - exp(-dt * 7))
        wash = to(wash, v.wash, k)
        let jawRate: Float = v.mouth > mouth ? 24 : 31
        mouth = to(mouth, v.mouth, 1 - exp(-dt * jawRate))
        yawn = to(yawn, v.yawn, look)
        scoop = to(scoop, v.scoop, quick)
        sweep = to(sweep, v.sweep, quick)
        toeWash = to(toeWash, v.toeWash, k)
        furWash = to(furWash, v.furWash, k)
        lick = to(lick, v.lick, quick)
        left = paws.follow(left, v.left, &momentum.foreLeft, speed: 10.8)
        rightPaw = paws.follow(rightPaw, v.rightPaw, &momentum.foreRight, speed: 10.8)
        crouchRear = to(crouchRear, v.crouchRear, k)
        arch = to(arch, v.arch, k)
        groom = to(groom, v.groom, k)
        backL = paws.follow(backL, v.backL, &momentum.hindLeft, speed: 10.8)
        backR = paws.follow(backR, v.backR, &momentum.hindRight, speed: 10.8)
        self.shift = neck.follow(self.shift, v.shift, &momentum.shift, speed: 4.3)
        wink = to(wink, v.wink, quick)
        trails += (v.trails - trails) * quick
        pile = to(pile, v.pile, quick)
        toy = v.toy
        prop = v.prop
        propSize = v.propSize
    }
}
