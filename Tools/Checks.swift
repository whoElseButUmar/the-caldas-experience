import AppKit
import simd

@main struct Checks {
    private static func checkGestures(at fps: Int) {
        let area = CGRect(x: 0, y: 0, width: 1400, height: 850)
        func sample(_ action: Play? = nil, _ antic: Antic? = nil) -> [Pose] {
            var motion = Motion(spontaneous: false)
            if let antic { motion.performAntic(antic) } else { motion.play(action) }
            return (0..<(fps * 4)).map { i in
                motion.update(
                    pointer: CGPoint(x: 640, y: 420), frame: area, scale: 1,
                    time: Double(i) / Double(fps), reduced: false)
                return motion.pose
            }
        }
        let nap = sample(.nap)
        let jaw = nap.firstIndex { $0.mouth > 0.79 }!
        let cup = nap.firstIndex { $0.yawn > 0.9 }!
        let lick = nap.firstIndex { $0.lick > 0.8 }!
        precondition(jaw < cup && cup < lick && nap[jaw].lid > 0.9)
        precondition(nap[lick].mouth < 0.4 && nap.last!.jawAngle < 0.001)
        for antic in [Antic.face, .toes] {
            let strokes = sample(nil, antic)
            var contacts = 0
            var touching = false
            for p in strokes {
                if p.lick > 0.85 && !touching {
                    let bones = p.skeleton()
                    let tip = point(bones[Part.head.rawValue], point(bones[Part.tongue.rawValue], .zero))
                    let paw = point(bones[(antic == .face ? Part.pawL : .footL).rawValue], .zero)
                    precondition((0.09...0.215).contains(length(tip - paw)), "Grooming missed the paw")
                    contacts += 1
                    touching = true
                }
                if p.lick < 0.2 { touching = false }
            }
            precondition(contacts >= 2)
        }
        let jumps = sample(.jump)
        let first = jumps.prefix(fps)
        let second = jumps.dropFirst(fps)
        precondition(first.filter { $0.jump > 0.1 }.count < second.filter { $0.jump > 0.1 }.count)
        let touchdown = first.firstIndex { $0.jump > 0.53 }!
        let landing = first[touchdown...]
        let front = landing.indices.max { landing[$0].duck < landing[$1].duck }!
        let hind = landing.indices.max { landing[$0].crouchRear < landing[$1].crouchRear }!
        precondition(front < hind && jumps[front].jump < 0.1)
    }

    private static func checkPawPlacement(frames: inout Int) {
        // Measure planted paws in world space. A planted paw must cancel the
        // body's travel, even as the hips gather and the shoulder blades slide.
        for speed in [68.0, 196.0, 468.0] {
            var runner = Motion(spontaneous: false)
            let field = CGRect(x: 0, y: 0, width: 6000, height: 1000)
            var prints = [Float?](repeating: nil, count: 4)
            var forePrint = [Float?](repeating: nil, count: 2)
            var matched = 0
            var plants = 0
            var minSpan: Float = 10
            var maxSpan: Float = 0
            var reach: Float = 0
            var scapula: Float = 0
            for i in 0..<300 {
                let t = Double(i) / 60
                frames += 1
                runner.update(
                    pointer: CGPoint(x: 400 + speed * t, y: 480), frame: field, scale: 1, time: t, reduced: false)
                if i < 60 { continue }
                let bones = runner.pose.skeleton()
                let span = bones[Part.bib.rawValue].columns.3.x - bones[Part.hip.rawValue].columns.3.x
                minSpan = min(minSpan, span)
                maxSpan = max(maxSpan, span)
                let left = bones[Part.armL.rawValue].columns.0
                let right = bones[Part.armR.rawValue].columns.0
                scapula = max(scapula, abs(left.z - right.z))
                let paws: [Part] = [.pawL, .pawR, .footL, .footR]
                for (index, paw) in paws.enumerated() {
                    let center = bones[paw.rawValue].columns.3
                    reach = max(reach, center.x)
                    if center.y > 0.13401 {
                        prints[index] = nil
                        continue
                    }
                    let x = Float(runner.feet.x) / 40 + center.x
                    if let first = prints[index] {
                        precondition(abs(x - first) < 0.015, "Sliding paw at \(speed) pt/s")
                    } else {
                        plants += 1
                        prints[index] = x
                        if i == 60 { continue }
                        if index < 2 {
                            forePrint[index] = x
                        } else if speed == 68, let track = forePrint[index - 2] {
                            precondition(abs(track - x) < 0.105, "Hind print missed by \(track-x) at \(i)")
                            matched += 1
                        }
                    }
                }
            }
            precondition(plants >= 12)
            if speed == 68 { precondition(matched >= 5 && scapula > 0.31) }
            if speed == 468 { precondition(maxSpan - minSpan > 0.55 && reach > 1.71) }
        }
    }

    private static func checkDynamics() {
        // Check the physical response at both idle and active update rates.
        for frequency: Float in [30, 60, 120] {
            var d = Dynamics()
            var compression: Float = 0
            var swing: Float = 0
            for frame in 0...Int(3 * frequency) {
                let seconds = Float(frame) / frequency
                let rise = limit((seconds - 0.31) / 0.58)
                var p = Pose(
                    t: seconds, yaw: ease((seconds - 0.4) * 4) * 1.42,
                    jump: 4 * rise * (1 - rise), sit: 0)
                d.update(&p, speed: 0, dt: 1 / frequency)
                let chain = p.tailJoints
                precondition(chain.count == tailCount + 1)
                precondition(length(chain[0] - (p.pelvis + V(0.1, 0.102, -0.334))) < 0.0001)
                for j in 1...tailCount {
                    precondition(abs(length(chain[j] - chain[j - 1]) - Dynamics.segment) < 0.0001)
                    precondition(chain[j].y + 0.59 * p.jump > 0.15)
                }
                if seconds > 0.875 { compression = max(compression, p.load) }
                swing = max(swing, length(p.earSwing), length(p.pendulum))
                if seconds > 2.45 { precondition(abs(p.load) + abs(p.nod) + length(p.earSwing) < 0.003) }
            }
            precondition(compression > 0.018 && swing > 0.07)
        }
        let closed = Pose()
        let open = Pose(mouth: 1)
        let pivot = V(0, -0.191, 0.233)
        precondition(length(point(open.jawHinge, pivot) - pivot) < 0.00001)
        precondition(open.bitePoint.y < closed.bitePoint.y - 0.06)
        for sign: Float in [-1, 1] {
            let sitting = Pose(yaw: sign * 1.57, pitch: -0.53)
            let bones = sitting.skeleton()
            let head = bones[Part.head.rawValue]
            let chin = bones[Part.chin.rawValue]
            let tip = point(head, V(0, -0.215, 0.723))
            let jaw = point(chin, V(0, 0, 0.143))
            precondition(abs(tip.x - jaw.x) < 0.071)
            precondition(bones[Part.bib.rawValue].columns.3.y > 1.5)
            precondition(
                abs(length(head.columns.0) - length(open.skeleton()[Part.head.rawValue].columns.0)) < 0.0001)
        }
    }

    static func main() throws {
        for fps in [30, 60, 120] { checkGestures(at: fps) }
        let model = Model()
        precondition(model.elements.allSatisfy { $0 < UInt32(model.vertices.count) })
        precondition(MemoryLayout<Vertex>.stride == 64)
        precondition(MemoryLayout<M>.stride * boneCount < 4096)
        for vertex in [model.vertices, model.hairs].joined() {
            precondition(vertex.pos.w.isFinite && vertex.pos.w >= 0 && vertex.pos.w < Float(boneCount))
        }
        let layouts =
            NSScreen.screens.map { $0.visibleFrame } + [
                CGRect(x: -1720, y: -710, width: 1440, height: 900), CGRect(x: 0, y: 0, width: 1024, height: 768),
            ]
        for voice in Voice.allCases {
            let wave = voice.wave()
            let clip = NSSound(data: wave)!
            precondition(clip.duration > 0.42 && clip.duration < 4.2)
            let peak = wave.dropFirst(44).withUnsafeBytes { bytes -> Int in
                bytes.bindMemory(to: Int16.self).map { abs(Int($0)) }.max()!
            }
            precondition(peak > 1250 && peak < 24000)
        }
        var frames = 0
        var seen = Set<Behavior>()
        var m = Motion(spontaneous: false)
        var t: Double = 0
        let region = CGRect(x: 0, y: 0, width: 1680, height: 1040)
        func advance(
            _ x: Double = 710, _ y: Double = 440, _ n: Int = 1, down: Bool = false, hold: Bool = false,
            inspect: Bool = false
        ) {
            for _ in 0..<n {
                t += 1.0 / 60
                m.update(
                    pointer: CGPoint(x: x, y: y), frame: region, scale: 1, time: t, reduced: false,
                    down: down, hold: hold, inspect: inspect)
                seen.insert(m.state)
                frames += 1
            }
        }
        for size: CGFloat in [0.625, 1, 1.5, 2] {
            for frame in layouts {
                for x in [frame.minX, frame.midX, frame.maxX] {
                    for y in [frame.minY, frame.midY, frame.maxY] {
                        for _ in 0..<380 {
                            t += 1.0 / 30
                            m.update(
                                pointer: CGPoint(x: x, y: y), frame: frame, scale: size, time: t, reduced: false)
                            precondition(
                                frame.insetBy(dx: -1, dy: -1).contains(
                                    CGRect(
                                        x: m.feet.x - 110 * size, y: m.feet.y - 17 * size, width: 220 * size,
                                        height: 148 * size)))
                            frames += 1
                        }
                        precondition(m.pose.lid > 0.98 && m.pose.lie > 0.98)
                        seen.insert(m.state)
                    }
                }
            }
        }
        m = Motion(spontaneous: false)
        for i in 0...2 {
            advance(710 + Double(i) * 3, 440, 1220)
        }
        advance(738, 440, 8)
        advance(738, 440, 90)
        advance(738, 440, 1, down: true)
        precondition(m.state == .swatting)
        advance(738, 440, 4)
        advance(738, 440, 1, down: true)
        precondition(m.state == .doubleTap)
        advance(738, 440, 24, down: true)
        precondition(m.state == .crouch)
        advance(814, 440, 4, down: true)
        precondition(m.state == .dragging)
        advance(814, 440)
        precondition(m.state == .pouncing)
        advance(814, 440, 80)
        advance(814, 440, 23, down: true)
        advance(814, 440)
        precondition(m.state == .reaching)
        advance(814, 440, 80)
        m.scroll(70)
        advance(814, 440)
        precondition(m.state == .looking)
        advance(814, 440, 42, hold: true)
        let frozen = m.feet
        advance(frozen.x, frozen.y + 71, 27, hold: true)
        precondition(m.feet == frozen && m.state == .petting && m.pose.lid > 0.88)
        advance(frozen.x + 287, frozen.y + 100, 32, hold: true, inspect: true)
        precondition(m.feet == frozen && abs(m.pose.yaw) > 2.6)
        advance(710, 440, 115)
        for i in 1...130 {
            let a = Double(i) * 0.14
            advance(655 + 55 * cos(a), 440 + 55 * sin(a))
        }
        precondition(seen.contains(.spinning))
        advance(710, 440, 82)
        for i in 0...110 { advance(710 + 30 * sin(Double(i) * 0.56), 440) }
        advance(708, 440, 80)
        for i in 0...70 { advance(708 + Double(i) * 13, 440) }
        advance(1618, 440, 96)
        advance(820, 440)
        advance(820, 440, 70)
        advance(1664, 440, 55)
        for a in Play.allCases {
            m.play(a)
            var prop = false
            for step in 0...Int((a.duration + 0.35) * 60) {
                advance(730, 480)
                prop = prop || m.pose.toy != nil
                if step % 4 == 0 {
                    for b in m.pose.skeleton() {
                        for j in 0..<4 { for k in 0..<4 { precondition(b[j][k].isFinite) } }
                    }
                }
            }
            if [.yarn, .butterfly, .laser, .feather, .snack].contains(a) { precondition(prop) }
            precondition(m.action == nil)
        }
        m.play(.butterfly)
        advance(730, 480, 40, hold: true)
        let starting = m.pose.prop
        advance(838, 555, 6, hold: true)
        precondition(length(m.pose.prop - starting) > 0.85)
        m.play(nil)
        m.update(pointer: .zero, frame: region, scale: 1, time: t + 1, reduced: true)
        precondition(m.pose.jump == 0 && m.pose.t == 0 && m.pose.run == 0)
        for (speed, expected) in [(68.0, Behavior.walk), (196.0, .trot), (468.0, .dash)] {
            m = Motion(spontaneous: false)
            var airborne = 0
            var steps = 0
            var wasUp = false
            var lastY: Float = 0
            var supports = Set<Int>()
            for i in 0...156 {
                advance(168 + speed * Double(i) / 60, 410)
                if i < 31 { continue }
                precondition(m.state == expected && m.pose.duck < 0.01 && m.pose.sit < 0.01)
                let b = m.pose.skeleton()
                precondition(b[Part.bib.rawValue].columns.3.y > 0.95)
                precondition(b[Part.hip.rawValue].columns.3.y > 0.97)
                let paws: [Part] = [.pawL, .pawR, .footL, .footR]
                let height = paws.map { b[$0.rawValue].columns.3.y }
                var support = 0
                for j in 0..<4 where height[j] < 0.151 { support |= 1 << j }
                supports.insert(support)
                if support == 0 { airborne += 1 }
                if height[0] > 0.16 && !wasUp { steps += 1 }
                if i > 31 { precondition(abs(height[0] - lastY) < 0.17) }
                wasUp = height[0] > 0.16
                lastY = height[0]
            }
            switch expected {
            case .walk: precondition(steps <= 4 && airborne == 0 && supports.count >= 4)
            case .trot: precondition((4...6).contains(steps) && supports.contains(9) && supports.contains(6))
            default: precondition(steps > 6 && airborne > 5)
            }
        }
        checkPawPlacement(frames: &frames)
        m = Motion(spontaneous: false)
        // A stopped pointer must not trigger a skid mid-stride.
        advance(200, 410, 120)
        for i in 1...48 { advance(200 + Double(i) * 23, 410) }
        advance(1304, 410, 30)
        precondition(m.state == .dash && m.pose.duck < 0.02)
        var braked = false
        for _ in 0..<110 {
            advance(1304, 410)
            if m.state == .skid {
                precondition(abs(m.feet.x - 1362) < 14)
                braked = true
            }
        }
        precondition(braked)
        m = Motion(spontaneous: false)
        advance(710, 440, 80)
        for a in Antic.allCases {
            m.performAntic(a)
            var peak: Float = 0
            for i in 0...Int((a.duration + 0.5) * 60) {
                let yaw = m.pose.yaw
                advance()
                precondition(abs(angleDifference(m.pose.yaw, yaw)) < 0.23)
                if i % 4 == 0 {
                    for b in m.pose.skeleton() {
                        for j in 0..<4 { for k in 0..<4 { precondition(b[j][k].isFinite) } }
                    }
                }
                switch a {
                case .bath: peak = max(peak, min(m.pose.backR.y, m.pose.lick))
                case .poop: peak = max(peak, m.pose.pile)
                case .scratch: peak = max(peak, m.pose.trails.max())
                case .nibble:
                    if (60...115).contains(i) {
                        let head = m.pose.skeleton()[Part.head.rawValue]
                        let jaw = point(head, m.pose.bitePoint)
                        let projected = jaw.y * cos(0.185) - jaw.z * sin(0.185) + 0.01
                        precondition(abs(m.feet.x + CGFloat(jaw.x) * 40 - 710) < 0.1)
                        precondition(abs(m.feet.y + CGFloat(projected) * 40 - 440) < 0.1)
                        peak = max(peak, m.pose.mouth)
                    }
                default: peak = 1
                }
            }
            precondition(peak > 0.75 && m.antic == nil && m.pose.pile < 0.001 && m.pose.trails.max() < 0.001)
        }
        m = Motion()
        var spontaneous = Set<Antic>()
        for n in 0..<Antic.allCases.count {
            let x = 710 + Double(n) * 5
            advance(x, 440, 210)
            guard let a = m.antic else { fatalError("No reaction to pause") }
            precondition(spontaneous.insert(a).inserted)
            advance(x, 440, 870)
        }
        precondition(spontaneous == Set(Antic.allCases))
        m = Motion()
        m.scroll(50)
        advance(710, 440, 210)
        precondition(m.antic == .scratch)
        advance(731, 440)
        precondition(m.antic == nil)
        advance(731, 440, 780)
        advance(811, 440)
        advance(811, 440, 210)
        precondition(m.antic == .nibble)
        m.update(pointer: .zero, frame: region, scale: 1, time: t + 0.017, reduced: true)
        precondition(m.antic == nil && m.pose.mouth == 0)
        checkDynamics()
        print(
            "Tested \(frames) updates, \(layouts.count) layouts, \(Play.allCases.count) actions, \(spontaneous.count) antics and \(seen.count) behaviors."
        )
        precondition(seen == Set(Behavior.allCases))
    }
}
