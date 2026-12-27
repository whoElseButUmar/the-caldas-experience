import Foundation

@main
struct WanderChecks {
    static func main() {
        let screen = CGRect(x: 0, y: 60, width: 1280, height: 810)
        let front = Ledges.Window(id: 1, rect: CGRect(x: 490, y: 95, width: 300, height: 475))
        let rear = Ledges.Window(id: 2, rect: CGRect(x: 230, y: 90, width: 850, height: 330))
        let pieces = Ledges.exposed([front, rear], in: screen, scale: 1)
        precondition(pieces.count == 3 && pieces[1].right == 439 && pieces[2].left == 841)
        let cover = Ledges.Window(id: 3, rect: screen)
        precondition(Ledges.exposed([cover, front, rear], in: screen, scale: 1).isEmpty)
        precondition(Ledges.exposed([front], in: screen, scale: 2).isEmpty)
        for s: CGFloat in [0.625, 1, 1.5, 2] {
            for hz in [15, 30, 60] {
                exercise(s, hz)
                checkPointer(s, hz)
            }
        }
        print(
            "Passed autonomous movement, ledge occlusion, jumps, recovery, naps and Reduce Motion at four sizes and three update rates."
        )
    }

    private static func checkPointer(_ s: CGFloat, _ hz: Int) {
        let frame = CGRect(x: -1280, y: 60, width: 1280, height: 810)
        var him = Motion(spontaneous: false)
        var her = Motion(spontaneous: false, amelia: true)
        var t = 0.0
        for x in [frame.midX, frame.minX, frame.maxX, frame.midX] {
            let pt = CGPoint(x: x, y: frame.midY)
            for _ in 0..<(hz * 4) {
                t += 1 / Double(hz)
                him.update(pointer: pt, frame: frame, scale: s, time: t, reduced: false, pairedFollow: true)
                her.update(pointer: pt, frame: frame, scale: s, time: t, reduced: false, pairedFollow: true)
                precondition(her.feet.x - him.feet.x > 140 * s, "Pointer followers overlapped")
                precondition(frame.contains(her.feet) && frame.contains(him.feet))
            }
            precondition(abs((her.feet.x - him.feet.x) / s - 152) < 5)
        }
        let here = CGPoint(x: frame.midX - 150, y: frame.midY)
        for _ in 0..<(hz * 3) {
            t += 1 / Double(hz)
            her.update(pointer: here, frame: frame, scale: s, time: t, reduced: false)
        }
        precondition(abs(her.feet.x - here.x - 58 * s) < 5 * s)
        var walk = Wander(startingFraction: 0.67, cautious: true)
        walk.leavePointer(at: her.feet, frame: frame, scale: s)
        precondition(walk.inFlight && walk.feet == her.feet)
        for _ in 0..<(hz * 2) {
            t += 1 / Double(hz)
            _ = walk.update(frame: frame, scale: s, ledges: [], now: t, busy: false, touching: false, reduced: false)
        }
        precondition(!walk.inFlight && walk.feet.y == Perch.floor(frame, s).y)
    }

    private static func exercise(_ s: CGFloat, _ hz: Int) {
        let frame = CGRect(x: -1480, y: 170, width: 1440, height: 890)
        let floor = Perch.floor(frame, s)
        let ledge = Perch(id: 4, left: -950, right: -420, y: floor.y + 235 * s)
        var world = [ledge]
        var pet = Wander()
        var motion = Motion(spontaneous: false)
        var time = 0.0
        var walked = false
        var landed = false
        var slept = false
        var peeked = false
        var stretched = false
        @discardableResult func tick(touch: Bool = false, reduced: Bool = false, busy: Bool = false) -> WanderStep {
            time += 1 / Double(hz)
            let step = pet.update(
                frame: frame, scale: s, ledges: world, now: time, busy: busy, touching: touch, reduced: reduced)
            let pointer = CGPoint(x: 1800 * cos(22 * time), y: 2000 * sin(12 * time))
            motion.update(
                pointer: pointer, frame: frame, scale: s, time: time, reduced: reduced, hold: touch, route: step)
            let f = motion.feet
            precondition(abs(f.x - step.feet.x) < 0.01 && abs(f.y - step.feet.y) < 0.01)
            precondition(
                f.x >= floor.left - 0.01 && f.x <= floor.right + 0.01 && f.y >= floor.y - 0.01
                    && f.y <= frame.maxY - 131 * s + 0.01)
            walked = walked || step.speed > 0
            landed = landed || pet.onWindow && !pet.inFlight
            peeked = peeked || step.lookDown > 0
            slept = slept || motion.state == .asleep && !pet.onWindow
            stretched = stretched || step.stretch > 0
            return step
        }
        for _ in 0..<(hz * 120) { tick() }
        precondition(walked && landed && slept && peeked && stretched)
        pet.ask(.window)
        for _ in 0..<(hz * 12) {
            tick()
            if pet.onWindow && !pet.inFlight { break }
        }
        precondition(pet.onWindow && !pet.inFlight)
        world[0] = Perch(id: 4, left: -950, right: -420, y: ledge.y - 20 * s)
        for _ in 0..<hz { tick() }
        precondition(abs(pet.feet.y - world[0].y) < 0.1)
        world = []
        for _ in 0..<(2 * hz) { tick() }
        precondition(!pet.onWindow && !pet.inFlight && pet.feet.y == floor.y)
        world = [ledge]
        pet.ask(.window)
        for _ in 0..<(hz * 12) {
            if (tick().flight ?? 0) > 0.28 { break }
        }
        precondition(pet.inFlight)
        world = []
        for _ in 0..<(2 * hz) { tick() }
        precondition(!pet.onWindow && !pet.inFlight && pet.feet.y == floor.y)
        pet.ask(.nap)
        for _ in 0..<(7 * hz) { tick() }
        precondition(motion.state == .asleep && pet.sleeping)
        tick(touch: true)
        precondition(!pet.sleeping)
        let pinned = pet.feet
        pet.ask(.explore)
        for _ in 0..<(2 * hz) { tick(busy: true) }
        precondition(pet.feet == pinned)
        for _ in 0..<(2 * hz) { tick() }
        precondition(pet.feet != pinned)
        world = [ledge]
        pet.ask(.window)
        let still = tick(reduced: true).feet
        for _ in 0..<(10 * hz) { precondition(tick(reduced: true).feet == still) }
    }
}
