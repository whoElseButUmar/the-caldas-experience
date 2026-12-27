import Foundation
import simd

struct Rehearsal {
    var cats = Company()
    var walk = Wander()
    var cat = Motion(spontaneous: false)
    var fish = Finnegan()
    var clock: Double = 0
    var scale: CGFloat = 1
    var frame = CGRect(x: -180, y: 27, width: 1050, height: 700)
    var shelf: Perch {
        Perch(id: 42, left: frame.midX - 147 * scale, right: frame.midX + 147 * scale, y: frame.minY + 180 * scale)
    }
    var floor: Perch { Perch.floor(frame, scale) }
    var ledges = [Perch]()
    var pointer: CGPoint { CGPoint(x: frame.midX, y: frame.minY + 78 * scale) }

    init(scale: CGFloat = 1) {
        self.scale = scale
        cats.herMotion = Motion(spontaneous: false, amelia: true)
        ledges = [shelf]
        advance(1 / 30)
    }

    mutating func stage(_ scene: Routine, sheAsked: Bool = true, side: CGFloat = 1) {
        cats.invite(
            scene, sheAsked: sheAsked, ledge: scene == .windowNap || scene == .ambush ? shelf : floor,
            center: frame.midX, side: side, scale: scale)
    }

    mutating func advance(_ dt: Double, interrupt: Bool = false) {
        clock += dt
        let plan = cats.plan(
            now: clock, frame: frame, scale: scale, ledges: ledges, pointer: pointer, cat: cat,
            walk: walk, fish: fish, petHim: false, petHer: interrupt, unavailable: false)
        let a = walk.update(
            frame: frame, scale: scale, ledges: ledges, now: clock, busy: false,
            touching: false, reduced: false, meeting: plan.his)
        let b = cats.herWalk.update(
            frame: frame, scale: scale, ledges: ledges, now: clock, busy: false,
            touching: interrupt, reduced: false, meeting: plan.hers)
        cat.update(
            pointer: pointer, frame: frame, scale: scale, time: clock, reduced: false,
            route: a, gesture: plan.gesture(forHer: false, at: cat.feet))
        cats.herMotion.update(
            pointer: pointer, frame: frame, scale: scale, time: clock, reduced: false,
            hold: interrupt, route: b, gesture: plan.gesture(forHer: true, at: cats.herMotion.feet))
        plan.resolve(&cat, &cats.herMotion)
        _ = fish.step(
            now: clock, frame: frame, scale: scale, pointer: pointer, cat: cat, companion: cats.herMotion,
            reduced: false)
    }
}

#if !OFFLINE_RENDER
    @main struct CompanyChecks {
        static func checkSpacing(_ w: Rehearsal, scene: Routine) {
            let his = w.cat
            let hers = w.cats.herMotion
            let dx = Float((hers.feet.x - his.feet.x) / (40 * w.scale))
            let dy = Float((hers.feet.y - his.feet.y) / (40 * w.scale))
            if abs(dx) > 3.7 || abs(dy) > 3 { return }
            let a = his.pose.skeleton()
            let b = hers.pose.skeleton()
            for i in [Part.head, .bib, .hip] {
                for j in [Part.head, .bib, .hip] {
                    let delta = V(dx, dy, 0) + 0.923 * point(b[j.rawValue], .zero) - point(a[i.rawValue], .zero)
                    let heads = (i == .head ? 1 : 0) + (j == .head ? 1 : 0)
                    let minimum: Float = heads == 2 ? 0.86 : heads == 1 ? 0.68 : 0.86
                    precondition(length(delta) > minimum, "\(scene) crossed \(i) and \(j) at \(w.clock)")
                }
            }
        }

        static func checkTransitions() {
            var w = Rehearsal()
            w.cats.automatic = false
            for scene in [Routine.nest, .zoom, .rub, .kiss, .cursor, .compete, .tumble] {
                w.cats.request(scene)
                var played = false
                for _ in 0..<1200 {
                    let before = [w.cat, w.cats.herMotion]
                    w.advance(1 / 60)
                    checkSpacing(w, scene: scene)
                    guard let m = w.cats.meeting, m.elapsed > 0.3 else { continue }
                    if [.cursor, .compete, .nest].contains(scene) {
                        for (a, b) in zip(before, [w.cat, w.cats.herMotion]) {
                            precondition(abs(a.feet.x - b.feet.x) < 0.1, "Slid while sitting in \(scene)")
                        }
                    }
                    if m.elapsed > 5.2 {
                        played = true
                        break
                    }
                }
                precondition(played, "Failed to switch to \(scene)")
            }
            w.cats.interrupt()
            for _ in 0..<45 {
                w.advance(1 / 60)
                checkSpacing(w, scene: .tumble)
            }
        }

        static func checkMenu() {
            let options = Routine.groups.flatMap { $0.1 }
            precondition(Set(options) == Set(Routine.allCases) && options.count == Routine.allCases.count)
            precondition(Set(options.map { $0.title }).count == options.count)
            var world = Rehearsal()
            world.cats.automatic = false
            for _ in 0..<720 {
                world.advance(1 / 30)
                precondition(world.cats.meeting == nil)
            }
            for scene in options {
                world.cats.request(scene)
                for _ in 0..<1500 {
                    world.advance(1 / 30)
                    if let m = world.cats.meeting {
                        precondition(m.requested && m.scene == scene)
                        if m.elapsed > 1 { break }
                    }
                }
                precondition((world.cats.meeting?.elapsed ?? 0) >= 1, "Menu failed to start \(scene)")
                world.cats.interrupt()
                world.advance(1 / 30)
                precondition(world.cats.meeting == nil && world.cats.requested == nil)
            }
            world.ledges = []
            world.cats.request(.windowNap)
            world.advance(1 / 30)
            precondition(world.cats.meeting == nil)
            print("Verified all menu choices, cancellation and separate activities")
        }

        static func main() {
            checkMenu()
            checkTransitions()
            let nose = Model().vertices.filter { $0.pos.w == Float(Part.head.rawValue) && $0.normal.w == 4 }
            let sample = nose.map { V($0.pos.x, $0.pos.y, $0.pos.z) }
            guard let leather = sample.min(by: { length($0 - Model.noseTip) < length($1 - Model.noseTip) }) else {
                preconditionFailure("Missing nose mesh")
            }
            precondition(length(leather - Model.noseTip) < 0.0001)
            for (hz, scale) in [(15, 0.625), (30, 1.0), (60, 1.5), (30, 2.0)] {
                for scene in Routine.allCases {
                    var world = Rehearsal(scale: scale)
                    world.stage(scene, sheAsked: hz != 30, side: hz == 30 ? 1 : -1)
                    var played = false
                    var stole = false
                    var circled = false
                    var layer = false
                    var crossings = 0
                    var swing: Float = 0
                    for i in 0..<(hz * 305) {
                        let before = [world.cat, world.cats.herMotion]
                        world.advance(1 / Double(hz))
                        guard let m = world.cats.meeting else { break }
                        let her = world.cats.herMotion
                        precondition(m.scene == scene && her.pose.amelia && !world.cat.pose.amelia)
                        precondition(her.pose.bowInMouth == world.cat.pose.bowInMouth)
                        stole = stole || m.carriesBow
                        if m.behind != layer {
                            layer = m.behind
                            crossings += 1
                        }
                        circled = circled || m.circles == 2
                        if scene == .moonlight && m.circles > 0 { precondition(world.cat.pose.lid > 0.95) }
                        if scene == .kiss && (1.19...1.62).contains(m.elapsed) {
                            let nose = point(world.cat.pose.skeleton()[Part.head.rawValue], leather)
                            let other = point(her.pose.skeleton()[Part.head.rawValue], leather) * 0.923
                            let offset = Float((her.feet.x - world.cat.feet.x) / (40 * scale))
                            let gap = other + V(offset, 0, 0) - nose
                            precondition(
                                length(gap) < 0.015 && gap.x * Float(m.side) >= -0.004, "Noses missed or overlapped"
                            )
                        }
                        if scene == .nest && m.settled {
                            let left = world.cat.pose.skeleton()
                            let right = her.pose.skeleton()
                            let offset = Float((her.feet.x - world.cat.feet.x) / (40 * scale))
                            let crown = point(right[Part.head.rawValue], .zero) * 0.923 + V(offset, 0, 0)
                            let chin = point(left[Part.chin.rawValue], .zero)
                            precondition(length(chin - crown) > 0.59, "Chin sank through Amélia’s head")
                            precondition(length(point(left[Part.head.rawValue], .zero) - crown) > 0.99)
                        }
                        if scene == .nest && (4...20).contains(m.elapsed) {
                            let him = world.cat
                            precondition(her.pose.lid > 0.99 && him.pose.lid > 0.99)
                            let a = her.pose.skeleton()
                            let c = him.pose.skeleton()
                            let distance = Float((her.feet.x - him.feet.x) / (40 * scale))
                            precondition(abs(distance - Float(scene.distance / 40)) < 0.03)
                            let crown = point(a[Part.head.rawValue], .zero) * 0.923 + right * distance
                            let chin = point(c[Part.chin.rawValue], .zero)
                            let paw = point(c[Part.pawR.rawValue], .zero)
                            let plume = point(c[boneCount - 1], .zero)
                            precondition(chin.y > crown.y && length(chin - crown) < 0.72)
                            precondition(paw.x > crown.x + 0.59 && paw.y > 0.69)
                            let tucked = point(a[Part.pawL.rawValue], .zero) * 0.923 + right * distance
                            precondition(tucked.x < distance && tucked.z < plume.z - 0.35)
                            precondition(plume.z > 1 && plume.x > 0.88)
                        }
                        if scene == .windowNap && m.settled {
                            precondition(world.walk.onWindow && world.cats.herWalk.onWindow)
                        }
                        swing = max(swing, abs(her.pose.ribbonSwing))
                        if !m.waitingAlone {
                            let transition = !m.settled || m.elapsed < 3 || m.elapsed > scene.duration - 3
                            if transition || i % 3 == 0 { checkSpacing(world, scene: scene) }
                            if scene == .moonlight && (0..<2).contains(m.circles) && m.circles > 0 {
                                let dx = Float((her.feet.x - world.cat.feet.x) / (scale * 40))
                                let dz = 0.923 * her.pose.shift.z
                                precondition(hypot(dx, dz) > 1.94, "Lap cut through Caldas")
                            }
                            if [.twine, .sulk, .tail, .ignore, .peace].contains(scene) && m.settled {
                                for (old, now) in zip(before, [world.cat, her]) {
                                    if min(old.pose.sit, now.pose.sit) > 0.8 {
                                        let turn = abs(angleDifference(old.pose.yaw, now.pose.yaw))
                                        precondition(turn * Float(hz) < 2.71, "Spun while seated in \(scene)")
                                    }
                                }
                            }
                            if [.chase, .bow, .zoom, .hide].contains(scene) && (2.18...7.85).contains(m.elapsed) {
                                precondition(world.cat.pose.sit < 0.1 && her.pose.sit < 0.1, "Sat mid-chase")
                            }
                        }
                        if i % 7 == 0 {
                            for cat in [world.cat, her] {
                                precondition(world.frame.contains(cat.feet))
                                let bones = cat.pose.skeleton()
                                precondition(
                                    bones.allSatisfy { $0.columns.3.x.isFinite && $0.columns.3.y.isFinite })
                                let worn = cat.pose.amelia != m.carriesBow
                                precondition((bones[Part.bow.rawValue].columns.3.w > 0) == worn)
                            }
                        }
                        played = played || m.elapsed > scene.duration - 0.3
                    }
                    precondition(played && world.cats.meeting == nil, "Did not finish \(scene) at \(hz) Hz")
                    precondition(world.cats.he.memory.favorites[scene.rawValue] != nil)
                    for frame in 0..<(hz * 2) {
                        world.advance(1 / Double(hz))
                        checkSpacing(world, scene: scene)
                        if frame >= hz { continue }
                        for kitten in [world.cat, world.cats.herMotion] {
                            precondition(kitten.pose.sit + kitten.pose.lie > 0.7, "Stood abruptly after \(scene)")
                        }
                    }
                    if scene == .bow { precondition(stole && swing > 0.05) }
                    if scene == .moonlight { precondition(circled && crossings == 4) }
                }
                print("Completed", Routine.allCases.count, "routines at", hz, "Hz and", scale, "scale")
            }
            var world = Rehearsal()
            world.stage(.windowNap)
            for _ in 0..<120 { world.advance(1 / 30) }
            world.ledges = []
            for _ in 0..<90 { world.advance(1 / 30) }
            precondition(!world.walk.onWindow && !world.cats.herWalk.onWindow && world.cats.meeting == nil)
            world.stage(.bow)
            for _ in 0..<120 { world.advance(1 / 30) }
            world.advance(1 / 30, interrupt: true)
            precondition(
                world.cats.meeting == nil && !world.cat.pose.bowInMouth && !world.cats.herMotion.pose.bowInMouth)
            var auto = Rehearsal()
            var scenes = Set<Routine>()
            for _ in 0..<18000 {
                auto.advance(1 / 30)
                if let m = auto.cats.meeting { scenes.insert(m.scene) }
            }
            precondition(scenes.count >= 3 && scenes.contains(.moonlight))
            print("Tested autonomous meetings, interruptions and removing a shared perch")
        }
    }
#endif
