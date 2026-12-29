import Foundation
#if !WINDOWS_PORT
import simd
#endif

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
    case shake = "Fluff Up and Shake"
    case peck = "Forage for Crumbs"
    case sneeze = "Tiny Sneeze"
    case stretch = "Stretch One Wing"
    case balance = "Balance on One Foot"
    case twirl = "Chase Your Tail"
    case stamp = "Puddle Stomp"
    case zoom = "Dock Zoomies"
    case yawn = "Big Yawn"
    case stroke = "Head Scritches"
    case tickle = "Tickle the Tummy"
    case nibble = "Nibble the Pointer"
    case imprint = "Follow My Pointer"
    case peek = "Peekaboo"
    case pea = "Catch a Pea"
    case ball = "Roll a Ball"
    case line = "Lead the Kittens"
    case bow = "Say Hello to a Kitten"
    case snuggle = "Nap by a Kitten"
    case echo = "Copy Finnegan’s Fins"

    case dash = "Fake a Nap and Bolt"
    case tantrum = "Throw a Tiny Tantrum"
    case victory = "Take a Victory Lap"
    case dive = "Dive Bomb the Dock"
    case swoop = "Buzz the Pointer"
    case freeze = "Play Statues"
    case toll = "Demand a Pointer Toll"
    case hurdles = "Leapfrog the Kittens"
    case tag = "Tag a Kitten and Run"
    case race = "Race Finnegan"
    case splash = "Dodge Finnegan’s Bubbles"

    var kittenGame: Bool { [.kittens, .line, .bow, .snuggle, .hurdles, .tag].contains(self) }
    var fishGame: Bool { [.fish, .echo, .race, .splash].contains(self) }

    var group: String? {
        switch self {
        case .shake, .peck, .sneeze, .stretch, .balance, .preen, .yawn: return "Little Habits"
        case .stroke, .tickle, .nibble, .sneak, .imprint, .peek, .swoop, .freeze, .toll: return "Play with the Pointer"
        case .hop, .dance, .stamp, .zoom, .twirl, .pea, .ball, .dash, .tantrum, .victory, .dive: return "Games and Tricks"
        case .line, .bow, .snuggle, .echo, .tag, .hurdles, .race, .splash: return "With Friends"
        default: return nil
        }
    }
}

struct DuckFlight {
    let feet: CGPoint
    let yaw: Float
    var bill: Float = 0
    var gulp: Float = 0
}

struct Ducky {
    private var onErrand = false
    var freeForMischief: Bool {
        !onErrand && !blade && pending == nil && trick != .nap && !trick.kittenGame
            && !trick.fishGame && (age < 0 || age >= duration - 0.5)
    }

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
    private var touchZone = 0
    private var pointerLast: CGPoint?
    private var curiousIn: Float = 0
    private var recent: [DuckTrick] = []
    private var pending: DuckTrick?
    private var chaseSide: CGFloat = 0
    private var lineup: CGFloat = 0
    private var liningUp = false
    private var passOver = false
    private var walk = DuckWalk()
    private var turnRate: Float = 0
    private var neckRate = V.zero
    private var pivotRate: Float = 0
    private var wingRate: Float = 0
    private var wagPhase: Float = 0
    private var climbRate: CGFloat = 0

    private var landing = Landing()
    private var briskUntil: Double = 0
    var brisk: Bool { (last ?? 0) < briskUntil }

    var chasing: Bool { trick.kittenGame && age >= 0 && age < duration - 0.6 }
    var playingWithFish: Bool { (trick == .echo || trick == .splash) && age >= 0 && age < duration - 0.5 }
    var greeting: CGFloat {
        guard chasing, trick == .bow || trick == .snuggle else { return 0 }
        return CGFloat(window(age, 0, duration - 0.6, 0.48))
    }
    var sayingHello: Bool { trick == .bow }
    private(set) var quacking = false
    var swimmingAfterFish: Bool { (trick == .fish || trick == .race) && age >= 0 && age < duration - 0.6 }
    var quiet: Bool {
        (trick == .nap || trick == .snuggle && pose.crouch > 0.96)
            && age > 1 && age < duration - 1 && height < 1 && abs(velocity) < 1
    }

    mutating func request(_ action: DuckTrick) { pending = action }

    private mutating func begin(_ next: DuckTrick, left: CGFloat, right: CGFloat, manual: Bool) {
        trick = next
        recent.append(next)
        if recent.count > 5 { recent.removeFirst() }
        curiousIn = manual ? 2.2 : 0.65
        age = 0
        chaseSide = 0
        liningUp = false
        blade = next == .parade || (next == .kittens || next == .fish) && (manual || Bool.random())
        if blade || next == .kittens || next == .fish { cooldown = Float.random(in: 43...82) }
        if next.kittenGame || next.fishGame { cooldown = max(31, cooldown) }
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
        case .shake, .balance, .twirl, .stamp, .pea: duration = 3.36
        case .peck, .stretch, .yawn, .peek, .ball: duration = 4.42
        case .tickle, .stroke, .sneeze: duration = 2.83
        case .nibble, .echo, .bow: duration = 6.2
        case .imprint, .snuggle: duration = 12
        case .dash, .tantrum, .victory, .dive, .swoop, .freeze, .toll, .hurdles, .tag, .race, .splash:
            chaseSide = towardsRight ? 1 : -1
            destination = end
            duration = next == .tantrum ? 4.1 : next == .dash ? 6.8 : next == .victory ? 14 : 10.6
        case .line, .zoom:
            chaseSide = towardsRight ? 1 : -1
            destination = end
            liningUp = next == .line
            duration = liningUp ? 12 : 5.2
        }
    }

    mutating func step(now: Double, frame: CGRect, scale s: CGFloat, pointer: CGPoint,
                       touched: Bool, caldas: CGPoint?, amelia: CGPoint?, fish: CGPoint?,
                       canChase: Bool, reduced: Bool, finSpread: Float = 0, kittenSleeping: Bool = false, errand: DuckFlight? = nil) {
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
            walk = DuckWalk()
            landing = Landing()
            briskUntil = 0
            turnRate = 0
            neckRate = .zero
            pivotRate = 0
            wingRate = 0
            climbRate = 0
            velocity = 0
            height = 0
            passOver = false
            destination = feet.x
        }
        if onErrand != (errand != nil) {
            onErrand = errand != nil
            if onErrand { pending = .imprint }
            else if pending == nil { pending = .waddle }
        }
        if reduced {
            passOver = false
            pose = DuckPose()
            quacking = false
            walk = DuckWalk()
            landing = Landing()
            briskUntil = 0
            turnRate = 0
            neckRate = .zero
            pivotRate = 0
            wingRate = 0
            climbRate = 0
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
        if onErrand { age = min(age, 1.5) }
        cooldown -= h
        blinkIn -= h
        if blinkIn < -0.19 { blinkIn = Float.random(in: 1.6...4.8) }
        curiousIn -= h
        let relative = CGPoint(x: (pointer.x - feet.x) / s, y: (pointer.y - feet.y) / s)
        let near = !onErrand && hypot(relative.x, relative.y - 48) < 48
        let zone = relative.y > 71 ? 1 : relative.y > 45 ? 2 : 3
        let travelSinceLast = pointerLast.map { hypot(pointer.x - $0.x, pointer.y - $0.y) / s } ?? 0
        pointerLast = pointer
        if pending == nil && touched && near && (!lastTap || touchZone != zone && curiousIn <= 0) {
            pending = zone == 1 ? .stroke : zone == 2 ? .nibble : .tickle
        }
        if near && !touched && curiousIn <= 0 && pending == nil && !chasing && !blade {
            if travelSinceLast > 24 && trick == .nap { pending = .shake }
            if travelSinceLast > 36 && age < 0 { pending = .peek }
        }
        lastTap = touched && near
        if lastTap { touchZone = zone }
        if let command = pending {
            pending = nil
            begin(command, left: left, right: right, manual: true)
        } else if age >= duration {
            var choices: [DuckTrick] = [
                .waddle, .waddle, .squeak, .preen, .hop, .dance, .nap, .shake, .peck, .stretch, .sneeze,
                .balance, .twirl, .stamp, .yawn, .pea, .ball, .zoom, .dash, .tantrum, .victory, .dive,
            ]
            if frame.contains(pointer) { choices += [.sneak, .peek, .imprint, .freeze, .toll, .swoop] }
            if near { choices += [.nibble, .squeak] }
            if trick == .yawn { choices += [.nap, .nap, .nap, .nap] }
            if kittenSleeping && !kittens.isEmpty { choices += [.nap, .preen, .yawn] }
            if cooldown <= 0 {
                choices.append(.parade)
                if canChase && !kittens.isEmpty {
                    choices += kittenSleeping ? [.snuggle, .snuggle] : [.kittens, .kittens, .line, .bow, .snuggle, .hurdles, .tag]
                }
                if fish != nil { choices += [.fish, .echo, .splash, .race] }
            }
            choices.removeAll { recent.contains($0) }
            begin(choices.randomElement() ?? .waddle, left: left, right: right, manual: false)
            age = -Float.random(in: 0.9...3.4)
        }
        if (chasing && (kittens.isEmpty || !canChase)) || (trick.fishGame && fish == nil) {
            begin(.squeak, left: left, right: right, manual: false)
        }
        let t = max(0, age)
        let active: Float = onErrand ? 1 : window(t, 0, duration, 0.44)
        var goal = feet.x
        var altitude: CGFloat = 0
        var speed: CGFloat = 0
        var glance: Float = 0, pitch: Float = 0, tilt: Float = 0, lean: Float = 0
        var bill: Float = 0, flap: Float = 0, jump: Float = 0, crouch: Float = 0, eyes: Float = 0
        var fluff: Float = 0, reach: Float = 0, spread: Float = 0, balance: Float = 0
        var prop: Float = 0, propX: Float = 0, propY: Float = 0, spin: Float = 0
        var watch = pointer
        let bob = sin(t * 7.6)
        var tongue: Float = 0, swallow: Float = 0, peaDepth: Float = 0
        // The sound peaks early. Let the jaw glide closed after the attack.
        func syllable(_ start: Float, _ rise: Float, _ fall: Float) -> Float {
            let elapsed = t - start
            return ease(elapsed / rise) * (1 - ease((elapsed - rise) / fall))
        }
        let first = syllable(0.29, 0.081, 0.245)
        let second = syllable(0.735, 0.105, 0.315)
        let quack = 0.66 * first + 0.86 * second
        switch trick {
        case .waddle, .parade:
            goal = destination
            speed = trick == .parade ? 145 : 100
            pitch = trick == .parade ? 0.15 : 0.02
            tilt = 0.06 * bob
        case .squeak:
            bill = quack
            pitch = 0.12 * first + 0.19 * second - 0.062 * syllable(0.13, 0.12, 0.15)
            tilt = sin(t * 3.4) * 0.17
            flap = 0.37 * quack
            tongue = 0.46 * first + 0.72 * second
            swallow = 0.4 * syllable(1.15, 0.13, 0.21)
        case .hop:
            for start: Float in [0.15, 0.87, 1.49] {
                let u = limit((t - start - 0.17) / 0.39)
                let arc = 4 * u * (1 - u)
                jump += arc * (start < 0.3 ? 19 : 15)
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
            let comb = max(0, sin(15.4 * t + 0.31 * bob))
            bill = clean * (0.08 + 0.23 * comb)
            tongue = comb * 0.46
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
        case .shake:
            let rattle = window(t, 0.45, 2.14, 0.4)
            fluff = window(t, 0.09, 2.8, 0.64)
            crouch = 0.42 * window(t, 0, 0.64, 0.25)
            tilt = rattle * 0.29 * sin(26 * t)
            glance = rattle * 0.52 * sin(23 * t)
            flap = rattle * (0.35 + 0.23 * cos(23 * t))
            eyes = rattle
        case .peck:
            for start: Float in [0.31, 1.16, 1.63, 3.02] {
                let dip = window(t, start, start + 0.47, 0.205)
                reach += dip
                pitch -= dip * 1.16
                crouch += 0.93 * dip
                bill += 0.41 * syllable(start + 0.035, 0.115, 0.135)
                tongue += 0.62 * syllable(start + 0.1, 0.081, 0.12)
                swallow += 0.57 * syllable(start + 0.29, 0.12, 0.23)
            }
            lean = 0.78 * reach
            glance = 0.23 * cos(t * 3.8)
        case .sneeze:
            let intake = window(t, 0.16, 1.16, 0.35)
            let sneeze = window(t, 1, 1.43, 0.14)
            pitch = 0.52 * intake - 0.78 * sneeze
            bill = 0.16 * intake + 0.79 * sneeze
            tongue = -0.45 * intake + 0.72 * sneeze
            eyes = window(t, 0.9, 1.64, 0.13)
            crouch = sneeze
            flap = window(t, 1.02, 1.9, 0.24) * 0.58
            fluff = window(t, 1, 2.1, 0.27)
            tilt = 0.18 * window(t, 1.61, 2.48, 0.22)
        case .stretch, .balance:
            let side = trick == .stretch ? Float(-1) : 1
            let hold = window(t, 0.48, duration - 0.53, 0.56)
            balance = side * hold
            spread = side * hold * (trick == .stretch ? 0.67 : 0.22)
            flap = abs(spread) + hold * 0.12 * (1 + cos(t * 7.1))
            tilt = -side * hold * 0.23
            pitch = 0.22 * hold
            eyes = trick == .stretch ? hold : 0
            if trick == .balance { tilt += sin(t * 9) * hold * 0.14 }
        case .twirl:
            balance = sin(17 * t) * window(t, 0.32, 2.25, 0.24) * 0.5
            spin = 2 * .pi * ease((t - 0.36) / 1.79)
            glance = window(t, 0.04, 2.1, 0.37) * 1.08
            flap = 0.45 * window(t, 0.4, 2.25, 0.35)
            lean = 0.64 * flap
            tilt = -0.28 * window(t, 2.1, 3.23, 0.43)
        case .stamp:
            balance = sin(t * 14.4) * window(t, 0.26, 2.83, 0.24) * 0.77
            pitch = -0.45
            flap = 0.48 + 0.18 * bob
            fluff = 0.61 * abs(balance)
            crouch = 0.3 * (1 - abs(balance))
        case .zoom:
            if abs(destination - feet.x) < 54 * s && t < duration - 0.95 {
                destination = destination < frame.midX ? right : left
            }
            goal = destination
            speed = 268
            lean = 0.95
            flap = 0.35 + 0.22 * sin(17 * t)
            bill = 0.28
        case .yawn:
            let breath = ease((t - 0.44) / 1.19) * (1 - ease((t - 2.12) / 0.67))
            let relax = syllable(2.59, 0.29, 0.63)
            bill = breath * (0.93 + 0.07 * cos(5.3 * (t - 1.91))) + 0.055 * relax
            eyes = window(t, 0.39, 3.28, 0.59)
            pitch = 0.29 * breath - 0.13 - 0.13 * relax
            flap = 0.44 * window(t, 1.19, 3.22, 0.79)
            crouch = 0.52 * (1 - breath)
            tongue = 0.94 * syllable(1.18, 0.83, 0.47) - 0.48 * relax
            swallow = syllable(2.66, 0.17, 0.38)
        case .stroke:
            eyes = window(t, 0.25, duration - 0.28, 0.31)
            tilt = limit(Float((feet.x - pointer.x) / s) / 75, -0.31, 0.31) + 0.08 * bob
            pitch = 0.19 + 0.06 * cos(t * 5)
            crouch = 0.38
            fluff = 0.65
        case .tickle:
            let giggle = window(t, 0.14, 2.45, 0.27)
            eyes = giggle
            bill = giggle * (0.45 + 0.34 * sin(15 * t))
            flap = giggle * (0.69 + 0.25 * sin(20 * t))
            crouch = giggle * abs(bob) * 0.64
            tilt = 0.17 * bob
            fluff = giggle
        case .imprint, .nibble:
            let follow = trick == .imprint
            let gap: CGFloat = follow ? 41 : 23
            let dx = (pointer.x - feet.x) / s
            goal = feet.x + (dx < 0 ? -1 : 1) * max(0, abs(dx) - gap) * s
            speed = follow ? 175 : 212
            let close = ease(Float(1 - max(0, abs(dx) - gap) / 55))
            let look = limit(Float((pointer.y - feet.y) / s - 62) / 66, -0.66, 0.55)
            pitch = close * look
            if follow {
                tilt = 0.22 * close * sin(t * 3.2)
                flap = 0.19 * (1 - close)
                bill = close * 0.42 * window(t, 2.27, 2.57, 0.1)
            } else {
                altitude = max(0, (pointer.y - ground) / s - 55)
                let dy = Float((pointer.y - feet.y) / s - 55)
                let contact = close * (1 - ease((abs(dy) - 14) / 30))
                let cycle = t.truncatingRemainder(dividingBy: 1.41)
                func nip(_ at: Float) -> Float {
                    window(cycle, at, at + 0.26, 0.118)
                }
                let nipPair = nip(0.09) + 0.73 * nip(0.38) + 0.86 * nip(0.93)
                reach = contact * (0.09 + 0.09 * nipPair)
                bill = contact * 0.49 * nipPair
                tongue = contact * 0.78 * nipPair
                glance = limit(Float(dx / 51), -0.66, 0.66) * close
                pitch = close * limit(dy / 54, -0.61, 0.56) + reach * 0.36
            }
        case .peek:
            let hide = window(t, 0.32, 1.53, 0.31) + window(t, 2.1, 3.24, 0.34)
            crouch = hide
            eyes = hide
            pitch = -0.47 * hide
            fluff = hide
            tilt = hide * -0.2 + (1 - hide) * 0.21
            flap = 0.84 * window(t, 3.1, 3.96, 0.26)
            bill = window(t, 3.29, 3.62, 0.12)
            jump = 15 * window(t, 3.19, 3.71, 0.25)
        case .pea:
            let toss = limit((t - 0.84) / 1.02)
            let catchPea = ease((t - 1.86) / 0.19)
            let gulp = syllable(2.07, 0.21, 0.39)
            pitch = -0.1 + 0.33 * syllable(0.72, 0.38, 0.88) + 0.44 * gulp
            bill = ease((t - 1.43) / 0.23) * (1 - ease((t - 1.98) / 0.17))
            eyes = window(t, 2.02, 2.53, 0.16)
            tongue = -0.47 * bill + 0.79 * syllable(1.94, 0.12, 0.12)
            swallow = syllable(2.08, 0.19, 0.28)
            flap = 0.32 * sin(.pi * toss)
            // Bring the pea around the tip before drawing it back over the tongue.
            prop = ease((t - 0.01) / 0.165) * (1 - ease((t - 1.98) / 0.09))
            peaDepth = 36.7 + 9.4 * ease(toss * 1.52) - 15.6 * catchPea
            propY = -0.71 + 22 * 4 * toss * (1 - toss) - 8.9 * toss + 1.33 * catchPea
            propX = 6.7 * sin(.pi * toss)
        case .ball:
            let nudge = window(t, 0.43, 1.12, 0.3)
            crouch = 0.86 * nudge
            reach = nudge
            pitch = -0.89 * nudge
            glance = 0.48 * nudge
            let roll = ease((t - 0.81) / 1.08) - ease((t - 2.16) / 1.56)
            prop = -window(t, 0, duration, 0.27)
            propX = 24 + 35 * roll
            propY = max(0, sin(roll * .pi * 3)) * 6 * (1 - roll)
            glance += 0.76 * roll
            pitch -= 0.37 * roll
            jump = 14 * window(t, 3.37, 3.98, 0.29)
            flap = jump / 24
        case .dash:
            let fake = window(t, 0, 2.4, 0.46)
            crouch = 0.83 * fake
            eyes = fake * (1 - 0.85 * syllable(1.33, 0.18, 0.27))
            tilt = 0.44 * fake
            speed = 273 * CGFloat(ease((t - 2.21) / 0.22))
            goal = destination
            jump = 36 * syllable(2.24, 0.32, 0.41)
            bill = syllable(2.35, 0.08, 0.42)
            flap = 0.7 * window(t, 2.27, 4.12, 0.4)
        case .tantrum:
            let stomp = window(t, 0.83, 2.77, 0.26)
            let beat = sin((t - 0.83) * 12)
            balance = stomp * beat
            jump = 9 * stomp * abs(beat)
            flap = stomp * (0.69 + 0.29 * bob)
            bill = quack + stomp * (0.5 + 0.35 * beat)
            fluff = 0.82 * active
            crouch = 0.81 * window(t, 2.72, 4, 0.28)
            tilt = 0.42 * crouch
            eyes = crouch
        case .victory, .dive:
            let lap = trick == .victory
            let cycle = t / (lap ? 6.7 : 4.9)
            let turn = CGFloat(cos(cycle * .pi))
            goal = frame.midX + (right - left) * 0.48 * chaseSide * turn
            speed = lap ? 258 : 208
            let wave = lap ? 0.48 + 0.4 * sin(2 * .pi * cycle) : window(cycle.truncatingRemainder(dividingBy: 1), 0, 0.74, 0.24)
            altitude = max(0, frame.height / s - 131) * CGFloat(wave)
            tilt = 0.34 * Float(chaseSide * turn)
            spread = 0.74
            pitch = limit(Float(altitude - height) / 240, -0.57, 0.42)
            bill = lap ? quack : 0.75 * max(0, -pitch)
        case .swoop, .toll, .freeze:
            let side: CGFloat = relative.x < 0 ? -1 : 1
            let close = hypot(relative.x, relative.y - 55) < 144
            goal = pointer.x - side * 58 * s
            altitude = max(0, (pointer.y - ground) / s - 55)
            speed = 188
            if trick == .swoop {
                let flyBy = sin(1.75 * t)
                goal = pointer.x + 194 * s * CGFloat(flyBy)
                altitude += CGFloat(83 * abs(flyBy))
                tilt = -0.31 * flyBy
                bill = 0.7 * max(0, 1 - abs(flyBy) * 4)
                speed = 273
            } else if trick == .freeze {
                if travelSinceLast > 2 { curiousIn = 0.62 }
                let caught = ease(curiousIn * 4)
                speed *= CGFloat(1 - caught)
                if caught > 0.5 { altitude = height }
                spread = 0.92 * caught
                eyes = caught * (0.58 + 0.41 * bob)
                tilt = 0.37 * caught
                crouch = 0.49 * (1 - caught)
            } else {
                let demand = max(0, sin(t * 4.6))
                reach = close ? demand : 0
                flap = close ? 0.83 : 0.2
                bill = close ? 0.91 * demand : quack
                pitch = -0.36 * reach
                tilt = 0.29 * sin(t * 3)
            }
        case .hurdles, .tag:
            let tag = trick == .tag
            let bolt = tag && t > 4.2
            if let friend = kittens.min(by: { abs($0.x - feet.x) < abs($1.x - feet.x) }) {
                watch = friend
                let gap = abs(friend.x - feet.x) / s
                if tag && !bolt {
                    goal = friend.x + (feet.x < friend.x ? -129 : 129) * s
                    speed = 183
                    reach = gap < 154 ? 0.87 * max(0, bob) : 0
                    bill = reach
                    pitch = -0.22 * reach
                    crouch = 0.42
                } else {
                    if bolt && !liningUp {
                        chaseSide = feet.x < friend.x ? -1 : 1
                        liningUp = true
                    }
                    if feet.x < left + 9 * s { chaseSide = 1 }
                    if feet.x > right - 9 * s { chaseSide = -1 }
                    goal = chaseSide > 0 ? right : left
                    altitude = max(0, (friend.y - ground) / s + 193) * max(0, min(1, (286 - gap) / 122))
                    speed = 256
                    glance = -Float(chaseSide) * 0.74
                    flap = altitude > 0 ? 0.84 : 0.24
                    bill = 0.72 * syllable(4.28, 0.1, 0.42)
                }
            }
        case .race, .splash:
            if let fish {
                watch = fish
                let race = trick == .race
                let dodge = Float(sin(t * 3.5))
                goal = fish.x + s * (race ? chaseSide * 166 : CGFloat(dodge) * 101)
                altitude = max(0, (fish.y - ground) / s - (race ? 151 : 206 - 51 * CGFloat(finSpread)))
                speed = race ? 273 : 201
                tilt = race ? 0.22 * bob : -0.41 * dodge
                pitch = 0.36
                flap = race ? 0.44 : finSpread
                bill = race ? quack : max(0, dodge) * finSpread
                eyes = race ? 0 : max(0, finSpread - 0.69) * 3
            }
        case .line:
            let room = min((right - left) * 0.78, (kittens.count > 1 ? 444 : 246) * s)
            lineup = chaseSide > 0 ? left + room : right - room
            if liningUp {
                altitude = 153
                speed = 199
                goal = lineup
                let ready = kittens.allSatisfy { (lineup - $0.x) * chaseSide > 125 * s }
                if abs(feet.x - goal) < 12 * s && t > 1 && (ready || t > 5) {
                    liningUp = false
                    duration = t + 5.5
                }
            } else {
                speed = height > 12 ? 40 : 126
                goal = destination
            }
            let check = window(t, 0.11, 1.13, 0.49) + window(t, 3.34, 4.4, 0.42)
            glance = -Float(chaseSide) * 1.22 * check
            bill = quack
            flap = 0.15 + 0.16 * bob
        case .bow, .snuggle:
            if let friend = kittens.min(by: { abs($0.x - feet.x) < abs($1.x - feet.x) }) {
                watch = friend
                let dx = friend.x - feet.x
                let near = ease(Float(1 - max(0, abs(dx) / s - 134) / 48))
                let side: CGFloat = dx > 0 ? 1 : -1
                let floor = Perch.floor(frame, s)
                let sameSide = kittens.filter { ($0.x - feet.x) * side > 0 }.count
                let gap: CGFloat = sameSide > 1 ? 334 : 134
                let approach = feet.x + side * max(0, abs(dx) - 134 * s)
                // Leave room for a second kitten to settle between us and the edge.
                goal = side > 0 ? min(approach, floor.right - gap * s) : max(approach, floor.left + gap * s)
                if kittens.count > sameSide {
                    goal = min(floor.right - 134 * s, max(floor.left + 134 * s, goal))
                }
                speed = 129
                let nod = max(0, sin((t - 0.32) * 4.1)) * near
                if trick == .snuggle {
                    eyes = near
                    crouch = near
                    tilt = 0.31 * near
                    pitch = -0.32 * near
                } else {
                    pitch = -0.43 * nod
                    crouch = 0.58 * nod
                    eyes = nod
                    flap = 0.35 * nod
                    bill = 0.49 * nod
                }
                glance = (dx > 0 ? 1 : -1) * 0.59 * near
            }
        case .echo:
            if let fish {
                watch = fish
                let dx = (fish.x - feet.x) / s
                pitch = 0.32
                glance = limit(Float(dx / 124), -0.66, 0.66)
                tilt = 0.11 * sin(t * 5)
                flap = 0.19 + 0.62 * finSpread + 0.14 * sin(t * 11)
                fluff = 0.42 * finSpread
            }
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

        if let errand {
            flap = 0
            goal = errand.feet.x
            speed = max(265, frame.width / (5 * s))
            altitude = (errand.feet.y - ground) / s
            glance = 0
            pitch = 0.27 * errand.gulp
            tilt = -0.11 * errand.gulp
            bill = errand.bill
            swallow = errand.gulp
            eyes = errand.gulp
            tongue = 0.36 * bill
        }
        // A detour during a pickup would pull the bill off the pointer.
        let onPath = onErrand ? [] : kittens.filter { $0.y < ground + 108 * s }
        let space = onPath.map { abs($0.x - feet.x) / s }.min() ?? 1000
        if trick == .kittens || trick == .line { passOver = false }
        if space < 113 && !passOver && trick != .kittens && trick != .line {
            passOver = true
            if abs(goal - feet.x) < 75 * s || abs(velocity) < 30 {
                heading = feet.x < frame.midX ? 1 : -1
            }
        }
        if space > (trick == .bow || trick == .snuggle ? 124 : 137) { passOver = false }
        if passOver {
            altitude = max(altitude, 153)
            if !swimmingAfterFish && trick != .hurdles && trick != .tag && trick != .bow && trick != .snuggle {
                if heading > 0 && feet.x > right - 10 * s { heading = -1 }
                if heading < 0 && feet.x < left + 10 * s { heading = 1 }
                goal = feet.x + heading * 160 * s
                speed = 187
            }
        }
        let travel: CGFloat = onErrand ? 1 : CGFloat(window(t, blade ? 0.48 : 0.02, duration - 0.13, 0.39))
        if !passOver { speed *= travel }
        let delta = (min(right, max(left, goal)) - feet.x) / s
        let desired = (delta < 0 ? -1.0 : 1.0) * min(speed, sqrt(2 * 554 * abs(delta)))
        velocity += min(554 * dt, max(-554 * dt, desired - velocity))
        if onErrand && abs(delta) <= abs(velocity * dt) + 0.15 && velocity * delta >= 0 {
            velocity = 0
            feet.x = min(right, max(left, goal))
        }
        if !passOver && abs(velocity) > 4 { heading = velocity > 0 ? 1 : -1 }
        let before = feet.x
        feet.x = min(right, max(left, before + velocity * dt * s))
        let targetHeight = min(max(0, frame.height / s - 125), altitude * (passOver ? 1 : travel))
        // Accelerate into a flutter and flare before landing. The bill
        // still needs to track the exact pickup path during pointer games.
        let gap = targetHeight - height
        let desiredClimb = min(448, max(-308, gap * 9))
        let thrust = (gap > 0 ? 3400.0 : 2160.0) * dt
        climbRate += min(thrust, max(-thrust, desiredClimb - climbRate))
        if onErrand {
            height += min(448 * dt, max(-308 * dt, gap * (1 - exp(-dt * 8))))
            climbRate = 0
        } else if abs(gap) <= abs(climbRate * dt) && gap * climbRate >= 0 {
            height = targetHeight
            climbRate = 0
        } else {
            height = min(max(0, frame.height / s - 125), max(0, height + climbRate * dt))
        }
        feet.y = ground + height * s
        let flight = ease(Float(height / 28))
        let walking = ease(Float(abs(velocity) / 72))
        let facing = errand?.yaw ?? ((velocity >= 0 ? Float(1) : -1) * walking * (blade ? 0.82 : 1.29))
        let looking = limit(Float((watch.x - feet.x) / (s * 280)), -1, 1)
        let up = limit(Float((watch.y - feet.y - 54 * s) / (s * 500)), -1, 1)
        if !onErrand && ![.preen, .nap, .snuggle, .ball, .pea, .peck, .twirl, .stroke, .bow, .nibble].contains(trick) {
            glance += looking * (0.42 - 0.29 * walking)
            pitch += up * 0.16
        }
        func blend(_ old: Float, _ new: Float, _ rate: Float = 12) -> Float {
            old + (new - old) * (1 - exp(-h * rate))
        }
        pose.time += h
        if pose.time > 3600 { pose.time -= 2 * .pi * 550 }
        pose.height = Float(height)
        pose.fluff = blend(pose.fluff, fluff * active, 15)
        pose.reach = blend(pose.reach, reach * active, 24)
        pose.spread = blend(pose.spread, spread * active, 16)
        pose.balance = blend(pose.balance, balance * active, 20)
        if prop == 0 || prop * pose.prop < 0 {
            pose.prop = max(0, abs(pose.prop) - 9 * h) * (pose.prop < 0 ? -1 : 1)
        } else {
            pose.prop = prop
            pose.propX = propX
            pose.propY = propY
            pose.peaDepth = peaDepth
        }
        let body = JointResponse(h, 16)
        let offset = angleDifference(spin, pose.spin)
        let pivot = body.follow(pose.spin, pose.spin + offset, &pivotRate, speed: 7)
        pose.spin = angleDifference(pivot, 0)
        pose.yaw = body.follow(pose.yaw, facing, &turnRate, speed: 7.5)
        let neck = JointResponse(h, 26).follow(
            V(pose.glance, pose.pitch, pose.tilt), V(glance, pitch, tilt) * active, &neckRate, speed: 9)
        pose.glance = neck.x
        pose.pitch = neck.y
        pose.tilt = neck.z
        pose.blink = max(window(blinkIn, -0.18, 0, 0.08), eyes * active, pose.blink - 10 * h)
        let targetBill = limit(bill * active)
        pose.bill = blend(pose.bill, targetBill, targetBill > pose.bill ? 35 : 25)
        pose.tongue = blend(pose.tongue, tongue * active, 18)
        pose.swallow = blend(pose.swallow, swallow * active, 17)
        let silent = trick == .preen || trick == .pea || trick == .nibble || trick == .yawn || trick == .peck
        quacking = !onErrand && !silent && targetBill > (quacking ? 0.14 : 0.32)
        pose.stride = blend(pose.stride, walking * (1 - flight))
        let stroke = max(flap * active, flight * (0.71 + 0.29 * sin(25 * pose.time)))
        pose.flap = JointResponse(h, 39).follow(pose.flap, stroke, &wingRate, speed: 14)
        pose.crouch = blend(pose.crouch, crouch * active * (1 - flight), 23)
        pose.jump = landing.follow(pose.jump, jump, dt: h, gravity: 1150)
        pose.carry = blend(pose.carry, blade ? active : 0, 18)
        wagPhase += h * (6 + (trick == .dance ? 10 * active : 0))
        wagPhase.formTruncatingRemainder(dividingBy: 2 * .pi)
        let wag = sin(wagPhase) * (0.34 + walking * 0.65)
        pose.wag = blend(pose.wag, wag, 21)
        pose.lean = blend(pose.lean, lean * active + walking * 0.34)
        walk.advance(&pose, dx: Float((feet.x - before) / s), dt: h, lift: max(flight, ease(pose.jump / 9)))
        if abs(velocity) > 48 || abs(climbRate) > 35 || abs(turnRate) + abs(pivotRate) > 0.9
            || pose.jump > 0.1 || abs(wingRate) > 1.2 || quacking {
            briskUntil = now + 0.24
        }
        pose.tuft = blend(pose.tuft, -pose.tilt * 6 + sin(pose.step - 0.43) * pose.stride, 10)
    }

    func escape(for kitten: CGPoint, other: CGPoint?, floor: Perch) -> MeetingPoint? {
        guard chasing, age > 0.35 else { return nil }
        if trick == .hurdles || trick == .tag {
            let side: CGFloat = kitten.x < (other?.x ?? floor.right) ? -1 : 1
            let center = (floor.left + floor.right) / 2
            let watch: Float = feet.x > kitten.x ? 1 : -1
            let base = other == nil ? center : center + side * min(172 * scale, (floor.right - floor.left) / 3)
            let chase = trick == .tag && age > 4.55
            let target = chase ? feet.x - 153 * scale * chaseSide : trick == .tag ? kitten.x : base
            let lane = other == nil ? target : center + side * max(96 * scale, (target - center) * side)
            return MeetingPoint(ledge: floor, x: floor.clamp(lane), speed: chase ? 229 : 112, facing: watch)
        }
        if trick == .line {
            let behind = other.map { ($0.x - kitten.x) * chaseSide > 0 } ?? false
            let gap: CGFloat = behind ? 343 : 150
            let anchor = liningUp ? lineup : feet.x
            let x = floor.clamp(anchor - gap * scale * chaseSide)
            return MeetingPoint(ledge: floor, x: x, speed: liningUp ? 212 : 158, facing: Float(chaseSide))
        }
        if trick == .bow || trick == .snuggle {
            let side: CGFloat = kitten.x < feet.x ? -1 : 1
            let closest = other.map { abs($0.x - feet.x) < abs(kitten.x - feet.x) } ?? false
            let same = other.map { ($0.x - feet.x) * side > 0 } ?? false
            let gap: CGFloat = same && closest ? 334 : 134
            let target = feet.x + gap * scale * side
            let reserve: CGFloat = same && !closest ? 200 * scale : 0
            let x = side > 0 ? min(floor.right - reserve, target) : max(floor.left + reserve, target)
            return MeetingPoint(ledge: floor, x: floor.clamp(x), speed: 108, facing: Float(-side))
        }
        guard age > 0.62, chaseSide != 0 else { return nil }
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

// Ankle positions stay in the ground plane while the body moves past them.
// Only the swinging foot gets a new landing point, even during a turn.
private struct DuckWalk {
    private var left = SIMD2<Float>(-10.9, -3), right = SIMD2<Float>(10.9, -3)
    private var swing: Float = 1
    private var age: Float = 0, duration: Float = 0
    private var launch = SIMD2<Float>.zero
    private var settle: Float = 0

    mutating func advance(_ pose: inout DuckPose, dx: Float, dt: Float, lift: Float) {
        let heading = pose.yaw + pose.spin
        let sn = sin(heading), cs = cos(heading)
        func home(_ side: Float) -> SIMD2<Float> {
            SIMD2(10.9 * side * cs - 3 * sn, -10.9 * side * sn - 3 * cs)
        }
        let speed = dx / max(0.001, dt)
        let fast = ease((abs(speed) - 70) / 137)
        let moving = abs(speed) > 4
        left.x -= dx
        right.x -= dx
        launch.x -= dx
        settle -= dt
        if lift > 0.4 {
            left = home(-1)
            right = home(1)
            duration = 0
            settle = 0
        }
        if duration == 0 && settle <= 0 && lift < 0.4 {
            let dl = simd_length(left - home(-1))
            let dr = simd_length(right - home(1))
            if moving || max(dl, dr) > 1.75 {
                if !moving { swing = dl > dr ? -1 : 1 }
                age = 0
                duration = moving ? 0.181 - 0.072 * fast : 0.127
                launch = swing < 0 ? left : right
            }
        }

        var arc: Float = 0, toe: Float = 0
        if duration > 0 {
            age = min(age + dt, duration)
            let t = age / duration
            arc = sin(.pi * t)
            let forward = limit(speed * (1.59 * duration - age), -18, 18)
            let aim = home(swing) + SIMD2(forward, -1.7 * arc)
            let foot = launch + (aim - launch) * ease(t) + SIMD2(cs, -sn) * (swing * 2.7 * arc)
            if swing < 0 { left = foot } else { right = foot }
            toe = 0.43 * sin(2 * .pi * t) * arc
            if age >= duration {
                arc = 0
                toe = 0
                duration = 0
                swing = -swing
                settle = moving ? 0.029 - 0.024 * fast : 0.046
            }
        }
        let rise = arc * (6.4 + 2.4 * fast)
        func local(_ p: SIMD2<Float>, side: Float) -> SIMD4<Float> {
            SIMD4(p.x * sn + p.y * cs + 3, side == swing ? rise : 0,
                  side == swing ? toe : 0, p.x * cs - p.y * sn - side * 10.9)
        }
        let l = local(left, side: -1), r = local(right, side: 1)
        (pose.leftZ, pose.leftY, pose.leftToe, pose.leftX) = (l.x, l.y, l.z, l.w)
        (pose.rightZ, pose.rightY, pose.rightToe, pose.rightX) = (r.x, r.y, r.z, r.w)
        // Sway and tuft follow the foot that actually took the step.
        pose.step = (swing > 0 ? 0 : .pi) + (duration > 0 ? .pi * age / duration : 0)
        let weight = -swing * arc * (1 - lift)
        let response = 1 - exp(-dt * 24)
        pose.shift += (weight * (3.4 - fast) - pose.shift) * response
        pose.roll += (-weight * (0.091 - 0.031 * fast) - pose.roll) * response
        pose.bob += (arc * (1.8 + 0.93 * fast) - pose.bob) * response
        pose.counter += ((1 - 2 * arc) * pose.stride * 1.27 - pose.counter) * response
    }
}
