import AppKit

// Local coordinates are in points at the standard pet size. All effects
// use the same paths in the live panels and the offline movie.
enum PrankArt {
    case pointer, bite, sneeze, paw, bubble, chip

    var radius: CGFloat {
        switch self {
        case .paw: return 18
        case .chip, .bite: return 150
        case .pointer: return 38
        case .bubble: return 132
        case .sneeze: return 163
        }
    }

    static func windowPiece(_ c: CGContext, image: CGImage, side: CGFloat, carried: Bool) {
        let path = CGMutablePath()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * side, y: y) }
        path.move(to: point(0, 72))
        for (x, y, a, b, u, v): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) in [
            (39, 61, 19, 74, 32, 70), (79, 47, 57, 67, 75, 59),
            (104, 19, 96, 48, 107, 34), (106, -18, 115, 9, 115, -8),
            (82, -47, 108, -33, 98, -47), (41, -62, 75, -61, 56, -68),
            (0, -72, 25, -73, 13, -70)
        ] {
            path.addCurve(to: point(x, y), control1: point(a, b), control2: point(u, v))
        }
        path.closeSubpath()
        if carried {
            c.setShadow(offset: CGSize(width: 0, height: -3), blur: 5, color: color(0x110d23, 0.48))
            c.addPath(path)
            c.setFillColor(color(0xffffff))
            c.fillPath()
            c.setShadow(offset: .zero, blur: 0, color: nil)
            c.addPath(path)
            c.clip()
            c.draw(image, in: CGRect(x: side > 0 ? 0 : -112, y: -72, width: 112, height: 144))
        } else {
            c.gradient(path, color(0x191522), color(0x3d3446))
        }
        c.line(path, color(0xffffff, 0.6), 1.8)
    }

    private static let arrow: CGPath = {
        let p = CGMutablePath()
        p.addLines(between: [
            .zero, CGPoint(x: 0, y: -20), CGPoint(x: 5, y: -15),
            CGPoint(x: 9, y: -24), CGPoint(x: 13, y: -22),
            CGPoint(x: 9, y: -14), CGPoint(x: 16, y: -14),
        ])
        p.closeSubpath()
        return p
    }()

    private func cursor(_ c: CGContext) {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: color(0x110d23, 0.55))
        c.line(Self.arrow, color(0xffffff), 2.8)
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.gradient(Self.arrow, color(0x30303c), color(0x080912))
        c.restoreGState()
    }

    func draw(_ c: CGContext, age t: CGFloat, direction d: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        func fade(_ start: CGFloat, _ span: CGFloat) -> CGFloat {
            1 - min(1, max(0, (t - start) / span))
        }
        switch self {
        case .pointer:
            c.setAlpha(fade(0.65, 0.45))
            c.rotate(by: d * -0.29 * sin(12 * t) * fade(0, 0.8))
            cursor(c)
        case .chip:
            c.setAlpha(fade(0.52, 0.13))
            let r = 9 * fade(0.38, 0.28)
            c.rotate(by: d * 0.6)
            if r > 0 {
                c.scaleBy(x: d * r / 13, y: r / 13)
                let chip = curve([0, 12, 5, 12, 7, 9, 6, 6, 13, 5, 14, -2, 9, -5, 10, -10, 5, -12, 0, -12])
                c.line(chip, color(0x574551, 0.6), 1.5)
                c.gradient(chip, color(0xffffff), color(0xc3b9b3))
            }
        case .bite:
            // Positive x points into the window, whichever edge was bitten.
            c.scaleBy(x: d, y: 1)
            let edge = curve(
                [
                    0, 28, 9, 28, 13, 22, 12, 16, 21, 17, 27, 9, 23, 2,
                    31, -3, 25, -15, 16, -14, 16, -22, 8, -28, 0, -27,
                ], close: false)
            c.saveGState()
            let heal = fade(2.4, 0.58)
            if heal > 0 {
                c.scaleBy(x: heal, y: sqrt(heal))
                c.line(edge, color(0x221728, 0.36), 5)
                c.line(edge, color(0xfff8eb), 3)
                c.gradient(edge, color(0x201b2a), color(0x665968))
                c.translateBy(x: -1, y: -1)
                c.line(edge, color(0x1e1726, 0.74), 1.8)
            }
            c.restoreGState()
            if t > 1.1 { return }
            c.setAlpha(fade(0.58, 0.47))
            for i in 0..<13 {
                let u = CGFloat(i)
                let x = 10 + t * (sin(u * 8) * 64 - 14)
                let y = cos(u * 11) * 17 + (43 + 62 * sin(u * 3.7)) * t - 137 * t * t
                let r = 1.1 + CGFloat(i % 4) * 0.65
                let fleck = oval(x, y, r * 2.2, r * 1.25, u + 11 * t)
                c.line(fleck, color(0x3f2f35, 0.5), 1)
                c.gradient(fleck, color(0xfffdf8), color(0xbda69d))
            }
        case .sneeze:
            c.setAlpha(fade(0.74, 0.52))
            for i in 0..<7 {
                let u = CGFloat(i)
                let a = max(0, t - u * 0.022)
                let size = (0.42 + 0.09 * CGFloat(i % 4)) * min(1, a * 12)
                guard size > 0 else { continue }
                c.saveGState()
                c.translateBy(
                    x: (u - 3) * 38 * a + d * 12 * a,
                    y: (86 + 55 * sin(u * 2.7)) * a - 130 * a * a)
                c.rotate(by: (u - 3) * a * 2.5)
                c.scaleBy(x: size, y: size)
                cursor(c)
                c.restoreGState()
            }
        case .paw:
            c.setAlpha(0.83 * fade(1.4, 1))
            c.rotate(by: -d * 1.38)
            let pad = curve([
                -7, -6, -8, -3, -3, 2, 0, 2, 3, 2, 8, -3, 7, -6,
                6, -10, 2, -7, 0, -7, -2, -7, -6, -10, -7, -6,
            ])
            func ink(_ path: CGPath) {
                c.line(path, color(0xf1edff, 0.66), 1.3)
                c.gradient(path, color(0x62587d), color(0x201e35))
            }
            ink(pad)
            for x: CGFloat in [-8, -3, 3, 8] {
                ink(oval(x, abs(x) > 4 ? 2 : 6.7, 4.4, 6.2, -x * 0.06))
            }
        case .bubble:
            for i in 0..<5 {
                let u = CGFloat(i)
                let a = t - u * 0.13
                guard a > 0, a < 1.84 else { continue }
                c.saveGState()
                defer { c.restoreGState() }
                let r: CGFloat = (i == 0 ? 22 : 3 + u) * min(1, a * 4)
                c.translateBy(x: d * (15 * sin(a * 3 + u) * a + u * 6), y: a * (51 + 3 * u))
                if a >= 1.59 {
                    c.setAlpha((1.84 - a) * 4)
                    for _ in 0..<9 {
                        c.rotate(by: 2 * .pi / 9)
                        c.paint(oval(0, r * (1 + (a - 1.59) * 3), 2, 4), color(0xdaf9ff))
                    }
                } else {
                    let shell = oval(0, 0, 2 * r, 2 * r)
                    c.gradient(shell, color(0x91ddff, 0.52), color(0xcfabff, 0.22))
                    c.line(shell, color(0x76ccec, 0.8), 1.6)
                    c.line(shell, color(0xfffaff, 0.93), 0.7)
                    c.paint(oval(-0.44 * r, 0.64 * r, 0.57 * r, 0.17 * r, 0.5), color(0xffffff, 0.96))
                    c.paint(oval(0.33 * r, -0.77 * r, 0.7 * r, 0.12 * r, 0.38), color(0xffe5fe, 0.85))
                    if i == 0 {
                        c.rotate(by: sin(a * 5) * 0.42)
                        c.translateBy(x: -0.3 * r, y: 0.5 * r)
                        c.scaleBy(x: r / 22, y: r / 22)
                        cursor(c)
                    }
                }
            }
        }
    }
}
