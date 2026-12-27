import AppKit

// The origin is the spot where Pipkin left the mark. The tools share the
// same drawing coordinates as the hit tests, including on Retina displays.
struct CleanupArt {
    let c: CGContext

    private func at(_ x: CGFloat, _ y: CGFloat, _ angle: CGFloat = 0, _ draw: () -> Void) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: angle)
        draw()
        c.restoreGState()
    }

    private func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(
            roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private func stroke(_ points: [CGPoint], _ ink: Int, _ width: CGFloat) {
        let p = CGMutablePath()
        p.addLines(between: points)
        c.line(p, color(ink), width)
    }

    private func shade(_ path: CGPath, _ top: Int, _ bottom: Int, _ edge: Int = 0x4c342a) {
        c.gradient(path, color(top), color(bottom))
        c.line(path, color(edge, 0.65), 0.85)
    }

    private func pile() {
        c.paint(oval(0, -9, 26, 6), color(0x321814, 0.23))
        shade(oval(0, -3, 23, 14), 0xbf7c43, 0x60301c)
        shade(oval(-0.4, 2, 18, 9, -0.12), 0xc18a57, 0x80401f)
        shade(curve([-6, 5, -6, 8, 1, 8, -2, 12, 4, 11, 8, 6, 5, 4, 2, 3, -4, 3, -6, 5]), 0xd69960, 0x8c4c26)
        for x: CGFloat in [-4, 4] {
            c.paint(oval(x, -2, 2.5, 3.2), color(0x291712))
            c.paint(oval(x - 0.35, -1.5, 0.85, 0.9), color(0xffffff))
            c.paint(oval(x * 1.62, -4, 2.7, 1.3), color(0xe18465))
        }
        c.line(curve([-2, -4, -1, -6, 1, -6, 2, -4], close: false), color(0x351a12), 1)
    }

    private func bucket() {
        c.paint(oval(0, -16, 37, 8), color(0x0f222d, 0.25))
        shade(
            curve([-18, 9, -17, 0, -14, -11, -14, -13, -11, -18, 10, -18, 14, -13, 15, -9, 17, 5, 18, 9]), 0x84dbd4,
            0x1e737d, 0x174653)
        c.line(oval(0, -11, 28, 6), color(0x64bbbd), 1.2)
        c.line(curve([-12, 5, -11, 0, -10, -6, -9, -10], close: false), color(0xedfffc, 0.68), 2)
        shade(oval(0, 10, 38, 13), 0x173744, 0x396d74)
        c.line(oval(0, 10, 38, 13), color(0xd2f5ed), 1.6)
        let handle = curve([-16, 5, -15, -14, 15, -14, 16, 5], close: false)
        c.line(handle, color(0x39454e), 2.7)
        c.line(handle, color(0xf9e8bc), 1.3)
        shade(rounded(-6, -11, 12, 4, 2), 0xe4ae66, 0x96522b)
    }

    private func shovel(_ carrying: Bool) {
        at(0, 0, -0.76) {
            shade(rounded(-2, 0, 4, 27, 2), 0xffce83, 0xb06434)
            shade(rounded(-7, 21, 14, 10, 4), 0x6ad3cc, 0x237780)
            c.paint(rounded(-4, 24, 8, 4, 2), color(0x194851))
            shade(
                curve([
                    -11, -8, -14, -5, -10, 5, -5, 8, -3, 10, 3, 10, 5, 8, 10, 5, 14, -5, 11, -8, 7, -11, -7, -11,
                    -11, -8,
                ]),
                0xeef4f2, 0x728795, 0x30485f)
            c.line(curve([-10, -6, -8, -9, 8, -9, 10, -6], close: false), color(0xfefdf7), 1.6)
        }
        if carrying { at(-2, 6) { pile() } }
    }

    private func cloth() {
        at(0, 0, -0.22) {
            shade(rounded(-17, -13, 34, 27, 4), 0xcdeee9, 0x248993, 0x135865)
            shade(
                curve([
                    -18, 6, -20, 14, -13, 17, -5, 15, 2, 13, 9, 16, 16, 12, 13, 4, 7, 1, 5, -9, -3, -4, -11, -10,
                    -18, -6,
                ]),
                0xbcfff4, 0x58b8be, 0x226371)
            let seam = curve([-15, -3, -8, -6, 0, -1, 5, -6], close: false)
            c.setLineDash(phase: 0, lengths: [2, 2])
            c.line(seam, color(0xffffff, 0.94), 1)
            c.setLineDash(phase: 0, lengths: [])
            c.line(curve([-16, 10, -10, 16, -4, 9, 10, 12], close: false), color(0xedfffa), 1.7)
            c.line(curve([7, -9, 10, -6, 12, 3, 16, 5], close: false), color(0x9ae0dd), 1.35)
        }
    }

    private func sponge() {
        shade(rounded(-15, -9, 30, 18, 5), 0x66bdad, 0x207278)
        shade(rounded(-15, -5, 30, 17, 5), 0xffeb96, 0xda9239)
        for i in 0..<9 {
            c.paint(
                oval(CGFloat(i % 3) * 9 - 10 + CGFloat(i % 2) * 3, CGFloat(i / 3) * 4, 2.6, 1.7),
                color(0xae671e, 0.49))
        }
        for i in 0..<3 {
            let x = CGFloat(i) * 6 - 13
            let y = CGFloat(15 - i % 2 * 4)
            c.paint(oval(x, y, 7, 7), color(0xe7ffff, 0.78))
            c.line(oval(x, y, 7, 7), color(0xffffff), 1)
        }
    }

    private func brush() {
        shade(rounded(-2, 2, 5, 24, 2), 0xffdb9d, 0x915320)
        shade(
            curve([-9, 5, -10, 1, -14, -4, -15, -10, -6, -12, 7, -12, 15, -10, 12, -6, 10, 1, 9, 5]), 0xffec98,
            0xca8641)
        for i in -4...4 {
            stroke([CGPoint(x: i * 2, y: 3), CGPoint(x: i * 3, y: -9)], i % 2 == 0 ? 0xffda80 : 0xb67934, 1)
        }
        shade(rounded(-11, 2, 22, 7, 2), 0xe3785a, 0xb74332)
    }

    private func soil(_ x: CGFloat, _ y: CGFloat) {
        at(x, y) {
            for i in 0..<7 {
                let r = CGFloat(4 + i % 4)
                shade(oval(CGFloat(i % 3) * 5 - 4, CGFloat(i / 3) * 3 - 3, r, r * 0.87), 0xb27b50, 0x573423)
            }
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
                for i in -1...1 {
                    let start = sign * (23.5 + CGFloat(i) * 3.35)
                    let end = start - sign * 6.3
                    let y = CGFloat(abs(i)) * 3.6 - 21
                    let cut = curve([start, 21, start, 10, start - sign * 1.4, -6, end, y], close: false)
                    c.line(cut, color(0x172132, 0.81), 2)
                    at(0.91, -0.4) { c.line(cut, color(0xf4fcff, 0.91), 1.05) }
                }
                c.restoreGState()
            }
        case .poop:
            if tool?.loaded != true { pile() }
            if let tool { at(tool.bucket.x, tool.bucket.y) { bucket() } }
        case .puddle:
            for (i, p) in Mark.drops.enumerated() where !mark.isClean(i) {
                at(p.x, p.y, CGFloat(i) * 0.15) {
                    let w: CGFloat = i == 1 ? 23 : 10
                    let drop = oval(0, 0, w, w * 0.62)
                    c.gradient(drop, color(0x477f9b, 0.81), color(0x96ecff, 0.86))
                    c.line(drop, color(0x306275, 0.55), 0.7)
                    c.paint(oval(-0.2 * w, 0.08 * w, 0.29 * w, 1.6), color(0xffffff, 0.95))
                }
            }
        case .hole:
            let width: CGFloat = mark.cleared == 0 ? 32 : 17
            shade(oval(0, 0, width, 14), 0x231319, 0x855737)
            c.line(oval(0, 0, width, 14), color(0xe2b173, 0.73), 1.6)
            if !mark.isClean(0) && !(tool?.loaded == true && tool?.soilSide == -1) { soil(-25, 0) }
            if !mark.isClean(1) && !(tool?.loaded == true && tool?.soilSide == 1) { soil(25, 0) }
        case .crumbs:
            if let tool {
                at(tool.bucket.x, 0) {
                    c.scaleBy(x: side, y: 1)
                    shade(rounded(4, -3, 23, 6, 3), 0x74d8cc, 0x286975)
                    shade(
                        curve([-15, -14, -4, -12, 9, -12, 9, -8, 11, -4, 11, 4, 9, 8, 9, 12, -4, 12, -15, 14]),
                        0x91ded4, 0x226272)
                    stroke([CGPoint(x: -15, y: -14), CGPoint(x: -15, y: 14)], 0xcdfaf8, 2)
                }
            }
            for i in 0..<9 {
                let x = max(CGFloat((i * 17) % 45 - 22), mark.progress * 88 - 25 + CGFloat(i % 3) * 4)
                let y = CGFloat((i * 11) % 19 - 9)
                shade(oval(x * side, y, CGFloat(4 + i % 3), 4, CGFloat(i)), 0xffce86, 0xb95d32)
            }
        case .yarn:
            let r = 8 + mark.progress * 7
            let thread = curve(
                [0, 0, -11, 18, -32, 3, -21, -6, -8, -15, 8, 13, 22, 4, 32, -2, 19, -14, 15, -5], close: false)
            at(0, 0, mark.progress * 6.28) {
                c.scaleBy(x: 1 - mark.progress, y: 1 - mark.progress)
                c.line(thread, color(0x883142), 3.2)
                c.line(thread, color(0xf5908a), 1.7)
            }
            shade(oval(0, 0, 2 * r, 2 * r), 0xffaba4, 0xb04053)
            at(0, 0, mark.progress * 6.28) {
                for i in -2...2 {
                    let y = CGFloat(i) * r * 0.27
                    c.line(
                        curve(
                            [-r * 0.7, y + r * 0.3, -r * 0.4, y, r * 0.2, y - r * 0.52, r * 0.71, y - r * 0.3],
                            close: false), color(0xffc6ae, 0.73), 1.1)
                }
            }
        }
        if let tool {
            at(tool.point.x, tool.point.y, tool.angle) {
                c.setShadow(offset: CGSize(width: 0, height: -2), blur: 3, color: color(0x182532, 0.35))
                switch mark.kind {
                case .scratches: cloth()
                case .poop: shovel(tool.loaded)
                case .puddle: sponge()
                case .hole:
                    shovel(false)
                    if tool.loaded { soil(-3, 6) }
                case .crumbs: brush()
                case .yarn: c.line(oval(0, 0, 10, 10), color(0xffdfad), 2)
                }
            }
        }
    }
}
