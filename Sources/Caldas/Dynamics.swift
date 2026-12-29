import Foundation
#if !WINDOWS_PORT
import simd
#endif

// Small spring steps let moving parts settle at the same rate during play
// and during the lower frame rate used for sleep.
private struct Spring {
    var value: Float = 0, velocity: Float = 0
    mutating func step(_ target: Float, _ h: Float, _ frequency: Float, _ damping: Float) {
        velocity += (target - value) * frequency * frequency * h
        velocity *= exp(-2 * damping * frequency * h)
        value += velocity * h
    }
}

struct Dynamics {
    private var shoulders = Spring(), head = Spring(), left = Spring(), right = Spring()
    private var sway = Spring(), bounce = Spring(), trail = Spring()
    private var lastYaw: Float = 0, lastPitch: Float = 0, lastHeight: Float = 0
    private var silk = Spring()
    private var speed: Float = 0, vertical: Float = 0
    private var tail = [V](), velocity = [V]()
    private var directions = [V](repeating: .zero, count: tailCount)
    static let segment: Float = 0.138
    private var side: Float = 0

    mutating func update(_ p: inout Pose, speed current: Float, dt: Float) {
        let heading = p.yaw + p.turn
        if tail.isEmpty {
            speed = current
            lastPitch = p.pitch
            lastHeight = p.jump
            lastYaw = heading
        }
        let fall = (p.jump - lastHeight) / dt
        let impact = limit((min(fall, 0) - min(vertical, 0)) * 0.32) * ease(1 - p.jump * 4)
        let acceleration = limit((current - speed) / (dt * 66), -1, 1)
        let turn = limit(angleDifference(heading, lastYaw) / dt, -10, 10)
        let pitch = limit((p.pitch - lastPitch) / dt, -7, 7)
        speed = current
        lastHeight = p.jump
        lastYaw = heading
        lastPitch = p.pitch
        vertical = fall
        shoulders.velocity += impact * 2.22
        head.velocity += impact * 1.46
        let steps = max(1, Int(ceil(dt * 120)))
        let h = dt / Float(steps)
        for _ in 0..<steps {
            shoulders.step(-0.043 * acceleration, h, 27, 0.52)
            head.step(-0.041 * acceleration - 0.012 * pitch + 0.53 * shoulders.value, h, 32, 0.56)
            // Free paws trail the chest on takeoff. The rig blends the
            // springs out at contact so they cannot pull a planted foot.
            sway.step(-0.023 * turn, h, 17, 0.46)
            bounce.step(-0.036 * fall, h, 23, 0.44)
            trail.step(-0.167 * acceleration, h, 18, 0.48)
            let flop = 0.009 * pitch + 0.035 * fall
            left.step(flop + 0.018 * turn, h, 38, 0.39)
            right.step(flop - 0.018 * turn, h, 36, 0.41)
            if p.amelia || p.bowInMouth {
                let beat = p.moving * 0.155 * sin(p.phase * 2 - 0.43)
                let wind = 0.031 * turn - 0.071 * fall + 0.018 * pitch
                silk.step(beat + wind + p.flick + right.value, h, 23, 0.37)
            }
        }
        p.pendulum = V(
            limit(sway.value, -0.19, 0.19), limit(bounce.value, -0.132, 0.132), limit(trail.value, -0.2, 0.2))
        p.earSwing = SIMD2(limit(left.value, -0.19, 0.19), limit(right.value, -0.19, 0.19))
        p.ribbonSwing = limit(silk.value, -0.56, 0.56)
        p.nod = limit(head.value, -0.112, 0.112)
        p.load = limit(shoulders.value, -0.046, 0.112)
        let base = p.pelvis + V(0.1, 0.102, -0.334)
        // Pick a side as he sits. A small turn while seated should never
        // pull the entire plume through him to the other side.
        let facing = sin(p.yaw)
        if side == 0 { side = facing > 0.28 ? -1 : 1 }
        let rest = p.tailRest < 0 ? max(p.sit, p.lie) : p.tailRest
        if rest < 0.04 {
            if facing > 0.42 { side = -1 }
            if facing < 0.14 { side = 1 }
        }
        p.wrap = side
        let guide = p.tailGuide(from: base)
        if tail.isEmpty {
            tail = guide.map { $0 - base }
            velocity = [V](repeating: .zero, count: tailCount + 1)
        }
        // Keep the spring state relative to the rump. Length and floor
        // corrections affect the rendered chain only. Feeding them back as
        // velocities made the last few joints bounce on a stationary floor.
        let floor = 0.166 - 1.9 * ease(abs(p.roll) * 1.35) - 0.59 * p.jump
        var chain = [base]
        chain.reserveCapacity(tailCount + 1)
        var previous = V.zero
        for j in 1...tailCount {
            let u = Float(j) / Float(tailCount)
            let omega = 42 - 23 * u
            let inertia = V(3.1 * turn, -3.6 - 7 * fall, -17 * acceleration) * u
            let target = guide[j] - base + inertia / (omega * omega)
            // Exact critically damped response for this frame interval.
            let offset = tail[j] - target
            let slope = velocity[j] + omega * offset
            let decay = exp(-omega * dt)
            tail[j] = target + (offset + dt * slope) * decay
            velocity[j] = (velocity[j] - dt * omega * slope) * decay

            let parent = chain[j - 1]
            let tangent = tail[j] - tail[j - 1]
            var dir = norm(tangent + 0.044 * (tail[j] + base - parent))
            if length_squared(dir) < 0.5 { dir = j == 1 ? -front : previous }
            if j > 1 {
                let cosAngle = dot(previous, dir)
                let smooth = 0.14 + 0.61 * ease((0.96 - cosAngle) * 1.32)
                dir = norm(blend(dir, previous, smooth))
            }
            // Limit sudden turns when the upright and resting poses cross.
            let old = directions[j - 1]
            if length_squared(old) > 0.5 {
                let change = length(dir - old)
                dir = norm(blend(old, dir, dt * 6.5 / max(0.0001, change)))
            }
            let minY = limit((floor - parent.y) / Self.segment, -1, 1)
            if dir.y < minY {
                let flat = V(dir.x, 0, dir.z)
                let across = length_squared(flat) > 0.000001 ? norm(flat) : -front
                dir = across * sqrt(max(0, 1 - minY * minY)) + up * minY
            }
            directions[j - 1] = dir
            previous = dir
            chain.append(parent + dir * Self.segment)
        }
        p.tailJoints = chain
    }
}

// Carry the joint's velocity across changes of intent. A distant goal moves
// the spring's anchor only as far as the joint can comfortably reach.
struct JointResponse {
    private let dt: Float
    private let frequency: Float
    private let decay: Float

    init(_ dt: Float, _ frequency: Float) {
        self.dt = dt
        self.frequency = frequency
        decay = exp(-frequency * dt)
    }

    func follow(_ current: Float, _ target: Float, _ velocity: inout Float, speed: Float) -> Float {
        let reach = 2 * speed / frequency
        let gap = limit(target - current, -reach, reach)
        let slope = velocity - frequency * gap
        velocity = (velocity - frequency * dt * slope) * decay
        return current + gap * (1 - decay) + slope * (dt * decay)
    }

    func follow(_ current: V, _ target: V, _ velocity: inout V, speed: Float) -> V {
        let delta = target - current
        let reach = 2 * speed / frequency
        let gap = delta * min(1, reach / max(length(delta), 0.00001))
        let slope = velocity - frequency * gap
        velocity = (velocity - frequency * dt * slope) * decay
        return current + gap * (1 - decay) + slope * (dt * decay)
    }
}

// A new action can clear its jump target in midair. Limit the descent to
// what gravity could have added since the previous frame.
struct Landing {
    private var descent: Float = 0

    mutating func follow(_ current: Float, _ target: Float, dt: Float, gravity: Float) -> Float {
        guard dt > 0 else { return current }
        let next = max(0, target, current - (descent + gravity * dt) * dt)
        descent = next > 0 ? max(0, (current - next) / dt) : 0
        return next
    }
}

struct KittenMomentum {
    var landing = Landing()
    var neck = V.zero, body = V.zero, shift = V.zero
    var foreLeft = V.zero, foreRight = V.zero
    var hindLeft = V.zero, hindRight = V.zero
    var roll: Float = 0, run: Float = 0
}
