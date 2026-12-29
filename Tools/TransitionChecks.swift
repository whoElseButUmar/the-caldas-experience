import Foundation
import simd

@main struct TransitionChecks {
    static let field = CGRect(x: 0, y: 0, width: 1500, height: 900)
    static let pointer = CGPoint(x: 650, y: 450)

    static func kitten(_ hz: Int, amelia: Bool) {
        var cat = Motion(spontaneous: false, amelia: amelia)
        var frame = 0
        func tick() {
            frame += 1
            cat.update(pointer: pointer, frame: field, scale: 1, time: Double(frame) / Double(hz), reduced: false)
        }
        tick()
        cat.play(.highFive)
        for _ in 0..<hz { tick() }
        let raised = cat.pose.rightPaw.y
        cat.play(.roll)
        tick()
        let drop = raised - cat.pose.rightPaw.y
        for _ in 0..<hz { tick() }
        let tilt = cat.pose.roll
        cat.play(.pet)
        tick()
        let unroll = abs(cat.pose.roll - tilt)
        precondition(raised > 1.4 && abs(tilt) > 0.87)
        precondition(drop >= 0 && drop * Float(hz) < 6.1 && unroll * Float(hz) < 3.5)
        for _ in 0..<hz { tick() }
        precondition(abs(cat.pose.roll) < 0.005 && cat.pose.rightPaw.y < 0.02)
        cat.performAntic(.tail)
        for _ in 0..<hz { tick() }
        let phase = cat.pose.phase
        cat.play(.pet)
        tick()
        precondition(abs(angleDifference(cat.pose.phase, phase)) < 0.01)
        cat.play(.jump)
        for _ in 0...hz / 2 { tick() }
        let apex = cat.pose.jump
        cat.play(.pet)
        tick()
        precondition(apex > 0.4 && (apex - cat.pose.jump) * Float(hz) < 3.2)
        for _ in 0..<hz { tick() }
        precondition(cat.pose.jump < 0.001)
    }

    static func duck(_ hz: Int) {
        var duck = Ducky()
        func tick(_ i: Int) {
            duck.step(now: Double(i) / Double(hz), frame: field, scale: 1, pointer: pointer,
                      touched: false, caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false)
        }
        duck.request(.twirl)
        for i in 0...hz { tick(i) }
        let turning = duck.pose.spin
        duck.request(.preen)
        tick(hz + 1)
        let step = angleDifference(duck.pose.spin, turning)
        precondition(turning > 0.8 && abs(step) * Float(hz) < 3.3)
        if hz >= 60 { precondition(step > 0) }
        for i in (hz + 2)...(3 * hz) { tick(i) }
        precondition(abs(duck.pose.spin) < 0.005)
        duck.request(.hop)
        let end = 3 * hz + 1 + hz / 2
        for i in (3 * hz + 1)...end { tick(i) }
        let apex = duck.pose.jump
        duck.request(.preen)
        tick(end + 1)
        precondition(apex > 17 && (apex - duck.pose.jump) * Float(hz) < 80)
        for i in (end + 2)...(end + hz) { tick(i) }
        precondition(duck.pose.jump == 0)
    }

    static func fish(_ hz: Int) {
        var fish = Finnegan()
        fish.request(.surface)
        for i in 0...(15 * hz) {
            let gulp = fish.pose.gulp
            if gulp > 0.85 { fish.request(.drift) }
            _ = fish.step(now: Double(i) / Double(hz), frame: field, scale: 1, pointer: pointer,
                          cat: nil, reduced: false)
            if gulp > 0.85 {
                precondition(abs(gulp - fish.pose.gulp) * Float(hz) < 5)
                return
            }
        }
        preconditionFailure("Surface breath never started")
    }

    static func main() {
        for hz in [15, 30, 60, 120] {
            kitten(hz, amelia: false)
            kitten(hz, amelia: true)
            duck(hz)
            fish(hz)
            print("Checked interrupted gestures and landings at \(hz) Hz")
        }
    }
}
