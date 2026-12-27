import Foundation

// A memory contains only preferences learned from completed encounters.
// Coordinates, window identifiers and pointer positions stay out of it.
struct KittenMemory: Codable {
    var favorites = [String: Float]()
    var favoriteSide: Float = 0
    var trust: Float = 0.54
    var naps = 0

    mutating func remember(_ scene: Routine, side: Float, enjoyed: Bool, reward: Float) {
        for key in favorites.keys { favorites[key, default: 0] *= 0.956 }
        favorites[scene.rawValue] = limit(
            favorites[scene.rawValue, default: 0] + (enjoyed ? reward : -0.6), -0.6, 3)
        trust = limit(trust + (enjoyed ? 0.04 * reward : -0.044), 0.24, 0.96)
        if scene.sleep && enjoyed {
            favoriteSide += 0.25 * (side - favoriteSide)
            naps = min(1000, naps + 1)
        }
    }
}

struct Temperament {
    let amelia: Bool
    var memory = KittenMemory()
    var energy: Float = 0.74
    var affection: Float = 0.72
    var jealousy: Float = 0
    var nerves: Float = 0
    var invitation: Float = 0

    mutating func feel(_ dt: Float, asleep: Bool, moving: Bool, close: Bool, stroked: Bool, ignored: Bool) {
        energy = limit(energy + dt * (asleep ? 0.039 : moving ? (amelia ? -0.018 : -0.012) : -0.002))
        affection = limit(affection + dt * (stroked ? -0.27 : close ? -0.025 : amelia ? 0.011 : 0.021))
        jealousy = limit(jealousy + dt * (ignored ? (amelia ? 0.48 : 0.93) : -0.067))
        nerves = limit(nerves - dt * (amelia ? 0.065 : 0.14))
        invitation += dt * (0.44 + energy + affection + jealousy) * (amelia ? 0.89 : 1.09)
    }

    func reward(_ m: Meeting) -> Float {
        let initiated = m.sheAsked == amelia
        let base: Float = initiated ? 0.69 : 0.42
        if m.scene.sleep { return base + (amelia ? 0.38 : 0.12) }
        if m.scene.play { return base + energy * (amelia ? 0.21 : 0.41) }
        return base + 0.26 * affection - 0.18 * nerves
    }

    func welcomes(_ scene: Routine, roll: Float) -> Bool {
        let desire = scene.sleep ? (1 - energy) : (scene.play ? energy : affection)
        let willingness = (amelia ? 0.29 : 0.47) + desire * 0.46 + memory.trust * 0.36
        return roll < willingness - nerves * 0.48 - jealousy * 0.11
    }
}

enum Routine: String, CaseIterable {
    case kiss, bump, cheeks, rub, ears, forehead, twine, blink, chin, bury
    case nest, curl, pillow, tuck, stretch, kick, paws, windowNap, moonlight
    case chase, wrestle, ambush, tail, bow, cursor, zoom, hide, tumble
    case steal, jealous, ignore, slap, sulk, peace, compete
    case watch, guardFish, startled, fishNap

    var sleep: Bool {
        switch self {
        case .nest, .curl, .pillow, .tuck, .stretch, .kick, .paws, .windowNap, .moonlight, .fishNap: return true
        default: return false
        }
    }
    var play: Bool {
        switch self {
        case .chase, .wrestle, .ambush, .tail, .bow, .cursor, .zoom, .hide, .tumble, .compete: return true
        default: return false
        }
    }
    var needsFish: Bool { self == .watch || self == .guardFish || self == .startled || self == .fishNap }
    var duration: Float {
        switch self {
        case .moonlight: return 48
        case .kick: return 12
        case .stretch: return 16
        case .bow, .zoom, .chase, .hide, .peace, .tumble: return 10
        case .ignore, .slap, .startled: return 3.8
        case .sulk, .tuck, .steal: return 8
        default: return sleep ? 25 : 5.8
        }
    }
    var distance: CGFloat {
        switch self {
        case .nest: return 92
        case .kiss: return 92
        case .bump: return 84
        case .cheeks, .rub, .bury, .chin, .pillow, .tuck, .stretch, .kick, .windowNap, .fishNap: return 55
        case .curl: return 69
        case .paws: return 82
        case .moonlight: return 57
        case .twine, .sulk: return 57
        case .ears, .forehead, .tumble: return 76
        case .blink, .ignore, .startled, .ambush, .chase, .zoom, .hide: return 125
        case .tail: return 114
        default: return 87
        }
    }
}

struct Meeting {
    var scene: Routine
    var sheAsked: Bool
    var ledge: Perch
    var center: CGFloat
    var side: CGFloat
    var elapsed: Float = 0
    var waiting: Float = 0
    var settled = false
    var delay: Float = 0
    var circles: Float = 0
    var arriving = false
    var behind = false
    // At the end of a run the two tails still extend behind the kittens.
    // Keep their separate canvases until the plumes have swung in.
    var shareCanvas: Bool { settled && !scene.play && elapsed > 0.61 }
    var waitingAlone: Bool { delay > 0 }
    var carriesBow: Bool { scene == .bow && elapsed > 1.15 && elapsed < 9 }
}

struct Invitations {
    var his: MeetingPoint?
    var hers: MeetingPoint?
    var shared: Meeting?
    var fish: CGPoint?
    var pointer: CGPoint = .zero
    var scale: CGFloat = 1
    var startled: Float = 0

    func gesture(forHer: Bool, at feet: CGPoint) -> ((inout Pose) -> Void)? {
        guard let shared, !(forHer && shared.waitingAlone) else {
            guard startled > 0 else { return nil }
            return { pose in
                guard pose.lie < 0.1 && pose.airborne == 0 else { return }
                let blink = window(startled, 0.44, 0.82, 0.12)
                pose.lid = max(pose.lid, blink)
                pose.ear += blink * 0.51
                pose.jump += window(startled, 0.08, 0.78, 0.29) * (forHer ? 0.36 : 0.54)
            }
        }
        let target = shared.scene.needsFish ? fish : pointer
        let offset = target.map { V(Float(($0.x - feet.x) / scale), Float(($0.y - feet.y) / scale), 0) }
        return { pose in
            shared.express(&pose, her: forHer, offset: offset, alarm: startled)
        }
    }
}

struct Company {
    var herWalk = Wander(startingFraction: 0.67, cautious: true)
    var herMotion = Motion(amelia: true)
    var he = Temperament(amelia: false)
    var she = Temperament(amelia: true)
    private(set) var meeting: Meeting?
    private var previous: Double?
    private var remaining: Float = 5.4
    private var last: Routine?
    private var answer: Routine?
    private var alarm: Float = 0
    private var reunion: Float = 185
    private var nightRun: Float = 0
    private var previousFish: Finnegan.Activity?
    private var screen = CGRect.zero
    private var size: CGFloat = 0
    private var first = true
    private var lastStroke: Float = 0
    private var lastSpot: CGFloat?
    private let defaults: UserDefaults?
    private static let key = "kittenPreferences"

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        if let data = defaults?.data(forKey: Self.key),
            let pair = try? JSONDecoder().decode([KittenMemory].self, from: data), pair.count == 2
        {
            he.memory = pair[0]
            she.memory = pair[1]
        }
    }

    mutating func interrupt() {
        meeting = nil
        answer = nil
        remaining = 7
    }

    private mutating func finish(_ m: Meeting) {
        let enjoyed = m.scene != .ignore && m.scene != .slap && m.scene != .sulk
        he.memory.remember(m.scene, side: -Float(m.side), enjoyed: enjoyed, reward: he.reward(m))
        she.memory.remember(m.scene, side: Float(m.side), enjoyed: enjoyed, reward: she.reward(m))
        if let defaults, let data = try? JSONEncoder().encode([he.memory, she.memory]) {
            defaults.set(data, forKey: Self.key)
        }
        if m.scene.sleep { lastSpot = m.center }
        last = m.scene
        meeting = nil
        remaining = Float.random(in: 8...21)
        switch m.scene {
        case .kiss where he.memory.naps == 0: answer = .nest
        case .slap: answer = .sulk
        case .sulk: answer = .peace
        case .steal: answer = .slap
        case .jealous: answer = Bool.random() ? .slap : .bump
        case .peace: answer = .nest
        default: break
        }
        if answer != nil { remaining = 0.3 }
    }

    private func favorite(_ options: [Routine], _ mind: Temperament) -> Routine {
        let weights = options.map {
            max(0.1, (1 + mind.memory.favorites[$0.rawValue, default: 0]) * ($0 == last ? 0.07 : 1))
        }
        var roll = Float.random(in: 0..<weights.reduce(0, +))
        for (scene, weight) in zip(options, weights) {
            roll -= weight
            if roll <= 0 { return scene }
        }
        return .blink
    }

    private mutating func choose(
        _ mind: Temperament, ledges: [Perch], nearFish: Bool, pointerLow: Bool, midnight: Bool
    ) -> Routine {
        if let answer {
            self.answer = nil
            return answer
        }
        if first {
            first = false
            return .kiss
        }
        if reunion <= 0 { return .moonlight }
        if max(he.jealousy, she.jealousy) > 0.24 { return .jealous }
        if midnight && nightRun <= 0 {
            nightRun = 420
            return .zoom
        }
        if nearFish && Float.random(in: 0...1) < 0.63 { return favorite([.watch, .guardFish, .fishNap], mind) }
        if pointerLow && Bool.random() { return favorite([.compete, .cursor], mind) }
        if lastSpot != nil && mind.amelia && Int.random(in: 0..<6) == 0 { return .steal }
        if mind.energy < 0.27 || Int.random(in: 0..<7) == 0 {
            var naps: [Routine] = [.nest, .nest, .curl, .tuck, .pillow, .paws, .kick, .stretch]
            if !ledges.isEmpty { naps += [.windowNap, .windowNap] }
            return favorite(naps, mind)
        }
        if mind.energy > 0.32 && Float.random(in: 0...1) < (mind.amelia ? 0.44 : 0.54) {
            var games: [Routine] = [.chase, .wrestle, .tail, .bow, .hide, .tumble]
            if !ledges.isEmpty { games.append(.ambush) }
            return favorite(games, mind)
        }
        return favorite([.kiss, .bump, .cheeks, .rub, .ears, .forehead, .twine, .blink, .chin, .bury], mind)
    }

    // Also used by the offline animation checks. Live invitations come from
    // the kittens' energy, attention, surroundings and recent encounters.
    mutating func invite(
        _ scene: Routine, sheAsked: Bool, ledge: Perch, center: CGFloat, side: CGFloat, scale: CGFloat
    ) {
        let margin = min((ledge.right - ledge.left) / 2, scale * (scene == .moonlight ? 116 : scene.distance / 2))
        var meeting = Meeting(
            scene: scene, sheAsked: sheAsked, ledge: ledge,
            center: max(ledge.left + margin, min(ledge.right - margin, center)), side: side)
        if scene == .nest || scene == .bow { meeting.side = 1 }
        if scene == .moonlight {
            reunion = Float.random(in: 480...800)
            meeting.delay = Float.random(in: 122...168)
        }
        self.meeting = meeting
    }

    mutating func plan(
        now: Double, frame: CGRect, scale s: CGFloat, ledges: [Perch], pointer: CGPoint,
        cat: Motion, walk: Wander, fish: Finnegan?, petHim: Bool, petHer: Bool, unavailable: Bool,
        midnight: Bool = false
    ) -> Invitations {
        let dt = limit(Float(now - (previous ?? now)), 0, 0.085)
        previous = now
        let ground = Perch.floor(frame, s)
        let gap = hypot(cat.feet.x - herMotion.feet.x, cat.feet.y - herMotion.feet.y) / s
        let close = gap < 144
        let sleeping = meeting?.settled == true && meeting?.scene.sleep == true
        he.feel(
            dt, asleep: walk.sleeping || sleeping || meeting?.waitingAlone == true, moving: cat.pose.run > 0.15,
            close: close, stroked: petHim, ignored: petHer)
        she.feel(
            dt, asleep: herWalk.sleeping || sleeping, moving: herMotion.pose.run > 0.15,
            close: close, stroked: petHer, ignored: petHim)
        if petHer || petHim { lastStroke = petHer ? 1 : -1 }
        let nearFish = fish.map { hypot($0.center.x - cat.feet.x, $0.center.y - cat.feet.y) < 255 * s } ?? false
        alarm = max(0, alarm - dt)
        let nearHer =
            fish.map { hypot($0.center.x - herMotion.feet.x, $0.center.y - herMotion.feet.y) < 229 * s } ?? false
        if !unavailable, nearFish || nearHer, fish?.activity == .flee, previousFish != .flee {
            alarm = 0.83
            she.nerves = 0.74
            he.nerves = 0.33
        }
        previousFish = fish?.activity
        var invitations = Invitations(fish: fish?.center, pointer: pointer, scale: s, startled: alarm)
        if screen != frame || size != s {
            screen = frame
            size = s
            lastSpot = nil
            if meeting != nil { interrupt() }
        }
        guard !unavailable, !petHim, !petHer, cat.action == nil, cat.antic == nil,
            ground.right - ground.left >= 136 * s
        else {
            if meeting != nil { interrupt() }
            if (petHim || petHer) && max(he.jealousy, she.jealousy) > 0.28 { remaining = 0.32 }
            return invitations
        }
        reunion -= dt
        nightRun -= dt
        remaining -= dt
        if meeting == nil, remaining <= 0, walk.canMeet, herWalk.canMeet, herMotion.antic == nil,
            !walk.sleeping, !herWalk.sleeping
        {
            let windows = ledges.filter { $0.right - $0.left > 149 * s }
            let asked = she.invitation * Float.random(in: 0.77...1.45) > he.invitation
            let invited = asked ? he : she
            let low = abs(pointer.y - ground.y) < 138 * s && frame.contains(pointer)
            let continuation = answer != nil || first
            var scene = choose(
                asked ? she : he, ledges: windows, nearFish: nearFish, pointerLow: low, midnight: midnight)
            if !continuation && scene != .moonlight && scene != .jealous
                && !invited.welcomes(scene, roll: Float.random(in: 0...1))
            {
                scene = .ignore
            }
            if alarm > 0 && !continuation { scene = .startled }
            if asked { she.invitation = 0 } else { he.invitation = 0 }
            let shelf = scene == .windowNap || scene == .ambush ? windows.randomElement() ?? ground : ground
            var x = asked ? cat.feet.x : herMotion.feet.x
            var side: CGFloat = herMotion.feet.x > cat.feet.x ? 1 : -1
            x += (asked ? 1 : -1) * side * scene.distance * s * 0.5
            if scene == .steal { x = lastSpot ?? x }
            if scene == .cursor || scene == .compete { x = pointer.x }
            let preferred = asked ? she.memory.favoriteSide : -he.memory.favoriteSide
            if scene.sleep && abs(preferred) > 0.55 { side = preferred < 0 ? -1 : 1 }
            if scene == .moonlight { x = cat.feet.x + side * scene.distance * s * 0.5 }
            if scene.needsFish, let fish { x = fish.center.x }
            invite(
                scene, sheAsked: scene == .jealous ? lastStroke < 0 : asked, ledge: shelf, center: x, side: side,
                scale: s)
        }
        guard var m = meeting else { return invitations }
        let scene = m.scene
        if scene.needsFish && fish == nil {
            interrupt()
            return invitations
        }
        if !m.ledge.isFloor {
            guard
                let updated = ledges.first(where: {
                    $0.id == m.ledge.id && abs($0.clamp(m.center) - m.center) < 5 * s
                        && $0.right - $0.left > 145 * s
                })
            else {
                interrupt()
                return invitations
            }
            m.ledge = updated
        }
        let sign = m.side
        let home = m.ledge
        let mid = max(home.left + scene.distance * s / 2, min(home.right - scene.distance * s / 2, m.center))
        var c = mid - sign * s * scene.distance / 2
        var a = mid + sign * s * scene.distance / 2
        let readyC = abs(cat.feet.x - c) < 4 * s && abs(cat.feet.y - home.y) < 4 * s && !walk.inFlight
        let readyA =
            abs(herMotion.feet.x - a) < 4 * s && abs(herMotion.feet.y - home.y) < 4 * s && !herWalk.inFlight
        var pace: CGFloat = scene.play ? 188 : 105
        var herPace: CGFloat = scene.play ? 157 : 93
        var hisShelf = home
        if m.waitingAlone {
            if readyC {
                m.delay = max(0, m.delay - dt)
                m.arriving = true
            } else {
                m.waiting += dt
            }
            if herMotion.antic != nil { m.delay = max(m.delay, 1) }
        } else if !m.settled {
            m.waiting += dt
            if scene == .moonlight {
                herPace = 45
                if readyC && (readyA || m.circles > 0) {
                    m.circles = min(2, m.circles + dt / 5.8)
                    let angle = CGFloat(m.circles) * 2 * CGFloat.pi
                    a = c + sign * s * scene.distance * cos(angle)
                    m.behind = sin(angle) > 0
                    herPace = 94
                }
            }
            if readyC && readyA && (scene != .moonlight || m.circles >= 2) { m.settled = true }
            if scene == .ambush && !readyA { hisShelf = ground }
            if scene == .steal && !readyA { c = cat.feet.x }
        } else {
            m.elapsed += dt
            let t = CGFloat(m.elapsed)
            switch scene {
            case .nest:
                // They take the final small steps as they lower their heads.
                let closer = 22 * s * CGFloat(window(m.elapsed, 0.18, scene.duration - 0.16, 1.93))
                c += closer
                a -= closer
            case .bow, .chase, .zoom, .hide:
                let run = scene == .bow ? t - 1.4 : t - 0.43
                if run > 0 && t < 8.4 {
                    let span = min(359 * s, (home.right - home.left) * 0.47)
                    let pivot = max(home.left + span, min(home.right - span, mid))
                    let beat: CGFloat = scene == .zoom ? 1.31 : 0.98
                    let lag: CGFloat = scene == .zoom ? 0.13 : scene == .hide ? 1.08 : 0.53
                    let lead: CGFloat = scene == .bow || m.sheAsked ? 1 : -1
                    let direction = sign * lead
                    c = pivot - direction * span * sin(beat * max(0, run - (lead < 0 ? lag : 0))) - sign * 40 * s
                    a = pivot - direction * span * sin(beat * max(0, run - (lead > 0 ? lag : 0))) + sign * 40 * s
                    pace = scene == .zoom ? 402 : 331
                    herPace = pace * 1.03
                    if scene == .hide { a = (sin(run * 1.2) > 0 ? home.right : home.left) }
                } else if scene == .bow && t >= 8.4 && gap > 91 {
                    m.elapsed -= dt
                    m.waiting += dt
                }
            case .rub:
                let pass = CGFloat(ease((m.elapsed - 1) / 3.25))
                c += sign * 114 * s * pass
                a -= sign * 114 * s * pass
                pace = 65
                herPace = 67
            case .cursor, .compete:
                if frame.contains(pointer) && abs(pointer.y - ground.y) < 160 * s {
                    let turn = sin(t * 2.75)
                    c = pointer.x - sign * s * (38 + 18 * turn)
                    a = pointer.x + sign * s * (38 - 18 * turn)
                }
            case .steal:
                a = mid
                c = mid - sign * 84 * s
            default: break
            }
        }
        if m.elapsed >= scene.duration {
            finish(m)
            return invitations
        }
        if m.waiting > 35 + Float(frame.width / s) / 42 {
            interrupt()
            return invitations
        }
        meeting = m
        invitations.shared = m
        invitations.his = MeetingPoint(ledge: hisShelf, x: c, speed: pace, facing: Float(sign))
        if !m.waitingAlone {
            invitations.hers = MeetingPoint(ledge: home, x: a, speed: herPace, facing: -Float(sign))
        }
        return invitations
    }
}

extension Meeting {
    func express(_ p: inout Pose, her: Bool, offset: V?, alarm: Float) {
        let d = Float(side) * (her ? -1 : 1)
        let first = her == sheAsked
        let t = elapsed
        let start = max(0, t - (first ? 0 : 0.53))
        let pulse = window(start, 0.08, 3.83, 0.8)
        let press = window(t, 0.6, 4.23, 0.76)
        let eyes = window(start, 0.56, 2.25, 0.66)
        let wave = sin(start * 4.3)
        let stretch = window(t, 7.5, 10.3, 0.91)
        p.bowInMouth = carriesBow
        if carriesBow && !her { p.mouth = 0.14 }
        func pat(_ height: Float, _ reach: Float, _ weight: Float, _ paw: Float = 1) {
            let sign = paw * d
            let offset = V(sign * 0.11, height, reach) * weight
            if sign < 0 { p.left += offset } else { p.rightPaw += offset }
            p.weight -= sign * weight * 0.58
        }
        func nap(_ w: Float) {
            p.lie = w
            p.sit = 1 - w
            p.curl = w
            p.poise = 0.74
            p.flank = d * w * 0.59
            p.lid = max(p.lid, w)
            p.tilt = -d * 0.22 * w
            p.turn = d * 0.24 * w
            p.pitch = -0.14 * w
            p.breath = 0.74 * sin(p.t * (her ? 2.43 : 2.17))
            p.gaze *= 1 - w
            p.flick *= 1 - w
            p.tip *= 1 - w
        }
        func lick(_ phase: Float, _ duration: Float) {
            let stroke = phase.truncatingRemainder(dividingBy: 0.77)
            let active = window(phase, 0, duration, 0.36)
            p.lick = active * window(stroke, 0.064, 0.63, 0.243)
            p.mouth = active * window(stroke, 0.015, 0.62, 0.175) * 0.29
            p.scoop = ease((stroke - 0.15) / 0.46)
            p.sweep = d * 0.045 * sin(phase * 3.2)
            p.pitch += active * 0.105 * cos(stroke * 8.16)
            p.lid = max(p.lid, 0.52 * p.lick)
            p.neckReach += 0.36 * p.lick
        }
        func look(_ aim: V) {
            p.yaw = limit(aim.x / 138, -0.79, 0.79)
            p.turn = limit(aim.x / 280, -0.4, 0.4)
            p.gaze.x = limit(aim.x * 0.002, -0.17, 0.17)
            p.gaze.y = limit((aim.y - 63) * 0.002, -0.16, 0.16)
            p.pitch = limit((57 - aim.y) * 0.003, -0.54, 0.23)
            p.pupil = 0.41
        }
        if scene == .moonlight && !her && arriving {
            nap(1)
            p.yaw = 0.407 * d
            p.embrace = d * ease((t - 3.6) / 3)
            return
        }
        guard p.airborne == 0 else { return }
        if !settled {
            if scene == .moonlight && her && circles > 0 {
                let arc = 2 * Float.pi * circles
                p.shift.y += 0.215 * sin(arc)
                p.yaw = atan2(d * sin(arc), cos(arc))
                p.tilt = 0.11 * sin(arc)
                p.turn = 0.19 * d
            } else if scene == .ambush && her && p.run < 0.1 {
                p.duck = 0.74
                p.pitch = 0.46
                p.tip = sin(9 * p.t)
            } else if p.run < 0.1 {
                p.yaw = 0.65 * d
                p.turn = 0.41 * d
                p.tilt = (first ? 0.23 : 0.11) * d
            }
            if scene == .peace && !her {
                p.toy = .yarn
                p.mouth = 0.24
                p.prop = point(p.skeleton()[Part.head.rawValue], p.bitePoint) - up * 0.127
                p.propSize = 0.74
            }
            return
        }
        if p.run > 0.14 && scene != .cursor && scene != .compete && scene != .nest {
            if scene == .hide { p.duck += 0.38 }
            if scene == .rub { p.bend = -d * 0.66 }
            return
        }
        p.sit = 1
        p.yaw = d * 0.71
        p.turn = d * 0.43
        p.pitch = her ? -0.23 : -0.072
        p.tilt = d * 0.084 * sin(2 * start)
        p.gaze.x = d * 0.064
        p.tip = 0.51 * sin(3.15 * start)
        switch scene {
        case .nest:
            let settle = ease((t - (her ? 0.12 : 0.87)) / 1.94) * ease((scene.duration - t) / 2.1)
            nap(settle)
            p.nest = settle
            p.run *= 1 - settle
            p.sit *= 1 - p.moving
            p.yaw = her ? -1.17 : 1.24
            p.turn = her ? 0.979 * settle : -0.81 * settle
            p.pitch = her ? -0.156 : -0.195
            p.tilt = (her ? 0.23 : 0.32) * settle
            p.ear = 0.14 * settle
            p.lid = max(p.lid, ease((t - 0.54) / 1.73) * ease((scene.duration - t) / 1.18))
        case .kiss, .bump, .cheeks, .rub:
            let bump = scene == .bump
            let brush = scene == .cheeks || scene == .rub
            p.yaw = d * (brush ? 0.38 : 1.05)
            p.turn = d * (brush ? 0.04 : 0.282)
            p.pitch = (her ? -0.26 : -0.02) + (bump ? 0.55 : 0.061) * pulse
            p.lid = max(p.lid, pulse * 0.97)
            let lean: Float = brush ? 0.13 : bump ? 0.14 : 0.107
            p.shift.x += d * lean * pulse
            p.duck = (her ? 0 : 0.37) * pulse
            p.tilt += d * (brush ? 0.34 * wave : 0.109) * pulse
            p.neckReach = (brush ? 0.13 : 0.34) * pulse
            p.ear = 0.24 * pulse
        case .ears, .forehead,
            .tumble where t < 4.6:
            let giver = (t < 2.85) == first
            let phase = t < 2.85 ? t : t - 2.85
            p.yaw = d * (giver ? 1.06 : 0.19)
            p.turn = d * (giver ? 0.384 : -0.18)
            p.lid = max(p.lid, giver ? 0.2 : 0.96)
            p.tilt = d * (giver ? -0.14 : 0.34)
            p.pitch = giver ? 0.25 : 0.19
            p.duck = giver ? 0 : 0.64
            p.poise = giver ? 0.97 : 0.52
            p.shift.x = d * (giver ? 0.21 : 0.12)
            if giver {
                p.neckReach = 0.72
                if scene == .ears {
                    p.pitch -= 0.27
                    p.shift.x -= d * 0.21
                }
                lick(phase, 2.73)
            } else {
                p.ear = 0.43
                p.flick = sin(phase * 12) * 0.13
            }
        case .twine, .sulk:
            p.yaw = -d * (scene == .sulk ? 1.36 : 0.74)
            p.turn = -d * 0.24
            p.ear = scene == .sulk ? 0.57 : 0.06
            p.embrace = d * press
            p.turn += d * window(start, 2.6, 4.5, 0.48) * 0.91
            if scene == .twine { p.lid = max(p.lid, eyes) }
        case .blink, .ignore:
            if first || scene == .blink {
                p.lid = max(p.lid, eyes, window(start, 3, 4.5, 0.56))
                p.tilt = d * pulse * 0.26
            } else {
                p.yaw = -d * 0.73
                p.turn = -d * 0.29
                p.ear = 0.37
                p.flick = 0.19 * wave
            }
        case .chin, .bury, .pillow, .tuck, .stretch, .kick, .windowNap, .fishNap, .paws, .curl, .moonlight:
            var sleep = ease((t - (scene == .moonlight ? 3.2 : first ? 0.72 : 1.42)) / 1.38)
            if scene == .moonlight && t < 3.5 {
                p.sit = 0.23
                p.yaw = d * 0.83
                p.turn = d * 0.17
                p.pitch = 0.59
                p.duck = 0.81
                lick(t, 3.2)
                return
            }
            if scene == .kick && !first { sleep *= 1 - ease((t - 7.56) / 0.54) }
            nap(sleep)
            p.yaw = d * (scene == .paws ? 1.042 : 0.39)
            if scene == .curl {
                p.yaw = Float(side) * 1.13
                p.roll = 0.41 * d * sleep
                p.turn = -d * 0.55
            }
            if scene == .chin || scene == .pillow || scene == .tuck || scene == .bury {
                let top = scene == .chin ? first : scene != .pillow ? !her : her
                p.poise = top ? 0.84 : 0.29
                if top {
                    p.lie -= 0.24 * sleep
                    p.sit += 0.24 * sleep
                }
                p.tilt = d * (top ? 0.36 : -0.32) * sleep
                p.turn = d * (top ? 0.35 : 0.63) * sleep
                if !top && (scene == .bury || scene == .tuck) { p.pitch = 0.45 * sleep }
            }
            if scene == .stretch && first {
                p.stretch = stretch
                p.lie *= 1 - stretch
                p.left.z += 0.26 * stretch
                p.rightPaw.z += 0.18 * stretch
            }
            if scene == .kick {
                if first {
                    p.backL = V(0.11, 0.34, 0.36) * window(t, 7.26, 7.79, 0.21)
                } else {
                    p.ear += window(t, 7.48, 9, 0.21) * 0.65
                }
            }
            if scene == .paws { pat(0.027, 0.209, sleep, her ? 1 : -1) }
            p.embrace = d * sleep
        case .chase, .zoom, .hide, .ambush, .tail, .bow:
            let pounce = window(start, 0, 1.5, 0.41)
            p.duck = 0.51 * pounce
            p.crouchRear = 0.31 * pounce
            p.pupil = 0.46
            p.jump = 0.61 * window(start, 1.14, 1.76, 0.31)
            if scene == .tail {
                if first {
                    pat(0.19, 0.69, max(0, wave))
                    p.pitch = 0.47
                } else {
                    p.yaw = -d * 1.31
                    p.wag = 1.05
                }
            }
            if scene == .bow {
                let snatch = window(t, 0.4, 1.65, 0.37) + window(t, 8.47, 9.93, 0.39)
                p.neckReach = snatch
                p.yaw = d * (her ? 1.38 : 1.29)
                p.mouth = max(p.mouth, 0.35 * snatch)
                p.tilt = her ? -d * snatch * 0.39 : 0
                p.shift.x = snatch * d * 0.28
            }
            if scene == .hide {
                p.duck += 0.39
                p.turn = -d * 0.58
            }
        case .wrestle, .tumble:
            let beat = (scene == .tumble ? t - 4.6 : t) + (first ? 0 : 0.58)
            let kick = max(0, sin(beat * 10.7))
            p.sit = 0
            p.lie = 0.91
            p.yaw = d * 1.14
            p.roll = d * (1.11 + 0.27 * sin(beat * 4.8))
            p.left += V(0, 0.33, 0.16) * kick
            p.rightPaw += V(0, 0.29, 0.19) * (1 - kick)
            p.backL = V(0, 0.17, 0.48) * kick
            p.backR = V(0, 0.27, 0.53) * (1 - kick)
            p.ear = 0.43
        case .cursor, .compete, .watch, .guardFish, .startled:
            if let offset { look(offset) }
            if scene == .cursor || scene == .compete {
                let attack = max(0, sin(2.75 * t) * (her ? 1 : -1))
                pat(0.74, 0.49, attack)
                p.jump = attack * (scene == .cursor ? 0.52 : 0.11)
            }
            if scene == .guardFish {
                pat(her ? 0.69 : 0.92, 0.75, window(t, her ? 1.32 : 0.87, her ? 3.5 : 2.26, 0.35))
                if her {
                    p.yaw = d * 1.15
                    p.turn = d * 0.23
                }
            }
            if scene == .startled { p.jump = 0.61 * window(t, 0.15, 0.88, 0.34) }
        case .steal, .jealous, .slap, .peace:
            if scene == .steal && her { nap(ease(t / 1.85)) }
            if scene == .jealous && first {
                p.ear += 0.31
                p.tilt = 0.25 * d
                p.tip = sin(9 * t)
                pat(0.43, 0.35, pulse * (her ? 0.5 : 1))
            }
            if scene == .slap {
                let tap = window(t, 0.65, 1.25, 0.245)
                if first {
                    pat(1.14, 0.82, tap)
                    p.yaw = d * 1.16
                } else {
                    p.lid = max(p.lid, tap)
                    p.shift.x = -d * 0.14 * tap
                }
                if t > 1.4 {
                    p.gaze.x = -d * 0.13
                    p.tip = 0
                }
            }
            if scene == .peace {
                let release = ease((t - 0.74) / 0.6)
                if !her {
                    p.toy = .yarn
                    p.mouth = 0.23 * (1 - release)
                    p.prop = blend(
                        point(p.skeleton()[Part.head.rawValue], p.bitePoint) - up * 0.127, V(d * 1.13, 0.18, 0.29),
                        release)
                    p.propSize = 0.81 * (1 - ease((t - 8) / 1.7))
                    p.spin = release * 3.9
                } else {
                    p.yaw = d * (-0.82 + 1.59 * ease((t - 3.2) / 1.83))
                    p.lid = max(p.lid, window(t, 5.5, 8.4, 0.83))
                }
            }
        }
        if alarm > 0 && !scene.sleep {
            p.jump = max(p.jump, 0.48 * window(alarm, 0.08, 0.83, 0.29))
            p.ear = 0.59
            p.pupil = 0.51
        }
    }
}
