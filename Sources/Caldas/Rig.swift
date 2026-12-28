import Foundation
#if !WINDOWS_PORT
import simd
#endif

enum Play: String, CaseIterable {
    case yarn = "Yarn Ball"
    case butterfly = "Butterfly"
    case feather = "Feather"
    case laser = "Laser Dot"
    case snack = "Fish Treat"
    case pet = "Chin Scratches"
    case highFive = "High Five"
    case roll = "Roll Over"
    case dance = "Stand Up"
    case jump = "Spring Up"
    case nap = "Take a Nap"
    var duration: Float {
        switch self {
        case .yarn, .butterfly, .feather, .laser: return 12
        case .nap: return 18
        case .snack, .pet: return 4
        default: return 2.5
        }
    }
}

struct Pose {
    var t: Float = 0, yaw: Float = 0, turn: Float = 0, pitch: Float = 0, tilt: Float = 0
    var gaze = V.zero, pupil: Float = 0.337, lid: Float = 0, ear: Float = 0, flick: Float = 0
    var leapPitch: Float = 0, airborne: Float = 0
    var wind: Float = 0, jump: Float = 0, sit: Float = 1, run: Float = 0, phase: Float = 0
    var breath: Float = 0, duck: Float = 0, lie: Float = 0, curl: Float = 0, stretch: Float = 0
    var boxing: Float = 0, roll: Float = 0, wag: Float = 0, swirl: Float = 0, tailDrag: Float = 0
    var wash: Float = 0, mouth: Float = 0, lick: Float = 0
    var yawn: Float = 0, scoop: Float = 0, sweep: Float = 0
    var toeWash: Float = 0, furWash: Float = 0
    var left = V.zero, rightPaw = V.zero
    var toy: Play? = nil, prop = V.zero, spin: Float = 0, propSize: Float = 1

    // Distance in body units per full stride. Stance moves backwards at
    // ground speed. The toes flex only after they leave the ground.
    var strideLength: Float = 1.76, bend: Float = 0, balance: Float = 0
    var tailRest: Float = -1, tip: Float = 0, neckReach: Float = 0
    var weight: Float = 0, flank: Float = 0

    var crouchRear: Float = 0, arch: Float = 0, groom: Float = 0
    var backL = V.zero, backR = V.zero, shift = V.zero
    var trails = SIMD2<Float>.zero
    var pile: Float = 0, wink: Float = 0
    var earSwing = SIMD2<Float>.zero
    var load: Float = 0, nod: Float = 0
    var pendulum = V.zero
    var tailJoints = [V]()
    var poise: Float = 1
    var upright: Float { sit * poise }
    var wrap: Float = 0
    var amelia = false
    var bowInMouth = false
    var ribbonSwing: Float = 0
    var embrace: Float = 0
    var nest: Float = 0
    var contact = V.zero
    var toeCorrection = SIMD4<Float>.zero
    var footholds = [V](repeating: .zero, count: 4)
    var clearance: Float = 0
    var greeting: Float = 0

    // Use the same hinge for the chin, the soft tissue and the bite target.
    var jawAngle: Float { 0.492 * limit(mouth + 0.137 * lick) }
    var jawHinge: M {
        let pivot = V(0, -0.191, 0.233)
        return position(pivot) * rotation(jawAngle, right) * position(-pivot)
    }
    var bitePoint: V { blend(V(0, -0.317, 0.609), point(jawHinge, V(0, -0.328, 0.609)), 0.5) }

    // The four columns describe the tongue from root to tip in head coordinates.
    // Resolve contact after the paws and the head have settled for this frame.
    private func tongueCurve(_ bones: [M]) -> M {
        let gape = jawAngle / 0.492
        let root = V(0, -0.322 - 0.124 * gape, 0.47)
        let reach = limit(lick)
        let contact = limit(max(furWash, max(wash, toeWash)))
        let curl = limit(scoop) * (1 - contact)
        let lift = yawn * (1 - reach)
        var tip = V(0.009 * lift, -0.316 - 0.149 * gape + 0.026 * lift, 0.534 + 0.077 * gape + 0.092 * lift)
        var goal = V(sweep, -0.375 + 0.184 * curl, 0.793 - 0.067 * curl)
        if contact > 0.001 {
            var stroke = V(sweep, -0.435 + 0.115 * scoop, 0.798 - 0.057 * scoop)
            if max(wash, toeWash) > 0.001 {
                let paw = toeWash > wash ? Part.footL : .pawL
                let center = point(bones[Part.head.rawValue].inverse, point(bones[paw.rawValue], .zero))
                let normal = norm(root - center)
                let slide = V(0, scoop - 0.5, 0) * 0.135
                let surface = center + 0.16 * normal + slide - normal * dot(normal, slide)
                let delta = surface - root
                let target = root + norm(delta) * min(0.41, length(delta))
                stroke = blend(stroke, target, max(wash, toeWash))
            }
            goal = blend(goal, stroke, contact)
        }
        tip = blend(tip, goal, reach)
        let base = root + V(0, -0.014 * gape + 0.018 * lift, 0.064 + 0.055 * reach)
        var bend = blend(base, tip, 0.55)
        bend.y -= 0.08 * lift + reach * (0.038 + 0.102 * curl)
        bend.z += 0.102 * curl * reach
        return M(columns: (Q(root, 1), Q(base, 1), Q(bend, 1), Q(tip, 1)))
    }

    var moving: Float { ease(run / 0.265) }
    var gallop: Float { ease((run - 0.646) / 0.354) }
    // Forefeet catch the landing just after full extension. The back rounds
    // between forefoot support and the next hind push.
    var gather: Float { gallop * (0.5 + 0.5 * cos(phase - 2.49)) }

    private struct Step {
        var offset: V
        var fold, support, swing: Float
    }

    private func footfall(_ side: Float, hind: Bool) -> Step {
        let trot = ease((run - 0.295) / 0.347)
        let bound = gallop
        // Regular walking has a longer forelimb stance. The difference
        // disappears as diagonal pairs take over at a trot.
        let stance = (hind ? 0.60 : 0.64) * (1 - trot) + 0.49 * trot - 0.183 * bound
        let beat: Float = side < 0 ? 0 : 0.5 - 0.407 * bound
        let delay: Float = hind ? 0.245 + 0.255 * trot - 0.047 * bound : 0
        let raw = phase / (2 * Float.pi) + beat + delay
        let cycle = raw - floor(raw)
        let swing = max(0, (cycle - stance) / (1 - stance))
        let weight = ease(cycle * 9) * ease((stance - cycle) * 8) * moving
        // A hind paw follows its forepaw into nearly the same print at a walk.
        // Lift the wrist early, pass under the chest, then open before touchdown.
        let arch = sin(.pi * swing)
        let flex = arch * arch * (1 + 0.53 * cos(.pi * swing))
        let fold = ease(swing * 4.1) * ease((0.76 - swing) * 3.18) * moving
        let reach = ease(swing) + arch * arch * (0.047 - 0.06 * bound)
        // The gallop opens into a long airborne reach before landing.
        // Keep that extra extension out of the grounded portion of the step.
        let extensionBeat = hind ? -ease((0.48 - swing) * 4.3) : ease((swing - 0.53) * 4.6)
        let advance = strideLength * (stance * 0.5 - cycle + reach) + bound * extensionBeat * arch * arch * 0.49
        let height: Float = hind ? 0.157 + 0.049 * trot + 0.166 * bound : 0.176 + 0.066 * trot + 0.193 * bound
        let width: Float = hind ? 0.041 + 0.077 * bound : -0.023
        let pos = V(side * width * flex, height * flex, advance) * moving
        return Step(offset: pos, fold: fold, support: weight, swing: arch * arch * moving)
    }

    // Position along the walking axis before any correction for ground contact.
    func sole(_ i: Int) -> (Float, Bool) {
        let rear = i >= 2
        let step = footfall(i % 2 == 0 ? -1 : 1, hind: rear)
        let z = rear ? rearTrack + 0.06 * moving - 0.137 * gallop : 0.65 + 0.271 * gallop
        return (z + step.offset.z, step.swing < 0.0001)
    }

    private var rearTrack: Float {
        -0.639 + 0.145 * sit - 0.17 * max(0, 1 - sit - lie - stretch - boxing)
    }

    var pelvis: V {
        let bound = gallop
        let standing = max(0, 1 - sit - lie - stretch - boxing)
        let compression = 0.076 * bound + 0.086 * duck
        let hipSwing = -0.056 * moving * (1 - bound) * sin(phase + 1.53) - 0.088 * bend + 0.036 * weight
        let rumpBob = moving * (1 - bound) * 0.044 * cos(2 * phase - 0.65) + 0.113 * bound * cos(phase - 1.08)
        let pelvisY: Float =
            0.787 - 0.195 * sit - 0.293 * lie + 0.335 * stretch + 0.459 * standing - 0.488 * crouchRear
        let waist = rearTrack - 0.134 * bound + 0.382 * gather
        return V(hipSwing + 0.158 * flank, pelvisY - compression + rumpBob - 0.51 * load, waist)
    }

    func tailGuide(from base: V) -> [V] {
        var path = [base]
        path.reserveCapacity(tailCount + 1)
        let side = wrap == 0 ? (sin(yaw) > 0.44 ? Float(-1) : 1) : wrap
        let rest = tailRest < 0 ? max(sit, lie) : tailRest
        let rolling = ease(abs(roll) * 1.9)
        let stream = ease((run - 0.32) / 0.66)
        let carried = 0.19 * abs(bend) + 0.081 * (1 - cos(t * 1.68))
        let lower = stream + (1 - stream) * (carried * (1 - max(0, greeting)) + 0.39 * max(0, -greeting))
        // Extend the tail behind the hips as a counterweight before lift-off.
        let counterbalance = ease(1.54 * jump + 0.83 * crouchRear)
        let drift = tailDrag - 0.25 * bend
        let hook = 0.5 + 0.13 * sin(t * 1.87) + 0.12 * tip
        var lifted = base
        var curled = base
        for j in 0..<tailCount {
            let u = Float(j + 1) / Float(tailCount)
            let a = 0.34 + 2.07 * ease(u * 1.45) + 0.69 * u
            let dip = -1.03 * (1 - ease((u - 0.17) * 4.0))
            let around = V(side * sin(a) * cos(dip), sin(dip), -cos(a) * cos(dip))
            curled += Dynamics.segment * around
            let sway = 0.67 * sin(t * 1.78 - 2.9 * u) + wag * sin(t * 6.32 - 4 * u)
            let flick = 0.061 * sin(t * 3.37 + u * 5) * u + tip * 0.124 * u * u
            let drape = curled + V(0.057 * sway * u, 0.054 * wag * u, 0.042 * sway * u)
            let tipCurl = ease((u - 0.61) / 0.39)
            let swayX = u * (0.32 * sway + drift + 0.104 * sin(phase - 3 * u) * moving)
            let angle =
                0.41 + max(0, greeting) * (0.36 - 0.29 * u) + 1.094 * u + hook * 1.36 * tipCurl - 0.416 * jump
            lifted += Dynamics.segment * V(0.1, sin(angle), -cos(angle))
            let high = lifted + V(swayX, 0.39 * flick, 0)
            let wave = sin(phase - 3.6 * u + 0.82)
            let chase = base + V(swayX, -0.22 * u + 0.19 * wave * u + hook * 0.64 * tipCurl + flick, -2.07 * u)
            let relaxed =
                base
                + V(
                    (0.57 + 0.22 * sway + tailDrag) * u, 1.237 * u + 0.277 * sin(u * 4.1) + flick,
                    -0.817 * u + 0.29 * sin(u * 5))
            var end = blend(relaxed, blend(high, chase, lower), moving)
            end = blend(end, chase, counterbalance)
            // Swing out to the side while lowering, so the upright and
            // curled paths never cancel halfway through sitting down.
            let sweep = 4 * rest * (1 - rest)
            end = blend(end, drape, rest) + V(side * 0.78, -0.13, -0.75) * sweep * u
            let drag = -0.33 * bend * u * u * (1 - rest)
            let twitch = tip * ease((u - 0.58) * 2.38)
            end.x += drag - 0.144 * twitch
            end.y += 0.104 * abs(twitch)
            end += V(-0.512 * curl * u * u, 0.23 * swirl * sin(5 * u), 0.274 * curl * u)
            end = blend(end, base + V(0.15 * sway * u, 0.05 * u, -1.17 * u), rolling)
            if embrace != 0 {
                let arc = 2.4 * u
                let reach = V(0.77 * (1 - cos(arc)), -0.33 * ease(u * 3), 0.87 * sin(arc))
                let across = V(embrace < 0 ? -reach.x : reach.x, reach.y + 0.105 * sin(8 * u), reach.z)
                end = blend(end, base + across, abs(embrace))
            }
            if nest > 0 {
                // The two tails follow opposite arcs around the outside of the hips.
                let a = (amelia ? 2.65 : 2.31) * u
                let outward: Float = amelia ? 1 : -1
                let forward = 0.71 * sin(a * 0.87) + 0.64 * u
                let lateral = outward * (0.27 * sin(a * 2.1) - 1.48 * u * u)
                let arc = V(lateral, -0.424 * ease(u * 2.7), forward)
                let target = point(rotation(-yaw, up), arc)
                end = blend(end, base + target, ease((nest - 0.19) * 1.26))
            }
            path.append(end)
        }
        return path
    }

    // Solve a pair of bones in the plane of the limb. Keep the bend on
    // the elbow or knee side even when a paw passes above its shoulder.
    private func joint(_ start: V, _ end: V, _ pole: V, _ upper: Float, _ lower: Float) -> V {
        let axis = norm(end - start)
        let span = max(0.055, length(end - start))
        let along = limit((span * span + upper * upper - lower * lower) / (2 * span), 0.21 * span, 0.79 * span)
        let height = sqrt(max(0.004, upper * upper - along * along))
        let bend = norm(pole - axis * dot(axis, pole))
        return start + axis * along + bend * height
    }

    func skeleton() -> [M] {
        var bones = Array(repeating: M(), count: boneCount)
        func put(_ part: Part, _ m: M) { bones[part.rawValue] = m }
        let bound = gallop
        let walk = moving * (1 - bound)
        let standing = max(0, 1 - sit - lie - stretch - boxing)
        let frontLoad = (rightPaw.y - left.y) * 0.082 - 0.078 * wash
        let flight = jump * 0.59
        let floorLift = -0.128 * ease(abs(roll) / 0.96)
        let center = V(0, 0.72, 0)
        let axis = position(shift + front * clearance + up * (flight + floorLift)) * rotation(yaw, up)
        let trunk = axis * position(center) * rotation(roll, front) * rotation(leapPitch, right) * position(-center)

        let hips = pelvis
        let shoulderSwing = -0.046 * walk * sin(phase) + 0.105 * bend - frontLoad + 0.049 * weight
        let compression = 0.026 * walk * (bell(5.1 * sin(phase - 0.52)) - 0.18)
        let chestBob = -compression - walk * 0.042 * cos(2 * phase - 1.13) - bound * 0.119 * cos(phase - 0.73)
        let chestY: Float =
            0.983 + 0.356 * upright + 0.24 * standing + 0.12 * sit - 0.284 * duck - 0.492 * lie - 0.464 * stretch
            + 0.399 * boxing - 0.164 * groom
        let chestZ: Float =
            0.331 + 0.153 * upright + 0.237 * standing - 0.161 * sit - 0.326 * groom + 0.263 * stretch - 0.245
            * boxing + 0.135 * bound - 0.265 * gather
        var shoulders = V(shoulderSwing, chestY - 0.062 * bound + chestBob - load, chestZ + 0.074 * neckReach)
        func local(_ world: V) -> V { point(rotation(-yaw, up), world) }
        if nest > 0 {
            let chest = amelia ? V(-0.10, 0.57, 0.37) : V(0.18, 0.851, 0.182)
            shoulders = blend(shoulders, local(chest + up * (0.016 * breath)), nest)
        }
        let hip = trunk * position(hips) * rotation(-balance * 0.06, front) * scale(V(1, 1 + breath * 0.012, 1))
        put(.hip, hip)
        let haunch = hips - front * 0.086 + up * (0.041 * standing + 0.175 * arch)
        let sternum = shoulders + up * (0.137 + 0.155 * arch + 0.181 * upright - 0.054 * standing)
        put(
            .body,
            trunk
                * link(
                    haunch, sternum, 0.514 + lie * 0.055 + 0.036 * standing,
                    0.479 + 0.017 * breath + 0.083 * standing))
        let bib =
            trunk * position(shoulders + up * (0.145 * upright + 0.026 * standing) - front * 0.038 * standing)
            * rotation(-balance * 0.106, front)
        put(
            .bib,
            bib
                * scale(
                    V(
                        1 + breath * 0.017 - 0.034 * standing,
                        0.955 + 0.243 * upright - 0.276 * lie + 0.024 * breath - 0.134 * standing - 0.23 * groom,
                        1 + 0.163 * standing)))
        let onSide = ease(abs(roll))
        let lookHeight =
            0.517 + 0.296 * upright + 0.177 * onSide - 0.343 * lie - 0.129 * stretch + 0.013 * breath + 0.017
            * standing - 0.153 * bound - 0.042 * moving - 0.207 * groom
        var neck =
            shoulders
            + V(
                0.074 * sin(turn) - 0.64 * walk * shoulderSwing, lookHeight - 0.73 * chestBob,
                0.302 - 0.074 * upright + 0.169 * standing + 0.136 * bound + 0.17 * groom + 0.092 * neckReach
                    + 0.172 * onSide)
        if nest > 0 {
            let rest = amelia ? V(-0.493, 0.952, 0.833) : V(0.367, 1.703, 0.524)
            // Keep the chin above the crown through the turn.
            let arc = sin(.pi * nest) * (amelia ? 0.045 : 0.245)
            neck = blend(neck, local(rest + up * (0.009 * breath)), nest) + up * arc
        }
        // Move the neck and skull together while the paws keep their support.
        neck += local(contact)
        let size: Float = 0.872
        let head =
            trunk * position(neck) * rotation(turn, up) * rotation(pitch + nod, right) * rotation(tilt, front)
            * scale(V(repeating: size))
        put(.head, head)
        let gape = jawAngle / 0.492
        if gape > 0.025 {
            let cavity = V(0, -0.319 - 0.079 * gape, 0.541 - 0.019 * gape)
            put(.mouth, head * position(cavity) * rotation(0.33 * gape, right) * scale(V(1, gape, 1)))
        }
        put(.chin, head * jawHinge * position(V(0, -0.383, 0.419 + 0.053 * gape)))
        for i in 0...1 {
            let l = i == 0
            let d: Float = l ? -1 : 1
            let twitch = l ? flick : -0.35 * flick
            let foldEar = amelia && l ? 0.77 * nest : 0
            let swivel = -d * (limit(0.112 + 0.36 * ear + twitch + earSwing[i], -0.103, 0.555) + foldEar)
            let aim = d * (0.494 + 0.235 * ear + 0.427 * twitch) + 0.63 * gaze.x + 0.24 * turn
            let earRoot = head * position(V(d * 0.411, 0.345, -0.046))
            put(
                l ? .leftEar : .rightEar,
                earRoot * rotation(swivel, front) * rotation(0.093 - ear * 0.27, right) * rotation(aim, up)
                    * scale(V(1, amelia ? 1.17 : 1, 1)))

            let fore = footfall(d, hind: false)
            let rear = footfall(d, hind: true)
            let step = fore.offset + front * toeCorrection[i]
            let hind = rear.offset + front * toeCorrection[i + 2]
            let reach = 0.523 - 0.08 * upright + 0.34 * lie + 0.593 * stretch + 0.127 * standing + 0.271 * bound
            var paw = V(d * (0.233 - 0.063 * moving), 0.134, reach) + step
            paw += V(d * 0.036, 0.129, 0.341) * jump
            paw += V(d * 0.074, 0.913, 0.223) * boxing
            paw += l ? left : rightPaw
            paw += footholds[i]
            paw += pendulum * (0.83 * jump + 0.27 * ease(step.y * 4))
            paw += V(d * 0.124, 0, -0.099 * d) * flank
            if l {
                let lickTarget = V(-0.195 + 0.11 * sweep, neck.y - 0.613 + 0.024 * scoop, neck.z + 0.596)
                paw = blend(paw, lickTarget, wash)
            }
            // The shoulder blade slides across the ribs before the paw lands.
            let slide = step.z * (0.371 - 0.091 * bound)
            let shoulderOffset = V(
                d * (0.24 + 0.019 * fore.support), 0.046 + 0.077 * fore.support - 0.061 * fore.fold,
                slide - 0.076 * standing)
            var wrist = paw + V(0, 0.066 + 0.115 * fore.fold, -0.081 + 0.127 * fore.fold)
            let blade = shoulders + shoulderOffset
            let shoulder = blade + norm(wrist - blade) * limit(length(wrist - blade) - 1.157, 0, 0.265)
            let flex = joint(shoulder, wrist, V(0.081 * d, -0.51, -1), 0.558, 0.61)
            let fold = blend(shoulder, wrist, 0.48) + V(d * 0.061, -0.132, -0.173)
            var elbow = blend(flex, fold, ease((0.867 - length(shoulder - wrist)) * 3.58))
            if nest > 0 {
                // One paw drapes over the far shoulder. The opposite paw
                // folds under the other kitten's chest as she settles.
                let arc = sin(.pi * nest)
                let lift = arc * (l ? 0.065 : amelia ? 0.12 : 0.43)
                let pawGoal: V
                let elbowGoal: V
                let wristGoal: V
                if !amelia && !l {
                    elbowGoal = V(1.032, 1.337, 0.14)
                    wristGoal = V(1.535, 1.169, 0.689)
                    pawGoal = V(1.693, 0.943, 0.842)
                } else if amelia && !l {
                    elbowGoal = V(0.065, 0.411, 0.931)
                    wristGoal = V(-0.742, 0.51, 1.239)
                    pawGoal = V(-1.046, 0.595, 1.247)
                } else if amelia {
                    elbowGoal = V(0.08, 0.235, 0.174)
                    wristGoal = V(-0.405, 0.182, 0.388)
                    pawGoal = V(-0.55, 0.155, 0.485)
                } else {
                    elbowGoal = V(-0.094, 0.498, 0.628)
                    wristGoal = V(0.251, 0.294, 0.911)
                    pawGoal = V(0.415, 0.198, 0.963)
                }
                // Carry the reaching paw behind the other head, then over the shoulder.
                let swing = !l && !amelia ? local(V(0.24, 0.19, -0.62)) * arc : .zero
                paw = blend(paw, local(pawGoal + up * lift), nest) + swing
                elbow = blend(elbow, local(elbowGoal + up * lift), nest)
                wrist = blend(wrist, local(wristGoal + up * lift), nest) + swing * 0.84
            }
            put(l ? .armL : .armR, M(columns: (Q(shoulder, 1), Q(elbow, 1), Q(wrist, 1), Q(paw, 1))))
            put(l ? .wristL : .wristR, trunk)
            let lift = max(0, min(1, paw.y - step.y - 0.248))
            let toe = -1.44 * lift + (0.692 + 0.296 * bound) * fore.fold - 0.231 * fore.swing
            let curledToe = toe + ((amelia ? 0.36 : 0.82) - toe) * nest
            let hand = trunk * position(paw) * rotation(curledToe, right) * rotation(d * (0.062 + flank * 0.21), up)
            put(l ? .pawL : .pawR, hand)

            let kick = (l ? backL : backR) + pendulum * (jump + 0.19 * ease(hind.y * 5))
            let tuck = hips + V(d * 0.331, -0.264 + hind.y * 0.41, 0.196 + 0.2 * sit + 0.52 * hind.z) + kick * 0.46
            let rearX = d * (0.329 - 0.154 * moving + 0.071 * bound) + onSide * 0.068
            let rearY = 0.134 + 0.176 * jump - 0.15 * onSide
            let heel =
                V(
                    rearX, rearY,
                    rearTrack + 0.06 * moving - 0.137 * bound + 0.408 * sit - 0.214 * jump + 0.27 * onSide) + hind
                + kick + footholds[i + 2]
            let thigh =
                hips + V(d * (0.248 + 0.043 * rear.support), 0.082 + 0.036 * rear.support, -0.127 + 0.209 * hind.z)
            let ankle = heel + V(0, 0.033, -0.064)
            let hock =
                ankle
                + V(
                    0, 0.106 + 0.237 * standing - 0.06 * rear.fold,
                    -0.075 - 0.063 * standing - 0.109 * rear.fold - 0.281 * hind.z)
            let flexKnee = joint(thigh, hock, V(0.249 * d, -0.215, 1), 0.531, 0.568)
            let push = bound * ease((-hind.z - 0.33) * 1.57)
            let extended = blend(thigh, hock, 0.5) + V(0.037 * d, 0, 0.094)
            let bent = blend(flexKnee, extended, 0.79 * push)
            let knee = blend(tuck, bent, standing * (1 - ease(kick.y * 2.44)) * (1 - crouchRear))
            put(l ? .thighL : .thighR, M(columns: (Q(thigh, 1), Q(knee, 1), Q(hock, 1), Q(heel, 1))))
            put(l ? .ankleL : .ankleR, trunk)
            let foot =
                trunk * position(heel) * rotation(d * 0.12, up)
                * rotation((0.655 + 0.472 * bound) * rear.fold - 0.17 * rear.swing - 1.27 * kick.y, right)
            put(l ? .footL : .footR, foot)
        }
        if amelia != bowInMouth {
            let mount: M
            if bowInMouth {
                mount = head * position(bitePoint + V(0, -0.043, 0.047)) * rotation(0.18, front)
            } else {
                let ear = bones[Part.rightEar.rawValue]
                let anchor = point(head, V(0.568, 0.34, 0.237))
                let twitch = point(ear, V(0.031, 0.14, 0.048)) - point(head, V(0.47, 0.49, -0.028))
                mount =
                    position(anchor + 0.33 * twitch) * rotation(yaw + turn + 0.69, up)
                    * rotation(pitch + nod - 0.12, right) * rotation(tilt - 0.132 + 0.25 * flick, front)
                    * scale(V(repeating: size))
            }
            let knot = mount * rotation(ribbonSwing * 0.41, front)
            put(.bow, knot)
            put(.ribbonL, knot * rotation(0.08 + ribbonSwing, right) * rotation(ribbonSwing * 0.52, front))
            put(.ribbonR, knot * rotation(-0.09 + ribbonSwing * 0.73, right) * rotation(ribbonSwing * 0.84, front))
        }
        if mouth + lick > 0.01 { put(.tongue, tongueCurve(bones)) }
        var last = hips + V(0.1, 0.102, -0.334)
        let chain = tailJoints.isEmpty ? tailGuide(from: last) : tailJoints
        for j in 0..<tailCount {
            var end = chain[j + 1]
            if nest > 0 && !amelia {
                let u = Float(j + 1) / Float(tailCount)
                let a = u * Float.pi * 0.72
                let x = -0.924 + 1.38 * (1 - cos(a)) - 0.19 * sin(2 * a)
                let z = -0.11 + 1.36 * sin(a) + 0.31 * u
                let tip = V(x, 0.215 + 0.156 * bell(u * 4) + 0.017 * sin(2 * t + 7 * u), z)
                end = blend(end, local(tip), ease(nest * 1.17 - 0.17))
            }
            let direction = norm(end - last)
            let rod = position((end + last) * 0.5) * M(simd_quatf(from: up, to: direction))
            bones[tailIndex + j] = trunk * rod * scale(V(1, max(0.88, length(end - last) * 5.2), 1))
            last = end
        }
        let item = position(prop) * scale(V(repeating: max(0.001, propSize)))
        switch toy {
        case .butterfly:
            put(.butterflyL, item * rotation(sin(t * 24) * 1.07, up))
            put(.butterflyR, item * rotation(-sin(t * 24) * 1.07, up))
        case .feather: put(.feather, item * rotation(spin, front))
        case .snack: put(.treat, item * rotation(spin, front))
        case .yarn:
            put(.ball, item * rotation(spin, front))
            put(.string, item * rotation(0.081 * sin(spin), front))
        case .laser: put(.light, item)
        default: break
        }
        if pile > 0.006 {
            let pop = 1 + 0.16 * sin(.pi * pile)
            put(
                .poop,
                position(V(-1.241, 0.009 + 0.28 * (1 - pile), 0.417)) * scale(V(pile * pop, pile, pile * pop)))
        }
        for i in 0...1 where trails[i] > 0.008 {
            let d: Float = i == 0 ? -1 : 1
            let top = position(V(0.588 * d, 2.247, 1.821))
            put(i == 0 ? .scratchL : .scratchR, top * scale(V(d, trails[i], 1)))
        }
        return bones
    }
}
