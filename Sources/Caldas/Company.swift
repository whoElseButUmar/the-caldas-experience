import Foundation
#if !WINDOWS_PORT
import simd
#endif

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

    var title: String {
        switch self {
        case .kiss: return "Touch Noses"
        case .bump: return "Bump Foreheads"
        case .cheeks: return "Rub Cheeks"
        case .rub: return "Brush Past Each Other"
        case .ears: return "Groom Ears"
        case .forehead: return "Lick Foreheads"
        case .twine: return "Twine Tails"
        case .blink: return "Trade Slow Blinks"
        case .chin: return "Rest a Chin"
        case .bury: return "Nuzzle into Fur"
        case .nest: return "Cuddle Up"
        case .curl: return "Curl Together"
        case .pillow: return "Use Amélia as a Pillow"
        case .tuck: return "Tuck Under His Chin"
        case .stretch: return "Sleepy Stretch"
        case .kick: return "Dream Kicks"
        case .paws: return "Hold Paws"
        case .windowNap: return "Nap on a Window"
        case .moonlight: return "Join Caldas’s Nap"
        case .chase: return "Play Tag"
        case .wrestle: return "Wrestle"
        case .ambush: return "Window Ambush"
        case .tail: return "Catch a Tail"
        case .bow: return "Steal Amélia’s Bow"
        case .cursor: return "Catch the Pointer"
        case .zoom: return "Zoomies"
        case .hide: return "Dock Hide-and-Seek"
        case .tumble: return "Groom and Tumble"
        case .steal: return "Steal the Nap Spot"
        case .jealous: return "Ask for Attention"
        case .ignore: return "Play Hard to Get"
        case .slap: return "Gentle Paw Tap"
        case .sulk: return "Sit Back-to-Back"
        case .peace: return "Bring a Peace Offering"
        case .compete: return "Race to the Pointer"
        case .watch: return "Watch Finnegan"
        case .guardFish: return "Stop Caldas’s Paw"
        case .startled: return "Get Spooked"
        case .fishNap: return "Nap by Finnegan"
        }
    }
    static let groups: [(String, [Routine])] = [
        ("Affection", [.kiss, .bump, .cheeks, .rub, .ears, .forehead, .twine, .blink, .chin, .bury]),
        ("Naps", [.nest, .curl, .pillow, .tuck, .stretch, .kick, .paws, .windowNap, .moonlight]),
        ("Play", [.chase, .wrestle, .ambush, .tail, .bow, .cursor, .zoom, .hide, .tumble]),
        ("Mischief", [.steal, .jealous, .ignore, .slap, .sulk, .peace, .compete]),
        ("With Finnegan", [.watch, .guardFish, .startled, .fishNap]),
    ]
    var needsWindow: Bool { self == .windowNap || self == .ambush }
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
        case .chin, .bury: return 9
        case .stretch: return 16
        case .bow, .zoom, .chase, .hide, .peace, .tumble: return 10
        case .ignore, .slap, .startled: return 3.8
        case .sulk, .tuck, .steal: return 8
        default: return sleep ? 25 : 5.8
        }
    }
    var distance: CGFloat {
        switch self {
        case .nest: return 56
        case .kiss: return 94
        case .bump: return 91
        case .bow: return 89
        case .wrestle: return 97
        case .cheeks: return 60
        case .rub: return 134
        case .bury, .chin, .pillow, .tuck, .stretch, .kick, .windowNap, .fishNap: return 63
        case .curl: return 71
        case .paws: return 92
        case .moonlight: return 67
        case .twine: return 69
        case .sulk: return 79
        case .ears, .forehead: return 82
        case .tumble: return 95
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
    var requested = false
    var pause: Float = 0
    var proximity: Float = 0
    var passing: Float = 0
    var separation: Float = 8
    var response: Float = 0.46
    var followUp: Bool = true
    var delay: Float = 0
    var circles: Float = 0
    var lapTime: Float = 0
    var lapRadius: Float = 0
    var lapStride: Float = 0
    var lapSpeed: Float = 0
    var arriving = false
    var behind = false
    // At the end of a run the two tails still extend behind the kittens.
    // Keep their separate canvases until the plumes have swung in.
    var shareCanvas: Bool { settled && !scene.play && elapsed > 0.61 }
    var waitingAlone: Bool { delay > 0 }
    // Face the right way before sitting. Only one kitten turns away
    // during a refusal, a tail game or a peace offering.
    func outwardAngle(her: Bool) -> Float? {
        switch scene {
        case .twine: return 0.74
        case .sulk: return 1.36
        case .ignore where her != sheAsked: return 0.73
        case .tail where her != sheAsked: return 1.31
        case .peace where her: return 0.82
        default: return nil
        }
    }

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
    var roaming = false
    var duckFriend: CGPoint?
    var duckInterest: Float = 0
    var duckSleep = false

    func gesture(forHer: Bool, at feet: CGPoint) -> ((inout Pose) -> Void)? {
        if let duckFriend, duckInterest > 0 {
            let dx = Float((duckFriend.x - feet.x) / scale)
            let dy = Float((duckFriend.y - feet.y) / scale)
            let near = duckInterest * ease((210 - hypot(dx, dy)) / 67)
            return { pose in
                guard pose.airborne == 0 else { return }
                let weight = near * (1 - ease(pose.run / 0.3))
                pose.turn += ((dx > 0 ? 0.36 : -0.36) - pose.turn) * weight
                pose.pitch += (0.34 - pose.pitch) * weight
                pose.tilt += (forHer ? 0.15 : -0.12) * weight
                let blink = duckSleep ? 1 : window(duckInterest, 0.2, 0.98, 0.28)
                pose.lid = max(pose.lid, weight * blink)
                if duckSleep { pose.lie = max(pose.lie, weight) }
            }
        }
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
            let circling = shared.circles > 0 && shared.circles < 2
            guard pose.airborne == 0, shared.passing < 0.25, !circling,
                !(shared.scene == .moonlight && !forHer && shared.arriving),
                !shared.settled || (pose.run > 0.08 && shared.scene != .rub)
            else { return }
            // Turn the shoulders away from the line of approach before the
            // muzzles meet. The neck can still turn toward the other kitten.
            let inward = Float(shared.side) * (forHer ? -1 : 1)
            let space = max(0, shared.separation - 1.18)
            let angle = 0.06 + 1.43 * ease(space / 3.05)
            let excess = max(0, pose.yaw * inward - angle)
            pose.yaw -= excess * inward
            pose.turn += inward * min(0.41, excess * 0.45)

        }
    }
}

struct Company {
    var herWalk = Wander(startingFraction: 0.67, cautious: true)
    var herMotion = Motion(amelia: true)
    var he = Temperament(amelia: false)
    var she = Temperament(amelia: true)
    private(set) var meeting: Meeting?
    var automatic = true
    private(set) var requested: Routine?
    private var previous: Double?
    private var release: Float = 0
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
        automatic = !(defaults?.bool(forKey: "separateActivities") ?? false)
        if let data = defaults?.data(forKey: Self.key),
            let pair = try? JSONDecoder().decode([KittenMemory].self, from: data), pair.count == 2
        {
            he.memory = pair[0]
            she.memory = pair[1]
        }
    }

    mutating func request(_ routine: Routine) {
        interrupt()
        first = false
        requested = routine
    }

    mutating func interrupt() {
        if let m = meeting, m.settled { release = m.scene.sleep ? 1.05 : 0.52 }
        requested = nil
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
        if m.requested || !automatic { return }
        switch m.scene {
        case .kiss where he.memory.naps == 0 && she.energy < 0.55: answer = .nest
        case .slap: answer = .sulk
        case .sulk: answer = .peace
        case .steal: answer = .slap
        case .jealous: answer = Bool.random() ? .slap : .bump
        case .peace: answer = .nest
        default: break
        }
        if answer != nil { remaining = Float.random(in: 1.28...2.14) }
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
            return Bool.random() ? .kiss : .blink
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
        let margin = min((ledge.right - ledge.left) / 2, scale * (scene == .moonlight ? 146 : scene.distance / 2))
        var meeting = Meeting(
            scene: scene, sheAsked: sheAsked, ledge: ledge,
            center: max(ledge.left + margin, min(ledge.right - margin, center)), side: side)
        if scene == .nest || scene == .bow { meeting.side = 1 }
        if scene == .moonlight {
            reunion = Float.random(in: 480...800)
            meeting.delay = Float.random(in: 122...168)
        }
        meeting.response = Float.random(in: sheAsked ? 0.32...0.61 : 0.49...0.91)
        meeting.followUp = Bool.random()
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
        invitations.roaming = !unavailable
        if screen != frame || size != s {
            screen = frame
            size = s
            lastSpot = nil
            if meeting != nil { interrupt() }
        }
        guard !unavailable, !petHim, !petHer, cat.action == nil, herMotion.action == nil, cat.antic == nil,
            ground.right - ground.left >= 136 * s
        else {
            if meeting != nil { interrupt() }
            if (petHim || petHer) && max(he.jealousy, she.jealousy) > 0.28 { remaining = 0.32 }
            return invitations
        }
        reunion -= dt
        nightRun -= dt
        remaining -= dt
        release = max(0, release - dt)
        if release > 0, requested != nil { return invitations }
        if let requested, !walk.inFlight, !herWalk.inFlight {
            let shelf = ledges.filter { $0.right - $0.left > 149 * s }.min {
                abs($0.clamp(cat.feet.x) - cat.feet.x) < abs($1.clamp(cat.feet.x) - cat.feet.x)
            }
            self.requested = nil
            guard !requested.needsWindow || shelf != nil, !requested.needsFish || fish != nil else {
                return invitations
            }
            let side: CGFloat = herMotion.feet.x < cat.feet.x ? -1 : 1
            let x =
                requested.needsFish
                ? (fish?.center.x ?? cat.feet.x)
                : (requested == .cursor || requested == .compete) ? pointer.x : (cat.feet.x + herMotion.feet.x) / 2
            invite(
                requested, sheAsked: requested == .moonlight || (requested != .bow && Bool.random()),
                ledge: requested.needsWindow ? (shelf ?? ground) : ground, center: x, side: side, scale: s)
            meeting?.requested = true
            if requested == .moonlight { meeting?.delay = 2.4 }
            meeting?.followUp = true
        }
        if automatic, meeting == nil, remaining <= 0, walk.canMeet, herWalk.canMeet, herMotion.antic == nil,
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
            // The invited kitten can keep its spot. A declined invitation ends
            // with a glance across the gap, without a trip across the desktop.
            x += (asked ? 1 : -1) * side * scene.distance * s * 0.5
            if scene == .ignore && gap > 148 { x = (cat.feet.x + herMotion.feet.x) / 2 }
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
        m.separation = Float(gap / 40)
        m.proximity = ease(Float((218 - gap) / 143))
        if scene == .ignore && !m.requested {
            m.settled = true
            m.elapsed += dt
            if m.elapsed > scene.duration {
                finish(m)
                return invitations
            }
            meeting = m
            invitations.shared = m
            invitations.his = MeetingPoint(ledge: walk.perch, x: cat.feet.x, facing: Float(m.side))
            invitations.hers = MeetingPoint(ledge: herWalk.perch, x: herMotion.feet.x, facing: -Float(m.side))
            return invitations
        }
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
        // Land with space to absorb the jump, then walk in along the sill.
        if scene.needsWindow && !m.settled {
            if !walk.onWindow { c = mid - sign * 68 * s }
            if !herWalk.onWindow { a = mid + sign * 68 * s }
        }
        // Start the first lap outside his coat. Complete both full
        // turns before taking the last few steps toward his forehead.
        let onLaps = scene == .moonlight && m.circles < 2
        if onLaps {
            let room = min(c - home.left, home.right - c)
            m.lapRadius = Float(min(112, room / s))
            a = c + sign * s * CGFloat(m.lapRadius)
        }
        let readyC = abs(cat.feet.x - c) < 4 * s && abs(cat.feet.y - home.y) < 4 * s && !walk.inFlight
        let readyA =
            abs(herMotion.feet.x - a) < 4 * s && abs(herMotion.feet.y - home.y) < 4 * s && !herWalk.inFlight
        var pace: CGFloat = scene.play ? 188 : 105
        var herPace: CGFloat = scene.play ? 157 : 93
        var hisShelf = home
        var runningDirection: CGFloat?
        let ordered = (herMotion.feet.x - cat.feet.x) * sign
        let passBy = !m.settled && ordered < 0 && !m.waitingAlone && m.circles == 0
        let passGoal = passBy ? ease(Float((232 - gap) / 80)) : 0
        m.passing += (passGoal - m.passing) * (1 - exp(-dt * (passBy ? 12 : 2.9)))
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
                if onLaps && readyC && (readyA || m.circles > 0) {
                    let oldAngle = 2 * Float.pi * m.circles
                    // Ramp up and brake over the first and last half second.
                    let duration: Float = 13.4
                    let ramp: Float = 0.62
                    m.lapTime = min(duration, m.lapTime + dt)
                    let edge = min(m.lapTime, duration - m.lapTime)
                    let progress = edge < ramp ? edge * edge / (2 * ramp) : edge - ramp / 2
                    let fraction = 2 * progress / (duration - ramp)
                    m.circles = m.lapTime < duration / 2 ? fraction : 2 - fraction
                    let angle = 2 * Float.pi * m.circles
                    let radius = m.lapRadius
                    a = c + sign * s * CGFloat(radius * cos(angle))
                    let chord = V(radius * (cos(angle) - cos(oldAngle)), 0, 94 * (sin(angle) - sin(oldAngle)))
                    let step = length(chord) / (40 * 0.923)
                    m.lapSpeed = step / max(dt, 0.001)
                    m.lapStride += 2 * .pi * step / 1.87
                    m.behind = m.circles < 2 && sin(angle) > 0
                    herPace = 137
                }
            }
            if readyC && readyA && !onLaps {
                m.pause += dt
                let turning = m.outwardAngle(her: true) != nil || m.outwardAngle(her: false) != nil
                m.settled = m.pause >= (turning ? 1.04 : 0.58)
            }
            if scene != .moonlight && !scene.needsWindow && !m.waitingAlone {
                if m.waiting < m.response && !passBy {
                    if m.sheAsked { c = cat.feet.x } else { a = herMotion.feet.x }
                }
                let slow = CGFloat(m.proximity)
                pace *= 1 - 0.57 * slow
                herPace *= 1 - 0.63 * slow
            }
            if scene == .ambush && !readyA { hisShelf = ground }

        } else {
            m.elapsed += dt
            let t = CGFloat(m.elapsed)
            switch scene {
            case .bow, .chase, .zoom, .hide:
                // The leader commits first. The follower keys off the leader's
                // actual position and stops short, then leads the return trip.
                let run = t - (scene == .bow ? 1.64 : 1.03)
                let turn = scene == .zoom ? CGFloat(1.76) : 2.16
                if run > 0 && t < 7.9 {
                    let out = run < turn
                    let rest = run >= turn && run < turn + 0.35
                    let leftFirst = scene == .bow || m.sheAsked
                    let towardLeft = leftFirst == (out || rest)
                    let room = (home.right - home.left)
                    let span = min(room * 0.43, (scene == .zoom ? 367 : 287) * s)
                    let pivot = max(home.left + span, min(home.right - span, mid))
                    let direction: CGFloat = towardLeft ? -sign : sign
                    let destination = pivot + direction * span
                    runningDirection = direction
                    let chaseGap = min(room * 0.43, (scene == .hide ? 184 : 134) * s)
                    let delay = scene == .hide ? 0.79 : 0.29
                    let pursues = out ? run > delay : run > turn + 0.35 + delay
                    if towardLeft {
                        c = destination
                        let roomToFollow = max(0, ordered - chaseGap)
                        a = herMotion.feet.x - (pursues || rest ? sign * roomToFollow : 0)
                    } else {
                        a = destination
                        let roomToFollow = max(0, ordered - chaseGap)
                        c = cat.feet.x + (pursues || rest ? sign * roomToFollow : 0)
                    }
                    pace = scene == .zoom ? 408 : 292
                    herPace = pace * (out ? 0.94 : 1.05)
                } else if t >= 7.9 {
                    // Rendezvous near the leader instead of racing back to a mark.
                    if !m.arriving {
                        m.center = home.clamp((cat.feet.x + herMotion.feet.x) / 2)
                        c = cat.feet.x
                        a = herMotion.feet.x
                        m.arriving = true
                    }
                    pace = 132
                    herPace = 121
                    if t > 8.31 && (!readyC || !readyA) && m.waiting < 28 { m.elapsed -= dt }
                }
            case .rub:
                let pass = CGFloat(ease((m.elapsed - 0.45) / 4.54))
                c += sign * 143 * s * pass
                a -= sign * 143 * s * pass
                pace = 61
                herPace = 64
            case .cursor, .compete:
                // Keep both sets of feet planted for a swat. Only pursue the
                // pointer if it leaves reach and there is room for both cats.
                if frame.contains(pointer) && abs(pointer.y - ground.y) < 160 * s {
                    let margin = scene.distance * s / 2
                    let goal = max(home.left + margin, min(home.right - margin, pointer.x))
                    if abs(goal - mid) > 53 * s { m.center = goal }
                }
            case .steal:
                let spot = home.clamp(mid - sign * 84 * s) + sign * 84 * s
                c += (spot - sign * 84 * s - c) * CGFloat(ease(m.elapsed / 1.27))
                a += (spot - a) * CGFloat(ease((m.elapsed - 0.82) / 1.45))
                pace = 57
                herPace = 54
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
        // Brake before the last steps, including a return from a sprint.
        if !passBy && m.circles == 0 && (!m.settled || m.arriving) {
            let closing = CGFloat(ease((m.separation - 1.2) / 3.8))
            if (c - cat.feet.x) * sign > 0 { pace = min(pace, 29 + 100 * closing) }
            if (a - herMotion.feet.x) * sign < 0 { herPace = min(herPace, 28 + 93 * closing) }
        }
        meeting = m
        invitations.shared = m
        func facing(her: Bool) -> Float {
            let d = Float(sign) * (her ? -1 : 1)
            if let runningDirection { return Float(runningDirection) }
            if scene == .rub && m.elapsed > 3 { return -d }
            if m.settled && m.outwardAngle(her: her) != nil && !(scene == .peace && m.elapsed > 4) { return -d }
            return d
        }
        invitations.his = MeetingPoint(ledge: hisShelf, x: c, speed: pace, facing: facing(her: false))
        if !m.waitingAlone {
            let waitToJump = scene == .windowNap && !herWalk.onWindow && m.waiting < 0.43
            invitations.hers = MeetingPoint(
                ledge: waitToJump ? herWalk.perch : home, x: waitToJump ? herMotion.feet.x : a, speed: herPace,
                facing: facing(her: true), circling: m.circles > 0 && m.circles < 2)
        }
        return invitations
    }
}

extension Meeting {
    func express(_ p: inout Pose, her: Bool, offset: V?, alarm: Float) {
        let d = Float(side) * (her ? -1 : 1)
        let first = her == sheAsked
        let t = elapsed
        let start = max(0, t - (first ? 0 : response))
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
            nap(ease((scene.duration - t) / 1.85))
            p.lid = 1
            p.yaw = 0.407 * d
            p.embrace = d * ease((t - 3.6) / 3)
            return
        }
        guard p.airborne == 0 else { return }
        if !settled {
            p.shift.z += (her ? 0.63 : -0.63) * passing
            if !scene.play && !scene.needsFish {
                p.greeting = scene == .moonlight ? -1 : (first ? 1 : 0.26) * proximity
                p.ear -= 0.11 * proximity
                p.gaze.x = 0.105 * d
                p.pitch += proximity * (her ? -0.092 : 0.055)
                p.tip += 0.41 * sin(p.t * 5.1) * proximity
            }
            if scene == .moonlight && her && circles > 0 && circles < 2 {
                let arc = 2 * Float.pi * circles
                p.greeting = -1
                p.shift.z -= 94 / (40 * 0.923) * sin(arc)
                p.yaw = atan2(d * lapRadius * sin(arc), -94 * cos(arc))
                p.sit = 0
                p.run = 0.295 * ease(lapSpeed / 0.67)
                p.phase = lapStride
                p.strideLength = 1.87
                p.tilt = 0.11 * sin(arc)
                p.turn = 0.19 * d
            } else if scene == .ambush && her && p.run < 0.1 {
                p.duck = 0.74
                p.pitch = 0.46
                p.tip = sin(9 * p.t)
            } else if p.run < 0.1 {
                let watch = ease(waiting / (first ? 0.42 : response))
                p.sit = 1
                let close = scene.distance < 75 ? Float(0.36) : 0.78
                p.yaw += (d * close - p.yaw) * watch
                p.turn = 0.39 * d * watch
                p.tilt = (first ? 0.14 : 0.085) * d * watch
                p.pitch = her ? -0.23 : 0.017
                if let angle = outwardAngle(her: her), pause > 0 {
                    let u = ease((pause - (first ? 0.08 : 0.22)) / 0.63)
                    p.yaw += (-d * angle - p.yaw) * u
                    p.turn = d * (0.32 - u * 0.56)
                    p.sit = ease((pause - 0.68) / 0.31)
                }
            }
            if scene == .peace && !her {
                p.toy = .yarn
                p.mouth = 0.24
                p.prop = point(p.skeleton()[Part.head.rawValue], p.bitePoint) - up * 0.127
                p.propSize = 0.74
            }
            return
        }
        // At a chase turnaround stay on all fours, looking toward the
        // next leg. Sitting between strides pulled the hips along the floor.
        if (scene == .chase || scene == .zoom || scene == .hide || scene == .bow)
            && t > (scene == .bow ? 1.64 : 1.03) && t < 7.9
        {
            if p.run < 0.08 {
                p.yaw = p.yaw < 0 ? -1.32 : 1.32
                p.duck = scene == .hide ? 0.59 : 0.23
            }
            p.sit = 0
            return
        }
        if p.run > 0.08 && scene != .rub {
            if scene == .hide { p.duck += 0.38 }
            return
        }
        if scene == .rub {
            let pass = window(t, 0, 5.48, 0.66)
            p.sit = 1 - pass
            p.yaw = d * (0.36 + 1.13 * pass)
            p.turn = -d * 0.28 * window(t, 1.35, 3.23, 0.68)
            p.bend = -d * 0.24 * pass
            p.shift.z = (her ? 0.82 : -0.82) * window(t, 0.42, 5.13, 1.29)
            p.lid = max(p.lid, window(t, 2.14, 2.87, 0.29))
            return
        }
        p.sit = 1
        p.yaw = d * 0.71
        p.turn = d * 0.43
        p.pitch = her ? -0.23 : -0.072
        p.tilt = d * 0.084 * sin(2 * start)
        p.gaze.x = d * 0.064
        p.tip = 0.33 * sin(4.2 * start) * window(start, 0.22, 1.92, 0.41)
        p.flick += 0.117 * window(start, 1.81, 2.13, 0.1)
        switch scene {
        case .nest:
            // She folds her paws first. He reaches over her shoulder only
            // after her head is down, then lifts away first when waking.
            let remaining = scene.duration - t
            let start: Float = her ? 0.12 : 1.30
            let release: Float = her ? 0 : 1.12
            let settle = ease((t - start) / 2.12) * ease((remaining - release) / 1.96)
            nap(settle)
            p.nest = settle
            p.poise = her ? 0.82 : 0.97
            p.yaw = d * (0.10 + (her ? 0.98 : 1.04) * settle)
            p.turn = d * (0.18 - (her ? 1.04 : 0.91) * settle)
            p.pitch = her ? -0.134 : -0.18
            p.tilt = (her ? 0.18 : 0.30) * settle
            p.ear = (her ? 0.30 : 0.11) * settle
            p.lid = max(p.lid, ease((t - start - 0.38) / 1.36) * ease((remaining - release) / 1.15))
        case .rub: break
        case .kiss, .bump, .cheeks:
            let bump = scene == .bump
            let brush = scene == .cheeks
            let touch = window(start, 0.11, 3.16, 0.81)
            let sniff = window(t, 0.57, 1.95, 0.41) * sin(14.1 * start)
            let glide = ease((start - 0.82) / 1.29)
            p.yaw = d * (brush ? 0.32 : 0.93 + 0.11 * touch)
            p.turn = d * (brush ? 0.032 + 0.13 * touch : 0.255 + 0.06 * touch)
            p.pitch = (her ? -0.215 : 0.022) + (bump ? 0.6 : 0.04) * touch + 0.014 * sniff
            p.lid = max(p.lid, window(start, 0.76, 2.58, 0.51) * (scene == .kiss ? 0.78 : 0.99))
            p.weight = d * 0.51 * touch
            p.duck = (her ? 0.04 : 0.37) * touch
            p.tilt += d * (brush ? 0.42 - 0.61 * glide : 0.117) * touch
            p.neckReach = (brush ? 0.17 : 0.39) * touch + 0.047 * sniff
            if brush { p.shift.z = (first ? 1 : -1) * (0.26 * glide - 0.12) * touch }
            p.ear = 0.16 * touch

        case .ears, .forehead,
            .tumble where t < 4.6:
            // The recipient ducks before the first stroke. Leave a gap
            // between bouts so a response does not snap both necks around.
            let phase = first ? t : t - 3.03
            let other = first ? t - 3.03 : t
            let end: Float = scene == .tumble && t >= 3.03 ? 1.52 : 2.78
            let give = window(phase, 0.13, end, 0.51) * (first || followUp ? 1 : 0)
            let accept = window(other, 0, end + 0.09, 0.51) * (!first || followUp ? 1 : 0)
            let ear = scene == .ears
            p.yaw = d * (0.61 + 0.39 * give - 0.36 * accept)
            p.turn = d * (0.26 + 0.071 * give - 0.36 * accept)
            p.lid = max(p.lid, 0.93 * accept)
            p.tilt = d * (-0.14 * give + 0.35 * accept)
            p.pitch = (ear ? 0.064 : 0.22) * give + 0.31 * accept
            p.duck = (her ? 0.51 : 0.73) * accept
            p.poise = 0.92 - (her ? 0.29 : 0.46) * accept
            p.neckReach = 0.31 * give
            p.ear = 0.33 * accept
            p.flick += sin(other * 12) * 0.13 * accept
            if give > 0 { lick((phase - 0.37) * (her ? 1.17 : 1.06), 2.31) }
        case .twine, .sulk:
            p.yaw = -d * (outwardAngle(her: her) ?? 0)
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
            let stacked = scene == .chin || scene == .pillow || scene == .tuck || scene == .bury
            let top = scene == .chin ? first : !her
            let foldsFirst = stacked ? !top : first
            let rise = ease((scene.duration - t - (foldsFirst ? 0 : 0.72)) / 1.61)
            var sleep = ease((t - (scene == .moonlight ? 3.2 : foldsFirst ? 0.52 : 1.54)) / 1.38) * rise
            if scene == .moonlight && t < 3.5 {
                let lean = window(t, 0, 3.5, 0.55)
                p.sit = 1 - 0.77 * lean
                p.yaw = d * (0.29 + 0.54 * lean)
                p.turn = d * 0.17 * lean
                p.pitch = -0.14 + 0.73 * lean
                p.duck = 0.81 * lean
                lick(t, 3.2)
                return
            }
            if scene == .kick && !first { sleep *= 1 - ease((t - 7.56) / 0.54) }
            nap(sleep)
            p.yaw = d * (scene == .paws ? 1.042 : 0.29)
            if scene == .curl {
                // Curve inward on opposite diagonals. Keep the tucked
                // paws at different depths so neither face meets a rump.
                p.yaw = d * (0.29 + 0.46 * sleep)
                p.roll = -0.16 * d * sleep
                p.turn = -d * 0.31 * sleep
                p.shift.z = (her ? 0.25 : -0.23) * sleep
                p.tilt = d * 0.33 * sleep
            }
            if stacked {
                let tucked = scene == .bury || scene == .tuck
                p.poise = top ? 0.84 : 0.47
                p.yaw += d * (top ? 0.34 : 0.23) * sleep
                if top {
                    let support: Float = her ? 0.50 : 0.36
                    p.lie -= support * sleep
                    p.sit += support * sleep
                }
                p.shift.z = (top ? -0.082 : 0.085) * sleep
                p.tilt = d * (top ? 0.37 : -0.24) * sleep
                p.turn = d * (top ? 0.05 : tucked ? 0.40 : -0.16) * sleep
                p.pitch = (top ? -0.13 : tucked ? 0.24 : -0.08) * sleep
                p.ear = (top ? 0.13 : 0.42) * sleep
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
            if scene == .paws {
                pat(her ? 0.07 : 0.015, 0.336, sleep)
                p.flank = -d * 0.26 * sleep
                p.turn = d * 0.09 * sleep
            }
            p.embrace = d * sleep
        case .chase, .zoom, .hide, .ambush, .tail, .bow:
            let pounce = window(start, 0, 1.28, 0.36)
            p.duck = 0.51 * pounce
            p.crouchRear = 0.31 * pounce
            p.pupil = 0.46
            p.tip = sin(13 * start) * pounce * 0.69
            if scene == .ambush {
                p.jump = 0.61 * window(start, 1.14, 1.76, 0.31)
                pat(0.43, 0.61, window(start, 1.33, 1.99, 0.21))
            }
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
                let snatch = window(t, 0.13, 1.63, 0.47) + window(t, 8.33, 9.97, 0.49)
                p.neckReach = snatch * (her ? 0 : 0.39)
                p.yaw = d * (her ? 1.06 : 1.11)
                p.turn = d * (her ? 0.84 : 0.39) * snatch
                p.duck = (her ? 0.79 : 0.26) * snatch
                p.crouchRear = 0
                p.poise = 1 - (her ? 0.72 : 0) * snatch
                p.mouth = max(p.mouth, (her ? 0 : 0.32) * snatch)
                p.tilt = her ? 0.22 * snatch : 0.12 * snatch
                p.pitch = her ? 0.04 * snatch : 0.074 * snatch
            }
            if scene == .hide {
                p.duck += 0.39
                p.turn = -d * 0.58
            }
        case .wrestle, .tumble:
            let beat = scene == .tumble ? t - 4.6 : t
            let down = window(beat, first ? 0 : 0.25, 5.39, 0.66)
            let lead = window(beat, 0.42, 2.01, 0.37)
            let reply = window(beat, 2.68, 4.91, 0.39)
            let active = first ? lead : reply
            let defend = first ? reply : lead
            let kick = max(0, sin(beat * (her ? 13.5 : 11.8))) * active
            p.sit = 1 - down
            p.lie = 0.82 * down
            p.yaw = d * (0.77 + 0.17 * down)
            p.turn = d * (0.18 - 0.31 * defend)
            p.roll = -d * (0.43 * down + 0.47 * defend + 0.19 * kick)
            p.shift.z = (her ? 0.21 : -0.21) * down
            p.left += V(0, 0.33, 0.29) * (0.43 * down + kick)
            p.rightPaw += V(0, 0.34, 0.31) * (0.46 * down + active - kick)
            p.backL = V(0, 0.17, 0.48) * kick
            p.backR = V(0, 0.27, 0.53) * (active - kick)
            p.ear = 0.26 * down
            p.lid = max(p.lid, 0.48 * defend)
        case .cursor, .compete, .watch, .guardFish, .startled:
            if let offset { look(offset) }
            if scene == .cursor || scene == .compete {
                let attack = max(0, sin(2.75 * t) * (her ? 1 : -1)) * ease((scene.duration - t) / 0.45)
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
            if scene == .steal && her { nap(window(t, 2.52, scene.duration, 1.48)) }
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

// Contact is solved after the two independent motion filters, in the same
// space as the shared Metal camera. Corrections expire on the next update.
extension Invitations {
    func resolve(_ him: inout Motion, _ her: inout Motion) {
        guard shared != nil || roaming else { return }
        let x = Float((her.feet.x - him.feet.x) / (40 * scale))
        let y = Float((her.feet.y - him.feet.y) / (40 * scale))
        guard abs(x) < 3.6 && abs(y) < 2.9 else { return }
        let a = him.pose
        let b = her.pose
        let size: Float = 0.923
        let origin = V(x, y, 0)
        let left = a.skeleton()
        let right = b.skeleton()
        let ha = left[Part.head.rawValue]
        let hb = right[Part.head.rawValue]

        // Keep the skull, chest and pelvis in separate lanes on a crossing.
        // The outer coats can touch. The center of a head cannot enter a ribcage.
        defer {
            let nest = min(a.nest, b.nest)
            let parts = [Part.head, .bib, .hip]
            var front: Float = 0
            var back: Float = 0
            var overlap = false
            var safeFront = Float.infinity
            var safeBack = -Float.infinity
            for i in parts {
                let u = point(left[i.rawValue], .zero) + (i == .head ? him.pose.contact - a.contact : .zero)
                for j in parts {
                    let v = point(right[j.rawValue], .zero) + (j == .head ? her.pose.contact - b.contact : .zero)
                    let gap = origin + size * v - u
                    let radius: Float
                    if i == .head && j == .head {
                        radius = 0.98 - 0.092 * nest
                    } else if i == .head || j == .head {
                        radius = 0.86 - 0.15 * nest
                    } else {
                        radius = 0.91
                    }
                    let span = radius * radius - gap.x * gap.x - gap.y * gap.y
                    if span <= 0 { continue }
                    let required = sqrt(span)
                    front = max(front, required - gap.z)
                    back = min(back, -required - gap.z)
                    if gap.z >= required { safeBack = max(safeBack, required - gap.z) }
                    if gap.z <= -required { safeFront = min(safeFront, -required - gap.z) }
                    overlap = overlap || abs(gap.z) < required
                }
            }
            let previous = size * her.previousDepth - him.previousDepth
            if overlap {
                // Keep the same kitten in front throughout a crossing.
                let depth =
                    abs(previous) > 0.045
                    ? (previous > 0 ? front : back)
                    : (front <= -back ? front : back)
                him.setClearance(-0.48 * depth)
                her.setClearance(0.52 * depth / size)
            } else if abs(previous) > 0.001 {
                // Ease out of the passing lane within the free space left
                // between the coats, even on the first frame clear of contact.
                let depth = limit(previous * him.depthDecay, safeBack, safeFront)
                him.setClearance(-0.48 * depth)
                her.setClearance(0.52 * depth / size)
            }
        }
        guard let m = shared, !m.waitingAlone, m.scene != .nest, abs(y) < 0.05 else { return }
        let axis = V(Float(m.side), 0, 0)
        let delta = origin + size * point(hb, .zero) - point(ha, .zero)
        let t = m.elapsed
        var adjust = V.zero
        var share: Float = 0.48
        if m.settled {
            switch m.scene {
            case .kiss, .bump:
                let bump = m.scene == .bump
                let contact = bump ? V(0, 0.21, 0.608) : Model.noseTip
                let error = origin + size * point(hb, contact) - point(ha, contact)
                let pressure = window(t, 0.33, 3.72, 0.81)
                let sniff = window(t, 1.68, 2.27, 0.28)
                let gap = (bump ? 0.015 : 0.001) + 0.129 * (1 - pressure) + 0.057 * sniff
                adjust = (error - axis * gap) * window(t, 0, 4.3, 0.54)
            case .cheeks:
                let press = window(t, 0.63, 3.42, 0.91)
                adjust = axis * (dot(delta, axis) - 1.04) * press
            case .chin, .pillow, .tuck, .bury:
                // Aim the chin at the surface of the other kitten’s crown.
                // Keep the lower kitten still as the upper one leans in.
                let sheRests = m.scene == .chin && m.sheAsked
                let chin = sheRests ? origin + size * point(right[Part.chin.rawValue], .zero)
                    : point(left[Part.chin.rawValue], .zero)
                let head = sheRests ? point(ha, .zero) : origin + size * point(hb, .zero)
                let outward: Float = sheRests ? 1 : -1
                let target = head + up * (sheRests ? 0.59 : 0.54) + axis * (outward * 0.27) + front * 0.09
                let pressure = window(t, 1.98, m.scene.duration - 1.08, 1.04)
                adjust = (chin - target) * (outward * pressure)
                share = sheRests ? 0.20 : 0.80
            case .bow:
                let ribbon = V(0.61, 0.33, 0.21)
                let error = origin + size * point(hb, ribbon) - point(ha, a.bitePoint + V(0, -0.043, 0.047))
                adjust = error * (window(t, 0.29, 1.61, 0.42) + window(t, 8.39, 9.93, 0.43))
                share = 0.61
            case .ears, .forehead, .tumble:
                let giver = (t < 2.94) != m.sheAsked
                let turn: Float = giver ? 1 : -1
                let lick = giver ? a.lick : b.lick
                let brow =
                    m.scene == .ears ? V(axis.x * turn * -0.44, 0.4, 0.11) : V(axis.x * turn * -0.19, 0.32, 0.47)
                let lip = V(0, -0.314, 0.764)
                let error = origin + size * point(hb, giver ? brow : lip) - point(ha, giver ? lip : brow)
                let phase = t < 2.94 ? t : t - 3.03
                let end: Float = m.scene == .tumble && t >= 3.03 ? 1.5 : 2.68
                let w = window(phase, 0.28, end, 0.38) * (m.followUp || t < 2.94 ? 1 : 0)
                adjust = error * w * (0.62 + 0.38 * lick)
                share = giver ? 0.69 : 0.31
            default: break
            }
        }
        let dist = length(delta - adjust)
        let radius: Float = m.scene == .bump ? 0.987 : 1.055
        if dist < radius && dist > 0.001 {
            adjust -= (delta - adjust) * ((radius - dist) / dist)
        }
        func bounded(_ v: V) -> V { v * min(1, 0.205 / max(0.0001, length(v))) }
        him.placeHead(bounded(adjust * share))
        her.placeHead(bounded(adjust * ((share - 1) / size)))
    }
}
