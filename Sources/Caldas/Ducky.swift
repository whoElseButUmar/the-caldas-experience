import Foundation

enum DuckTrick: String, CaseIterable {
    case waddle = "Waddle Along the Dock"
    case squeak = "Quack Twice"
    case hop = "Happy Hops"
    case dance = "Wiggle and Flap"
    case preen = "Preen Feathers"
    case sneak = "Sneak Up on the Pointer"
    case parade = "Butter Knife Parade"
    case kittens = "Chase the Kittens"
    case fish = "Chase Finnegan"
    case nap = "Tuck In for a Nap"
}

struct Ducky {
    private(set) var pose = DuckPose()
    private(set) var feet = CGPoint.zero
    private(set) var trick: DuckTrick = .squeak
    private var last: Double?
    private var area = CGRect.zero
    private var scale: CGFloat = 1
    private var age: Float = 0, duration: Float = 2.7, blinkIn: Float = 2.2
    private var velocity: CGFloat = 0, destination: CGFloat = 0, height: CGFloat = 0
    private var heading: CGFloat = 1
    private var blade = false
    private var cooldown: Float = 0
    private var lastTap = false
    private var pending: DuckTrick?
    private var chaseSide: CGFloat = 0
    private var liningUp = false
    private var passOver = false
    private var distance: CGFloat = 0

    var chasing: Bool { trick == .kittens && age >= 0 && age < duration - 0.6 }
    var swimmingAfterFish: Bool { trick == .fish && age >= 0 && age < duration - 0.6 }
    var quiet: Bool { trick == .nap && age > 1 && age < duration - 1 && height < 1 }

    mutating func request(_ action: DuckTrick) { pending = action }

    private mutating func begin(_ next: DuckTrick, left: CGFloat, right: CGFloat, manual: Bool) {
        trick = next
        age = 0
        chaseSide = 0
        liningUp = false
        blade = next == .parade || (next == .kittens || next == .fish) && (manual || Bool.random())
        if blade || next == .kittens || next == .fish { cooldown = Float.random(in: 43...82) }
        let towardsRight = feet.x < (left + right) / 2
        let end = towardsRight ? right : left
        switch next {
        case .waddle, .parade:
            destination = feet.x + (end - feet.x) * CGFloat.random(in: 0.48...0.92)
            duration = min(9, 1.9 + Float(abs(destination - feet.x) / scale) / (next == .parade ? 143 : 99))
        case .sneak: duration = 6.6
        case .squeak: duration = 2.2
        case .preen: duration = 3.9
        case .hop: duration = 2.45
        case .dance: duration = 3.7
        case .nap: duration = Float.random(in: 10...23)
        case .kittens, .fish: duration = 7.6
        }
    }

    mutating func step(now: Double, frame: CGRect, scale s: CGFloat, pointer: CGPoint,
                       touched: Bool, caldas: CGPoint?, amelia: CGPoint?, fish: CGPoint?,
                       canChase: Bool, reduced: Bool) {
        let dt = CGFloat(min(0.085, max(0, now - (last ?? now))))
        last = now
        let h = Float(dt)
        let margin = min(frame.width / 2, 61 * s)
        let left = frame.minX + margin, right = frame.maxX - margin
        let ground = Perch.floor(frame, s).y
        let kittens = [caldas, amelia].compactMap { $0 }
        if frame != area || scale != s {
            let x = area.isEmpty ? frame.minX + frame.width * 0.15 : feet.x
            feet = CGPoint(x: min(right, max(left, x)), y: ground)
            area = frame
            scale = s
            velocity = 0
            height = 0
            passOver = false
            destination = feet.x
        }
        if reduced {
            passOver = false
            pose = DuckPose()
            velocity = 0
            feet.y = ground
            height = 0
            pending = nil
            trick = .squeak
            age = 0
            blade = false
            duration = 2.2
            return
        }
        age += h
        cooldown -= h
        blinkIn -= h
        if blinkIn < -0.19 { blinkIn = Float.random(in: 1.6...4.8) }
        let near = hypot(pointer.x - feet.x, pointer.y - feet.y - 46 * s) < 43 * s
        if touched && near && !lastTap { pending = Bool.random() ? .hop : .dance }
        lastTap = touched && near
        if let command = pending {
            pending = nil
            begin(command, left: left, right: right, manual: true)
        } else if age >= duration {
            var choices: [DuckTrick] = [.waddle, .waddle, .squeak, .preen, .hop, .dance, .nap, .sneak]
            if cooldown <= 0 {
                choices.append(.parade)
                if canChase && !kittens.isEmpty { choices += [.kittens, .kittens] }
                if fish != nil { choices.append(.fish) }
            }
            choices.removeAll { $0 == trick }
            begin(choices.randomElement() ?? .waddle, left: left, right: right, manual: false)
            age = -Float.random(in: 0.9...3.4)
        }
        if (chasing && (kittens.isEmpty || !canChase)) || (swimmingAfterFish && fish == nil) {
            begin(.squeak, left: left, right: right, manual: false)
        }
        let t = max(0, age)
        let active = window(t, 0, duration, 0.44)
        var goal = feet.x
        var altitude: CGFloat = 0
        var speed: CGFloat = 0
        var glance: Float = 0, pitch: Float = 0, tilt: Float = 0, lean: Float = 0
        var bill: Float = 0, flap: Float = 0, jump: Float = 0, crouch: Float = 0, eyes: Float = 0
        var watch = pointer
        let bob = sin(t * 7.6)
        let quack = window(t, 0.24, 0.56, 0.11) + window(t, 0.71, 1.08, 0.13)
        switch trick {
        case .waddle, .parade:
            goal = destination
            speed = trick == .parade ? 145 : 100
            pitch = trick == .parade ? 0.15 : 0.02
            tilt = 0.06 * bob
        case .squeak:
            bill = quack
            pitch = 0.22 * quack
            tilt = sin(t * 3.4) * 0.21
            flap = 0.37 * quack
        case .hop:
            for start: Float in [0.15, 0.87, 1.49] {
                let u = limit((t - start - 0.17) / 0.39)
                let arc = 4 * u * (1 - u)
                jump += arc * (start < 0.3 ? 24 : 17)
                flap += arc * 0.83
                crouch += window(t, start, start + 0.2, 0.09) + 0.55 * window(t, start + 0.51, start + 0.7, 0.085)
                bill += arc * 0.48
            }
            tilt = 0.12 * bob
        case .dance:
            tilt = 0.24 * bob
            glance = 0.38 * sin(3.8 * t)
            flap = 0.55 - 0.42 * cos(15.2 * t)
            crouch = 0.5 * bob * bob
            eyes = window(t, 0.6, 2.77, 0.19)
            bill = quack
        case .preen:
            let clean = window(t, 0.25, 3.48, 0.51)
            glance = -1.28 * clean
            pitch = -(0.65 + 0.18 * bob) * clean
            tilt = 0.22 * clean
            flap = 0.28 * clean
            eyes = clean
            bill = 0.34 * max(0, bob) * clean
        case .nap:
            crouch = 0.92
            eyes = 1
            glance = 0.61
            pitch = -0.37
            tilt = -0.3
        case .sneak:
            goal = pointer.x
            speed = t < 3.9 ? 77 : 232
            crouch = 0.52 * window(t, 0.2, 4, 0.44)
            lean = 0.48
            jump = 18 * window(t, 4.3, 4.86, 0.27)
            flap = jump / 23
            bill = 0.65 * window(t, 4.41, 4.9, 0.17)
        case .kittens, .fish:
            if trick == .kittens, chaseSide == 0, let low = kittens.map(\.x).min(),
               let high = kittens.map(\.x).max() {
                // If both kittens are near a corner, circle behind them first.
                chaseSide = feet.x < frame.midX ? 1 : -1
                if right - high < 220 * s && low - left > 290 * s { chaseSide = -1 }
                if low - left < 220 * s && right - high > 290 * s { chaseSide = 1 }
                liningUp = chaseSide > 0 ? feet.x > low - 110 * s : feet.x < high + 110 * s
                if liningUp { duration += 3.6 }
            }
            let closest = kittens.filter { ($0.x - feet.x) * chaseSide > 0 }
                .min { abs($0.x - feet.x) < abs($1.x - feet.x) }
            if liningUp {
                goal = chaseSide > 0 ? left : right
                speed = 280
                altitude = 153
                if abs(feet.x - goal) < 11 * s {
                    liningUp = false
                    duration = t + 6.5
                }
            } else if let target = trick == .fish ? fish : closest {
                watch = target
                if chaseSide == 0 { chaseSide = target.x >= feet.x ? 1 : -1 }
                let side: CGFloat = trick == .fish ? (target.x >= feet.x ? 1 : -1) : chaseSide
                let gap: CGFloat = trick == .fish ? 118 : 145
                let delta = (target.x - feet.x) * side / s
                goal = feet.x + side * max(0, delta - gap) * s
                if trick == .fish {
                    // Leave a vertical lane for Finnegan to turn back over the bill.
                    altitude = max(0, (target.y - ground) / s - 158)
                }
                speed = trick == .fish ? 239 : 218
                lean = 0.56
                bill = quack + 0.46 * window(t, 3.1, 3.6, 0.15)
                pitch = 0.12
                if trick == .kittens && t > 2.6 && delta < gap + 8 && abs(velocity) < 12 {
                    duration = min(duration, t + 0.82)
                }
            }
        }

        // Take a short flying detour over a passing kitten. Keep the feet down when
        // the kitten is running away and Ducky has room to brake behind it.
        let onPath = kittens.filter { $0.y < ground + 108 * s }
        let space = onPath.map { abs($0.x - feet.x) / s }.min() ?? 1000
        if trick == .kittens { passOver = false }
        if space < 123 && !passOver && trick != .kittens {
            passOver = true
            if abs(goal - feet.x) < 75 * s || abs(velocity) < 30 {
                heading = feet.x < frame.midX ? 1 : -1
            }
        }
        if space > 163 { passOver = false }
        if passOver {
            altitude = max(altitude, 153)
            if !swimmingAfterFish {
                if heading > 0 && feet.x > right - 10 * s { heading = -1 }
                if heading < 0 && feet.x < left + 10 * s { heading = 1 }
                goal = feet.x + heading * 160 * s
                speed = 187
            }
        }
        let travel = CGFloat(window(t, blade ? 0.48 : 0.02, duration - 0.13, 0.39))
        if !passOver { speed *= travel }
        let delta = (min(right, max(left, goal)) - feet.x) / s
        let desired = (delta < 0 ? -1.0 : 1.0) * min(speed, sqrt(2 * 554 * abs(delta)))
        velocity += min(554 * dt, max(-554 * dt, desired - velocity))
        if !passOver && abs(velocity) > 4 { heading = velocity > 0 ? 1 : -1 }
        let before = feet.x
        feet.x = min(right, max(left, before + velocity * dt * s))
        let moved = abs(feet.x - before) / s
        distance += moved
        let targetHeight = min(max(0, frame.height / s - 125), altitude * (passOver ? 1 : travel))
        height += min(448 * dt, max(-308 * dt, (targetHeight - height) * (1 - exp(-dt * 8))))
        feet.y = ground + height * s
        let flight = ease(Float(height / 28))
        let walking = ease(Float(abs(velocity) / 72))
        let facing = (velocity >= 0 ? Float(1) : -1) * walking * (blade ? 0.71 : 1.13)
        let looking = limit(Float((watch.x - feet.x) / (s * 280)), -1, 1)
        let up = limit(Float((watch.y - feet.y - 54 * s) / (s * 500)), -1, 1)
        if trick != .preen && trick != .nap {
            glance += looking * (0.42 - 0.29 * walking)
            pitch += up * 0.16
        }
        func blend(_ old: Float, _ new: Float, _ rate: Float = 12) -> Float {
            old + (new - old) * (1 - exp(-h * rate))
        }
        pose.time += h
        if pose.time > 3600 { pose.time -= 2 * .pi * 550 }
        pose.height = Float(height)
        pose.yaw = blend(pose.yaw, facing, 8)
        pose.glance = blend(pose.glance, glance * active, 10)
        pose.pitch = blend(pose.pitch, pitch * active, 14)
        pose.tilt = blend(pose.tilt, tilt * active)
        pose.blink = max(window(blinkIn, -0.18, 0, 0.08), eyes * active, pose.blink - 10 * h)
        pose.bill = blend(pose.bill, bill * active, 27)
        pose.step = Float(distance.truncatingRemainder(dividingBy: 48) * .pi / 24)
        pose.stride = blend(pose.stride, walking * (1 - flight))
        pose.flap = max(blend(pose.flap, flap * active, 21), flight * (0.71 + 0.29 * sin(25 * pose.time)))
        pose.crouch = blend(pose.crouch, crouch * active * (1 - flight), 23)
        pose.jump = max(0, pose.jump - 190 * h, jump)
        pose.carry = blend(pose.carry, blade ? active : 0, 18)
        let wag = sin(pose.time * (trick == .dance ? 16 : 6)) * (0.34 + walking * 0.65)
        pose.wag = blend(pose.wag, wag, 21)
        pose.lean = blend(pose.lean, lean * active + walking * 0.34)
        pose.tuft = blend(pose.tuft, -pose.tilt * 6 + sin(pose.step - 0.43) * pose.stride, 10)
    }

    func escape(for kitten: CGPoint, other: CGPoint?, floor: Perch) -> MeetingPoint? {
        guard chasing, age > 0.62, chaseSide != 0 else { return nil }
        let ahead = (kitten.x - feet.x) * chaseSide / scale
        let partnerAhead = other.map { ($0.x - feet.x) * chaseSide / scale } ?? -1
        let nearby = ahead < 335 || (partnerAhead > 0 && partnerAhead < 335)
        guard liningUp || ahead > 0 && nearby else { return nil }
        let blocked = other.map { ($0.x - kitten.x) * chaseSide > 0 } ?? false
        let edge = chaseSide > 0 ? floor.right : floor.left
        let end = edge - (blocked ? 193 * scale * chaseSide : 0)
        if liningUp {
            let staging = edge - (blocked ? 425 : 256) * scale * chaseSide
            return MeetingPoint(ledge: floor, x: staging, speed: 174, facing: Float(-chaseSide))
        }
        let room = max(0, (end - kitten.x) * chaseSide)
        let goal = kitten.x + min(room, 280 * scale) * chaseSide
        return MeetingPoint(ledge: floor, x: goal, speed: 247, facing: Float(-chaseSide))
    }
}
