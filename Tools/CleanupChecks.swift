import AppKit
import simd

@main struct CleanupChecks {
    @MainActor static func main() {
        let _ = NSApplication.shared
        let frame = CGRect(x: -800, y: 0, width: 800, height: 600)
        var now = 0.0
        for kind in Mess.allCases {
            let desktop = Desktop()
            var m = Motion(spontaneous: false)
            let pt = CGPoint(x: -450, y: 305)
            m.update(pointer: pt, frame: frame, scale: 1, time: now, reduced: false)
            switch kind {
            case .scratches: m.performAntic(.scratch)
            case .poop: m.performAntic(.poop)
            case .puddle: m.performAntic(.wet)
            case .hole: m.performAntic(.dig)
            case .crumbs: m.play(.snack)
            case .yarn: m.play(.yarn)
            }
            let duration = m.action?.duration ?? m.antic!.duration
            var center: CGPoint?
            for _ in 0..<Int((duration + 1) * 60) {
                now += 1.0 / 60
                m.update(pointer: pt, frame: frame, scale: 1, time: now, reduced: false)
                if center == nil, let (type, offset) = Mess.deposit(m) {
                    precondition(type == kind)
                    center = CGPoint(x: m.feet.x + offset.x, y: m.feet.y + offset.y)
                }
                _ = desktop.record(m, scale: 1, screen: frame)
            }
            precondition(desktop.hasMarks && center != nil)
            let panel = NSApp.windows.compactMap { $0 as? CompanionPanel }.first { $0.isVisible }!
            let view = panel.contentView!
            precondition(panel.ignoresMouseEvents && view.bounds.width >= 76)
            let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: image)
            let drawn = (0..<image.pixelsHigh).contains { y in
                (0..<image.pixelsWide).contains { x in
                    (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
                }
            }
            precondition(drawn, "Invisible mark for \(kind)")
            let cleaned = desktop.update(center!, option: true, now: now, reduced: false, trackingMenu: true)
            precondition(!cleaned && !desktop.cleaning && panel.isVisible)
            desktop.pause(true)
            precondition(!panel.isVisible)
            desktop.pause(false)
            precondition(panel.isVisible)
            func move(_ x: CGFloat, _ y: CGFloat, _ option: Bool = true) -> Bool {
                now += 0.05
                return desktop.update(
                    CGPoint(x: center!.x + x, y: center!.y + y), option: option, now: now, reduced: false)
            }
            precondition(!move(0, 0, false))
            switch kind {
            case .scratches:
                precondition(!move(-22, 21) && !move(-17, -22))
                precondition(!move(18, -21) && move(22, 21))
            case .poop:
                precondition(!move(0, 0) && !move(28, 0) && !move(80, 0, false))
                precondition(desktop.hasMarks && !desktop.cleaning)
                precondition(!move(0, 0) && move(113, 4))
            case .puddle:
                precondition(!move(-21, 1) && move(21, 1))
            case .hole:
                precondition(!move(-25, 0) && !move(0, 0))
                precondition(!move(26, 0) && move(0, 0))
            case .crumbs:
                precondition(!move(-18, 0) && !move(54, 0) && !move(54, 0, false))
                precondition(!move(-18, 0) && move(86, 0))
            case .yarn:
                for i in 0...20 {
                    let a = CGFloat(i) * CGFloat.pi / 10
                    if move(21 * cos(a), 21 * sin(a)) { break }
                }
            }
            precondition(!desktop.hasMarks, "Unfinished \(kind)")
            desktop.clear()
            print("Cleaned", kind)
        }
        for scale: CGFloat in [1, 1.5, 2] {
            for edge in [frame.minX, frame.maxX] {
                var mark = Mark(kind: .poop, center: CGPoint(x: edge, y: 0), scale: scale)
                mark.fit(in: frame)
                var tool = Cleaning(point: .zero, direction: mark.direction(in: frame))
                precondition(frame.contains(CGPoint(x: mark.center.x + scale * tool.bucket.x, y: mark.center.y)))
                precondition(tool.move(tool.bucket, on: &mark))
            }
        }
        // The desktop must cap manual actions and release their windows.
        let desktop = Desktop()
        let screen = CGRect(x: -6200, y: 0, width: 5100, height: 650)
        var motion = Motion(spontaneous: false)
        let panels = NSHashTable<CompanionPanel>.weakObjects()
        for i in 0..<120 {
            autoreleasepool {
                let wide = screen.offsetBy(dx: CGFloat(i % 2), dy: 0)
                let point = CGPoint(x: wide.minX + 300 + CGFloat(i % 40) * 105, y: 340)
                now += 0.02
                motion.update(pointer: point, frame: wide, scale: 1, time: now, reduced: false)
                motion.performAntic(.scratch)
                for _ in 0..<84 {
                    now += 1.0 / 60
                    motion.update(pointer: point, frame: wide, scale: 1, time: now, reduced: false)
                    _ = desktop.record(motion, scale: 1, screen: wide)
                }
                let windows = NSApp.windows.compactMap { $0 as? CompanionPanel }.filter { $0.isVisible }
                precondition(windows.count == min(24, i + 1))
                for panel in windows { panels.add(panel) }
            }
        }
        precondition(!desktop.allowsMoreMesses)
        autoreleasepool { desktop.clear() }
        // Drain delayed AppKit releases as the app would between events.
        for _ in 0..<5 { autoreleasepool { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1)) } }
        precondition(panels.allObjects.isEmpty, "Retained cleanup windows")
        print("Released cleanup panels after 120 antics")
        for hz: Float in [30, 60, 120] {
            var d = Dynamics()
            var last = V.zero
            var speed = V.zero
            var t: Float = 0
            for i in 0..<Int(12 * hz) {
                let dt = (i % 3 == 0 ? Float(1.1) : 0.95) / hz
                t += dt
                var p = Pose(t: t, yaw: 0.34)
                d.update(&p, speed: 0, dt: dt)
                let x = p.tailJoints.last! - p.tailJoints[0]
                let v = (x - last) / dt
                if t > 1 { precondition(length(v - speed) < 0.03 && length(v) < 0.2) }
                last = x
                speed = v
            }
            print("Stable seated tail at", Int(hz), "Hz")
        }
    }
}
