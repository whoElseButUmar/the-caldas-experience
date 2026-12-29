import Foundation

struct Perch: Equatable {
    let id: UInt32
    let left, right, y: CGFloat
    static let pawOffset: CGFloat = 6
    var isFloor: Bool { id == 0 }
    func clamp(_ x: CGFloat) -> CGFloat { max(left, min(x, right)) }

    static func floor(_ frame: CGRect, _ s: CGFloat) -> Perch {
        let pad = min(frame.width / 2, 132 * s)
        return Perch(id: 0, left: frame.minX + pad, right: frame.maxX - pad, y: frame.minY + pawOffset * s)
    }
}

// A route controls the paws. The actual pointer is still available to the eyes,
// petting gestures and toys, independently of where the kitten wants to go.
struct WanderStep {
    var feet: CGPoint
    var direction: Float
    var speed: Float = 0
    var pivot: Float?
    var flight: Float?
    var crouch: Float = 0
    var impact: Float = 0
    var hindImpact: Float = 0
    var vertical: Float = 0
    var effort: Float = 0
    var forward: Float = 0
    var lookDown: Float = 0
    var stalk: Float = 0
    var stretch: Float = 0
    var awake = false
    var social = false
    var napAge: Float?

    var airborne: Bool { flight != nil }
    var active: Bool { airborne || pivot != nil || speed > 0 || stretch > 0 || lookDown > 0 || stalk > 0 }

    func pose(_ p: inout Pose) {
        if speed > 0 {
            p.turn *= 0.46
            p.duck += 0.33 * stalk
            p.neckReach += 0.49 * stalk
            p.tailDrag -= 0.21 * stalk
            p.pitch += 0.15 * stalk
        }
        if lookDown > 0 {
            p.yaw += (direction * 0.78 - p.yaw) * lookDown
            p.pitch += (0.52 - p.pitch) * lookDown
            p.gaze.y = -0.16 * lookDown
            p.neckReach = 0.68 * lookDown
            p.tilt = -direction * 0.18 * lookDown
            p.rightPaw = V(0.08, 0.10, 0.35) * lookDown
            p.tip += lookDown * 0.6
        }
        if stretch > 0 {
            p.sit *= 1 - stretch
            p.stretch = stretch
            p.lid = max(p.lid, stretch * 0.85)
            p.wag = stretch
        }
        guard let u = flight else { return }
        let arc = 4 * u * (1 - u)
        p.sit = 0
        p.run = 0
        p.poise = 0
        p.yaw = direction * 1.37
        p.turn = 0
        p.pitch = -0.29 * vertical * arc + 0.16 * impact
        p.duck = crouch * 0.96 + impact * 0.88
        p.crouchRear = crouch * 0.67 + hindImpact * 0.49
        p.jump = (0.36 + 0.28 * effort) * arc
        p.airborne = ease(arc * 3)
        p.flightPose(u, vertical: vertical, forward: forward, lead: direction, power: effort)
        p.pupil = 0.48
        p.lid = impact * 0.34
    }
}

struct MeetingPoint {
    let ledge: Perch
    let x: CGFloat
    var speed: CGFloat = 106
    var facing: Float = 1
    var circling = false
}

struct Wander {
    var startingFraction: CGFloat
    var cautious: Bool
    init(startingFraction: CGFloat = 0.38, cautious: Bool = false) {
        self.startingFraction = startingFraction
        self.cautious = cautious
    }
    var perch: Perch { support }
    var canMeet: Bool { !inFlight && request == nil && approach == nil }

    private struct Leap {
        let start, end: CGPoint
        let perch: Perch
        let windup, duration, rise: CGFloat
    }
    private enum Phase {
        case pause, walk, peek, sleep, wake
        case leap(Leap)
    }
    enum Request { case window, nap, explore, dock }

    private var phase = Phase.pause
    private var floor = Perch.floor(.zero, 1)
    private var support = Perch.floor(.zero, 1)
    private var area = CGRect.zero
    private var scale: CGFloat = 1
    private var previousTime: Double?
    private var age: CGFloat = 0
    private var duration: CGFloat = 0
    private var direction: CGFloat = 1
    private var target: CGFloat = 0
    private var velocity: CGFloat = 0
    private var pivotRemaining: CGFloat = 0
    private var cruise: CGFloat = 0
    private var hunting = false
    private var visits = 0
    private var walks = 0
    private var napIn: CGFloat = 42
    private var request: Request?
    private var approach: Perch?
    private(set) var feet = CGPoint.zero
    var onWindow: Bool { !support.isFloor }
    var inFlight: Bool {
        if case .leap = phase { return true }
        return false
    }
    var sleeping: Bool {
        if case .sleep = phase { return true }
        return false
    }
    var needsFrequentScan: Bool { onWindow || approach != nil || inFlight }

    private var pursueAfter: Double = 0
    mutating func notice(_ fish: Encounter?, now: Double) {
        guard case .pause = phase, request == nil, approach == nil, now > pursueAfter,
            napIn > 4, let fish, fish.curious, abs(fish.offset.x) > 125, fish.offset.y < 138
        else { return }
        let step = CGFloat(fish.offset.x) * 0.55 * scale
        let goal = support.clamp(feet.x + step)
        guard abs(goal - feet.x) > 44 * scale else { return }
        pursueAfter = now + 10
        walk(to: goal, speed: 119)
        hunting = true
    }

    mutating func clearRequest() {
        request = nil
        approach = nil
    }

    // Resume from the pointer, even if the old perch is no longer there.
    mutating func leavePointer(at point: CGPoint, frame: CGRect, scale s: CGFloat) {
        area = frame
        scale = s
        floor = Perch.floor(frame, s)
        support = floor
        feet = CGPoint(x: floor.clamp(point.x), y: max(floor.y, min(frame.maxY, point.y)))
        approach = nil
        request = nil
        previousTime = nil
        if feet.y > floor.y + 2 * s {
            jump(to: floor, x: feet.x, falling: true)
        } else {
            feet.y = floor.y
            begin(.pause, for: 0.6)
        }
    }

    mutating func ask(_ command: Request) { request = command }

    private mutating func begin(_ next: Phase, for seconds: CGFloat = 0) {
        phase = next
        age = 0
        duration = seconds
        velocity = 0
        pivotRemaining = 0
        hunting = false
    }

    private mutating func walk(to x: CGFloat, speed: CGFloat) {
        target = support.clamp(x)
        direction = target >= feet.x ? 1 : -1
        begin(.walk)
        cruise = speed * scale
    }

    // A pointer pounce lands back on the same spot, even if the game ends midair.
    mutating func pounce(height: CGFloat, toward x: CGFloat? = nil) {
        guard !inFlight, support.isFloor else { return }
        jump(to: floor, x: x ?? feet.x, crest: height)
    }

    private mutating func jump(to ledge: Perch, x: CGFloat, falling: Bool = false, crest: CGFloat? = nil) {
        let end = CGPoint(x: ledge.clamp(x), y: ledge.y)
        let dx = end.x - feet.x
        let dy = end.y - feet.y
        if abs(dx) > 2 { direction = dx > 0 ? 1 : -1 }
        // Solve a parabola with the crest just above the higher landing.
        // Gravity stays constant during the flight, even on a long descent.
        let room = max(0, area.maxY - 134 * scale - max(feet.y, end.y))
        let extra = falling ? 0 : min(room, crest ?? (17 * scale + abs(dx) * 0.19))
        let high = max(0, dy) + extra
        let gravity = 2580 * scale
        let seconds = max(0.14, sqrt(2 * high / gravity) + sqrt(2 * (high - dy) / gravity))
        let rise = gravity * seconds * seconds * 0.5
        begin(
            .leap(
                Leap(start: feet, end: end, perch: ledge, windup: falling ? 0 : 0.32, duration: seconds, rise: rise)
            ))
        approach = nil
    }

    private mutating func visit(_ ledge: Perch) {
        let gap: CGFloat = direction * 104 * scale
        let landing = ledge.clamp(feet.x + gap)
        if abs(landing - feet.x) > 260 * scale {
            if onWindow {
                request = .window
                descend()
                return
            }
            let near = landing > feet.x ? landing - 132 * scale : landing + 132 * scale
            let start = support.clamp(near)
            if abs(start - feet.x) > 48 * scale {
                approach = ledge
                walk(to: start, speed: 175)
                return
            }
        }
        jump(to: ledge, x: landing)
    }

    private mutating func descend() {
        let step = direction * CGFloat.random(in: 82...176) * scale
        let x = abs(floor.clamp(feet.x + step) - feet.x) < 44 * scale ? feet.x - step : feet.x + step
        jump(to: floor, x: x)
    }

    private mutating func patrol() {
        let room = support.right - support.left
        guard room > 24 * scale else {
            begin(.pause, for: 3)
            return
        }
        let right = feet.x - support.left < room * 0.5
        let distance = min(room * CGFloat.random(in: 0.28...0.74), CGFloat.random(in: 225...510) * scale)
        let x = feet.x + (right ? distance : -distance)
        let style = walks % 5
        let pace: [CGFloat] = cautious ? [57, 95, 44, 286, 71] : [83, 139, 49, 315, 92]
        walk(to: x, speed: pace[style])
        hunting = style == 2
        walks += 1
    }

    private mutating func dockNap() {
        napIn = CGFloat.random(in: 68...112)
        begin(.sleep, for: CGFloat.random(in: 23...39))
    }

    private func matching(_ old: Perch, near x: CGFloat, in ledges: [Perch]) -> Perch? {
        ledges.filter { $0.id == old.id }.min { abs($0.clamp(x) - x) < abs($1.clamp(x) - x) }
    }

    mutating func update(
        frame: CGRect, scale s: CGFloat, ledges: [Perch], now: Double,
        busy: Bool, touching: Bool, reduced: Bool, meeting: MeetingPoint? = nil
    ) -> WanderStep {
        let dt = CGFloat(min(0.085, max(0, now - (previousTime ?? now))))
        previousTime = now
        let base = Perch.floor(frame, s)
        if area != frame || scale != s {
            let start = area == .zero ? frame.minX + frame.width * startingFraction : feet.x
            area = frame
            scale = s
            floor = base
            support = base
            feet = CGPoint(x: base.clamp(start), y: base.y)
            approach = nil
            begin(.pause, for: cautious ? 3.8 : 1.4)
        }
        if reduced {
            support = floor
            feet.y = floor.y
            request = nil
            approach = nil
            begin(.pause, for: 2)
            return WanderStep(feet: feet, direction: Float(direction))
        }
        if onWindow && !inFlight {
            if let updated = matching(support, near: feet.x, in: ledges),
                abs(updated.clamp(feet.x) - feet.x) < 46 * s, abs(updated.y - feet.y) < 64 * s
            {
                support = updated
                let smoothing = 1 - exp(-dt * 21)
                feet.x += (updated.clamp(feet.x) - feet.x) * smoothing
                feet.y += (updated.y - feet.y) * smoothing
                target = updated.clamp(target)
            } else {
                jump(to: floor, x: feet.x + direction * 37 * s, falling: true)
            }
        }
        if let meeting, !inFlight, !busy, !touching, request == nil {
            approach = nil
            var goal = meeting.ledge.clamp(meeting.x)
            if support.id != meeting.ledge.id {
                if onWindow && !meeting.ledge.isFloor {
                    descend()
                } else if abs(goal - feet.x) < 215 * s || onWindow {
                    jump(to: meeting.ledge, x: feet.x + max(-205 * s, min(205 * s, goal - feet.x)))
                } else {
                    goal = support.clamp(goal)
                }
            }
            if !inFlight {
                let delta = support.clamp(goal) - feet.x
                let sign: CGFloat = delta >= 0 ? 1 : -1
                let acceleration = (meeting.speed > 170 ? 945 : 423) * s
                let braking = acceleration * (cautious ? 0.76 : 0.91)
                let reverse = direction * sign < 0 && abs(delta) > 2 * s
                // Stop and pick up the inside forepaw before changing course.
                // Tiny corrections at the end of a step need no full pivot.
                if reverse && !meeting.circling && pivotRemaining == 0 && abs(delta) > 31 * s {
                    pivotRemaining = 0.43
                    direction = sign
                }
                let pivot = pivotRemaining > 0 ? Float(1 - pivotRemaining / 0.43) : nil
                pivotRemaining = max(0, pivotRemaining - dt)
                let remaining = max(0, abs(delta) - velocity * dt * 0.5)
                let desired = min(meeting.speed * s, sqrt(2 * braking * remaining))
                let push = CGFloat(ease(((pivot ?? 1) - 0.76) / 0.24))
                if reverse { velocity = 0 }
                velocity += max(-braking * dt, min(acceleration * dt, desired * push - velocity))
                let travel = min(abs(delta), dt * velocity)
                feet.x += sign * travel
                if abs(delta) > 0.2 {
                    direction = sign
                } else if pivot == nil {
                    direction = CGFloat(meeting.facing)
                }
                phase = .pause
                duration = 2.4
                age = 0
                hunting = false
                var step = WanderStep(feet: feet, direction: Float(direction))
                step.speed = Float(travel / max(dt, 0.0001))
                step.awake = true
                step.pivot = pivot
                step.social = true
                step.stalk = meeting.speed < 50 && travel > 0 ? 0.51 : 0
                return step
            }
        }
        if !inFlight {
            if touching {
                approach = nil
                begin(.pause, for: 2.6)
            }
            if busy && sleeping { begin(.pause, for: 2) }
            if busy || touching { return WanderStep(feet: feet, direction: Float(direction)) }
            napIn -= dt
            if let command = request {
                request = nil
                approach = nil
                switch command {
                case .nap:
                    if onWindow {
                        descend()
                        napIn = 0
                    } else {
                        dockNap()
                    }
                case .window:
                    if let ledge = ledges.first(where: { $0.id != support.id }) ?? ledges.first {
                        visits = 0
                        visit(ledge)
                    } else {
                        patrol()
                    }
                case .dock:
                    if onWindow {
                        descend()
                        request = .dock
                    } else {
                        patrol()
                    }
                case .explore: patrol()
                }
            }
        }

        pivotRemaining = 0
        age += dt
        var step = WanderStep(feet: feet, direction: Float(direction))
        switch phase {
        case .pause:
            if age >= duration {
                if napIn <= 0 {
                    if onWindow { descend() } else { dockNap() }
                } else if onWindow {
                    if visits == 0 && support.right - support.left > 88 * s {
                        visits = 1
                        patrol()
                    } else if visits < 2,
                        let other = ledges.first(where: {
                            $0.id != support.id && abs($0.clamp(feet.x) - feet.x) < 210 * s
                        })
                    {
                        visits = 2
                        visit(other)
                    } else {
                        descend()
                    }
                } else if walks > 0 && walks % 2 == 1, let ledge = ledges.randomElement() {
                    visits = 0
                    visit(ledge)
                    walks += 1
                } else {
                    patrol()
                }
            }
        case .walk:
            if let intended = approach, matching(intended, near: target, in: ledges) == nil {
                approach = nil
                begin(.pause, for: 1.2)
                break
            }
            let distance = abs(target - feet.x)
            direction = target >= feet.x ? 1 : -1
            let acceleration = 580 * s
            let top = hunting && distance < min(96 * s, age * 65 * s) ? 224 * s : cruise
            let speed = min(top, sqrt(2 * acceleration * distance))
            velocity += max(-acceleration * dt, min(acceleration * dt, speed - velocity))
            let travel = min(distance, velocity * dt)
            feet.x += direction * travel
            step.speed = Float(travel / max(0.0001, dt))
            step.stalk = hunting ? Float(max(0, min(1, (distance / s - 68) / 40))) : 0
            step.awake = true
            if distance - travel < 0.2 {
                feet.x = target
                if let intended = approach, let ledge = matching(intended, near: feet.x, in: ledges),
                    abs(ledge.clamp(feet.x) - feet.x) < 270 * s
                {
                    jump(to: ledge, x: feet.x + direction * 105 * s)
                } else {
                    approach = nil
                    begin(.pause, for: onWindow ? 3.8 : CGFloat.random(in: 2.6...5.7))
                }
            }
        case .leap(let leap):
            if !leap.perch.isFloor {
                let landing = matching(leap.perch, near: leap.end.x, in: ledges)
                if landing == nil || abs((landing?.y ?? 0) - leap.end.y) > 12 * s
                    || abs((landing?.clamp(leap.end.x) ?? 0) - leap.end.x) > 12 * s
                {
                    if age <= leap.windup && !onWindow {
                        begin(.pause, for: 1.3)
                    } else {
                        jump(to: floor, x: feet.x + direction * 38 * s, falling: true)
                    }
                    break
                }
            }
            let u = min(1, max(0, (age - leap.windup) / leap.duration))
            let landed = age - leap.windup - leap.duration
            feet.x = leap.start.x + (leap.end.x - leap.start.x) * u
            feet.y = leap.start.y + (leap.end.y - leap.start.y) * u + leap.rise * u * (1 - u)
            step.flight = Float(u)
            step.social = meeting != nil
            step.awake = true
            let dy = leap.end.y - leap.start.y
            let duration = leap.duration * s
            let takeoff = Float((leap.rise + dy) / duration)
            let arrival = Float((leap.rise - dy) / duration)
            let force = limit(arrival / 1380, 0.42, 1)
            step.forward = limit(Float(abs(leap.end.x - leap.start.x) / duration) / 370, 0.29, 1)
            step.effort = limit(max(takeoff, arrival) / 1240, 0.51, 1)
            step.vertical = limit((takeoff - (takeoff + arrival) * Float(u)) / 950, -1, 1)
            if leap.windup > 0 {
                step.crouch =
                    window(Float(age), 0.04, Float(leap.windup) + 0.03, 0.11)
                    * limit(takeoff / 1240, 0.48, 1)
            }
            step.impact = force * window(Float(landed), -0.032, 0.24, 0.084)
            step.hindImpact = force * window(Float(landed), 0.018, 0.287, 0.103)
            if landed >= 0 {
                support = leap.perch
                if landed > 0.29 {
                    if onWindow {
                        begin(.peek, for: 2.2)
                    } else if napIn <= 0 {
                        dockNap()
                    } else {
                        begin(.pause, for: CGFloat.random(in: 3...5))
                    }
                }
            }
        case .peek:
            step.lookDown = window(Float(age), 0, Float(duration), 0.55)
            step.awake = true
            if age >= duration { begin(.pause, for: 3.6) }
        case .sleep:
            step.napAge = Float(age)
            if age >= duration { begin(.wake, for: 1.65) }
        case .wake:
            step.awake = true
            step.stretch = window(Float(age), 0, 1.65, 0.52)
            if age >= duration { begin(.pause, for: 1) }
        }
        step.direction = Float(direction)
        step.feet = feet
        return step
    }
}
