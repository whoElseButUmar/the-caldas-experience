import Foundation

@main struct DuckChecks {
    private static func checkSteps(_ frame: CGRect, _ scale: CGFloat, _ fps: Int) {
        var duck = Ducky()
        duck.request(.waddle)
        var planted = 0
        var lifted = Set<Int>()
        func ankles(_ p: DuckPose) -> [Float] {
            let c = cos(p.yaw), s = sin(p.yaw)
            return [(p.leftX - 10.9) * c + (p.leftZ - 3) * s, (p.rightX + 10.9) * c + (p.rightZ - 3) * s]
        }
        for i in 0..<(fps * 2) {
            let origin = duck.feet
            let old = ankles(duck.pose)
            let y = [duck.pose.leftY, duck.pose.rightY]
            duck.step(now: Double(i) / Double(fps), frame: frame, scale: scale, pointer: .zero,
                      touched: false, caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false)
            let next = ankles(duck.pose)
            let height = [duck.pose.leftY, duck.pose.rightY]
            if i < fps / 2 { continue }
            for foot in 0...1 {
                if height[foot] > 4 { lifted.insert(foot) }
                if height[foot] == 0 && y[foot] == 0 {
                    let dx = Float((duck.feet.x - origin.x) / scale) + next[foot] - old[foot]
                    precondition(abs(dx) < 0.01, "A planted ankle slipped")
                    planted += 1
                }
            }
        }
        precondition(lifted.count == 2 && planted >= fps)
        var now = 2.0
        for (zone, reaction) in [(80.0, DuckTrick.stroke), (57.0, .nibble), (32.0, .tickle)] {
            for held in [true, false] {
                let point = CGPoint(x: duck.feet.x, y: duck.feet.y + zone * scale)
                now += 1 / Double(fps)
                duck.step(now: now, frame: frame, scale: scale, pointer: point, touched: held,
                          caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false)
                precondition(duck.trick == reaction)
            }
        }
    }

    private static func checkBill(_ fps: Int) {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 600)
        for action in [DuckTrick.squeak, .pea, .nibble, .yawn, .preen, .peck] {
            var bird = Ducky()
            bird.request(action)
            var calls = 0, bites = 0
            var caught = false, swallowed = false
            var peak: Float = 0
            let duration: Double = action == .squeak ? 1.8 : action == .pea ? 3.2 : 3.8
            for i in 0...Int(duration * Double(fps)) {
                let now = Double(i) / Double(fps)
                let open = bird.pose.bill > 0.19
                let sounding = bird.quacking
                bird.step(now: now, frame: frame, scale: 1, pointer: CGPoint(x: 173, y: 62),
                          touched: false, caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false)
                let p = bird.pose
                precondition((0...1).contains(p.bill) && (-1...1).contains(p.tongue) && (0...1).contains(p.swallow))
                if !sounding && bird.quacking { calls += 1 }
                if !open && p.bill > 0.19 { bites += 1 }
                peak = max(peak, p.bill)
                if action == .pea && now > 1.82 && p.prop > 0.15 && p.peaDepth < 42 {
                    precondition(p.bill > 0.72, "The jaw closed before the catch")
                    caught = true
                }
                if p.swallow > 0.7 && p.prop == 0 { swallowed = true }
            }
            precondition(calls == (action == .squeak ? 2 : 0))
            switch action {
            case .squeak: precondition(bites == 2 && bird.pose.bill < 0.01)
            case .yawn: precondition(bites == 1 && peak > 0.95 && swallowed && bird.pose.bill < 0.01)
            case .pea: precondition(caught && swallowed)
            case .nibble: precondition(bites >= 5 && peak < 0.5)
            default: break
            }
        }
    }

    static func main() {
        for fps in [15, 24, 30, 60, 120] { checkBill(fps) }
        for scale: CGFloat in [0.625, 1, 1.5, 2] {
            for fps in [15, 30, 60] {
                let frame = CGRect(x: -1440, y: 41, width: 1440, height: 812)
                checkSteps(frame, scale, fps)
                let floor = Perch.floor(frame, scale)
                let pointer = CGPoint(x: -286, y: 411)
                for action in DuckTrick.allCases {
                    var duck = Ducky()
                    var first = Wander(), second = Wander(startingFraction: 0.67, cautious: true)
                    var fish = Finnegan()
                    var fled = false, ran = false, carried = false
                    var last = CGPoint.zero
                    var led = false, greeted = false, copied = false
                    for i in 0..<(fps * 7) {
                        let now = Double(i) / Double(fps)
                        if i == 1 { duck.request(action) }
                        let a = first.feet, b = second.feet
                        duck.step(now: now, frame: frame, scale: scale, pointer: pointer, touched: false,
                                  caldas: a, amelia: b, fish: fish.center, canChase: true, reduced: false,
                                  finSpread: fish.pose.spread)
                        let his = duck.escape(for: a, other: b, floor: floor)
                        let hers = duck.escape(for: b, other: a, floor: floor)
                        let step = first.update(frame: frame, scale: scale, ledges: [], now: now, busy: false,
                                                touching: false, reduced: false, meeting: his)
                        _ = second.update(frame: frame, scale: scale, ledges: [], now: now, busy: false,
                                          touching: false, reduced: false, meeting: hers)
                        let chest = CGPoint(x: duck.feet.x, y: duck.feet.y + 52 * scale)
                        _ = fish.step(now: now, frame: frame, scale: scale, pointer: pointer, cat: nil,
                                      duck: duck.swimmingAfterFish ? chest : nil,
                                      friend: duck.playingWithFish ? duck.feet : nil, reduced: false)
                        if duck.trick == .line, let his, let hers {
                            let front = max(his.x, hers.x)
                            led = led || (front < duck.feet.x - 120 * scale && abs(his.x - hers.x) > 178 * scale)
                        }
                        greeted = greeted || (duck.greeting > 0.9 && his != nil)
                        copied = copied || (duck.playingWithFish && fish.pose.spread > 0.5 && duck.pose.flap > 0.48)
                        ran = ran || (step.social && step.speed > 75)
                        fled = fled || fish.activity == .flee
                        carried = carried || duck.pose.carry > 0.99
                        precondition(frame.contains(duck.feet))
                        precondition(duck.feet.y >= floor.y && duck.feet.y + 116 * scale < frame.maxY)
                        if i > 0 {
                            precondition(abs(duck.feet.x - last.x) < 281 * scale / CGFloat(fps))
                            precondition(abs(duck.feet.y - last.y) < 449 * scale / CGFloat(fps))
                        }
                        last = duck.feet
                    }
                    if action == .line { precondition(led) }
                    if action == .bow || action == .snuggle { precondition(greeted) }
                    if action == .echo { precondition(copied) }
                    if action == .kittens { precondition(ran, "No kitten response at \(scale) \(fps)") }
                    if action == .fish { precondition(fled, "No fish response at \(scale) \(fps)") }
                    if [.kittens, .fish, .parade].contains(action) { precondition(carried) }
                    duck.step(now: 8, frame: frame, scale: scale, pointer: pointer, touched: false,
                              caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: true)
                    precondition(!duck.chasing && !duck.swimmingAfterFish && duck.pose.carry == 0)
                    precondition(duck.feet.y == floor.y)
                }
                print("Passed all \(DuckTrick.allCases.count) Ducky actions at \(fps) Hz and \(scale) scale")
            }
        }
    }
}
