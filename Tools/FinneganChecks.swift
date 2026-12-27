import Foundation
import simd

@main struct FinneganChecks {
    static func main() {
        var seen = Set<Finnegan.Activity>()
        for hz in [15, 30, 60, 120] {
            let rect = CGRect(x: -1320, y: -375, width: 1260, height: 760)
            let pointer = CGPoint(x: -900, y: 250)
            var cat = Motion(spontaneous: false)
            var fish = Finnegan()
            let seat = WanderStep(feet: CGPoint(x: -812, y: -327), direction: 1)
            var trailing = false
            var reached = false
            var evaded = false
            for i in 0..<(hz * 58) {
                let now = Double(i) / Double(hz)
                if i == hz * 9 { fish.request(.circle) }
                if i == hz * 15 { fish.request(.display) }
                if i == hz * 21 { fish.request(.surface) }
                if i == hz * 27 { fish.request(.rest) }
                if i == hz * 34 { cat.play(.butterfly) }
                if i == hz * 47 {
                    cat.play(.nap)
                    fish.request(.visit)
                }
                cat.update(pointer: pointer, frame: rect, scale: 1, time: now, reduced: false, route: seat)
                let old = fish.center
                let angle = fish.pose.yaw
                cat.encounter = fish.step(
                    now: now, frame: rect, scale: 1, pointer: pointer, cat: cat, reduced: false)
                if abs(fish.pose.trail - fish.pose.bank) > 0.12 { trailing = true }
                seen.insert(fish.activity)
                let p = fish.center
                precondition(rect.insetBy(dx: 72, dy: 54).contains(p))
                if i > 0 {
                    precondition(hypot(p.x - old.x, p.y - old.y) * CGFloat(hz) < 335)
                    precondition(abs(angle - fish.pose.yaw) * Float(hz) < 5.7)
                }
                if i < hz * 5 {
                    reached = reached || cat.state == .reaching
                    evaded = evaded || fish.activity == .flee
                }
            }
            print("Visit at", hz, "Hz. Reached", reached, "evaded", evaded)
            precondition(reached && evaded && trailing)
            // The mixed routine can interrupt a long ascent with a rest, and
            // a second autonomous visit may follow. Isolate one complete trip.
            var surface = Finnegan()
            surface.request(.surface)
            var gulping = false
            var breaths = 0
            for i in 0..<(hz * 12) {
                _ = surface.step(
                    now: Double(i) / Double(hz), frame: rect, scale: 1, pointer: pointer, cat: cat, reduced: false)
                if surface.activity != .surface { break }
                if surface.pose.gulp > 0.5 {
                    if !gulping { breaths += 1 }
                    precondition(surface.center.y > rect.maxY - 78 && surface.pose.pitch < -0.55)
                }
                gulping = surface.pose.gulp > 0.5
            }
            precondition(surface.activity == .drift && breaths == 1)

            var calm = Finnegan()
            calm.request(.forage)
            var nips = 0
            var mouth = false
            for i in 0..<(hz * 5) {
                _ = calm.step(
                    now: Double(i) / Double(hz), frame: rect, scale: 1, pointer: pointer, cat: cat, reduced: false)
                if calm.pose.gulp > 0.25 && !mouth { nips += 1 }
                mouth = calm.pose.gulp > 0.25
            }
            precondition(nips == 2)
            print("Checked the turn, surface gulp and foraging at", hz, "Hz")
            for scale: CGFloat in [0.625, 1, 1.5, 2] {
                let small = CGRect(x: -800, y: 27, width: 500, height: 350)
                let old = fish.pose.phase
                for i in 0..<100 {
                    let update = fish.step(
                        now: 60 + Double(i) / 60, frame: small, scale: scale, pointer: pointer, cat: cat,
                        reduced: true)
                    precondition(update == nil && small.contains(fish.center))
                    if i > 0 { precondition(fish.pose.phase == 0 || fish.pose.phase == old) }
                }
            }
        }
        for a in [Finnegan.Activity.surface, .circle, .toy, .display, .rest, .doze] {
            precondition(seen.contains(a), "Missing \(a)")
        }
        print("Tested", seen.count, "fish activities, four sizes and Reduce Motion")
    }
}
