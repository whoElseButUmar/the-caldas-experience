import Foundation

enum Antic: String, CaseIterable {
    case nibble = "Bite the Pointer"
    case scratch = "Scratch the Screen"
    case poop = "Potty Break"
    case tail = "Chase His Tail"
    case crab = "Crab Walk"
    case peek = "Peekaboo"
    case ambush = "Sneaky Ambush"
    case dig = "Dig a Hole"
    case bath = "Wash Between His Legs"
    case ear = "Scratch an Ear"
    case toes = "Clean His Toes"
    case face = "Wipe His Face"
    case shoulder = "Groom a Shoulder"
    case sneeze = "Double Sneeze"
    case wet = "Shake a Wet Paw"
    case back = "Arch His Back"
    case bunny = "Bunny Kicks"
    case leap = "Catch a Moth"
    case boxing = "Shadowboxing"
    case chase = "Chase a Flea"
    case leapfrog = "Two Little Hops"
    case shimmy = "Wiggle and Pounce"
    case juggle = "Bat a Butterfly"
    case skid = "Slide into a Sit"
    case chirp = "Chatter at Birds"
    case headbutt = "Head Bump"
    case wink = "Slow Wink"
    case tiptoe = "Stand on Tiptoe"
    case tumble = "Belly Flop"
    case rub = "Rub a Cheek"
    case nod = "Fight Sleep"
    case dream = "Dream of Running"

    static let groups = ["Mischief", "Grooming", "Playtime", "Quiet Moments"]
    var duration: Float {
        switch self {
        case .poop: return 4.9
        case .bath, .ear, .dream, .nod, .bunny: return 3.95
        case .face, .shoulder, .toes, .scratch, .juggle, .tail, .chase: return 3.37
        case .wink, .sneeze, .wet, .skid: return 2.21
        default: return 2.83
        }
    }

    // The mouth follows the pointer only during the catch. The real pointer
    // and all clicks continue to belong to the app underneath.
    func biteWeight(_ seconds: Float) -> Float {
        self == .nibble ? window(seconds, 0.12, duration - 0.08, 0.64) : 0
    }

    func animate(_ p: inout Pose, time a: Float, side d: Float) {
        let u = a / duration
        let w = window(a, 0, duration, 0.36)
        func beat(_ start: Float, _ end: Float, _ edge: Float = 0.12) -> Float {
            window(u, start, end, edge)
        }
        func arc(_ start: Float, _ end: Float) -> Float {
            let t = limit((u - start) / (end - start))
            return 4 * t * (1 - t)
        }
        func pulse(_ frequency: Float, _ phase: Float = 0) -> Float {
            0.5 - 0.5 * cos(a * frequency * 2 * Float.pi + phase)
        }
        var q = Pose(t: p.t, yaw: d * 0.25, pitch: -0.16, pupil: 0.378, breath: p.breath)
        q.phase = p.phase
        q.tip = sin(9 * a) * w
        switch self {
        case .nibble:
            let catchTime = beat(0.19, 0.87)
            let bite = pulse(2.56) * catchTime
            q.yaw = d * 0.59
            q.turn = -d * 0.14
            q.pitch = 0.36 - 0.174 * catchTime + 0.089 * bite
            q.duck = 0.67 * catchTime
            q.neckReach = 0.93 * catchTime
            q.left = V(-0.043, 0.74, 0.51) * catchTime
            q.rightPaw = V(0.043, 0.68, 0.49) * catchTime
            q.mouth = 0.935 * bite
            q.ear = 0.37 * bite
            q.lid = 0.48 * bite
            q.tilt = d * 0.165 * sin(a * 8)
            q.noseLick((u - 0.821) / 0.169, side: d)
            q.gaze = V(-d * 0.076, -0.176, 0)
            q.pupil = 0.525
        case .scratch:
            let stand = beat(0.025, 0.94, 0.16)
            q.yaw = 0
            q.boxing = stand
            q.pitch = -0.112
            q.turn = 0.122 * sin(a * 8)
            q.wag = 1.32
            for i in 0...1 {
                let sign: Float = i == 0 ? -1 : 1
                let cycle = (max(0, a - 0.56) * 1.66 + Float(i) * 0.5).truncatingRemainder(dividingBy: 1)
                let drag = ease(cycle / 0.62) * (1 - ease((cycle - 0.62) / 0.38))
                let paw = V(sign * (0.277 - 0.156 * drag), 1.032 - 0.989 * drag, 0.659) * stand
                if i == 0 { q.left = paw } else { q.rightPaw = paw }
                q.trails[i] = ease(cycle / 0.62) * (1 - ease((cycle - 0.68) / 0.32)) * beat(0.16, 0.886, 0.063)
            }
        case .poop:
            let squat = beat(0.165, 0.651, 0.123)
            let push = squat * pulse(1.77)
            let bury = beat(0.683, 0.972, 0.082)
            q.sit = 0
            q.yaw = 1.13
            q.turn = -0.788 * beat(0.085, 0.707)
            q.crouchRear = squat
            q.arch = 0.81 * squat
            q.duck = 0.227 * push + 0.23 * bury
            q.lid = 0.98 * push
            q.pitch = -0.19 - 0.195 * push
            q.ear = 0.51 * push
            q.mouth = 0.23 * push
            q.wag = 0.56 + squat
            q.pile = beat(0.494, 0.923, 0.092)
            q.backR = V(0, 0.229, -0.545) * pulse(2.92) * bury
            q.shift = V(0.301 * bury, 0, 0)
            q.tilt = 0.265 * beat(0.59, 0.77, 0.071)
        case .tail:
            q.sit = 0
            q.run = 0.54 * w
            q.phase = a * 11.4
            q.yaw = d * (0.3 + 4 * Float.pi * ease((u - 0.129) / 0.721))
            q.turn = d * 0.847
            q.bend = d
            q.tilt = -0.22 * d
            q.tailDrag = d * 0.78
            q.wag = 1.8
            q.jump = 0.32 * arc(0.72, 0.91)
        case .crab:
            q.sit = 0
            q.arch = 1
            q.ear = 0.68
            q.yaw = 0.15
            q.turn = d * 0.65
            let step = sin(8.2 * a)
            q.shift.x = 0.561 * step * w
            q.jump = 0.24 * step * step
            q.left = V(-0.212, 0.202, 0) * max(0, step)
            q.rightPaw = V(0.212, 0.202, 0) * max(0, -step)
            q.backL = q.rightPaw
            q.backR = q.left
            q.pupil = 0.51
        case .peek:
            let hide = beat(0.1, 0.466) + beat(0.56, 0.895)
            q.yaw = 0
            q.duck = 0.36
            q.lid = hide
            q.tilt = 0.141 * cos(9 * a)
            q.left = V(0.046, 1.33, 0.699) * hide
            q.rightPaw = V(-0.045, 1.33, 0.699) * beat(0.114, 0.878)
            q.pupil = 0.543
        case .ambush:
            let sneak = beat(0.03, 0.58)
            q.sit = 0
            q.yaw = d * 0.91
            q.duck = sneak
            q.run = 0.285 * sneak
            q.phase = 7 * a
            q.shift.x = d * (-0.39 + 0.71 * ease(u))
            q.neckReach = 0.41
            q.pitch = 0.185
            q.spring(seconds: a - 1.61, height: 0.69, forward: 1, lead: d)
            q.pupil = 0.53
        case .dig:
            q.sit = 0
            q.yaw = -0.725
            q.duck = 0.8
            q.pitch = 0.519
            q.weight = sin(17 * a)
            q.left = V(0, 0.233 * pulse(2.7), 0.418 * sin(17 * a))
            q.rightPaw = V(0, 0.233 * pulse(2.7, .pi), -0.418 * sin(17 * a))
        case .bath:
            let fold = beat(0.12, 0.89, 0.174)
            q.furWash = fold
            q.yaw = -0.37
            q.groom = fold
            q.backR = V(0.46, 1.63, 0.392) * fold
            q.backL = V(-0.225, 0.089, 0.51) * fold
            q.rightPaw = V(0.269, 0, 0.19) * fold
            q.left = V(-0.21, 0, 0.075) * fold
            q.pitch = fold * 1.04
            q.turn = -0.164 * fold
            q.lid = 0.87 * fold
            q.groomStroke(at: a - 0.89, rate: 1.74, strength: fold)
            q.backR.y -= 0.067 * q.scoop
            q.tilt = -0.153 * fold
        case .ear:
            let scratch = beat(0.12, 0.89)
            let tap = pulse(4.16)
            q.yaw = -0.51
            q.duck = 0.673 * scratch
            q.tilt = -0.54 * scratch
            q.backR = V(0.38, 1.22 + 0.203 * tap, 0.413) * scratch
            q.flick = -0.59 * tap * scratch
            q.lid = scratch
        case .toes:
            let lift = beat(0.06, 0.912)
            q.yaw = 0.29
            q.groom = 0.476 * lift
            q.pitch = 0.471 * lift
            q.toeWash = lift
            q.backL = V(0.124, 0.553, 0.917) * lift
            q.left = V(-0.274, 0, 0) * lift
            q.turn = -0.22
            q.lid = 0.68 * lift
            q.groomStroke(at: a - 0.48, rate: 2.13, strength: lift)
        case .face:
            let cycle = (max(0, a - 0.28) * 0.71).truncatingRemainder(dividingBy: 1)
            let wipe = window(cycle, 0.36, 0.974, 0.253)
            let lift = beat(0.012, 0.986, 0.11)
            q.wash = lift * (1 - wipe)
            q.left = V(0.076, 0.92 + 0.64 * wipe, 0.61 - 0.077 * wipe) * lift
            q.turn = -0.241
            q.tilt = 0.31 * wipe
            q.pitch = 0.217
            q.lid = max(wipe, 0.51 * lift)
            if cycle < 0.41 && u < 0.9 {
                q.groomStroke(at: cycle / 0.71, rate: 1.69, strength: lift)
            }
        case .shoulder:
            let lean = beat(0.015, 0.985, 0.16)
            q.yaw = 0.892
            q.turn = -1.225 * lean
            q.tilt = 0.177 * lean
            q.lid = 0.78 * lean
            q.pitch = 0.452 * lean
            q.furWash = lean
            q.left = V(-0.11, 0.302, -0.032)
            q.neckReach = -0.54 * lean
            q.groomStroke(at: a - 0.43, rate: 1.93, strength: lean)
        case .sneeze:
            let ah = beat(0.13, 0.427) + beat(0.53, 0.749, 0.094)
            let choo = beat(0.373, 0.54, 0.062) + beat(0.708, 0.879, 0.059)
            q.pitch = -0.389 * ah + 0.49 * choo
            q.duck = 0.76 * choo
            q.mouth = 0.68 * ah
            q.ear = 0.89 * choo
            q.lid = choo
            q.flick = 0.29 * sin(31 * a)
        case .wet:
            let shake = beat(0.18, 0.78)
            q.rightPaw = V(0.182 + 0.23 * sin(a * 35), 0.702 + 0.19 * cos(35 * a), 0.439) * shake
            q.turn = 0.414
            q.pitch = 0.26
            q.tilt = -0.245
            q.lid = 0.42 * shake
        case .back:
            let stretch = beat(0.065, 0.873, 0.286)
            q.sit = 0
            q.yaw = d * 1.163
            q.arch = 1.61 * stretch
            q.pitch = 0.478 * stretch
            q.lid = stretch
            q.backR = V(0, 0.193, -0.609) * beat(0.57, 0.91)
            q.tailDrag = -0.413 * stretch
        case .bunny:
            let flop = beat(0.031, 0.958, 0.164)
            q.sit = 1 - flop
            q.lie = flop * 0.95
            q.roll = -1.24 * flop
            q.yaw = 0.742
            q.tilt = flop * 0.91
            q.turn = -0.55
            q.pitch = 0.425 * flop
            q.left = V(0.123, 0.312, -0.105)
            q.rightPaw = V(-0.125, 0.331, -0.124)
            q.backL = V(0, 0.331, 0.539) * flop * pulse(3.24)
            q.backR = V(0, 0.362, 0.541) * flop * pulse(3.24, .pi)
        case .leap:
            q.turn = 0.41 * sin(5 * a)
            q.pitch = -0.402
            q.duck = 0.72 * beat(0.17, 0.41)
            q.sit = 1 - beat(0.33, 0.79)
            q.spring(seconds: a - 1.19, height: 0.86, forward: 0.27, lead: d)
            q.pupil = 0.541
            q.left += V(-0.241, 1.24, 0.42) * q.jump
            q.rightPaw += V(0.211, 1.14, 0.531) * q.jump
        case .boxing:
            q.yaw = 0
            q.boxing = 0.88
            q.weight = 0.6 * sin(11 * a)
            q.left = V(0.129, 0.62, 0.651) * pulse(1.76)
            q.rightPaw = V(-0.111, 0.619, 0.651) * pulse(1.76, .pi)
            q.turn = 0.147 * q.weight
            q.mouth = 0.398 * pulse(1.76)
        case .chase:
            let look = sin(a * 5)
            q.turn = 0.783 * look
            q.pitch = 0.52
            q.duck = 0.402
            q.tilt = look * 0.21
            q.left = V(-0.237, 0.328, 0.469) * max(0, -look)
            q.rightPaw = V(0.237, 0.328, 0.469) * max(0, look)
            q.pupil = 0.553
            q.wag = 1.495
        case .leapfrog:
            q.yaw = -0.89
            q.sit = 0
            let second = a > 0.941
            q.spring(
                seconds: a - (second ? 1.24 : 0.43), height: second ? 0.75 : 0.49, forward: 0.62,
                lead: second ? -d : d)
            q.shift.x = 0.449 - 0.436 * ease((a - 0.43) / 0.37) - 0.557 * ease((a - 1.24) / 0.46)
        case .shimmy:
            let wiggle = beat(0.05, 0.612)
            q.sit = 0
            q.yaw = 0.46
            q.duck = wiggle
            q.weight = 1.56 * wiggle * sin(23 * a)
            q.bend = wiggle * sin(23 * a)
            q.pitch = 0.258
            q.spring(seconds: a - 1.69, height: 0.64, forward: 1.15, lead: d)
        case .juggle:
            let swing = sin(a * 5.38)
            q.toy = .butterfly
            q.prop = V(swing, 1.94 + 0.89 * abs(cos(a * 5.38)), 1.45)
            q.propSize = w
            q.turn = 0.411 * swing
            q.pitch = -0.353
            q.boxing = 0.734
            q.left = V(-0.472, 1.209, 0.54) * max(0, -swing)
            q.rightPaw = V(0.472, 1.209, 0.54) * max(0, swing)
        case .skid:
            q.yaw = 0.934
            q.run = 0.52 * beat(0, 0.354)
            q.phase = 16 * a
            q.sit = ease((u - 0.361) / 0.297)
            q.shift.x = -0.478 + 0.781 * ease(u * 1.63)
            q.left = V(0, 0, 0.687) * beat(0.27, 0.823)
            q.rightPaw = q.left
            q.lid = beat(0.438, 0.713)
            q.tilt = 0.249
        case .chirp:
            q.pitch = -0.45
            q.turn = 0.474 * sin(a * 2.42)
            q.pupil = 0.53
            q.mouth = 0.411 * pulse(5.81) * (beat(0.14, 0.49) + beat(0.59, 0.83))
            q.ear = -0.11
            q.neckReach = 0.86
            q.flick = 0.099 * sin(15 * a)
        case .headbutt:
            let bump = beat(0.25, 0.75, 0.226)
            q.yaw = 0
            q.neckReach = 2.3 * bump
            q.duck = 0.48 * bump
            q.lid = bump
            q.pitch = 0.367 * bump
            q.tilt = -0.386 * bump
            q.ear = 0.54 * bump
            q.left = V(0, 0.303, 0.356) * bump
        case .wink:
            q.yaw = 0
            q.tilt = 0.275 * w
            q.turn = d * 0.12
            q.wink = beat(0.19, 0.734, 0.196)
            q.flick = 0.265 * q.wink
            q.noseLick((u - 0.67) / 0.22, side: d)
        case .tiptoe:
            let reach = beat(0.17, 0.865, 0.246)
            q.sit = 0
            q.boxing = 0.811 * reach
            q.arch = 0.442 * reach
            q.left = V(0, 0.254, 0.392) * reach
            q.rightPaw = q.left
            q.pitch = -0.516 * reach
            q.turn = 0.519 * sin(3 * a)
            q.neckReach = 0.786
        case .tumble:
            let drop = ease((u - 0.271) / 0.234)
            q.lie = drop
            q.sit = 0
            q.jump = 0.236 * arc(0.083, 0.36)
            q.left = V(-0.39, 0, 0.14) * drop
            q.rightPaw = V(0.399, 0, 0.12) * drop
            q.lid = drop
            q.tilt = 0.391 * drop
            q.pitch = 0.167 * drop
            q.wag = 1.43 * (1 - drop)
        case .rub:
            q.turn = 0.437 * sin(4.53 * a)
            q.tilt = 0.349 * sin(4.53 * a + 0.73)
            q.rightPaw = V(0.195, 1.071, 0.398)
            q.lid = 0.94
            q.ear = 0.245
            q.weight = 0.73 * sin(4.53 * a)
        case .nod:
            let droop = pow(pulse(0.543), 1.45)
            q.pitch = 0.666 * droop - 0.131
            q.lid = droop
            q.duck = 0.41 * droop
            q.flick = sin(18 * a) * beat(0.335, 0.488, 0.042) * 0.319
        case .dream:
            q.lie = 1
            q.sit = 0
            q.roll = -0.861
            q.tilt = 0.723
            q.pitch = 0.254
            q.lid = 1
            q.yaw = 0.58
            let twitch = beat(0.24, 0.43, 0.046) + beat(0.541, 0.815)
            q.left = V(0, 0.23, 0.256) * pulse(3.276) * twitch
            q.rightPaw = V(0, 0.23, 0.256) * pulse(3.276, .pi) * twitch
            q.flick = twitch * 0.115 * sin(22 * a)
        }
        // Ease in from a sit and settle before giving control back to following.
        // Use the shortest rotation so a full tail chase never unwinds.
        q.yaw = d * 0.34 + w * angleDifference(q.yaw, d * 0.34)
        q.turn *= w
        q.pitch = -0.16 + w * (q.pitch + 0.16)
        q.tilt *= w
        q.sit = 1 + w * (q.sit - 1)
        q.lie *= w
        q.roll *= w
        q.shift *= w
        q.left *= w
        q.rightPaw *= w
        q.backL *= w
        q.backR *= w
        q.jump *= w
        q.boxing *= w
        q.duck *= w
        q.arch *= w
        q.neckReach *= w
        q.lid *= w
        q.lick *= w
        q.mouth *= w
        q.ear *= w
        p = q
    }
}
