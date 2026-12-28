import Foundation

@main struct DuckChecks {
    static func main() {
        for scale: CGFloat in [0.625, 1, 1.5, 2] {
            for fps in [15, 30, 60] {
                let frame = CGRect(x: -1440, y: 41, width: 1440, height: 812)
                let floor = Perch.floor(frame, scale)
                let pointer = CGPoint(x: -286, y: 411)
                for action in DuckTrick.allCases {
                    var duck = Ducky()
                    var first = Wander(), second = Wander(startingFraction: 0.67, cautious: true)
                    var fish = Finnegan()
                    var fled = false, ran = false, carried = false
                    var last = CGPoint.zero
                    for i in 0..<(fps * 7) {
                        let now = Double(i) / Double(fps)
                        if i == 1 { duck.request(action) }
                        let a = first.feet, b = second.feet
                        duck.step(now: now, frame: frame, scale: scale, pointer: pointer, touched: false,
                                  caldas: a, amelia: b, fish: fish.center, canChase: true, reduced: false)
                        let his = duck.escape(for: a, other: b, floor: floor)
                        let hers = duck.escape(for: b, other: a, floor: floor)
                        let step = first.update(frame: frame, scale: scale, ledges: [], now: now, busy: false,
                                                touching: false, reduced: false, meeting: his)
                        _ = second.update(frame: frame, scale: scale, ledges: [], now: now, busy: false,
                                          touching: false, reduced: false, meeting: hers)
                        let chest = CGPoint(x: duck.feet.x, y: duck.feet.y + 52 * scale)
                        _ = fish.step(now: now, frame: frame, scale: scale, pointer: pointer, cat: nil,
                                      duck: duck.swimmingAfterFish ? chest : nil, reduced: false)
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
