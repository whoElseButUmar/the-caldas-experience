#if WINDOWS_PORT
import Foundation
#else
import AppKit
import ScreenCaptureKit
#endif

enum Prank: String, CaseIterable {
    case heist = "Ducky"
    case caldas = "Caldas"
    case amelia = "Amélia"
    case chase = "Kitten Chase"
    case bite = "Take a Window Bite"
    case sneeze = "Sneeze Out Pointers"
    case prints = "Leave Inky Paw Prints"
    case bubbles = "Blow a Pointer Bubble"

    case finnegan = "Finnegan"

    var kittenGame: Bool { self == .caldas || self == .amelia || self == .chase }
    var takesPointer: Bool { self == .heist || self == .finnegan || kittenGame }

    func available(duck: Bool, cats: Bool, fish: Bool, her: Bool = false) -> Bool {
        switch self {
        case .heist, .bite, .sneeze: return duck
        case .caldas, .prints: return cats
        case .amelia, .chase: return cats && her
        case .bubbles, .finnegan: return fish
        }
    }
}

#if !WINDOWS_PORT
private final class PrankView: NSView {
    var piece: CGImage?
    var art = PrankArt.pointer
    var age: CGFloat = 0
    var direction: CGFloat = 1
    var scale: CGFloat = 1

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(dirtyRect)
        c.saveGState()
        c.translateBy(x: bounds.midX, y: bounds.midY)
        c.scaleBy(x: scale, y: scale)
        if let piece {
            PrankArt.windowPiece(c, image: piece, side: direction, carried: art == .chip)
        } else {
            art.draw(c, age: age, direction: direction)
        }
        c.restoreGState()
    }
}

#endif
#if !WINDOWS_PORT
@MainActor
#endif
final class Mischief: NSObject {
    #if WINDOWS_PORT
    var windows = [Ledges.Window]()
    var effects = [(PrankArt, CGPoint, CGFloat, CGFloat)]()
    var pointer = CGPoint.zero
    var warp: CGPoint?
    static var inputBusy = false
    static var recentInput = false
    func settings(auto: Bool, carry: Bool, bites: Bool = false) {
        automatic = auto
        real = carry
        automaticBites = bites
    }
    var biteID: UInt32? { scene?.errand?.bite?.id }
    func request(_ kind: Prank, now: Double) {
        pending = kind
        requestedAt = now
        idleSince = now
        wantsWalk = kind == .prints || kind.kittenGame
    }
    override init() { automatic = true; real = false; super.init() }
    #else
    private let defaults: UserDefaults
    #endif
    private var automaticBites = false
    private var automatic: Bool
    private var real: Bool
    private var pending: Prank?
    private var requestedAt = 0.0
    private var waitingForDuck: Prank?
    private var last: Prank?
    private(set) var wantsWalk = false
    func preparedWalk() { wantsWalk = false }
    var game: KittenHeist? { scene?.game }
    var plans: Invitations? { scene?.plans }
    private var next = 0.0
    private var idleSince = 0.0
    private var previous: CGPoint?
    #if !WINDOWS_PORT
    private var panels = [CompanionPanel]()
    private var used = 0

    #endif
    #if !WINDOWS_PORT
    @MainActor
    #endif
    private final class Scene {
        let kind: Prank
        let start: Double
        let frame: CGRect
        let scale: CGFloat
        var errand: Errand?
        #if !WINDOWS_PORT
        var capturing = false
        var piece: CGImage?
        #endif
        var swim: Getaway?
        var taken: Double?
        var initialPointer = CGPoint.zero
        var pursuing = false
        var catchPoint: CGPoint?
        var cargo: CGPoint?
        var returning: Double?
        var game: KittenHeist?
        var plans: Invitations?
        var cursor: PointerCarry?
        var anchor: CGPoint?
        var direction: CGFloat = 1
        var scanAt: Double = 0
        var prints: [(point: CGPoint, time: Double, side: CGFloat)] = []
        var hers = false
        init(_ kind: Prank, _ now: Double, _ frame: CGRect, _ scale: CGFloat) {
            self.kind = kind
            start = now
            self.frame = frame
            self.scale = scale
        }
    }

    private var scene: Scene?

    #if !WINDOWS_PORT
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        automatic = !defaults.bool(forKey: "pauseMischief")
        automaticBites = defaults.bool(forKey: "automaticBites")
        real = defaults.bool(forKey: "allowPointerCarry")
    }

    func install(_ menu: NSMenu) {
        let list = NSMenu()
        list.autoenablesItems = false
        menu.addItem(withTitle: "Desktop Mischief", action: nil, keyEquivalent: "").submenu = list
        func add(_ title: String, _ action: Selector, _ tag: Int = -1) {
            let item = list.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.tag = tag
        }
        let players = NSMenu()
        players.autoenablesItems = false
        list.addItem(withTitle: "Steal My Pointer", action: nil, keyEquivalent: "").submenu = players
        for (i, kind) in Prank.allCases.enumerated() {
            let group = kind.takesPointer ? players : list
            let item = group.addItem(withTitle: kind.rawValue, action: #selector(play(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
        }
        list.addItem(.separator())
        add("Automatic Mischief", #selector(toggleAutomatic))
        add("Allow Automatic Window Bites", #selector(toggleBites))
        add("Allow Moving My Pointer", #selector(togglePointer))
    }

    func refresh(_ menu: NSMenu, duck: Bool, cats: Bool, her: Bool, fish: Bool, paused: Bool) {
        cancel()
        guard let root = menu.item(withTitle: "Desktop Mischief"), let list = root.submenu else { return }
        root.isEnabled = !paused
        guard let steal = list.items.first, let players = steal.submenu else { return }
        steal.isHidden = !duck && !cats && !fish
        steal.title = real ? "Steal My Pointer" : "Steal a Pointer Copy"
        for item in list.items + players.items {
            if item.action == #selector(toggleAutomatic) { item.state = automatic ? .on : .off }
            if item.action == #selector(toggleBites) {
                item.isHidden = !duck
                item.state = automaticBites ? .on : .off
            }
            if item.action == #selector(togglePointer) {
                item.isHidden = !duck && !cats && !fish
                item.state = real ? .on : .off
            }
            if item.action == #selector(play(_:)) {
                let kind = Prank.allCases[item.tag]
                item.isHidden = !kind.available(duck: duck, cats: cats, fish: fish, her: her)
            }
        }
    }

    @objc private func play(_ item: NSMenuItem) {
        let kind = Prank.allCases[item.tag]
        if kind == .bite && !windowAccess() { return }
        pending = kind
        wantsWalk = pending == .prints || pending?.kittenGame == true
        requestedAt = ProcessInfo.processInfo.systemUptime
        idleSince = requestedAt
    }

    private func windowAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() { return true }
        let alert = NSAlert()
        alert.messageText = "Ducky needs Screen Recording permission"
        alert.informativeText = "To carry a piece of a visible window, Ducky needs access in System Settings. He keeps the small image in memory until the chase ends. You can play every other game without it."
        alert.runModal()
        return false
    }

    @objc private func toggleBites() {
        if !automaticBites {
            let alert = NSAlert()
            alert.messageText = "Let Ducky take window bites on his own?"
            alert.informativeText = "When Automatic Mischief is on, Ducky may copy a small part of a visible window, including private text. The piece stays on your screen until you catch him or open the menu. The app never saves or sends the image."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Allow Window Bites")
            guard alert.runModal() == .alertSecondButtonReturn, windowAccess() else { return }
        }
        automaticBites.toggle()
        defaults.set(automaticBites, forKey: "automaticBites")
    }

    @objc private func toggleAutomatic() {
        automatic.toggle()
        defaults.set(!automatic, forKey: "pauseMischief")
    }

    @objc private func togglePointer() {
        real.toggle()
        defaults.set(real, forKey: "allowPointerCarry")
    }

    #endif
    func cancel() {
        scene = nil
        wantsWalk = false
        waitingForDuck = nil
        pending = nil
        #if WINDOWS_PORT
        warp = nil
        effects.removeAll(keepingCapacity: true)
        #else
        for panel in panels { panel.orderOut(nil) }
        panels.removeAll()
        #endif
        previous = nil
    }

    private func checkEdge(_ scene: Scene, now: Double, top: CGFloat, feet: CGPoint) {
        guard now >= scene.scanAt else { return }
        scene.scanAt = .infinity
        let frame = scene.frame
        #if WINDOWS_PORT
        guard let edge = WindowBite.find(windows, in: frame, scale: scene.scale, from: feet) else {
            cancel()
            return
        }
        if let existing = scene.errand?.bite {
            if existing.id != edge.id || existing.point != edge.point { cancel() }
        } else {
            scene.errand = Errand(now: now, frame: frame, scale: scene.scale, pointer: .zero, bite: edge)
            scene.anchor = feet
        }
        scene.scanAt = now + 0.22
        #else
        DispatchQueue.global(qos: .utility).async { [weak self, weak scene] in
            let windows = Ledges.windows(in: frame, desktopTop: top)
            DispatchQueue.main.async {
                guard let self, let scene, self.scene === scene else { return }
                guard let edge = WindowBite.find(windows, in: frame, scale: scene.scale, from: feet) else {
                    self.cancel()
                    return
                }
                if let existing = scene.errand?.bite {
                    if existing.id != edge.id || existing.point != edge.point { self.cancel() }
                } else {
                    scene.errand = Errand(now: now, frame: frame, scale: scene.scale, pointer: .zero, bite: edge)
                    scene.anchor = feet
                }
                scene.scanAt = now + 0.22
            }
        }
        #endif
    }

    #if !WINDOWS_PORT
    private static var inputBusy: Bool {
        NSEvent.pressedMouseButtons != 0
            || !NSEvent.modifierFlags.intersection([.control, .option, .command, .shift]).isEmpty
    }

    // Only elapsed time is queried. No key codes or scroll events are collected.
    private static var recentInput: Bool {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.6
            || CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .scrollWheel) < 0.6
    }

    #endif
    func step(
        now: Double, frame: CGRect, scale s: CGFloat, top: CGFloat, pointer: CGPoint,
        paused: Bool, free: Bool, showDuck: Bool, showCats: Bool, showHer: Bool, showFish: Bool,
        duck: inout Ducky, fish: inout Finnegan, wander: inout Wander, partner: inout Wander
    ) -> DuckFlight? {
        fish.pointerRun = nil
        guard !paused, frame.width >= 260 * s, frame.height >= 200 * s else {
            if scene != nil { cancel() }
            previous = nil
            return nil
        }
        if next == 0 { next = now + Double.random(in: 48...92) }
        let busy = Self.inputBusy
        if pointer != previous || busy { idleSince = now }
        if let run = scene, run.cursor != nil, Self.recentInput {
            cancel()
            return nil
        }
        previous = pointer
        if scene == nil {
            if pending != nil && now - requestedAt > 10 { pending = nil }
            let manual = pending != nil
            guard !busy, manual || (automatic && free && now >= next && now - idleSince > 6) else { return nil }
            if !manual && real && Self.recentInput {
                idleSince = now
                return nil
            }
            // Give the user time to leave the menu. Only a real grab needs a still pointer.
            if pending?.takesPointer == true && (now - requestedAt < 1 || (real && now - idleSince < 0.75)) {
                return nil
            }
            let choices = Prank.allCases.filter {
                $0.available(
                    duck: showDuck && duck.trick != .nap, cats: showCats && !wander.sleeping,
                    fish: showFish && !fish.resting, her: showHer && !partner.sleeping)
                    && ($0 != .bite || automaticBites)
                    && (!$0.takesPointer || frame.contains(pointer))
                    && (!$0.kittenGame || (!duck.chasing && (!showHer || !partner.sleeping)))
            }
            let fresh = choices.filter { $0 != last }
            let pool = fresh.isEmpty ? choices : fresh
            if let waitingForDuck, !choices.contains(waitingForDuck) { self.waitingForDuck = nil }
            guard let kind = pending ?? waitingForDuck ?? pool.randomElement() else {
                next = now + 3
                return nil
            }
            if !manual && kind.available(duck: true, cats: false, fish: false) && !duck.freeForMischief {
                waitingForDuck = kind
                next = now + 0.44
                return nil
            }
            pending = nil
            waitingForDuck = nil
            guard kind.available(duck: showDuck, cats: showCats, fish: showFish, her: showHer) else { return nil }
            let run = Scene(kind, now, frame, s)
            run.initialPointer = pointer
            scene = run
            last = kind
            next = now + Double.random(in: 95...200)
            switch kind {
            case .finnegan:
                let x = min(frame.maxX - 20 * s, max(frame.minX + 20 * s, pointer.x))
                let y = min(frame.maxY - 63 * s, max(frame.minY + 63 * s, pointer.y))
                let p = CGPoint(x: x, y: y)
                run.direction = p.x < frame.midX ? -1 : 1
                run.anchor = p
                run.swim = Getaway(frame: frame, scale: s)
                if real && !Self.recentInput && pointer == p { run.cursor = PointerCarry(expected: p) }
            case .heist:
                let p = frame.contains(pointer) ? pointer : CGPoint(x: frame.midX, y: frame.midY)
                let route = Errand(now: now, frame: frame, scale: s, pointer: p, bite: nil)
                run.errand = route
                let grip = route.bill(route.pickup)
                if real && !Self.recentInput && abs(grip.x - pointer.x) < 1 && abs(grip.y - pointer.y) < 1 {
                    run.cursor = PointerCarry(expected: pointer)
                }
            case .caldas, .amelia, .chase:
                wander.clearRequest()
                partner.clearRequest()
                let p = frame.contains(pointer) ? pointer : CGPoint(x: frame.midX, y: frame.midY)
                let game = KittenHeist(
                    now: now, frame: frame, scale: s, pointer: p, his: wander.feet,
                    hers: showHer ? partner.feet : nil, amelia: kind == .amelia, chase: kind == .chase)
                run.game = game
                if real && !Self.recentInput && hypot(game.target.x - pointer.x, game.target.y - pointer.y) < 1 {
                    run.cursor = PointerCarry(expected: pointer)
                }
            case .bite: break
            case .sneeze: duck.request(.sneeze)
            case .bubbles: fish.request(.display)
            case .prints:
                run.hers = showHer && !partner.sleeping && Bool.random()
                if run.hers { partner.ask(.dock) } else { wander.ask(.dock) }
            }
        }
        guard let run = scene else { return nil }
        let pointerTime = run.taken.map { now - $0 } ?? 0
        let lifetime: Double = run.game != nil ? 52 : run.taken == nil ? 24 : run.kind == .bite ? .infinity : 47
        guard run.frame == frame, run.scale == s, now - run.start < lifetime,
            run.cursor == nil || pointerTime < 20,
            run.kind.available(duck: showDuck, cats: showCats, fish: showFish, her: showHer),
            run.cursor.map({ !busy && $0.stillIdle(pointer) }) ?? true
        else {
            cancel()
            return nil
        }
        if run.cursor == nil, run.taken != nil, run.returning == nil {
            if hypot(pointer.x - run.initialPointer.x, pointer.y - run.initialPointer.y) > 9 * s {
                run.pursuing = true
            }
            let close = [run.catchPoint, run.cargo].compactMap { $0 }.contains {
                hypot(pointer.x - $0.x, pointer.y - $0.y) < (run.kind == .bite ? 63 : 45) * s
            }
            if run.pursuing && pointerTime >= 1.5 && close {
                if run.kind == .bite { run.returning = now }
                else { cancel(); return nil }
            }
        }
        if run.kind == .finnegan, let p = run.anchor {
            let goal = run.taken == nil ? p : run.swim?.steer(
                pointerTime, from: fish.center, pursuer: run.pursuing ? pointer : nil) ?? p
            fish.pointerRun = (goal, run.direction, run.taken != nil, run.swim?.taunting == true)
        }
        if run.game != nil {
            if busy || run.game?.finished == true {
                cancel()
                return nil
            }
            run.plans = run.game?.plan(now: now, him: &wander, her: &partner)
        }
        if run.kind == .bite { checkEdge(run, now: now, top: top, feet: run.anchor ?? duck.feet) }
        return run.errand?.steer(now: now, duck: duck, pursuer: run.pursuing ? pointer : nil)
    }

    private func show(_ art: PrankArt, at p: CGPoint, age: Double, side: CGFloat = 1) {
        #if WINDOWS_PORT
        effects.append((art,p,CGFloat(age),side))
        #else
        guard let run = scene else { return }
        let size = 2 * art.radius * run.scale
        let rect = CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size)
        if panels.count == used {
            panels.append(CompanionPanel(view: PrankView(frame: CGRect(origin: .zero, size: rect.size))))
        }
        let panel = panels[used]
        used += 1
        guard let view = panel.contentView as? PrankView else { return }
        if rect != panel.frame { panel.setFrame(rect, display: false) }
        view.piece = (art == .bite || art == .chip) ? run.piece : nil
        view.art = art
        view.scale = run.scale
        view.age = age
        view.direction = side
        view.needsDisplay = true
        if !panel.isVisible {
            if art == .bite { panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1) }
            panel.orderFrontRegardless()
        }
        #endif
    }

    private func carryPointer(_ run: Scene, to target: CGPoint, top: CGFloat) {
        guard var carry = run.cursor else { return }
        let dx = target.x - carry.expected.x, dy = target.y - carry.expected.y
        let descending = run.game?.phase == .pounce && dy < 0 && abs(dx) < 17
        let k = min(1, (descending ? 71 : 17) / max(1, hypot(dx, dy)))
        let point = CGPoint(x: carry.expected.x + dx * k, y: carry.expected.y + dy * k)
        #if WINDOWS_PORT
        let moved = carry.move(to: point, in: run.frame, live: pointer, busy: Self.inputBusy,
                               descending: run.game?.phase == .pounce) {
            warp = $0
            return true
        }
        if moved { run.cursor = carry } else { cancel() }
        #else
        var denied = false
        let moved = carry.move(
            to: point, in: run.frame, live: NSEvent.mouseLocation, busy: Self.inputBusy,
            descending: run.game?.phase == .pounce
        ) {
            denied = CGWarpMouseCursorPosition(CGPoint(x: $0.x, y: top - $0.y)) != .success
            return !denied
        }
        if moved { run.cursor = carry } else if denied { run.cursor = nil } else { cancel() }
        #endif
    }

    private func carry(_ run: Scene, point: CGPoint, now: Double, top: CGFloat) {
        if run.taken == nil { run.taken = now }
        let t = now - (run.taken ?? now)
        run.cargo = point
        if run.cursor != nil {
            carryPointer(run, to: point, top: top)
        } else if t < 21 {
            show(.pointer, at: point, age: max(0, t - 20), side: run.direction)
        } else { cancel() }
    }

    #if !WINDOWS_PORT
    @available(macOS, introduced: 13, deprecated: 14, obsoleted: 14)
    private static func legacyPiece(_ crop: CGRect, window id: CGWindowID) -> CGImage? {
        CGWindowListCreateImage(crop, .optionIncludingWindow, id, [.boundsIgnoreFraming, .bestResolution])
    }

    private static func capture(_ crop: CGRect, window id: CGWindowID) async throws -> CGImage? {
        guard CGPreflightScreenCaptureAccess() else { return nil }
        if #available(macOS 14, *) {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard let window = content.windows.first(where: { $0.windowID == id }),
                  window.frame.contains(crop),
                  let screen = content.displays.first(where: { $0.frame.contains(crop) }) else { return nil }
            let filter = SCContentFilter(display: screen, including: [window])
            let options = SCStreamConfiguration()
            options.sourceRect = crop.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
            options.width = Int(ceil(crop.width * 2))
            options.height = Int(ceil(crop.height * 2))
            options.showsCursor = false
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: options)
        } else {
            return legacyPiece(crop, window: id)
        }
    }
    #endif

    private func windowChase(_ run: Scene, edge: WindowBite, bill: CGPoint, feet: CGPoint,
                             now: Double, top: CGFloat) {
        let s = run.scale
        if run.taken == nil {
            #if !WINDOWS_PORT
            if run.piece == nil {
                guard !run.capturing else { return }
                run.capturing = true
                let r = edge.crop(s)
                let crop = CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
                Task { [weak self, weak run] in
                    let image = try? await Self.capture(crop, window: edge.id)
                    guard let self, let run, self.scene === run else { return }
                    guard let image, image.width > 1, image.height > 1 else { self.cancel(); return }
                    run.piece = image
                }
                return
            }
            #endif
            run.taken = now
        }
        let original = edge.crop(s)
        let home = CGPoint(x: original.midX, y: original.midY)
        let center: CGPoint
        if let start = run.returning, let from = run.cargo {
            let u = (now - start) / 0.56
            if u >= 1 { cancel(); return }
            let k = CGFloat(u * u * (3 - 2 * u))
            center = CGPoint(x: from.x + k * (home.x - from.x), y: from.y + k * (home.y - from.y))
        } else {
            let k = CGFloat(ease(Float((now - (run.taken ?? now)) / 0.36)))
            let x = bill.x + (bill.x - feet.x) * 1.19
            let dest = min(run.frame.maxX - 56 * s, max(run.frame.minX + 56 * s, x))
            let y = min(run.frame.maxY - 72 * s, max(run.frame.minY + 72 * s, bill.y - 16 * s))
            center = CGPoint(x: home.x + k * (dest - home.x), y: home.y + k * (y - home.y))
            run.cargo = center
        }
        show(.bite, at: edge.point, age: 0, side: edge.inward)
        let origin = CGPoint(x: center.x - edge.inward * 56 * s, y: center.y)
        show(.chip, at: origin, age: 0, side: edge.inward)
    }

    func render(now: Double, top: CGFloat, duck: Ducky, fish: Finnegan, his: Motion, hers: Motion) {
        guard let run = scene else { return }
        #if !WINDOWS_PORT
        used = 0
        defer { for panel in panels.dropFirst(used) where panel.isVisible { panel.orderOut(nil) } }
        #endif
        let s = run.scale
        let age = now - run.start
        switch run.kind {
        case .caldas, .amelia, .chase:
            guard let point = run.game?.arrow(him: his, her: hers), let game = run.game else { return }
            if game.caught && run.taken == nil { run.taken = now }
            run.catchPoint = point
            if run.cursor != nil {
                guard game.caught else { return }
                carryPointer(run, to: point, top: top)
                if game.dropped != nil { cancel() }
            } else {
                let fade = game.phase == .drop ? max(0, game.elapsed - 0.16) : 0
                show(.pointer, at: point, age: fade, side: game.direction)
            }
        case .finnegan:
            guard let p = run.anchor else { return }
            let mouth = CGPoint(x: fish.center.x + CGFloat(fish.pose.snout.x) * s,
                                y: fish.center.y + CGFloat(fish.pose.snout.y) * s)
            guard run.taken != nil || hypot(mouth.x - p.x, mouth.y - p.y) <= 10 * s else { return }
            run.catchPoint = fish.center
            carry(run, point: mouth, now: now, top: top)
        case .heist, .bite:
            guard let route = run.errand, let contact = route.contact, now >= contact else { return }
            let bill = route.bill(duck.feet)
            run.catchPoint = CGPoint(x: duck.feet.x, y: duck.feet.y + 53 * s)
            if let bite = route.bite {
                windowChase(run, edge: bite, bill: bill, feet: duck.feet, now: now, top: top)
            } else {
                run.direction = route.facing
                carry(run, point: bill, now: now, top: top)
            }
        case .sneeze:
            if age >= 2.4 {
                cancel()
                return
            }
            guard age >= 1.11 else { return }
            if run.anchor == nil {
                run.direction = duck.pose.yaw >= 0 ? 1 : -1
                run.anchor = CGPoint(
                    x: duck.feet.x + CGFloat(sin(duck.pose.yaw + duck.pose.glance)) * 36 * s,
                    y: duck.feet.y + 25 * s)
            }
            show(.sneeze, at: run.anchor ?? duck.feet, age: age - 1.11, side: run.direction)
        case .bubbles:
            if age >= 2.96 {
                cancel()
                return
            }
            guard age >= 0.58 else { return }
            if run.anchor == nil {
                run.direction = fish.pose.snout.x < 0 ? -1 : 1
                run.anchor = CGPoint(
                    x: fish.center.x + CGFloat(fish.pose.snout.x) * s,
                    y: fish.center.y + CGFloat(fish.pose.snout.y) * s)
            }
            show(.bubble, at: run.anchor ?? fish.center, age: age - 0.58, side: run.direction)
        case .prints:
            if age >= 8 {
                cancel()
                return
            }
            let feet = run.hers ? hers.feet : his.feet
            let dx = feet.x - (run.anchor ?? feet).x
            if run.anchor == nil { run.anchor = feet }
            if age < 5.6 && abs(dx) >= 23 * s {
                let dir: CGFloat = dx > 0 ? 1 : -1
                if abs(feet.y - (run.anchor ?? feet).y) < 2 * s {
                    run.direction *= -1
                    let p = CGPoint(x: feet.x - dir * 19 * s, y: feet.y + (7 + run.direction * 5) * s)
                    run.prints.append((p, now, dir))
                }
                run.anchor = feet
            }
            run.prints.removeAll { now - $0.time >= 2.4 }
            if run.prints.count > 9 { run.prints.removeFirst() }
            for step in run.prints { show(.paw, at: step.point, age: now - step.time, side: step.side) }
        }
    }
}
