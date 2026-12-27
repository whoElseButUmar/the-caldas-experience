import AppKit

final class CompanionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init(view: NSView) {
        super.init(
            contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        contentView = view
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isMovable = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        level = .statusBar
    }
}

@MainActor
private final class MarkView: NSView {
    var mark: Mark
    var tool: Cleaning?
    var hint = false
    var screenFrame: CGRect
    var finish: CGFloat?
    var finishPoint = CGPoint.zero

    init(_ item: Mark, in frame: CGRect) {
        mark = item
        screenFrame = frame
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(dirtyRect)
        c.saveGState()
        c.translateBy(x: bounds.midX, y: bounds.midY)
        c.scaleBy(x: mark.scale, y: mark.scale)
        if let finish {
            c.translateBy(x: finishPoint.x, y: finishPoint.y)
            for i in 0..<5 {
                let a = CGFloat(i) * 2 * CGFloat.pi / 5
                let r = 10 + finish * 17
                c.saveGState()
                c.translateBy(x: cos(a) * r, y: sin(a) * r + 8 * finish)
                let s = (1 - finish) * CGFloat(4 + i % 3)
                c.scaleBy(x: s, y: s)
                let star = curve([
                    0, 1, 0, 0.31, 0.28, 0, 0.85, 0, 0.28, 0, 0, -0.31, 0, -1, 0, -0.31, -0.28, 0, -0.85, 0, -0.28,
                    0, 0, 0.31, 0, 1,
                ])
                c.paint(star, color(0xffefb5))
                c.line(star, color(0xbf792d, 0.72), 0.14)
                c.restoreGState()
            }
        } else {
            CleanupArt(c: c).draw(mark, tool)
        }
        c.restoreGState()
        guard hint, finish == nil else { return }
        let message = (tool == nil ? "Hold ⌥  ·  " : "") + mark.kind.hint
        let text = NSAttributedString(
            string: message,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white,
            ])
        let size = text.size()
        let w = ceil(size.width) + 20
        let x = max(screenFrame.minX + 4, min(screenFrame.maxX - 4 - w, mark.center.x - w / 2))
        let offset = mark.scale * 49
        let y = mark.center.y + offset + 30 < screenFrame.maxY ? offset : -offset - 26
        let box = CGRect(x: round(bounds.midX + x - mark.center.x), y: round(bounds.midY + y), width: w, height: 26)
        let shape = CGPath(roundedRect: box, cornerWidth: 8, cornerHeight: 8, transform: nil)
        c.paint(shape, color(0x202229, 0.94))
        c.line(shape, color(0xffffff, 0.3), 0.8)
        text.draw(at: CGPoint(x: box.minX + 10, y: box.midY - round(size.height / 2)))
    }
}

// One small transparent window per mark. Resting marks need no drawing
// loop and never receive clicks or keyboard events.
@MainActor
private final class Spot {
    let view: MarkView
    let panel: CompanionPanel
    var finishTime: Double?
    init(_ mark: Mark, screen: CGRect) {
        view = MarkView(mark, in: screen)
        panel = CompanionPanel(view: view)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        place()
    }
    func place() {
        let s = view.mark.scale
        let size =
            view.hint || finishTime != nil
            ? CGSize(width: max(500, 290 * s), height: max(190, 166 * s))
            : CGSize(width: 76 * s, height: 54 * s)
        let p = view.mark.center
        let rect = CGRect(
            x: round(p.x - size.width / 2), y: round(p.y - size.height / 2), width: size.width, height: size.height)
        if panel.frame != rect { panel.setFrame(rect, display: false) }
        view.needsDisplay = true
    }
    func reset() {
        if view.mark.kind == .crumbs { view.mark.progress = 0 }
        view.tool = nil
        view.hint = false
        place()
    }
}

@MainActor
final class Desktop {
    private var spots = [Spot]()
    private var focus: Spot?
    private var hoverStart: Double = 0
    private var deposited: UInt?
    private var waitForRelease = false
    private var paused = false
    var allowsMoreMesses: Bool { spots.count < 12 }
    var cleaning: Bool { focus?.view.tool != nil }
    var hasMarks: Bool { spots.contains { $0.finishTime == nil } }

    func clear() {
        for spot in spots { spot.panel.orderOut(nil) }
        spots.removeAll()
        focus = nil
    }
    func pause(_ value: Bool) {
        paused = value
        focus?.reset()
        focus = nil
        for spot in spots {
            if value { spot.panel.orderOut(nil) } else { spot.panel.orderFrontRegardless() }
        }
    }
    func restart() {
        deposited = nil
        pause(false)
    }

    func arrange(_ frames: [CGRect]) {
        guard let first = frames.first else { return }
        for spot in spots {
            let view = spot.view
            let screen = frames.first { $0.contains(view.mark.center) } ?? first
            view.screenFrame = screen
            view.mark.fit(in: screen)
            spot.place()
        }
    }

    func record(_ m: Motion, scale: CGFloat, screen: CGRect) -> Pose {
        var pose = m.pose
        if deposited != m.playID, let (kind, offset) = Mess.deposit(m) {
            deposited = m.playID
            var mark = Mark(
                kind: kind, center: CGPoint(x: m.feet.x + offset.x * scale, y: m.feet.y + offset.y * scale),
                scale: max(1, scale))
            mark.fit(in: screen)
            // Repeated swipes at the same spot deepen a single mark.
            if let same = spots.last(where: {
                $0.finishTime == nil && $0.view.mark.kind == kind && $0.view.mark.touches(mark.center)
            }) {
                if focus === same {
                    focus = nil
                    same.reset()
                }
                same.view.screenFrame = screen
                same.view.mark = mark
                same.place()
            } else {
                // Explicit menu actions can exceed the spontaneous limit.
                // Retire the oldest mark before allocating another window.
                if spots.count >= 24 {
                    let first = spots.removeFirst()
                    if focus === first { focus = nil }
                    first.panel.orderOut(nil)
                }
                let spot = Spot(mark, screen: screen)
                spots.append(spot)
                if !paused { spot.panel.orderFrontRegardless() }
            }
        }
        if deposited == m.playID {
            pose.trails = .zero
            pose.pile = 0
        }
        return pose
    }

    @discardableResult
    func update(_ pt: CGPoint, option: Bool, now: Double, reduced: Bool) -> Bool {
        if !option { waitForRelease = false }
        guard !paused, !spots.isEmpty else { return false }
        spots.removeAll { spot in
            guard let start = spot.finishTime else { return false }
            let t = CGFloat((now - start) / 0.34)
            if t >= 1 || reduced {
                spot.panel.orderOut(nil)
                return true
            }
            spot.view.finish = t
            spot.view.needsDisplay = true
            return false
        }
        let held = option && !waitForRelease
        if !held || !cleaning {
            let hit = spots.last { $0.finishTime == nil && $0.view.mark.touches(pt) }
            if focus !== hit || (!held && cleaning) {
                focus?.reset()
                focus = hit
                hoverStart = now
            }
        }
        guard let spot = focus else { return false }
        let v = spot.view
        if !v.hint && (held || now - hoverStart > 0.32) {
            v.hint = true
            spot.place()
            spot.panel.orderFrontRegardless()
        }
        guard held else { return false }
        let p = v.mark.local(pt)
        if v.tool?.point == p { return false }
        var tool = v.tool ?? Cleaning(point: p, direction: v.mark.direction(in: v.screenFrame))
        let done = tool.move(p, on: &v.mark)
        v.tool = tool
        v.needsDisplay = true
        if done {
            v.finishPoint = (v.mark.kind == .poop || v.mark.kind == .crumbs) ? tool.bucket : .zero
            v.finish = 0
            spot.finishTime = now
            focus = nil
            waitForRelease = true
            return true
        }
        if abs(p.x) > 127 || abs(p.y) > 71 {
            spot.reset()
            focus = nil
        }
        return false
    }
}
