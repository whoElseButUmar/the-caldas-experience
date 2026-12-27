import AppKit

// Keep the material samples out of the mouse tracking loop. Each stamp is
// generated once at four pixels per point, even on a double-size Retina pet.
private enum Material: CaseIterable {
    case water, pile, soil, grain, hole, yarn, steel, pail, brush, cloth, sponge, pan, glass
    private static let images = allCases.map { item in
        raster(224, 272) { ctx in
            ctx.translateBy(x: 112, y: 112)
            ctx.scaleBy(x: 4, y: 4)
            CleanupArt(c: ctx).paint(item)
        }
    }
    var image: CGImage { Self.images[Self.allCases.firstIndex(of: self)!] }
}

struct CleanupArt {
    let c: CGContext

    private func at(_ x: CGFloat, _ y: CGFloat, _ angle: CGFloat = 0, _ draw: () -> Void) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: angle)
        draw()
        c.restoreGState()
    }
    private func stamp(_ item: Material, _ size: CGFloat = 1) {
        c.draw(item.image, in: CGRect(x: -28 * size, y: -28 * size, width: 56 * size, height: 68 * size))
    }
    fileprivate func paint(_ item: Material) {
        var seed: UInt32 = 739629
        func rnd() -> CGFloat {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return CGFloat(seed >> 8) / 16_777_216
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
            CGPath(
                roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
                transform: nil)
        }
        func ramp(_ p: CGPath, _ tones: [Int], _ across: Bool = false) {
            let rect = p.boundingBoxOfPath
            let g = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: tones.map { color($0) } as CFArray,
                locations: nil)!
            at(0, 0) {
                c.addPath(p)
                c.clip()
                c.drawLinearGradient(
                    g, start: CGPoint(x: rect.minX, y: rect.maxY),
                    end: CGPoint(x: across ? rect.maxX : rect.minX, y: across ? rect.maxY : rect.minY), options: [])
            }
        }
        func grit(_ path: CGPath, _ n: Int, _ length: CGFloat = 0.4, _ strength: CGFloat = 0.26) {
            let r = path.boundingBoxOfPath
            at(0, 0) {
                c.addPath(path)
                c.clip()
                for _ in 0..<n {
                    let x = r.minX + rnd() * r.width
                    let y = r.minY + rnd() * r.height
                    c.paint(
                        oval(x, y, 0.16 + length * rnd(), 0.14 + rnd() * 0.36, rnd() * 1.6 - 0.8),
                        color(rnd() > 0.5 ? 0xfff5db : 0x150e0b, rnd() * strength))
                }
            }
        }
        func shadow(_ y: CGFloat, _ w: CGFloat) {
            for i in 1...12 {
                let t = CGFloat(i) / 12
                c.paint(oval(t, y, w * (0.6 + 0.6 * t), 1 + t * 7), color(0x110f17, 0.07))
            }
        }
        let metal = [0x49545f, 0x98a3ae, 0xebf2f4, 0xbec6c8, 0x767e84, 0x626870, 0xb6b8b6, 0x485261]
        let oak = [0x552f17, 0xae6538, 0xfcc996, 0xbc8051, 0x61361d]
        switch item {
        case .water:
            let outline = curve([
                -12, -1, -12, 3, -8, 4, -4, 5, 1, 8, 6, 5, 10, 3, 15, 0, 11, -4, 6, -5, 0, -7, -11, -7, -12, -1,
            ])
            at(0, -0.7) { c.line(outline, color(0x0e1d29, 0.29), 1.1) }
            c.paint(outline, color(0x92d0e6, 0.17))
            at(0, 0) {
                c.addPath(outline)
                c.clip()
                for i in 0..<22 {
                    let t = CGFloat(i) / 22
                    c.line(outline, color(0x031627, 0.062 * (1 - t)), 0.35 + t * 5)
                }
                let focus = curve([-10, -2, -6, -7, 7, -6, 10, -2], close: false)
                for i in 1...9 { c.line(focus, color(0xe0fcff, 0.095), CGFloat(i) * 0.38) }
                c.line(curve([-11, 0, -9, 4, -2, 5, 0, 5.5], close: false), color(0xffffff, 0.76), 0.42)
                for x: CGFloat in [-7, -5, -3] {
                    c.paint(oval(x, 2.7 + (x + 7) * 0.29, 1.9, 1.12, 0.35), color(0xffffff, 0.92))
                }
                c.paint(oval(7, -3.6, 3.6, 0.68, 0.39), color(0xffffff))
                c.paint(oval(9, 1, 0.78, 0.78), color(0xffffff))
            }
        case .soil, .grain, .pile:
            let pebble = item == .grain
            if item == .soil { ramp(oval(0, 0, 18, 9), [0x7a4c31, 0x291809]) }
            let count = item == .soil ? 228 : (pebble ? 1 : 5)
            if !pebble { shadow(item == .pile ? -8 : -5, 22) }
            for i in 0..<count {
                var x: CGFloat = 0
                var y: CGFloat = 0
                var w: CGFloat = 12
                var h: CGFloat = 9
                var angle: CGFloat = 0
                if item == .soil {
                    x = (rnd() - 0.5) * 19
                    y = (rnd() - 0.5) * (12 - abs(x) * 0.75)
                    w = 0.28 + rnd() * 2.9
                    h = w * (0.48 + rnd() * 0.8)
                    angle = rnd() * 6.28
                } else if item == .pile {
                    (x, y, w, h, angle) =
                        [
                            (-4, -3, 14, 10, 0.35), (5, -3, 12, 10, -0.35), (1, 3, 15, 10, -0.4),
                            (-4, 6, 10, 7, 0.64), (-2, -4, 12, 9, -0.42),
                        ][i]
                }
                at(x, y, angle) {
                    let p = CGMutablePath()
                    for j in 0..<28 {
                        let a = CGFloat(j) * CGFloat.pi / 14
                        let r = 0.46 + rnd() * 0.064 + 0.024 * cos(5 * a)
                        let q = CGPoint(x: w * r * cos(a), y: h * r * sin(a))
                        if j == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                    p.closeSubpath()
                    ramp(
                        p,
                        pebble
                            ? [0xffdb95, 0xcf833c, 0x743b1b] : [0x4c2d1a, 0x80502f, 0x59331e, 0x331d14, 0x21150d])
                    if item == .soil {
                        grit(p, 9, 0.52, 0.36)
                    } else {
                        grit(p, 680, 0.69, 0.24)
                        for _ in 0..<12 {
                            c.paint(
                                oval((rnd() - 0.5) * w * 0.65, rnd() * h * 0.26, 0.7, 0.3, rnd()),
                                color(0xffdbad, 0.28))
                        }
                    }
                }
            }
        case .hole:
            for _ in 0..<220 {
                let a = rnd() * 6.283
                let s = 0.9 + rnd() * 3
                c.gradient(oval(15 * cos(a), 7 * sin(a), s * 1.35, s, a), color(0xb18a60), color(0x3c281a))
            }
            ramp(oval(0, 0, 31, 14), [0x190f0b, 0x090807, 0x23160e, 0x604129])
            grit(oval(0, 0, 31, 14), 700, 0.6, 0.13)
        case .glass:
            for i in -1...1 {
                let shift = CGFloat(i) * 4
                var x: CGFloat = 3 + shift
                var y: CGFloat = 20 - abs(shift) * rnd()
                for j in 1...62 {
                    let t = CGFloat(j) / 62
                    let u = 3 + shift - 6.4 * t * t + rnd() * 0.35
                    let v = 20 - (42 - abs(shift)) * t
                    let w = sin(.pi * t) * 0.94 + 0.16
                    let p = CGMutablePath()
                    p.addLines(between: [CGPoint(x: x, y: y), CGPoint(x: u, y: v)])
                    c.line(p, color(0x050f18, 0.66), w * 1.4)
                    at(0.64, -0.15) { c.line(p, color(0xe6faff, 0.48 + rnd() * 0.5), w * 0.85) }
                    if rnd() < 0.16 {
                        let d: CGFloat = rnd() > 0.5 ? 1 : -1
                        c.line(
                            curve(
                                [
                                    u, v, u + d, v + 1, u + d * 0.76, v + 1.8, u + d * (rnd() * 2 + 1),
                                    v + 2 + rnd() * 2,
                                ], close: false), color(0xedfaff, 0.7), 0.25)
                    }
                    x = u
                    y = v
                }
            }
        case .yarn:
            shadow(-14, 24)
            let ball = oval(0, 0, 30, 30)
            ramp(ball, [0xb85349, 0x4d131b])
            at(0, 0) {
                c.addPath(ball)
                c.clip()
                for i in 0..<8 {
                    at(0, 0, CGFloat(i) * 2.34) {
                        for j in 0..<8 {
                            let y = CGFloat(j) * 1.44 - 4
                            let thread = curve([-16, y - 8, -10, y + 6, 10, y + 7, 16, y - 8], close: false)
                            c.line(thread, color(0x541d24), 1.95)
                            c.line(thread, color(0xc45b58), 1.47)
                            at(0, 0.28) { c.line(thread, color(0xf59d89), 0.52) }
                        }
                    }
                }
                for i in 0..<25 { c.line(oval(0, 0, 30, 30), color(0x210410, 0.044), CGFloat(i) * 0.58) }
            }
            grit(ball, 2800, 1)
        case .pail:
            shadow(-16, 34)
            let pot = curve([
                -18, 10, -17, 3, -15, -10, -14, -14, -10, -18, 10, -18, 14, -14, 15, -10, 17, 3, 18, 10,
            ])
            ramp(pot, metal, true)
            grit(pot, 1800, 1, 0.14)
            for y: CGFloat in [-12, -9, 4] {
                let s: CGFloat = y < 0 ? 14.5 : 17
                let p = curve([-s, y, -s + 4, y - 4, s - 4, y - 4, s, y], close: false)
                c.line(p, color(0x333436, 0.66), 0.88)
                at(0, 0.7) { c.line(p, color(0xfffcf4, 0.74), 0.57) }
            }
            ramp(oval(0, 10, 38, 12), metal, true)
            ramp(oval(0, 10, 35, 10), [0x393c42, 0x12151a, 0x626872], true)
            c.line(oval(0, 10, 37, 12), color(0xf0eee6), 0.78)
            let handle = curve([-16, 5, -14, -15, 14, -15, 16, 5], close: false)
            c.line(handle, color(0x33312d), 1.6)
            at(0, 0.48) { c.line(handle, color(0xfffdf8), 0.7) }
            ramp(box(-6, -12, 12, 4, 1), oak)
        case .steel, .brush:
            ramp(box(-2.3, 2, 4.6, 28, 2.3), oak, true)
            ramp(box(-2.7, 5, 5.4, 6, 0.5), metal, true)
            if item == .steel {
                let blade = curve([-11, -9, -11, 2, -10, 8, 0, 8, 10, 8, 11, 2, 11, -9, 8, -12, -8, -12, -11, -9])
                ramp(blade, metal, true)
                grit(blade, 540, 1, 0.18)
                c.line(curve([-11, -9, -8, -12, 8, -12, 11, -9], close: false), color(0xfffdfa), 1)
                ramp(oval(0, 6, 4, 10), metal, true)
            } else {
                for _ in 0..<222 {
                    let x = (rnd() - 0.5) * 18
                    c.line(
                        curve([x, 5, x, 0, x * 1.45, -7, x * 1.64 + rnd(), -10 - rnd() * 2], close: false),
                        color([0x945729, 0xf4d294, 0xd0a357, 0x955734][Int(rnd() * 4)]), 0.39)
                }
                ramp(box(-11, 2, 22, 6, 1), oak)
            }
        case .cloth:
            for i in 0..<3 {
                at(0, CGFloat(i) * 3 - 3, CGFloat(i) * 0.09 - 0.18) {
                    let p = curve([
                        -17, -10, -9, -14, 5, -7, 15, -10, 19, -8, 13, 6, 16, 11, 4, 15, -7, 9, -16, 12, -19, 9,
                        -15, -4, -17, -10,
                    ])
                    ramp(p, [0x2e6669, 0x80b8b6, 0xd0e1d5, 0x74a09e, 0x517d7f, 0xb8d9cc, 0x3e7076], true)
                    c.line(p, color(0x30595e), 1.8)
                    c.setLineDash(phase: 0, lengths: [0.66, 0.36])
                    c.line(p, color(0xc7ded9), 0.94)
                    grit(p, 5100, 0.63, 0.39)
                }
            }
        case .sponge:
            for i in 0...2 {
                let p = box(-16, CGFloat(i) * 3 - 11, 32, 17, 3)
                ramp(p, i == 0 ? [0x416841, 0x183d31] : (i == 1 ? [0xc18025, 0x9b5d19] : [0xffedb0, 0xf7b843]))
                grit(p, 3500, 0.8, 0.37)
            }
            for _ in 0..<86 {
                let x = rnd() * 29 - 14.5
                let y = rnd() * 13 - 3
                let r = 0.24 + rnd() * 1.35
                ramp(oval(x, y, r, r * 0.8), [0x965622, 0xe7a238, 0xffec9e])
            }
        case .pan:
            ramp(box(4, -3, 23, 6, 3), oak)
            let p = curve([-15, -14, -4, -12, 9, -12, 10, -8, 12, -4, 12, 4, 10, 8, 9, 12, -4, 12, -15, 14])
            ramp(p, metal)
            ramp(
                curve([-15, -12, -6, -10, 7, -7, 8, 0, 7, 7, -6, 10, -15, 12]), [0xccd2ce, 0x858e96, 0x34414c], true
            )
            grit(p, 1200, 2, 0.14)
            c.line(curve([-15, -14, -15, -4, -15, 4, -15, 14], close: false), color(0xe6ecf0), 1.1)
        }
    }
    func draw(_ mark: Mark, _ tool: Cleaning?) {
        c.saveGState()
        defer { c.restoreGState() }
        let side = tool?.direction ?? 1
        switch mark.kind {
        case .scratches:
            for sideIndex in 0...1 {
                let sign: CGFloat = sideIndex == 0 ? -1 : 1
                c.saveGState()
                let strips = CGMutablePath()
                for i in 0..<12 where !mark.isClean(i + sideIndex * 12) {
                    strips.addRect(CGRect(x: -35, y: CGFloat(i) * 3.6 - 21.6, width: 70, height: 3.61))
                }
                if strips.isEmpty {
                    c.restoreGState()
                    continue
                }
                c.addPath(strips)
                c.clip()
                at(sign * 20, 0) {
                    c.scaleBy(x: sign, y: 1)
                    stamp(.glass)
                }
                c.restoreGState()
            }
        case .poop:
            if tool?.loaded != true { stamp(.pile) }
            if let tool { at(tool.bucket.x, tool.bucket.y) { stamp(.pail) } }
        case .puddle:
            for (i, p) in Mark.drops.enumerated() where !mark.isClean(i) {
                at(p.x, p.y, CGFloat(i) * 0.15) {
                    stamp(.water, i == 1 ? 1 : 0.48)
                }
            }
        case .hole:
            at(0, 0) {
                c.scaleBy(x: mark.cleared == 0 ? 1 : 0.53, y: 1)
                stamp(.hole)
            }
            if !mark.isClean(0) && !(tool?.loaded == true && tool?.soilSide == -1) { at(-25, 0) { stamp(.soil) } }
            if !mark.isClean(1) && !(tool?.loaded == true && tool?.soilSide == 1) { at(25, 0) { stamp(.soil) } }
        case .crumbs:
            if let tool {
                at(tool.bucket.x, 0) {
                    c.scaleBy(x: side, y: 1)
                    stamp(.pan)
                }
            }
            for i in 0..<9 {
                let x = max(CGFloat((i * 17) % 45 - 22), mark.progress * 88 - 25 + CGFloat(i % 3) * 4)
                let y = CGFloat((i * 11) % 19 - 9)
                at(x * side, y, CGFloat(i)) { stamp(.grain, 0.35 + CGFloat(i % 3) * 0.09) }
            }
        case .yarn:
            let r = 8 + mark.progress * 7
            let thread = curve(
                [0, 0, -11, 18, -32, 3, -21, -6, -8, -15, 8, 13, 22, 4, 32, -2, 19, -14, 15, -5], close: false)
            at(0, 0, mark.progress * 6.28) {
                c.scaleBy(x: 1 - mark.progress, y: 1 - mark.progress)
                c.setShadow(offset: CGSize(width: 1, height: -1), blur: 2, color: color(0x211315, 0.48))
                c.line(thread, color(0x531e28), 2.65)
                c.setShadow(offset: .zero, blur: 0, color: nil)
                c.line(thread, color(0xaa4443), 2.08)
                at(0, 0.31) {
                    c.line(thread, color(0xd0675c), 1.12)
                    c.setLineDash(phase: 0, lengths: [0.63, 0.82])
                    c.line(thread, color(0xffb291, 0.88), 0.66)
                }
            }
            at(0, 0, mark.progress * 6.28) { stamp(.yarn, r / 15) }
        }
        if let tool {
            at(tool.point.x, tool.point.y, tool.angle) {
                c.setShadow(offset: CGSize(width: 0, height: -2), blur: 3, color: color(0x182532, 0.35))
                switch mark.kind {
                case .scratches: at(0, 0, -0.25) { stamp(.cloth) }
                case .poop:
                    at(0, 0, -0.76) { stamp(.steel) }
                    if tool.loaded { at(-2, 6) { stamp(.pile) } }
                case .puddle: stamp(.sponge)
                case .hole:
                    at(0, 0, -0.76) { stamp(.steel) }
                    if tool.loaded { at(-3, 6) { stamp(.soil) } }
                case .crumbs: stamp(.brush)
                case .yarn: break
                }
            }
        }
    }
}
