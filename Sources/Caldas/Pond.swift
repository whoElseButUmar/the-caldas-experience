import AppKit

enum Pond {
    static func background(_ c: CGContext, _ rect: CGRect) {
        c.saveGState()
        defer { c.restoreGState() }
        c.gradient(CGPath(rect: rect, transform: nil), color(0xf9edda), color(0x859ed0))
        c.scaleBy(x: rect.width / 780, y: rect.height / 500)
        let mist = curve([
            0, 440, 120, 414, 230, 505, 424, 442, 570, 400, 722, 471, 780, 453,
            780, 328, 780, 180, 780, 12, 540, 69, 334, 30, 0, 74,
        ])
        c.gradient(mist, color(0xbae7df), color(0xa0b7da))
        for i in 0..<7 {
            let x = CGFloat(i) * 148 - 90
            c.paint(
                curve([
                    x, 500, x - 55, 296, x - 80, 230, x - 160, 136,
                    x - 90, 335, x + 25, 454, x + 84, 500,
                ]), color(0xfffcda, 0.10))
        }
        for i in 0..<34 {
            let x = CGFloat((i * 193 + 34) % 820)
            let y = CGFloat((i * 37) % 50) + 440
            let w = CGFloat((i * 47) % 74) + 11
            c.paint(oval(x, y, w, CGFloat(i % 6) + 1.8, 0.04 * sin(x)), color(0xffffea, 0.42))
        }
        c.paint(
            curve([
                0, 223, 131, 155, 210, 177, 327, 173, 505, 165, 592, 71, 780, 161,
                780, 100, 780, 50, 780, 0, 520, 0, 260, 0, 0, 0,
            ]), color(0xa1b7dc, 0.43))
        c.paint(
            curve([
                0, 127, 146, 150, 345, 19, 524, 89, 630, 130, 707, 114, 780, 119,
                780, 100, 780, 50, 780, 0, 520, 0, 260, 0, 0, 0,
            ]), color(0x849fd1, 0.47))
        for i in 0..<135 {
            let x = CGFloat((i * 307 + 15) % 780)
            let y = CGFloat((i * i * 19 + i * 73 + 21) % 447)
            let r = 0.65 + CGFloat(i % 5) * 0.49
            c.paint(oval(x, y, r, r), color(0xffffff, 0.45))
        }
        for (x, y, r) in [
            (42.0, 335.0, 34.0), (81, 379, 13), (72, 408, 6), (637, 283, 11), (655, 301, 5),
            (733, 136, 26), (694, 173, 10), (708, 202, 6), (258, 115, 13), (246, 141, 6),
        ] {
            let sphere = oval(x, y, 2 * r, 2 * r)
            c.gradient(sphere, color(0xfbffef, 0.34), color(0xe0e4ff, 0.12))
            c.line(sphere, color(0xfffeed, 0.48), 0.95)
            c.paint(oval(x - r * 0.43, y + r * 0.53, r * 0.46, r * 0.26, 0.61), color(0xfffefa, 0.83))
        }
        for flip: CGFloat in [1, -1] {
            c.saveGState()
            if flip < 0 {
                c.translateBy(x: 780, y: 0)
                c.scaleBy(x: -0.82, y: 0.82)
            }
            for i in 0..<10 {
                let x = CGFloat(i * 12)
                let h = 220 - x * 1.53 + 41 * sin(x * 4 + flip)
                let u = x + 48 * sin(x + 1)
                let blade = curve([
                    x, 0, x - 21, 0.44 * h, u - 33, h + 12, u, h, u + 29, h - 8, x + 8, 0.4 * h, x + 21, 0,
                ])
                c.gradient(blade, i % 3 == 0 ? color(0x84c2bf) : color(0x80b4ca), color(0x6385b6))
                c.line(
                    curve([x + 9, 0, x + 3, h * 0.36, u - 2, h * 0.83, u, h * 0.91], close: false),
                    color(0xc6efcc, 0.37), 1.3)
            }
            c.restoreGState()
        }
        c.gradient(
            curve([
                0, 54, 178, 91, 239, 10, 464, 40, 598, 58, 690, 76, 780, 48,
                780, 28, 780, 22, 780, 0, 520, 0, 260, 0, 0, 0,
            ]), color(0xe6c5be), color(0xa49abe))
        for i in 0..<26 {
            let x = CGFloat((i * 143) % 790)
            let w = CGFloat((i * 47) % 29) + 7
            c.paint(oval(x, CGFloat((i * 49) % 32), w, w * 0.37, 0.12 * sin(x)), color(0x736d9c, 0.18))
        }
    }

    static func fish(_ c: CGContext, at point: CGPoint, scale s: CGFloat, flip: Bool, phase: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: point.x, y: point.y)
        c.scaleBy(x: flip ? -s : s, y: s)
        c.rotate(by: 0.06 * sin(phase))
        let tail = 40 + 3.2 * sin(phase * 2)
        c.gradient(
            curve([
                16, 0, 29, 17, tail + 4, 18, tail, 6, tail - 3, 1, tail - 3, -2, tail, -6,
                tail + 3, -20, 28, -14, 16, 0,
            ]), color(0xffc7a6), color(0xef8e89))
        c.gradient(oval(-1, 0, 51, 35), color(0xffce9c), color(0xf18e86))
        c.paint(oval(-13, 2, 5, 5.7), color(0x774954))
        c.paint(oval(-14, 3, 1.9, 1.9), color(0xffffff))
        c.paint(oval(-10, -4, 8, 3.5), color(0xe87879, 0.72))
        c.paint(oval(9, -4, 14, 8, -0.35 + sin(phase) * 0.17), color(0xffd6aa, 0.78))
        c.paint(oval(-7, 11, 12, 4, 0.2), color(0xffefd2, 0.77))
    }
}

final class PondView: NSView {
    var onPlay: ((Play?) -> Void)?
    var onScroll: ((Float) -> Void)?
    private var nextToy = 0
    var reduced = false { didSet { arrangeFish() } }
    private var school: [CALayer] = []
    private var lastSize: CGSize = .zero
    private let dot = NSCursor(
        image: NSImage(size: NSSize(width: 14, height: 14), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.paint(oval(7, 7, 11, 11), color(0xfffbec))
            c.paint(oval(7, 7, 7.6, 7.6), color(0x754832))
            return true
        }, hotSpot: NSPoint(x: 7, y: 7))

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: dot)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for _ in 0..<3 {
            let fish = CALayer()
            fish.contents = raster(200, 112) { c in
                Pond.fish(c, at: CGPoint(x: 100, y: 56), scale: 2, flip: false, phase: 0)
            }
            fish.contentsScale = 2
            school.append(fish)
            layer?.addSublayer(fish)
        }
    }
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        guard bounds.size != lastSize else { return }
        lastSize = bounds.size
        arrangeFish()
    }

    private func arrangeFish() {
        let s = min(bounds.width / 780, bounds.height / 500)
        let group: [(CGFloat, CGFloat, CGFloat)] = [(0.76, 0.7, 1.07), (0.21, 0.39, 0.71), (0.13, 0.33, 0.46)]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (i, fish) in school.enumerated() {
            fish.removeAllAnimations()
            let (x, y, k) = group[i]
            let direction: CGFloat = i == 0 ? -1 : 1
            fish.bounds = CGRect(x: 0, y: 0, width: 100 * s * k, height: 56 * s * k)
            fish.position = CGPoint(x: x * bounds.width, y: y * bounds.height)
            fish.transform = CATransform3DMakeScale(-direction, 1, 1)
            if reduced { continue }
            let swim = CAKeyframeAnimation(keyPath: "position")
            let turn = CAKeyframeAnimation(keyPath: "transform")
            var route = [CGPoint]()
            var angles = [NSValue]()
            for n in 0...180 {
                let a = CGFloat(n) * .pi / 90
                let px = (x + direction * 0.12 * sin(a)) * bounds.width
                let py = (y + 0.02 * sin(a * 6 + CGFloat(i))) * bounds.height
                route.append(CGPoint(x: px, y: py))
                let facing = -direction * min(1, max(-1, cos(a) * 13))
                let shape = CATransform3DMakeScale(facing, 1, 1)
                let tilt = CATransform3DRotate(shape, 0.08 * sin(12 * a), 0, 0, 1)
                angles.append(NSValue(caTransform3D: tilt))
            }
            swim.values = route.map { NSValue(point: $0) }
            turn.values = angles
            for animation in [swim, turn] {
                animation.duration = i == 0 ? 32 : 26
                animation.repeatCount = .infinity
                fish.add(animation, forKey: animation.keyPath)
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if event.clickCount > 1 {
            onPlay?(.jump)
            return
        }
        if let layer = school.first(where: { ($0.presentation() ?? $0).frame.insetBy(dx: -7, dy: -7).contains(p) })
        {
            let bounce = CABasicAnimation(keyPath: "opacity")
            bounce.fromValue = 1.0
            bounce.toValue = 0.24
            bounce.duration = 0.16
            bounce.autoreverses = true
            layer.add(bounce, forKey: "tap")
            onPlay?(.snack)
        } else {
            next()
        }
    }

    private func next() {
        onPlay?(Play.allCases[nextToy])
        nextToy = (nextToy + 1) % Play.allCases.count
    }

    override func scrollWheel(with event: NSEvent) { onScroll?(Float(event.scrollingDeltaY)) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            window?.performClose(nil)
        } else if event.keyCode == 49 {
            next()
        } else if let text = event.charactersIgnoringModifiers, let index = Int(text) {
            onPlay?(index == 0 ? nil : Play.allCases[index - 1])
        } else {
            super.keyDown(with: event)
        }
    }

    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        Pond.background(c, bounds)
    }
}
