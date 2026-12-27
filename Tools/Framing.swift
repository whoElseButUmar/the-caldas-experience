import AppKit

@main struct Framing {
    static func main() throws {
        let r = try Renderer()
        for yaw: Float in [-0.43, 0, 0.43] {
            checkFace(r, Pose(yaw: yaw, pitch: -0.16, tilt: yaw * 0.34))
        }
        checkFace(r, Pose(yaw: 0.493, turn: -0.405, pitch: -0.057, tilt: 0.394))
        checkYawn(r)
        let fish = try FinRenderer(device: r.gpu)
        var fishCount = 0
        for i in 0..<360 {
            let t = Float(i) / 30
            let p = FinPose(
                time: t, phase: 11 * t, effort: 0.5 + 0.5 * sin(5 * t), yaw: -1.57 + 1.57 * cos(2 * t),
                pitch: -0.16 + 0.26 * sin(3 * t), bank: 0.85 * sin(2 * t), spread: 0.5 + 0.5 * sin(4 * t))
            let shot = fish.snapshot(p, width: 395, height: 319)
            let bytes = shot.dataProvider!.data!
            defer { withExtendedLifetime(bytes) {} }
            let pixels = CFDataGetBytePtr(bytes)!
            for y in 0..<shot.height {
                let row = y * shot.bytesPerRow
                for x in [0, shot.width - 1] {
                    precondition(pixels[row + x * 4 + 3] == 0, "Fin edge hit at frame \(i)")
                }
            }
            for x in 0..<shot.width {
                for y in [0, shot.height - 1] {
                    precondition(pixels[y * shot.bytesPerRow + x * 4 + 3] == 0, "Fin edge hit at frame \(i)")
                }
            }
            fishCount += 1
        }
        print(fishCount, "fish frames without edge contact")
        var count = 0
        var clipped = 0
        func check(_ p: Pose, _ title: String) {
            autoreleasepool {
                let w = 456
                let h = 252
                let frame = r.snapshot(p, width: w, height: h)
                let data = frame.dataProvider!.data!
                defer { withExtendedLifetime(data) {} }
                let pixels = CFDataGetBytePtr(data)!
                var hits = 0
                for y in 0..<h {
                    for x in [0, w - 1] where pixels[y * frame.bytesPerRow + x * 4 + 3] > 160 { hits += 1 }
                }
                for x in 0..<w {
                    for y in [0, h - 1] where pixels[y * frame.bytesPerRow + x * 4 + 3] > 160 { hits += 1 }
                }
                if hits > 0 {
                    if clipped < 12 { print("Touches edge", title, hits) }
                    clipped += 1
                }
                count += 1
            }
        }
        for sign: Float in [-1, 1] {
            for pitch: Float in [-0.53, 0, 0.253] {
                for jaw: Float in [0, 0.55, 1] {
                    let p = Pose(yaw: sign * Float.pi / 2, pitch: pitch, mouth: jaw)
                    check(p, "side profile")
                }
            }
        }
        var m = Motion(spontaneous: false)
        let rect = CGRect(x: 0, y: 0, width: 1600, height: 1200)
        var t: Double = 0
        for a in Play.allCases {
            m.play(a)
            for i in 0..<min(420, Int(a.duration * 60)) {
                t += 1.0 / 60
                m.update(pointer: CGPoint(x: 640, y: 470), frame: rect, scale: 1, time: t, reduced: false)
                if i % 6 == 0 { check(m.pose, "\(a) \(i)") }
            }
        }
        for a in Antic.allCases {
            m.performAntic(a)
            for i in 0..<Int((a.duration + 0.45) * 60) {
                t += 1.0 / 60
                m.update(pointer: CGPoint(x: 640, y: 470), frame: rect, scale: 1, time: t, reduced: false)
                if i % 6 == 0 { check(m.pose, "\(a) \(i)") }
            }
        }
        m.play(nil)
        for speed in [68.0, 196.0, 468.0] {
            for heading in [0.0, Double.pi / 2, Double.pi] {
                var kitten = Motion(spontaneous: false)
                let bounds = CGRect(x: 0, y: 0, width: 4000, height: 4000)
                for i in 0..<156 {
                    let seconds = Double(i) / 60
                    let aim = CGPoint(
                        x: 2000 + seconds * speed * sin(heading), y: 2000 - seconds * speed * cos(heading))
                    kitten.update(pointer: aim, frame: bounds, scale: 1, time: seconds, reduced: false)
                    if i % 3 == 0 { check(kitten.pose, "pace \(speed), heading \(heading), frame \(i)") }
                }
            }
        }
        for i in 0..<600 {
            t += 1.0 / 60
            let phase = Double(i) / 18
            m.update(
                pointer: CGPoint(x: 640 + 329 * cos(phase), y: 460 + 243 * sin(phase)), frame: rect, scale: 1,
                time: t, reduced: false)
            if i % 2 == 0 { check(m.pose, "running \(i)") }
        }
        var wander = Wander()
        var jumper = Motion(spontaneous: false)
        let ledge = Perch(id: 1, left: 510, right: 900, y: 800)
        wander.ask(.window)
        for i in 0..<420 {
            t += 1.0 / 60
            if i == 195 { wander.ask(.nap) }
            let step = wander.update(
                frame: rect, scale: 1, ledges: [ledge], now: t, busy: false, touching: false, reduced: false)
            jumper.update(pointer: .zero, frame: rect, scale: 1, time: t, reduced: false, route: step)
            if step.airborne || i % 5 == 0 { check(jumper.pose, "window jump \(i)") }
        }
        print(count, "3D frames,", clipped, "with edge contact")
        if clipped > 0 { exit(1) }
    }

    // Sample the rendered face so an overlapping whisker pad or fur patch
    // that covers the nose, mouth or pupils fails the test.
    private static func checkFace(_ r: Renderer, _ pose: Pose) {
        let camera = Camera(halfWidth: 1, halfHeight: 1, tilt: 0.16, center: 2.20)
        let frame = r.snapshot(pose, width: 800, height: 800, camera: camera)
        let head = pose.skeleton()[Part.head.rawValue]
        let data = frame.dataProvider!.data!
        let pixels = CFDataGetBytePtr(data)!
        func brightness(_ v: V) -> Int {
            let p = point(head, v)
            let x = Int(400 * (1 + p.x))
            let y = Int(400 * (1 + camera.center - p.y * cos(camera.tilt) + p.z * sin(camera.tilt)))
            var total = 0
            for j in (y - 2)...(y + 2) {
                for i in (x - 2)...(x + 2) {
                    let at = j * frame.bytesPerRow + i * 4
                    precondition(pixels[at + 3] > 240)
                    total += Int(pixels[at + 1])
                }
            }
            return total / 25
        }
        let muzzle = brightness(V(0.079, -0.276, 0.627))
        let nose = brightness(V(0, -0.215, 0.723))
        let lip = brightness(V(0, -0.314, 0.598))
        print("Face yaw \(pose.yaw), muzzle \(muzzle), nose \(nose), lip \(lip)")
        precondition(nose + 68 < muzzle && lip + 22 < muzzle)
        // A second dark line below the lip makes the mouth appear to flicker.
        let chin = brightness(V(0, -0.49, 0.448))
        precondition(chin + 32 > muzzle, "Dark band under the chin")
        for sign: Float in [-1, 1] {
            precondition(brightness(V(sign * 0.236, 0.029, 0.514)) < 91)
        }
        withExtendedLifetime(data) {}
    }

    // Follow the underside of the chin through a wide yawn. Average each
    // row across several hairs to ignore individual strand highlights.
    private static func checkYawn(_ r: Renderer) {
        var motion = Motion(spontaneous: false)
        motion.play(.nap)
        for i in 0...104 {
            motion.update(
                pointer: CGPoint(x: 655, y: 425), frame: CGRect(x: 0, y: 0, width: 1480, height: 900),
                scale: 1, time: Double(i) / 60, reduced: false)
            guard (50...86).contains(i), i % 4 == 2 else { continue }
            let pose = motion.pose
            let chin = point(pose.skeleton()[Part.chin.rawValue], .zero)
            let camera = Camera(
                halfWidth: 0.62, halfHeight: 0.62, tilt: 0.185,
                center: chin.y * cos(0.185) - chin.z * sin(0.185))
            let frame = r.snapshot(pose, width: 640, height: 640, camera: camera)
            let data = frame.dataProvider!.data!
            let pixels = CFDataGetBytePtr(data)!
            let x = Int(320 * (1 + chin.x / camera.halfWidth))
            var darkest = 255
            for y in 351...425 {
                var green = 0
                for j in (x - 12)...(x + 12) { green += Int(pixels[y * frame.bytesPerRow + 4 * j + 1]) }
                darkest = min(darkest, green / 25)
            }
            withExtendedLifetime(data) {}
            precondition(darkest > 110, "Lip shading leaked under the open jaw")
        }
    }
}
