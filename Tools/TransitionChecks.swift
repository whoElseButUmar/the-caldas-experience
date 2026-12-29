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

    // Copy the simulation at four different points in a gesture. Each new
    // command gets exactly the same starting pose and incoming velocity.
    static func switches<Pet, Command: Equatable>(
        _ initial: Pet, _ commands: [Command],
        start: (inout Pet, Command) -> Void, step: (inout Pet, Double) -> Void,
        smooth: (Pet, Pet) -> Bool
    ) -> Int {
        var count = 0
        for first in commands {
            var pet = initial
            step(&pet, 0)
            start(&pet, first)
            for frame in 1...213 {
                step(&pet, Double(frame) / 60)
                guard [32, 68, 131, 213].contains(frame) else { continue }
                for second in commands where second != first {
                    var copy = pet
                    start(&copy, second)
                    step(&copy, Double(frame + 1) / 60)
                    precondition(smooth(pet, copy), "Abrupt change from \(first) to \(second) at frame \(frame)")
                    count += 1
                }
            }
        }
        return count
    }

    enum Command: Equatable {
        case play(Play), antic(Antic)
    }

    static func checkSwitches() {
        var count = 0
        let actions = Play.allCases.map(Command.play) + Antic.allCases.map(Command.antic)
        for amelia in [false, true] {
            count += switches(Motion(spontaneous: false, amelia: amelia), actions) { pet, command in
                switch command {
                case .play(let action): pet.play(action)
                case .antic(let antic): pet.performAntic(antic)
                }
            } step: { pet, time in
                pet.update(pointer: pointer, frame: field, scale: 1, time: time, reduced: false)
            } smooth: { old, new in
                let a = old.pose, b = new.pose
                return max(length(a.left - b.left), length(a.rightPaw - b.rightPaw)) < 0.21
                    && length(V(a.turn - b.turn, a.tilt - b.tilt, a.pitch - b.pitch)) < 0.16
                    && length(V(a.sit - b.sit, a.lie - b.lie, a.boxing - b.boxing)) < 0.13
                    && abs(angleDifference(a.roll, b.roll)) < 0.12
                    && abs(angleDifference(a.yaw, b.yaw)) < 0.24 && abs(a.jump - b.jump) < 0.16
            }
        }
        count += switches(Ducky(), DuckTrick.allCases) { $0.request($1) } step: { bird, time in
            bird.step(now: time, frame: field, scale: 1, pointer: pointer, touched: false,
                      caldas: CGPoint(x: 550, y: 50), amelia: CGPoint(x: 750, y: 50),
                      fish: CGPoint(x: 850, y: 100), canChase: true, reduced: false)
        } smooth: { old, new in
            let a = old.pose, b = new.pose
            return length(V(a.glance - b.glance, a.tilt - b.tilt, a.pitch - b.pitch)) < 0.17
                && abs(angleDifference(a.spin, b.spin)) < 0.15
                && abs(a.flap - b.flap) < 0.26 && abs(a.jump - b.jump) < 3.6
        }
        count += switches(Finnegan(), Finnegan.Activity.allCases) { $0.request($1) } step: { fish, time in
            _ = fish.step(now: time, frame: field, scale: 1, pointer: pointer, cat: nil, reduced: false)
        } smooth: { old, new in
            abs(old.pose.pitch - new.pose.pitch) < 0.07 && abs(old.pose.gulp - new.pose.gulp) < 0.16
        }
        print("Checked the first frame after \(count) action switches at 60 Hz")
    }

    static func main() {
        checkSwitches()
        for hz in [15, 30, 60, 120] {
            kitten(hz, amelia: false)
            kitten(hz, amelia: true)
            duck(hz)
            fish(hz)
            print("Checked interrupted gestures and landings at \(hz) Hz")
        }
    }
}
