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
    var flex: Float = 0, gaze: Float = 0, sweep: Float = 0, flutter: Float = 0
    var bubbleA = SIMD4<Float>.zero, bubbleB = SIMD4<Float>.zero
    var bubbleC = SIMD4<Float>.zero, pellet = SIMD4<Float>.zero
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

        case bubbles, snack, eight, boop, sprint, peek, amelia, duet

        var courting: Bool {
            switch self {
            case .visit, .circle, .tease, .shadow, .doze, .amelia: return true
            default: return false
            }
        }

        var requiresCat: Bool { courting || self == .toy }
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
    private var airIn: Float = 32
    private var attentionPoint = XY.zero
    private var command: Activity?
    private var heardAntic: UInt?
    private var watchedToy: UInt?
    private var previousPointer = XY.zero
    var pointerRun: (goal: CGPoint, side: CGFloat, holding: Bool, teasing: Bool)?
    private var onRun = false
    private var nextBubble: Float = 0
    var resting: Bool { pointerRun == nil && (activity == .rest || activity == .doze) }
    var settled: Bool { resting && length(velocity) < 12 && abs(angular) < 0.15 }
    var courting: Bool { pointerRun != nil || activity.courting }
    mutating func request(_ choice: Activity) { command = choice }

    // A game is a short sequence of goals. Only the current game owns a target.
    // The swimming muscles and the water keep moving across changes of mind.
    private var anchor = XY.zero
    private var stageTime: Float = 0
    private var stage = 0
    private var energy: Float = 0.8
    private var trust: Float = 0.26
    private var favorite: XY?
    private var deck: [Activity] = []
    private var lastGame: Activity?
    private var manual = false
    private var hover: Float = 0, wiggle: Float = 0, pointerSign: Float = 0
    private var duckClock: Float = 0
    private var treat: XY?
    private var water = Water()

    // Keep a few bubbles in desktop coordinates so they rise independently
    // of the fish. Each occupies one quad in the existing transparent window.
    private struct Water {
        struct Bubble {
            var origin = XY.zero
            var age: Float = 2
            var size: Float = 0
            mutating func rise(_ dt: Float, _ center: XY) -> SIMD4<Float> {
                guard age < 1.65 else { return .zero }
                age += dt
                let offset = origin - center + XY(3 * sin(age * 5 + size), age * (33 + size))
                let fade = min(ease(age / 0.12), ease((1.65 - age) / 0.28))
                return Water.sprite(offset, size * (0.62 + 0.38 * ease(age / 0.5)), fade)
            }
        }
        var a = Bubble(), b = Bubble(), c = Bubble()
        mutating func blow(_ nose: XY, radius: Float) {
            c = b
            b = a
            a = Bubble(origin: nose, age: 0, size: radius)
        }
        static func sprite(_ offset: XY, _ radius: Float, _ opacity: Float) -> SIMD4<Float> {
            let clearance = min(77 - abs(offset.x), 62 - abs(offset.y)) - radius
            let alpha = opacity * ease(clearance / 6)
            return alpha > 0 ? SIMD4(offset.x, offset.y, radius, alpha) : .zero
        }
        mutating func draw(_ p: inout FinPose, center: XY, pellet: XY?, dt: Float) {
            p.bubbleA = a.rise(dt, center)
            p.bubbleB = b.rise(dt, center)
            p.bubbleC = c.rise(dt, center)
            p.pellet = pellet.map { Water.sprite($0 - center, 3.7, 1) } ?? .zero
        }
    }

    private mutating func chooseGame() -> Activity {
        if deck.isEmpty {
            deck = [.eight, .bubbles, .sprint, .forage, .peek, .cruise, .drift, .snack].shuffled()
            if deck.last == lastGame { deck.swapAt(0, deck.count - 1) }
        }
        let game = deck.removeLast()
        lastGame = game
        return game
    }

    private mutating func begin(_ game: Activity, bounds: XY, cursor: XY, owner: XY, requested: Bool = false) {
        let forward: Float = cos(pose.yaw) > 0 ? -1 : 1
        let inward: Float = position.x > bounds.x * 0.5 ? -1 : 1
        let across = length(bounds) / 155 + 2
        anchor = position
        destination = position
        attentionPoint = cursor
        stageTime = 0
        stage = 0
        treat = nil
        manual = requested
        age = 0
        activity = game
        side = owner.x > bounds.x * 0.5 ? -1 : 1
        switch game {
        case .visit, .amelia, .circle, .tease, .shadow, .toy, .doze:
            nextVisit = Float.random(in: 14...25)
            duration = max(7, across)
        case .duet: duration = 6
        case .surface:
            destination.x += forward * 98
            duration = bounds.y / 83 + 4
        case .rest:
            destination.x = favorite?.x ?? position.x + inward * 72
            duration = bounds.y / 80 + 5
        case .drift:
            destination += XY(forward * 64, -28)
            duration = 2.3
        case .cruise:
            destination = bounds * XY(inward > 0 ? 0.8 : 0.2, Float.random(in: 0.26...0.76))
            duration = max(4, length(destination - position) / 100 + 1)
        case .forage:
            destination += XY(forward * 67, -42)
            duration = 5
        case .display: duration = 3.4
        case .flee:
            side = position.x > owner.x ? 1 : -1
            if abs(position.x + side * 144 - bounds.x / 2) > bounds.x / 2 - 78 { side = inward }
            destination += XY(side * 215, position.y > bounds.y * 0.7 ? -91 : 97)
            duration = 1.38
        case .inspect, .boop:
            side = cursor.x > position.x ? -1 : 1
            duration = requested ? max(5, across) : 3.7
        case .eight:
            anchor = bounds * 0.5 + (position - bounds * 0.5) * 0.5
            side = inward
            duration = 10 + across
        case .peek:
            side = forward
            destination += XY(forward * 38, 11)
            duration = 4.3
        case .sprint:
            side = inward
            duration = 5.6
        case .snack, .bubbles:
            side = forward
            duration = game == .snack ? 4.6 : 3.8
        }
    }

    mutating func step(
        now: Double, frame: CGRect, scale: CGFloat, pointer: CGPoint, cat: Motion?, companion: Motion? = nil,
        duck: CGPoint? = nil, friend: CGPoint? = nil, duckFeet: CGPoint? = nil, reduced: Bool, followPointer: Bool = false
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
            favorite = nil
            water = Water()
            hover = 0
            wiggle = 0
            if cat != nil { begin(.visit, bounds: bounds, cursor: cursor, owner: feet) }
        }
        if cat == nil {
            if command?.requiresCat == true { command = nil }
            if reset || activity.requiresCat {
                begin(.cruise, bounds: bounds, cursor: cursor, owner: feet)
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
            briskUntil = 0
            water = Water()
            treat = nil
            water.draw(&pose, center: position, pellet: nil, dt: 0)
            command = nil
            return nil
        }
        age += dt
        stageTime += dt
        airIn -= dt * (1 + pose.effort + pose.spread * 1.6)
        if cat != nil { nextVisit -= dt }
        refractory -= dt
        interest -= dt
        let delta = position - feet
        let near = cat != nil && length(delta) < 242
        let toy = cat.map { $0.pose.toy != nil && $0.pose.propSize > 0.2 } ?? false
        let nose = position + pose.snout
        let other = companion.map { local($0.feet) }
        let chase = duck.map(local)
        let partner = (friend ?? duckFeet).map(local)
        let threat = threatPoint(cat, at: feet, companion, at: other, duck: chase)
        let scene = Scene(bounds: bounds, low: low, high: high, cursor: cursor, feet: feet, other: other,
                          duck: partner, echo: friend != nil, nose: nose, near: near, toy: toy, nap: nap,
                          followPointer: followPointer)
        let plan: Plan
        if let run = pointerRun {
            if !onRun {
                begin(.cruise, bounds: bounds, cursor: cursor, owner: feet)
                nextBubble = 0
                onRun = true
            }
            let point = local(run.goal)
            let hold = run.holding
            let tease = run.teasing
            let close = length(nose - point) < 65
            let ripple = sin(10 * pose.time)
            nextBubble -= dt
            if hold && nextBubble <= 0 {
                water.blow(nose, radius: tease ? 6.2 : 3.5)
                nextBubble = tease ? 0.25 : 1.34
            }
            plan = Plan(goal: hold ? point : point - XY(63.5 * Float(run.side), 0),
                        speed: max(290, bounds.x / 4), face: hold ? nil : point.x,
                        front: tease ? 0.66 : 0, fan: tease ? 1 : hold ? 0.52 : 0.18,
                        wiggleTail: tease ? 0.74 : 0.19,
                        mouth: hold ? 0.26 + 0.09 * ripple : close ? 0.83 : 0.07,
                        nod: tease ? 0.16 * ripple : 0, pitch: hold ? nil : -0.39)
        } else {
            if onRun {
                begin(.cruise, bounds: bounds, cursor: cursor, owner: feet)
                onRun = false
            }
            decide(scene, cat: cat, threat: threat, dt: dt)
            plan = perform(scene, cat: cat, companion: companion, dt: dt)
        }
        swim(plan, in: scene, now: now, dt: dt)
        let relative = position - feet
        guard cat != nil, length(relative) < 270 && !nap else { return nil }
        let focus = position + pose.snout
        return Encounter(
            offset: focus - feet, rush: pose.effort, display: pose.spread, curious: courting || activity == .toy)
    }

    private struct Scene {
        let bounds, low, high, cursor, feet: XY
        let other, duck: XY?
        let echo: Bool
        let nose: XY
        let near, toy, nap, followPointer: Bool
        func inside(_ point: XY) -> XY { simd_clamp(point, low, high) }
    }

    private func threatPoint(_ cat: Motion?, at feet: XY, _ companion: Motion?, at other: XY?,
                             duck: XY?) -> (point: XY, duck: Bool)? {
        guard refractory <= 0 else { return nil }
        let nose = position + pose.snout
        func close(_ point: XY, _ distance: Float) -> Bool {
            min(length(point - nose), length(point - position)) < distance
        }
        func lunges(_ kitten: Motion, _ base: XY) -> Bool {
            let p = kitten.pose
            guard p.lie < 0.7 && close(base, 154) else { return false }
            let noisy = kitten.antic == .sneeze || kitten.antic == .scratch || kitten.antic == .bunny
            if noisy && kitten.elapsed > 0.55 && kitten.elapsed < 1.15 { return true }
            if p.airborne > 0.25 || p.jump > 0.25 || p.run > 0.61 { return true }
            guard max(p.left.y, p.rightPaw.y) > 0.15 else { return false }
            // Project each raised paw to screen space so a swat can miss.
            let bones = p.skeleton()
            for paw in [Part.pawL, .pawR] {
                let tip = point(bones[paw.rawValue], .zero)
                let offset = XY(tip.x, tip.y * cos(0.185) - tip.z * sin(0.185))
                if tip.y > 0.66 && close(base + offset * (p.amelia ? 36.92 : 40), 57) { return true }
            }
            return false
        }
        if let cat, lunges(cat, feet) { return (feet, false) }
        if let companion, let other, lunges(companion, other) { return (other, false) }
        if let duck, length(position - duck) < 218 || length(nose - duck) < 154 { return (duck, true) }
        return nil
    }

    private mutating func decide(_ scene: Scene, cat: Motion?, threat: (point: XY, duck: Bool)?, dt: Float) {
        let bounds = scene.bounds, cursor = scene.cursor, feet = scene.feet
        let near = scene.near, nap = scene.nap, toy = scene.toy
        let motion = cursor - previousPointer
        let pointerSpeed = length(motion) / max(0.001, dt)
        let byNose = length(cursor - scene.nose) < 36
        let withinReach = length(cursor - position) < 130
        hover = byNose && pointerSpeed < 55 ? hover + dt : 0
        wiggle = max(0, wiggle - 1.65 * dt)
        if withinReach && abs(motion.x) > max(1, dt * 85) {
            let sign: Float = motion.x > 0 ? 1 : -1
            if pointerSign == -sign { wiggle += 1 }
            pointerSign = sign
        } else if !withinReach { pointerSign = 0 }
        energy = limit(energy + dt * (resting ? 0.22 : 0.012 - pose.effort * 0.109))
        trust = max(0.15, trust - dt * 0.003)
        duckClock = !scene.echo ? 0 : duckClock + dt
        let other = scene.other
        let partner = other ?? feet
        let duckTarget = scene.duck
        let choice = command
        command = nil
        if let choice, (choice != .amelia || other != nil), (choice != .duet || duckTarget != nil) {
            begin(choice, bounds: bounds, cursor: cursor, owner: choice == .amelia ? partner : feet, requested: true)
            interest = 5
            refractory = 1.1
        } else if (activity == .amelia && other == nil) || (activity == .duet && duckTarget == nil) {
            begin(.drift, bounds: bounds, cursor: cursor, owner: feet)
        } else if let threat {
            begin(.flee, bounds: bounds, cursor: cursor, owner: threat.point)
            refractory = threat.duck ? 1.68 : 3.5
        } else if activity != .flee && !manual && interest <= 0 && !scene.followPointer && withinReach
                    && (hover > 0.52 || wiggle > 1.9 || (pointerSpeed > 1280 && byNose)) {
            let startled = pointerSpeed > 1280 && byNose
            let reply: Activity = startled ? .flee : (wiggle > 1.9 ? .inspect : .boop)
            begin(reply, bounds: bounds, cursor: cursor, owner: cursor)
            interest = 6
            trust = limit(trust + (startled ? -0.16 : 0.25))
            hover = 0
            wiggle = 0
        } else if let cat, toy && watchedToy != cat.playID && activity != .flee && (!manual || resting) {
            watchedToy = cat.playID
            begin(.toy, bounds: bounds, cursor: cursor, owner: feet)
        } else if let cat, near, let trick = cat.antic, heardAntic != cat.playID, activity != .flee,
            cat.elapsed > 0.64 && !manual {
            heardAntic = cat.playID
            switch trick {
            case .wet, .dig:
                begin(.inspect, bounds: bounds, cursor: feet + XY(trick == .wet ? 39 : -39, 0), owner: feet)
            case .wink, .chirp, .back: begin(.display, bounds: bounds, cursor: feet, owner: feet)
            case .dream, .nod: begin(.doze, bounds: bounds, cursor: cursor, owner: feet)
            case .crab, .tail, .tumble: begin(.circle, bounds: bounds, cursor: cursor, owner: feet)
            case .peek, .tiptoe, .headbutt: begin(.tease, bounds: bounds, cursor: cursor, owner: feet)
            default: break
            }
        } else if nap && near && courting && !resting && activity != .amelia {
            begin(.doze, bounds: bounds, cursor: cursor, owner: feet)
        } else if age >= duration {
            let next: Activity
            if activity == .surface { next = .drift }
            else if airIn <= 0 { next = .surface }
            else if activity == .flee { next = .display }
            else if energy < 0.18 && !resting { next = .rest }
            else if activity == .visit && near { next = Bool.random() ? .circle : .tease }
            else if activity == .boop && trust > 0.6 { next = .bubbles }
            else if cat != nil && nextVisit <= 0 {
                next = other != nil && Bool.random() ? .amelia : (nap ? .doze : .visit)
            } else { next = chooseGame() }
            begin(next, bounds: bounds, cursor: cursor, owner: next == .amelia ? partner : feet)
        }
    }

    private struct Plan {
        let goal: XY
        let speed: Float
        let face: Float?
        let front, fan, wiggleTail, mouth, nod: Float
        let pitch: Float?
    }

    private mutating func perform(_ scene: Scene, cat: Motion?, companion: Motion?, dt: Float) -> Plan {
        let low = scene.low, high = scene.high, bounds = scene.bounds
        let cursor = scene.cursor, feet = scene.feet, nose = scene.nose
        let partner = scene.other ?? feet
        // Compose a swimming target and a gesture separately. The turn,
        // braking and tail response below always start at the previous pose.
        var goal = destination
        var speed: Float = 135
        var face: Float?
        var front: Float = 0, fan: Float = 0, wiggleTail: Float = 0
        var mouth: Float = 0, nod: Float = 0, pitchOverride: Float?
        let t = pose.time
        let nearGoal = length(scene.inside(goal) - position)
        switch activity {
        case .surface:
            goal.y = high.y
            speed = 148
            pitchOverride = -0.74
            if high.y - position.y < 13 && stage == 0 {
                destination.x = position.x
                stage = 1
                stageTime = 0
                duration = age + 1.45
            }
            if stage > 0 {
                mouth = window(stageTime, 0.27, 0.94, 0.22)
                fan = 0.35 * mouth
                nod = -0.07 * mouth
                if stageTime > 0.59 && stage == 1 {
                    stage = 2
                    airIn = 35 + 6 * sin(t)
                    water.blow(nose, radius: 3)
                }
            }
        case .forage:
            speed = 99
            if nearGoal < 17 && stage == 0 {
                stage = 1
                stageTime = 0
                duration = max(5, age + 2.1)
            }
            if stage > 0 {
                let dip = window(stageTime, 0.08, 0.67, 0.17) + window(stageTime, 1.02, 1.48, 0.16)
                goal.y -= 15 * dip
                mouth = 0.57 * dip
                pitchOverride = -0.17 + 0.23 * dip
            }
        case .rest:
            goal.y = low.y + 5
            speed = 114
            if stage == 0 && length(scene.inside(goal) - position) < 14 {
                duration = age + 4.8
                stage = 1
            }
        case .drift: speed = 43
        case .visit, .amelia, .tease, .shadow, .doze, .circle:
            let base = activity == .amelia ? partner : feet
            if abs(base.x + side * 116 - bounds.x / 2) > bounds.x / 2 - low.x {
                side = base.x < bounds.x / 2 ? 1 : -1
            }
            speed = 172
            if length(position - base) < 222 && stage == 0 {
                stageTime = 0
                stage = 1
                duration = age + (activity == .circle ? 6.6 : activity == .doze ? 7 : 4.4)
            }
            let beat = stage == 0 ? 0 : stageTime
            let invite = window(beat, 0.38, 1.43, 0.38) + window(beat, 2.12, 3.76, 0.44)
            if activity == .doze {
                goal = base + XY(side * 131, 61)
                speed = 95
            } else if activity == .tease {
                goal = base + XY(side * (164 - 79 * invite), 122 - 39 * invite)
                speed = 216
                wiggleTail = invite
            } else if activity == .circle {
                let a = beat * 1.05
                goal = base + XY(side * 170 * cos(a), 131 + 68 * abs(sin(a)))
            } else if activity == .shadow {
                goal = base + XY(side * 179, 122 + 21 * sin(beat * 1.86))
            } else if activity == .amelia {
                let tucked = (companion?.pose.lie ?? 0) > 0.7
                goal = base + XY(side * (tucked ? 135 : 146 - 48 * invite), tucked ? 63 : 115 - 27 * invite)
                fan = tucked ? 0 : 0.68 * (1 - invite)
                nod = 0.12 * invite
            } else {
                goal = base + XY(side * (108 + 10 * sin(age * 1.86)), 92 + 15 * cos(age * 1.9))
            }
            if length(goal - position) < 77 && activity != .circle { face = base.x }
        case .toy:
            if let cat, scene.toy {
                let prop = feet + XY(cat.pose.prop.x, cat.pose.prop.y) * 40
                goal = prop + XY(side * 82, 57)
                face = prop.x
                speed = 195
            } else {
                goal = feet + XY(side * 139, 135)
                duration = min(duration, age + 1.6)
            }
        case .flee:
            speed = 326
            wiggleTail = window(age, 0, 0.67, 0.16)
        case .inspect, .boop:
            // Keep the lip on the near side of the pointer and back away
            // after contact. Never capture clicks or move the system pointer.
            if (activity == .boop && stage == 0) || (activity == .inspect && interest > 0 && length(cursor - position) < 225) {
                attentionPoint = cursor
            }
            if abs(attentionPoint.x - position.x) > 80 { side = attentionPoint.x < position.x ? 1 : -1 }
            if attentionPoint.x + side * 62 < low.x { side = 1 }
            if attentionPoint.x + side * 62 > high.x { side = -1 }
            face = attentionPoint.x
            speed = activity == .inspect ? 197 : 156
            if activity == .inspect {
                let bounce = sin(5.4 * age)
                goal = attentionPoint + XY(side * (83 + 18 * bounce), 17 + 35 * cos(3.1 * age))
                fan = 0.52 * window(age, 0.2, duration, 0.54)
                wiggleTail = 0.7
            } else {
                pitchOverride = -0.37
                let tap = window(stageTime, 0.09, 0.71, 0.23)
                let retreat = stage == 0 ? 0 : ease((stageTime - 0.54) / 0.55)
                goal = attentionPoint + XY(side * (62 + 36 * retreat), 2 + 19 * retreat)
                if stage == 0 && (length(nose - attentionPoint) < 13
                    || (age > 0.8 && length(scene.inside(goal) - position) < 9)) {
                    stage = 1
                    stageTime = 0
                    duration = age + 1.7
                    favorite = position
                } else if stage > 0 {
                    mouth = 0.68 * tap
                    fan = 0.6 * retreat
                    if stage == 1 && stageTime > 0.38 {
                        stage = 2
                        water.blow(nose, radius: 4.7)
                    }
                }
            }
        case .display:
            face = scene.near ? feet.x : attentionPoint.x
            fan = window(age, 0, duration, 0.51) * (1 - 0.48 * window(age, 1.1, 1.7, 0.22))
            wiggleTail = 0.5 * fan
        case .cruise:
            goal.y += min(69, nearGoal * 0.23) * sin(1.13 * age)
            if nearGoal < 24 { duration = min(duration, age + 0.65) }
        case .eight:
            // Start the loop on arrival so a long journey can't skip it.
            goal = anchor
            if stage == 0 && length(position - anchor) < 34 {
                stage = 1
                stageTime = 0
                duration = age + 8.6
            }
            if stage > 0 {
                let a = min(2 * Float.pi, 0.78 * stageTime)
                let room = simd_min(anchor - low, high - anchor)
                goal += XY(side * min(174, room.x) * sin(a), min(71, room.y) * sin(2 * a))
                speed = 203
                fan = 0.68 * pow(abs(sin(a)), 6)
            }
        case .peek:
            front = window(age, 0.62, 3.56, 0.88)
            fan = front * (0.67 + 0.32 * cos(age * 5))
            goal.y += front * (10 + 14 * sin(age * 4))
            nod = front * 0.17 * cos(age * 5.2)
            mouth = 0.45 * window(age, 1.84, 2.32, 0.19)
            pitchOverride = -0.37
        case .sprint:
            let dash = window(stageTime, 0.35, 1.74, 0.26)
            if stageTime > 1.84 {
                stageTime = 0
                anchor = position
                side = -side
                stage += 1
            }
            let pushOff = ease((stageTime - 0.31) / 0.44)
            goal = anchor + XY(side * 269, stage == 1 ? -86 : 63) * pushOff
            speed = 72 + 231 * dash
            wiggleTail = window(stageTime, 0, 0.56, 0.14)
            fan = 0.68 * (1 - dash)
        case .bubbles:
            pitchOverride = -0.66
            face = position.x + side * 87
            let breath = stageTime.truncatingRemainder(dividingBy: 0.87)
            let puff = window(breath, 0.17, 0.72, 0.17)
            if stage < 4 && age >= 0.51 + 0.87 * Float(stage) {
                water.blow(nose, radius: stage == 2 ? 6.1 : stage == 1 ? 3.6 : 4.9)
                stage += 1
            }
            mouth = puff * window(age, 0, duration, 0.28)
            nod = -0.12 * puff
            fan = 0.45 * puff
            goal.y += 7 * puff
            speed = 36
        case .snack:
            // Let the pellet sink past the eyes. A bite only succeeds at
            // the projected lips, including when a turn delays the approach.
            if stage == 0 {
                goal = anchor
                face = position.x + side * 88
                pitchOverride = -0.41
                if length(velocity) < 21 && abs(angular) < 0.35 && abs(cos(pose.yaw)) > 0.96 {
                    side = cos(pose.yaw) > 0 ? -1 : 1
                    treat = position + XY(67 * side, 51)
                    stage = 1
                    stageTime = 0
                    duration = age + 4.3
                }
            } else if var pellet = treat {
                pellet.y -= dt * 26
                pellet.x += dt * 5 * sin(stageTime * 5)
                treat = pellet
                goal = pellet - XY(side * 62, max(0, pellet.y - position.y - 15))
                face = pellet.x
                let d = length(pellet - nose)
                pitchOverride = limit(-0.39 - (pellet.y - position.y) * 0.013, -0.74, 0.03)
                mouth = ease((22 - d) / 15)
                if d < 8 {
                    stage = 2
                    stageTime = 0
                    treat = nil
                    anchor = position
                    duration = age + 1.65
                    energy = limit(energy + 0.29)
                    favorite = position
                }
            } else {
                goal = anchor - XY(side * 16, 12)
                mouth = 0.42 * window(stageTime, 0.28, 0.71, 0.2)
                wiggleTail = window(stageTime, 0.23, 1.45, 0.41)
                fan = wiggleTail * 0.69
            }
        case .duet: break
        }
        if let d = scene.duck, ((scene.echo && !manual) || activity == .duet) && activity != .flee {
            let beat = scene.echo ? duckClock : stageTime
            let cue = window(beat.truncatingRemainder(dividingBy: 1.6), 0.13, 1.23, 0.37)
            goal = d + XY(118 * cos(beat * 1.19), 148 + 42 * cue)
            face = d.x
            speed = 199
            fan = 0.13 + 0.84 * cue
            nod = 0.16 * sin(beat * 4)
        }
        if scene.followPointer && !manual && activity != .snack && activity != .flee {
            goal = cursor + XY(cursor.x < position.x ? 64 : -64, 14)
            face = cursor.x
            speed = 188
        }
        let bob = XY(3 * sin(t * 1.3) + 2 * cos(t * 0.7), 4 * cos(t * 1.8) + 1.8 * sin(t * 0.6))
        if activity != .surface && activity != .snack && activity != .boop {
            goal += bob * (resting ? 0.18 : 1)
        }
        // When both kittens are watching, arc over their ears on the way
        // past. Steer early enough to keep the fins clear of their faces.
        if let other = scene.other, cat != nil, activity != .snack, activity != .boop {
            let nextX = position.x + velocity.x * 0.38
            for base in [feet, other] {
                let across = min(abs(nextX - base.x), abs(goal.x - base.x))
                let close = ease((178 - across) / 84)
                if base.y < position.y && base.y + 154 <= high.y {
                    goal.y += max(0, base.y + 154 - goal.y) * close
                }
            }
        }
        return Plan(goal: goal, speed: speed, face: face, front: front, fan: fan, wiggleTail: wiggleTail,
                    mouth: mouth, nod: nod, pitch: pitchOverride)
    }

    private mutating func swim(_ plan: Plan, in scene: Scene, now: Double, dt: Float) {
        let goal = plan.goal, speed = plan.speed, face = plan.face, front = plan.front
        let t = pose.time
        let gap = scene.inside(goal) - position
        let distance = length(gap)
        let dx = (distance > 96 && pointerRun != nil ? goal.x : face ?? goal.x) - position.x
        if abs(dx) > 22 { heading = dx > 0 ? -.pi : 0 }
        let dart = activity == .flee
        let still = resting && distance < 24
        let speedNow = length(velocity)
        let peekAngle = -Float.pi / 2 + 0.34 * sin(2.9 * age)
        let turn = heading + (peekAngle - heading) * front - pose.yaw
        let maxTurn: Float = dart ? 5.56 : 4.65
        let steering = limit(turn * 6.4, -maxTurn, maxTurn)
        angular += (steering - angular) * (1 - exp(-dt * (dart ? 17 : 11)))
        pose.yaw = limit(pose.yaw + angular * dt, -.pi, 0)
        let alignment = max(0.075, cos(heading - pose.yaw))
        let facing: Float = (face == nil || distance > 96) && front < 0.1 ? alignment : 1

        // The fish pushes for a few beats, then loses speed to drag.
        // Near the target the pectorals take over and the tail relaxes.
        let glide = 1 - exp(-dt * 6)
        coastClock = (coastClock + dt * (3.24 + 0.44 * sin(t * 1.3) + 0.52 * pose.effort)).truncatingRemainder(
            dividingBy: 2 * .pi)
        let burst = dart ? 1 : ease((cos(coastClock) + 0.65) * 0.85)
        let cruise = limit((distance - 20) / 77)
        let stroke = 1 - cruise * (1 - burst) * 0.48
        // Brake in advance of the side walls. Preserve motion parallel to
        // the glass so a diagonal approach becomes a gliding turn.
        let room = simd_min(position - scene.low, scene.high - position)
        let outward = velocity.x * (position.x - scene.bounds.x * 0.5) > 0
        let brakeDistance = velocity.x * velocity.x / 950
        let wall = outward && !dart ? ease((brakeDistance + 18 - room.x) / 28) : 0
        var desired = gap * (min(speed * stroke, distance * 2.5) / max(1, distance)) * facing
        desired.x *= 1 - 0.86 * wall
        let push = desired - velocity
        let braking = limit((speedNow - length(desired)) / 65)
        let thrust: Float = dart ? 1180 : 260 + burst * 174 + braking * 110
        velocity += push * min(1, thrust * dt / max(1, length(push)))
        velocity *= exp(-dt * (0.20 + 0.38 * braking))
        let next = position + velocity * dt
        position = scene.inside(next)
        if next.x != position.x { velocity.x = 0 }
        if next.y != position.y { velocity.y = 0 }
        let drive = limit(length(velocity) / 190) * (0.37 + 0.63 * burst)
        let effort = limit(drive + abs(angular) * 0.07 + limit(length(push) / 300) * 0.17)
        let acceleration = length(push) / max(1, speed)
        let sweep = limit(0.7 * acceleration + 0.48 * braking)
        pose.sweep += (sweep - pose.sweep) * (1 - exp(-dt * 9))
        pose.flutter += (plan.wiggleTail - pose.flutter) * (1 - exp(-dt * 12))
        let look = limit(((face ?? goal.x) - scene.nose.x) / 90, -1, 1)
        pose.gaze += (look * cos(pose.yaw) - pose.gaze) * (1 - exp(-dt * 15))
        let counter = limit(angular * 0.16, -0.85, 0.85)
        pose.flex += (counter - pose.flex) * (1 - exp(-dt * 15))
        pose.bank += (angular * 0.166 - pose.bank) * (1 - exp(-dt * 10))
        pose.trail += (pose.bank - pose.trail) * (1 - exp(-dt * 4.7))
        pose.brake += (braking - pose.brake) * glide
        pose.effort += (effort - pose.effort) * glide
        pose.spread += (plan.fan - pose.spread) * glide
        let level = limit(length(velocity) / 72)
        let swimmingPitch = -0.13 - 0.24 * level - limit(velocity.y * 0.004, -0.42, 0.49)
        let pitch = still ? -0.34 : (plan.pitch ?? swimmingPitch) + plan.nod
        let aim = limit(pitch + 0.025 * sin(t * 1.8), -0.83, 0.065)
        pose.pitch = JointResponse(dt, 13).follow(pose.pitch, aim, &pitchRate, speed: 3.4)
        // Keep the fin beats and gill cycle moving as he drifts to rest.
        let rest = resting ? ease((32 - distance) / 19) * (1 - ease(speedNow / 54)) : 0
        tempo += (1 - 0.65 * rest - tempo) * (1 - exp(-dt * (resting ? 4 : 9)))
        let beat = 1.86 * tempo + 14.3 * pose.effort + 18 * pose.flutter + 3 * pose.sweep
        pose.phase = (pose.phase + dt * beat).truncatingRemainder(dividingBy: 2 * .pi)
        // Preserve independent cycles through a rest, a turn and a burst.
        let paddleRate = tempo * (17.8 + 2.6 * cos(1.3 * t) + 7 * pose.brake + 5 * pose.sweep + abs(angular))
        pose.paddle = (pose.paddle + dt * paddleRate).truncatingRemainder(dividingBy: 2 * .pi)
        pose.time = (pose.time + dt * tempo).truncatingRemainder(dividingBy: 20 * .pi)
        breathing = (breathing + dt * (1.96 + 2.24 * tempo + pose.effort * 3.1)).truncatingRemainder(
            dividingBy: 2 * .pi)
        pose.breath = 0.50 + 0.48 * sin(breathing)
        pose.gulp = limit(JointResponse(dt, 33).follow(pose.gulp, plan.mouth, &gapeRate, speed: 8))
        water.draw(&pose, center: position, pellet: treat, dt: dt)
        if (length(velocity) > 75 || abs(angular) > 0.85 || pose.effort > 0.53 || pose.flutter > 0.2 || treat != nil) {
            briskUntil = now + 0.24
        }
    }
}
