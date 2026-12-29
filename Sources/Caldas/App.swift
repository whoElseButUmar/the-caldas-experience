import AppKit

final class CompanionView: NSView {
    private let canvas = CAMetalLayer()
    private(set) var renderer: Renderer?

    func prepare(_ engine: Renderer) {
        renderer = engine
        wantsLayer = true
        canvas.device = engine.gpu
        canvas.pixelFormat = .bgra8Unorm
        canvas.isOpaque = false
        canvas.backgroundColor = NSColor.clear.cgColor
        canvas.framebufferOnly = true
        canvas.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        canvas.maximumDrawableCount = 2
        canvas.allowsNextDrawableTimeout = true
        layer?.addSublayer(canvas)
    }

    func render(_ pose: Pose, partner: CompanionDraw?) {
        if canvas.frame != bounds {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            canvas.frame = bounds
            // Sample the fine hairs above display resolution, then filter down
            // to the panel. Limit the largest surface to 1488 by 823 pixels.
            let density = min(CGFloat(4), 1488 / max(1, bounds.width))
            canvas.contentsScale = density
            canvas.minificationFilter = .linear
            canvas.drawableSize = CGSize(width: bounds.width * density, height: bounds.height * density)
            CATransaction.commit()
        }
        guard let renderer, let frame = canvas.nextDrawable() else { return }
        // Both panels use identical texture dimensions, so consecutive draws
        // reuse the same depth, color and antialiasing buffers on one queue.
        let scale: Float = pose.amelia ? 0.923 : 1
        let camera = Camera(halfWidth: 3.8 / scale, halfHeight: 2.1 / scale, center: 1.49 / scale)
        renderer.draw(
            pose, to: frame.texture, camera: camera, panelWidth: bounds.width * CGFloat(scale), companion: partner,
            drawable: frame)
    }
}

@main
@MainActor
final class CaldasApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let updates = Updates()
    private var catPanel: CompanionPanel?
    private var ameliaPanel: CompanionPanel?
    private var company = Company(defaults: .standard)
    private var lastAmelia: Double = 0
    private var behind = false
    private var wantsAmelia = !UserDefaults.standard.bool(forKey: "hideAmelia")
    private var midnight = false
    private var checkHour: Double = 0
    private var showCat: Bool { catPanel != nil }
    private var status: NSStatusItem?
    private var session: PetSession?
    private let sizes = NSMenu()
    private let catOnlyTag = 100
    private let scales: [CGFloat] = [0.625, 1, 1.5, 2]
    private var selection = 1
    private var hidden = false
    private var clock: Timer?
    private var motion = Motion()
    private var reduced = false
    private var lastPaint: TimeInterval = 0
    private var screens: [NSScreen] = []
    private var sleeping = false
    private var menuOpen = false
    private var lastPointer: CGPoint?
    private var waitForMouseUp = false
    private var scrollMonitor: Any?
    private var follows = UserDefaults.standard.bool(forKey: "followPointer")
    private var ameliaFollows = UserDefaults.standard.bool(forKey: "ameliaFollowsPointer")
    private var sheFollows: Bool { ameliaPanel != nil && ameliaFollows }
    private var trackingPointer: Bool { follows || sheFollows }
    private var wander = Wander()
    private var habitat: NSScreen?
    private var ledges = [Perch]()
    private var scanningWindows = false
    private var nextScan: TimeInterval = 0
    private let sounds = CatSounds()
    private let desktop = Desktop()
    private var fish = Finnegan()
    private var fishView: FishView?
    private var fishPanel: CompanionPanel?
    private var lastSwim: Double = 0
    private var showFish = !UserDefaults.standard.bool(forKey: "hideFinnegan")

    private let mischief = Mischief()
    private var duck = Ducky()
    private var duckPanel: CompanionPanel?
    private var showDuck: Bool { duckPanel != nil }
    private var lastDuck: Double = 0
    private var duckSounds = UserDefaults.standard.bool(forKey: "duckSounds")
    private var quack: NSSound?

    private func prepareDuck() {
        guard !showDuck, let gpu = MTLCreateSystemDefaultDevice() else { return }
        do {
            duckPanel = CompanionPanel(view: try GridView<DuckPose>(gpu))
            lastDuck = 0
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func prepareCat() throws {
        let view = CompanionView(frame: NSRect(x: 0, y: 0, width: 304, height: 168))
        view.prepare(try Renderer())
        catPanel = CompanionPanel(view: view)
        if wantsAmelia { prepareAmelia() }
    }

    private func prepareAmelia() {
        guard let renderer = (catPanel?.contentView as? CompanionView)?.renderer else { return }
        let view = CompanionView(frame: NSRect(x: 0, y: 0, width: 304, height: 168))
        view.prepare(renderer)
        ameliaPanel = CompanionPanel(view: view)
        company = Company(defaults: .standard)
        lastAmelia = 0
        behind = false
    }

    @objc private func toggleAmelia() {
        wantsAmelia.toggle()
        UserDefaults.standard.set(!wantsAmelia, forKey: "hideAmelia")
        if wantsAmelia {
            prepareAmelia()
        } else {
            ameliaPanel?.orderOut(nil)
            ameliaPanel = nil
            company.interrupt()
            sounds.stop()
        }
        monitorScroll()
        lastPaint = 0
    }

    private func prepareFish() {
        guard showFish, fishPanel == nil else { return }
        guard let gpu = MTLCreateSystemDefaultDevice() else {
            showFish = false
            return
        }
        do {
            let view = try FishView(gpu)
            fishView = view
            fishPanel = CompanionPanel(view: view)
            lastSwim = 0
        } catch {
            showFish = false
            NSAlert(error: error).runModal()
        }
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = CaldasApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { [self] in
            do {
                let owner = try PetSession()
                let replacing = CommandLine.arguments.contains("--caldas-update")
                guard try await owner.claim(replacing: replacing, reopen: { [weak self] in self?.reopen() }) else {
                    NSApp.terminate(nil)
                    return
                }
                session = owner
                launchPets()
            } catch {
                NSAlert(error: error).runModal()
                NSApp.terminate(nil)
            }
        }
    }

    private func launchPets() {
        let saved = UserDefaults.standard.integer(forKey: "sizeIndex")
        if UserDefaults.standard.object(forKey: "sizeIndex") != nil && scales.indices.contains(saved) {
            selection = saved
        }
        screens = NSScreen.screens
        prepareFish()
        if !UserDefaults.standard.bool(forKey: "hideDucky") { prepareDuck() }
        if (!showFish && !showDuck) || !UserDefaults.standard.bool(forKey: "hideCaldas") {
            do { try prepareCat() } catch {
                NSAlert(error: error).runModal()
                if !showFish && !showDuck {
                    NSApp.terminate(nil)
                    return
                }
            }
        }
        installMenu()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            self, selector: #selector(suspend), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(
            self, selector: #selector(resume), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(
            self, selector: #selector(motionSetting),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        motionSetting()
        start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stop()
        desktop.clear()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        if let status { NSStatusBar.system.removeStatusItem(status) }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        mischief.cancel()
        screens = NSScreen.screens
        lastDuck = 0
        nextScan = 0
        desktop.arrange(screens.map { $0.visibleFrame })
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reopen()
        return false
    }

    private func reopen() {
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        if hidden { toggle() }
    }

    @objc private func suspend() {
        sleeping = true
        stop()
    }

    @objc private func resume() {
        sleeping = false
        start()
    }

    @objc private func motionSetting() {
        lastPaint = 0
        lastSwim = 0
        lastDuck = 0
        reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduced { company.interrupt() }
        lastAmelia = 0
    }

    private func start() {
        guard !sleeping, !hidden, clock == nil else { return }
        monitorScroll()
        duck = Ducky()
        lastDuck = 0
        fish = Finnegan()
        company = Company(defaults: .standard)
        lastSwim = 0
        motion = Motion()
        wander = Wander()
        nextScan = 0
        if showCat { desktop.restart() }
        lastPaint = 0
        lastAmelia = 0
        tick()
        catPanel?.orderFrontRegardless()
    }

    private func monitorScroll() {
        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }
        guard showCat && trackingPointer && !hidden && !sleeping else { return }
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.showCat, !self.hidden, !self.menuOpen else { return }
            if self.follows { self.motion.scroll(Float(event.scrollingDeltaY)) }
            if self.sheFollows { self.company.herMotion.scroll(Float(event.scrollingDeltaY)) }
        }
    }

    private func stop() {
        mischief.cancel()
        clock?.invalidate()
        clock = nil
        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }
        desktop.pause(true)
        sounds.stop()
        quack?.stop()
        duckPanel?.orderOut(nil)
        fishPanel?.orderOut(nil)
        ameliaPanel?.orderOut(nil)
        catPanel?.orderOut(nil)
    }

    private func setRate(_ hz: CGFloat) {
        if clock?.timeInterval == 1 / hz { return }
        clock?.invalidate()
        let timer = Timer(
            timeInterval: 1 / hz, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = (hz >= 60 ? 0.025 : 0.08) / hz
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func display(at pt: CGPoint) -> NSScreen? {
        screens.first(where: { $0.frame.contains(pt) }) ?? NSScreen.main
    }

    private func perches(on screen: NSScreen) -> [Perch] {
        guard !reduced, let primary = screens.first else { return [] }
        return Ledges.visible(in: screen.visibleFrame, scale: scales[selection], desktopTop: primary.frame.maxY)
    }

    // Keep Window Server calls off the animation timer. Only one scan may
    // be outstanding, even when the computer is under heavy load.
    private func scanWindows(on screen: NSScreen, now: TimeInterval) {
        guard !scanningWindows, let primary = screens.first else { return }
        scanningWindows = true
        let frequent = wander.needsFrequentScan || (ameliaPanel != nil && company.herWalk.needsFrequentScan)
        nextScan = now + (frequent ? 0.18 : 1.8)
        let top = primary.frame.maxY
        let frame = screen.visibleFrame
        let scale = scales[selection]
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Ledges.visible(in: frame, scale: scale, desktopTop: top)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.scanningWindows = false
                guard self.showCat, !self.follows, !self.hidden, !self.reduced,
                    self.habitat?.visibleFrame == frame, self.scales[self.selection] == scale
                else { return }
                self.ledges = result
            }
        }
    }

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        // Keep the pets moving while AppKit tracks the menu. The menu owns
        // the pointer and modifiers until the selection click is released.
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        if !pressed { waitForMouseUp = false }
        let trackingMenu = menuOpen || waitForMouseUp
        if !trackingMenu { lastPointer = NSEvent.mouseLocation }
        let pt = lastPointer ?? NSEvent.mouseLocation
        let modifiers: NSEvent.ModifierFlags = trackingMenu ? [] : NSEvent.modifierFlags
        if (showCat && trackingPointer) || !screens.contains(where: { $0 == habitat }) {
            let screen = display(at: pt)
            if screen != habitat {
                habitat = screen
                ledges = []
                nextScan = 0
            }
        }
        guard let screen = habitat else {
            setRate(10)
            return
        }
        let s = scales[selection]
        let process = ProcessInfo.processInfo
        let conserve =
            process.isLowPowerModeEnabled
            || process.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        let top = screens.first?.frame.maxY ?? screen.frame.maxY
        if mischief.wantsWalk && !trackingMenu && !reduced && !desktop.cleaning {
            mischief.preparedWalk()
            company.interrupt()
            motion.play(nil)
            company.herMotion.play(nil)
            if trackingPointer { setFollowing(caldas: false, amelia: false) }
        }
        let free = !trackingPointer && company.meeting == nil && company.requested == nil
            && motion.action == nil && motion.antic == nil && !desktop.cleaning
            && (ameliaPanel == nil || company.herMotion.action == nil && company.herMotion.antic == nil)
        let flight = mischief.step(
            now: now, frame: screen.visibleFrame, scale: s, top: top, pointer: pt,
            paused: reduced || trackingMenu || desktop.cleaning, free: free,
            showDuck: showDuck, showCats: showCat, showHer: ameliaPanel != nil, showFish: showFish,
            duck: &duck, fish: &fish, wander: &wander, partner: &company.herWalk)
        defer {
            mischief.render(now: now, top: top, duck: duck, fish: fish,
                            his: motion, hers: company.herMotion)
        }
        if showDuck {
            let touching = modifiers.contains(.option)
            let closed = !duck.quacking
            duck.step(
                now: now, frame: screen.visibleFrame, scale: s, pointer: pt, touched: touching,
                caldas: showCat ? motion.feet : nil, amelia: ameliaPanel == nil ? nil : company.herMotion.feet,
                fish: showFish ? fish.center : nil, canChase: free && mischief.game == nil, reduced: reduced,
                finSpread: fish.pose.spread, kittenSleeping: wander.sleeping || (ameliaPanel != nil && company.herWalk.sleeping),
                errand: flight)
            if duckSounds && closed && duck.quacking {
                if quack == nil { quack = NSSound(data: Voice.quack.wave()) }
                quack?.stop()
                quack?.play()
            }
        }
        drawDuck(now: now, scale: s, conserve: conserve, screen: screen)
        guard let panel = catPanel, let companion = panel.contentView as? CompanionView else {
            swim(now: now, screen: screen, pointer: pt, scale: s, conserve: conserve)
            return
        }
        let down = pressed && !trackingMenu
        let hold = modifiers.contains(.option)
        let cleaned = desktop.update(
            pt, option: hold && !down && !modifiers.contains(.shift), now: now, reduced: reduced,
            trackingMenu: trackingMenu)
        if cleaned { motion.cleanedUp() }
        motion.allowsMoreMesses = desktop.allowsMoreMesses
        let before = motion.state
        let inspect = modifiers.contains(.shift)
        let near = abs(pt.x - motion.feet.x) < 99 * s && (-15 * s...134 * s).contains(pt.y - motion.feet.y)
        let interact = !trackingMenu && !desktop.cleaning && !wander.inFlight && screen.frame.contains(pt)
        let together = ameliaPanel != nil
        let herFeet = company.herMotion.feet
        let herDistance = hypot(pt.x - herFeet.x, pt.y - herFeet.y - 49 * s)
        let hisDistance = hypot(pt.x - motion.feet.x, pt.y - motion.feet.y - 53 * s)
        let pairFollows = follows && sheFollows
        let chooseHer =
            together && !trackingMenu && !desktop.cleaning
            && (sheFollows ? !follows || herDistance < hisDistance
                : !company.herWalk.inFlight && herDistance < 74 * s && herDistance < hisDistance)
        let pet = hold && (pairFollows || !chooseHer && (follows || interact && (near || inspect)))
        let tap = !chooseHer && down && (follows || interact && near)
        let game = mischief.game
        var plans = mischief.plans ?? Invitations()
        if game == nil && together && !reduced {
            if now >= checkHour {
                midnight = Calendar.current.component(.hour, from: Date()) == 0
                checkHour = now + 45
            }
            plans = company.plan(
                now: now, frame: screen.visibleFrame, scale: s, ledges: ledges, pointer: pt,
                cat: motion, walk: wander, fish: showFish ? fish : nil, petHim: pet, petHer: chooseHer && hold,
                unavailable: trackingPointer || reduced || down && (tap || chooseHer) || desktop.cleaning
                    || showDuck && duck.chasing,
                midnight: midnight)
        }
        if game == nil && showDuck && duck.chasing && !reduced && !pet && !tap && !trackingPointer {
            let floor = Perch.floor(screen.visibleFrame, s)
            plans.scale = s
            plans.roaming = true
            plans.duckFriend = duck.feet
            plans.duckInterest = Float(duck.greeting)
            plans.duckSleep = !duck.sayingHello
            plans.his = duck.escape(for: motion.feet, other: together ? herFeet : nil, floor: floor)
            if together { plans.hers = duck.escape(for: herFeet, other: motion.feet, floor: floor) }
        }
        var route: WanderStep?
        if !follows {
            if !reduced && !menuOpen && (!wander.sleeping || together) && now >= nextScan {
                scanWindows(on: screen, now: now)
            }
            if plans.his == nil && !pet && !tap && !reduced && motion.action == nil && motion.antic == nil {
                wander.notice(motion.encounter, now: now)
            }
            let scanning = wander.needsFrequentScan
            route = wander.update(
                frame: screen.visibleFrame, scale: s, ledges: ledges, now: now,
                busy: motion.action != nil || motion.antic != nil, touching: pet || tap, reduced: reduced,
                meeting: plans.his)
            if !scanning && wander.needsFrequentScan { nextScan = 0 }
        }
        motion.update(
            pointer: pt, frame: screen.visibleFrame, scale: s, time: now,
            reduced: reduced, down: tap, hold: pet, inspect: inspect, route: route, pairedFollow: pairFollows,
            pointerGame: game != nil, gesture: game?.gesture(her: false) ?? plans.gesture(forHer: false, at: motion.feet))
        var activeAmelia = false
        if together {
            let scanning = company.herWalk.needsFrequentScan
            let path = sheFollows ? nil : company.herWalk.update(
                frame: screen.visibleFrame, scale: s, ledges: follows ? [] : ledges, now: now,
                busy: company.herMotion.action != nil || company.herMotion.antic != nil && plans.hers == nil,
                touching: chooseHer && (hold || down), reduced: reduced, meeting: plans.hers)
            if !scanning && company.herWalk.needsFrequentScan { nextScan = 0 }
            company.herMotion.allowsMoreMesses = false
            company.herMotion.update(
                pointer: pt, frame: screen.visibleFrame, scale: s, time: now, reduced: reduced,
                down: chooseHer && down, hold: (chooseHer || pairFollows) && hold, inspect: inspect,
                route: path, pairedFollow: pairFollows,
                pointerGame: game != nil, gesture: game?.gesture(her: true) ?? plans.gesture(forHer: true, at: herFeet))
            plans.resolve(&motion, &company.herMotion)
            let her = company.herMotion
            let following = sheFollows && (her.idle < 0.64 || her.pose.run > 0.01)
            activeAmelia =
                path?.active == true || her.brisk || following || her.action != nil || her.antic != nil
                || chooseHer && (!sheFollows || hold || down)
            if chooseHer { sounds.respond(company.herMotion.state, action: nil, time: now) }
        }
        sounds.respond(motion.state, action: motion.action, time: now)
        let pose = desktop.record(motion, scale: s, screen: screen.visibleFrame)
        let napping =
            plans.shared.map {
                $0.scene.sleep && $0.elapsed > 7 && $0.elapsed < $0.scene.duration - 2.4 && $0.scene != .kick
                    && $0.scene != .stretch
            }
            ?? false
        let fast =
            !napping
            && (activeAmelia || plans.shared != nil && plans.shared?.waitingAlone == false || route?.active == true
                || desktop.cleaning || motion.brisk || motion.idle < 0.64 || motion.pose.run > 0.01
                || motion.action != nil
                || motion.antic != nil || motion.state == .stretching
                || motion.state == .yawning || motion.state == .washing || motion.state == .pouncing)
        let asleepAlone = plans.shared?.arriving == true && plans.shared?.waitingAlone == true
        let activeRate: CGFloat =
            (fast || game != nil) && (!asleepAlone || activeAmelia) ? (conserve ? 30 : 60) : (conserve && !showFish ? 15 : 30)
        let quickCompanion = showDuck && duck.brisk || showFish && fish.brisk
        setRate(!conserve && !reduced && quickCompanion ? 60 : activeRate)
        swim(now: now, screen: screen, pointer: pt, scale: s, conserve: conserve)
        var origin = motion.feet
        var partner: CompanionDraw?
        if let other = ameliaPanel, let view = other.contentView as? CompanionView {
            let her = company.herMotion
            let dx = Float((her.feet.x - motion.feet.x) / (40 * s))
            if let m = plans.shared,
                m.shareCanvas && abs(dx) < 2.5 && abs(her.feet.y - motion.feet.y) < s
            {
                origin.x = (motion.feet.x + her.feet.x) / 2
                partner = CompanionDraw(pose: her.pose, separation: dx)
                if other.isVisible { other.orderOut(nil) }
                lastAmelia = 0
            } else {
                let back = plans.shared?.behind == true
                if !other.isVisible || back != behind {
                    behind = back
                    other.order(back ? .below : .above, relativeTo: panel.windowNumber)
                }
                let herRate: Double = napping || her.state == .asleep ? 8 : Double(activeRate)
                drawCat(
                    other, view, her.feet, her.pose, screen, s, now, rate: herRate, refresh: false,
                    dragging: her.state == .dragging, painted: &lastAmelia)
            }
        }
        let rate: Double =
            napping || motion.state == .asleep
                || asleepAlone ? 8 : Double(activeRate)
        drawCat(
            panel, companion, origin, pose, screen, s, now, rate: rate, refresh: before != motion.state,
            dragging: motion.state == .dragging, painted: &lastPaint, partner: partner)
    }

    private func drawCat(
        _ panel: CompanionPanel, _ companion: CompanionView, _ feet: CGPoint,
        _ pose: Pose, _ screen: NSScreen, _ s: CGFloat, _ now: Double, rate: Double,
        refresh: Bool, dragging: Bool, painted: inout Double, partner: CompanionDraw? = nil
    ) {
        let density = screen.backingScaleFactor
        func pixel(_ point: CGFloat) -> CGFloat { round(point * density) / density }
        let rect = NSRect(
            x: pixel(feet.x - 152 * s), y: pixel(feet.y - 24 * s),
            width: 304 * s, height: 168 * s)
        let changed = panel.frame != rect
        if changed { panel.setFrame(rect, display: false) }
        let needsFrame = changed || refresh || (!reduced && now - painted >= 0.84 / rate)
        if needsFrame || painted == 0 {
            companion.render(pose, partner: partner)
            painted = now
        }
        let alpha: CGFloat = dragging ? 0.53 : 1
        if panel.alphaValue != alpha { panel.alphaValue = alpha }
    }

    private func drawDuck(now: Double, scale s: CGFloat, conserve: Bool, screen: NSScreen) {
        guard let panel = duckPanel, let view = panel.contentView as? GridView<DuckPose> else { return }
        let fps: Double = duck.quiet ? 8 : (conserve ? 24 : duck.brisk ? 60 : 30)
        guard lastDuck == 0 || (!reduced && now - lastDuck >= 0.84 / fps) else { return }
        let size = DuckPose.size
        let density = screen.backingScaleFactor
        let box = NSRect(
            x: round((duck.feet.x - size.width * s / 2) * density) / density,
            y: round((duck.feet.y - 14 * s) * density) / density,
            width: size.width * s, height: size.height * s)
        if panel.frame != box { panel.setFrame(box, display: false) }
        view.render(duck.pose)
        if !panel.isVisible { panel.orderFrontRegardless() }
        lastDuck = now
    }

    private func swim(now: Double, screen: NSScreen, pointer pt: CGPoint, scale s: CGFloat, conserve: Bool) {
        if !showCat {
            let duckRate: CGFloat = !showDuck ? 0 : (duck.quiet ? 8 : duck.brisk ? 60 : 30)
            let fishRate: CGFloat = !showFish ? 0 : (fish.settled ? 15 : fish.brisk ? 60 : 30)
            setRate(reduced ? 2 : min(conserve ? 24 : 60, max(8, duckRate, fishRate)))
        }
        if showFish, let fishPanel, let fishView {
            let oldCenter = fish.center
            let hadEffects = fish.pose.pellet.w > 0 || fish.pose.bubbleA.w > 0 || fish.pose.bubbleB.w > 0 || fish.pose.bubbleC.w > 0
            motion.encounter = fish.step(
                now: now, frame: screen.visibleFrame, scale: s, pointer: pt, cat: showCat ? motion : nil,
                companion: ameliaPanel == nil ? nil : company.herMotion,
                duck: showDuck && duck.swimmingAfterFish ? CGPoint(x: duck.feet.x, y: duck.feet.y + 52 * s) : nil,
                friend: showDuck && duck.playingWithFish ? duck.feet : nil,
                duckFeet: showDuck ? duck.feet : nil,
                reduced: reduced)
            let fps: Double = fish.settled ? 15 : (conserve ? 24 : fish.brisk ? 60 : 30)
            if ameliaPanel != nil {
                let f = company.herMotion.feet
                let delta = SIMD2<Float>(Float((fish.center.x - f.x) / s), Float((fish.center.y - f.y) / s))
                company.herMotion.encounter =
                    hypot(delta.x, delta.y) < 267 && !reduced
                    ? Encounter(
                        offset: delta + fish.pose.snout, rush: fish.pose.effort, display: fish.pose.spread,
                        curious: fish.courting) : nil
            }
            let needsFrame = reduced
                ? hadEffects || oldCenter != fish.center || fishPanel.frame.width != 158 * s
                : now - lastSwim >= 0.84 / fps
            if lastSwim == 0 || needsFrame {
                let box = NSRect(
                    x: fish.center.x - 79 * s, y: fish.center.y - 63.8 * s, width: 158 * s, height: 127.6 * s)
                if fishPanel.frame != box { fishPanel.setFrame(box, display: false) }
                fishView.render(fish.pose)
                if !fishPanel.isVisible { fishPanel.orderFrontRegardless() }
                lastSwim = now
            }
        }
    }

    @objc private func performTrick(_ item: NSMenuItem) {
        if hidden { toggle() }
        company.interrupt()
        let play = Play.allCases.indices.contains(item.tag) ? Play.allCases[item.tag] : nil
        if item.representedObject as? String == "Amélia" {
            company.herMotion.play(play)
            lastAmelia = 0
        } else {
            motion.play(play)
        }
        lastPaint = 0
    }

    private func addPlayMenu(_ menu: NSMenu, forHer: Bool = false) {
        let toys = NSMenu()
        let label = menu.addItem(
            withTitle: forHer ? "Play with Amélia" : "Play with Caldas", action: nil, keyEquivalent: "")
        label.submenu = toys
        for (i, choice) in Play.allCases.enumerated() {
            if i == 4 || i == 6 { toys.addItem(.separator()) }
            let item = toys.addItem(
                withTitle: choice.rawValue, action: #selector(performTrick(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
        }
        if forHer {
            toys.addItem(.separator())
            addAntics(toys, forHer: true)
        }
        toys.addItem(.separator())
        let cancel = toys.addItem(
            withTitle: "Stop Playing", action: #selector(performTrick(_:)), keyEquivalent: "")
        cancel.tag = -1
        if forHer {
            for item in toys.items where item.action == #selector(performTrick(_:)) {
                item.representedObject = "Amélia"
            }
        }
        cancel.target = self
    }

    @objc private func chooseAntic(_ item: NSMenuItem) {
        if hidden { toggle() }
        guard Antic.allCases.indices.contains(item.tag) else { return }
        company.interrupt()
        if item.representedObject as? String == "Amélia" {
            company.herMotion.performAntic(Antic.allCases[item.tag])
            lastAmelia = 0
        } else {
            motion.performAntic(Antic.allCases[item.tag])
        }
        lastPaint = 0
    }

    private func addAntics(_ menu: NSMenu, forHer: Bool = false) {
        let list = NSMenu()
        menu.addItem(withTitle: "Kitten Antics", action: nil, keyEquivalent: "").submenu = list
        for (group, title) in Antic.groups.enumerated() {
            let section = NSMenu()
            list.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = section
            for (index, trick) in Antic.allCases.enumerated() where index / 8 == group {
                if forHer && [.nibble, .poop, .dig, .wet, .scratch].contains(trick) { continue }
                let title = forHer ? trick.rawValue.replacingOccurrences(of: "His ", with: "Her ") : trick.rawValue
                let item = section.addItem(
                    withTitle: title, action: #selector(chooseAntic(_:)), keyEquivalent: "")
                item.target = self
                item.tag = index
                if forHer { item.representedObject = "Amélia" }
            }
        }
        list.addItem(.separator())
        let stop = list.addItem(
            withTitle: "Stop Playing", action: #selector(performTrick(_:)), keyEquivalent: "")
        stop.tag = -1
        if forHer { stop.representedObject = "Amélia" }
        stop.target = self
    }

    private func addTogether(_ menu: NSMenu) {
        let options = NSMenu()
        options.autoenablesItems = false
        menu.addItem(withTitle: "Together", action: nil, keyEquivalent: "").submenu = options
        for (title, scenes) in Routine.groups {
            let section = NSMenu()
            section.autoenablesItems = false
            options.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = section
            for scene in scenes {
                let item = section.addItem(
                    withTitle: scene.title, action: #selector(chooseScene(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = scene.rawValue
            }
        }
        options.addItem(.separator())
        options.addItem(
            withTitle: "Play Together Automatically", action: #selector(toggleMeetings), keyEquivalent: ""
        ).target = self
        options.addItem(withTitle: "Stop Shared Activity", action: #selector(stopTogether), keyEquivalent: "")
            .target = self
    }

    @objc private func toggleMeetings() {
        company.automatic.toggle()
        UserDefaults.standard.set(!company.automatic, forKey: "separateActivities")
        if !company.automatic && company.meeting?.requested == false { stopTogether() }
    }

    @objc private func stopTogether() {
        company.interrupt()
        lastPaint = 0
        lastAmelia = 0
    }

    @objc private func chooseScene(_ item: NSMenuItem) {
        guard let key = item.representedObject as? String, let scene = Routine(rawValue: key),
            showCat, wantsAmelia, !reduced
        else { return }
        if hidden { toggle() }
        setFollowing(caldas: false, amelia: false)
        if scene.needsWindow, let screen = habitat { ledges = perches(on: screen) }
        motion.play(nil)
        company.herMotion.play(nil)
        wander.clearRequest()
        company.herWalk.clearRequest()
        company.request(scene)
        lastPaint = 0
        lastAmelia = 0
    }

    @objc private func soundToggle(_ item: NSMenuItem) {
        sounds.toggle()
        item.state = sounds.enabled ? .on : .off
    }

    private enum Movement: String, CaseIterable {
        case roam = "Explore Freely"
        case follow = "Caldas Follows Pointer"
        case followAmelia = "Amélia Follows Pointer"
        case walk = "Walk Along the Dock"
        case jump = "Jump onto a Window"
        case nap = "Nap by the Dock"
    }

    private func addMovement(_ menu: NSMenu) {
        let list = NSMenu()
        list.autoenablesItems = false
        menu.addItem(withTitle: "Movement", action: nil, keyEquivalent: "").submenu = list
        for (index, mode) in Movement.allCases.enumerated() {
            if mode == .walk { list.addItem(.separator()) }
            let item = list.addItem(withTitle: mode.rawValue, action: #selector(moveCat(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
        }
    }

    private func setFollowing(caldas: Bool, amelia: Bool) {
        if let frame = habitat?.visibleFrame {
            let s = scales[selection]
            if follows && !caldas { wander.leavePointer(at: motion.feet, frame: frame, scale: s) }
            if sheFollows && !amelia {
                company.herWalk.leavePointer(at: company.herMotion.feet, frame: frame, scale: s)
            }
        }
        follows = caldas
        ameliaFollows = amelia
        UserDefaults.standard.set(caldas, forKey: "followPointer")
        UserDefaults.standard.set(amelia, forKey: "ameliaFollowsPointer")
        monitorScroll()
        lastPaint = 0
        lastAmelia = 0
        nextScan = 0
    }

    @objc private func moveCat(_ item: NSMenuItem) {
        guard Movement.allCases.indices.contains(item.tag) else { return }
        company.interrupt()
        let mode = Movement.allCases[item.tag]
        if hidden { toggle() }
        let screen = display(at: NSEvent.mouseLocation)
        if screen != habitat { ledges = [] }
        habitat = screen
        if mode == .followAmelia {
            company.herMotion.play(nil)
            setFollowing(caldas: follows, amelia: !ameliaFollows)
            return
        }
        motion.play(nil)
        setFollowing(caldas: mode == .follow && !follows, amelia: mode == .roam ? false : ameliaFollows)
        switch mode {
        case .follow, .followAmelia: break
        case .roam: wander.ask(.explore)
        case .walk: wander.ask(.dock)
        case .jump:
            if let screen { ledges = perches(on: screen) }
            wander.ask(.window)
        case .nap: wander.ask(.nap)
        }
    }

    private static let fishChoices: [(String, Finnegan.Activity)] = [
        ("Feed a Pellet", .snack), ("Blow Bubbles", .bubbles), ("Kiss the Pointer", .boop),
        ("Play Peekaboo", .peek), ("Swim a Figure Eight", .eight), ("Race Across the Screen", .sprint),
        ("Flare Fins", .display), ("Swim to the Surface", .surface), ("Take a Break", .rest),
        ("Visit Caldas", .visit), ("Swim Around Caldas", .circle), ("Visit Amélia", .amelia),
        ("Dance with Ducky", .duet),
    ]

    @objc private func toggleDuck() {
        guard showFish || showCat else {
            toggle()
            return
        }
        if showDuck {
            duckPanel?.orderOut(nil)
            quack?.stop()
            quack = nil
            duckPanel = nil
            duck = Ducky()
        } else {
            prepareDuck()
        }
        UserDefaults.standard.set(!showDuck, forKey: "hideDucky")
    }

    @objc private func toggleQuacks() {
        duckSounds.toggle()
        if !duckSounds { quack?.stop() }
        UserDefaults.standard.set(duckSounds, forKey: "duckSounds")
    }

    private func addDuck(_ menu: NSMenu) {
        let list = NSMenu()
        list.autoenablesItems = false
        menu.addItem(withTitle: "Ducky", action: nil, keyEquivalent: "").submenu = list
        func populate(_ menu: NSMenu, group: String?) {
            for (i, trick) in DuckTrick.allCases.enumerated() where trick.group == group {
                let item = menu.addItem(withTitle: trick.rawValue, action: #selector(duckAction(_:)), keyEquivalent: "")
                item.target = self
                item.tag = i
            }
        }
        populate(list, group: nil)
        list.addItem(.separator())
        for group in ["Little Habits", "Games and Tricks", "Play with the Pointer", "With Friends"] {
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            list.addItem(withTitle: group, action: nil, keyEquivalent: "").submenu = submenu
            populate(submenu, group: group)
        }
        list.addItem(.separator())
        list.addItem(withTitle: "Ducky Sounds", action: #selector(toggleQuacks), keyEquivalent: "").target = self
    }

    @objc private func duckAction(_ item: NSMenuItem) {
        guard showDuck, !reduced, DuckTrick.allCases.indices.contains(item.tag) else { return }
        if hidden { toggle() }
        let trick = DuckTrick.allCases[item.tag]
        if trick.kittenGame && showCat {
            company.interrupt()
            setFollowing(caldas: false, amelia: false)
            motion.play(nil)
            company.herMotion.play(nil)
            wander.clearRequest()
            company.herWalk.clearRequest()
        }
        duck.request(trick)
    }

    private func addFinnegan(_ menu: NSMenu) {
        let list = NSMenu()
        list.autoenablesItems = false
        menu.addItem(withTitle: "Finnegan", action: nil, keyEquivalent: "").submenu = list
        for (i, choice) in Self.fishChoices.enumerated() {
            let item = list.addItem(
                withTitle: choice.0, action: #selector(fishAction(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
        }
    }

    private var catVisibilityTitle: String {
        if wantsAmelia { return showCat ? "Hide Kittens" : "Show Kittens" }
        return showCat ? "Hide Caldas" : "Show Caldas"
    }

    @objc private func toggleCaldas() {
        guard showFish || showDuck else {
            toggle()
            return
        }
        if showCat {
            ameliaPanel?.orderOut(nil)
            catPanel?.orderOut(nil)
            ameliaPanel = nil
            company.interrupt()
            catPanel = nil
            sounds.stop()
            desktop.pause(true)
        } else {
            do { try prepareCat() } catch {
                NSAlert(error: error).runModal()
                return
            }
            desktop.restart()
        }
        motion = Motion()
        wander = Wander()
        ledges = []
        nextScan = 0
        lastPaint = 0
        monitorScroll()
        UserDefaults.standard.set(!showCat, forKey: "hideCaldas")
        if !hidden && !sleeping {
            tick()
            catPanel?.orderFrontRegardless()
        }
    }

    private var fishVisibilityTitle: String {
        showFish ? "Hide Finnegan" : "Show Finnegan"
    }

    @objc private func toggleFinnegan() {
        guard showCat || showDuck else {
            toggle()
            return
        }
        if showFish {
            showFish = false
            fishPanel?.orderOut(nil)
            fishPanel = nil
            fishView = nil
            fish = Finnegan()
            motion.encounter = nil
            company.herMotion.encounter = nil
        } else {
            showFish = true
            prepareFish()
        }
        UserDefaults.standard.set(!showFish, forKey: "hideFinnegan")
    }

    @objc private func fishAction(_ item: NSMenuItem) {
        guard showFish, Self.fishChoices.indices.contains(item.tag), !reduced else { return }
        if hidden { toggle() }
        let choice = Self.fishChoices[item.tag].1
        if choice == .duet { duck.request(.echo) }
        fish.request(choice)
    }

    private func installMenu() {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.status = status
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            for sign: CGFloat in [-1, 1] {
                let ear = CGMutablePath()
                ear.addLines(between: [
                    CGPoint(x: 10 + sign * 8.1, y: 9), CGPoint(x: 10 + sign * 7.7, y: 18.4),
                    CGPoint(x: 10 + sign * 1.1, y: 13),
                ])
                ear.closeSubpath()
                c.paint(ear, color(0))
            }
            c.paint(oval(10, 8.2, 17.5, 13.3), color(0))
            c.setBlendMode(.clear)
            for sign: CGFloat in [-1, 1] {
                c.paint(oval(10 + sign * 3.6, 8.7, 2.4, 3.1), color(0))
            }
            c.paint(oval(10, 6.2, 1.75, 1.25), color(0))
            return true
        }
        image.isTemplate = true
        status.button?.image = image
        status.button?.toolTip = "The Caldas Experience"
        status.button?.setAccessibilityLabel("The Caldas Experience")
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        menu.addItem(withTitle: "Hide Both Pets", action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(withTitle: catVisibilityTitle, action: #selector(toggleCaldas), keyEquivalent: "").target =
            self
        menu.addItem(withTitle: "Hide Amélia", action: #selector(toggleAmelia), keyEquivalent: "").target = self
        menu.addItem(withTitle: fishVisibilityTitle, action: #selector(toggleFinnegan), keyEquivalent: "").target =
            self
        menu.addItem(withTitle: "Hide Ducky", action: #selector(toggleDuck), keyEquivalent: "").target = self
        let sizeItem = menu.addItem(withTitle: "Pet Size", action: nil, keyEquivalent: "")
        sizeItem.identifier = NSUserInterfaceItemIdentifier("size")
        sizeItem.submenu = sizes
        for (i, title) in ["Tiny", "Small", "Medium", "Large"].enumerated() {
            let item = sizes.addItem(withTitle: title, action: #selector(resize(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = (selection == i ? .on : .off)
        }
        addFinnegan(menu)
        addDuck(menu)
        mischief.install(menu)
        let catStart = menu.numberOfItems
        addMovement(menu)
        addTogether(menu)
        addPlayMenu(menu)
        addAntics(menu)
        addPlayMenu(menu, forHer: true)
        menu.addItem(withTitle: "Clean Up Everything", action: #selector(clearMarks), keyEquivalent: "").target =
            self
        let sound = menu.addItem(withTitle: "Cat Sounds", action: #selector(soundToggle(_:)), keyEquivalent: "")
        sound.target = self
        sound.state = sounds.enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hold ⌥ to pet a kitten or clean up", action: nil, keyEquivalent: "").isEnabled =
            false
        for item in menu.items.dropFirst(catStart) { item.tag = catOnlyTag }
        menu.addItem(.separator())
        updates.add(to: menu)
        menu.addItem(
            withTitle: "Quit The Caldas Experience", action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        status.menu = menu
        let main = NSMenu()
        let entry = main.addItem(withTitle: "The Caldas Experience", action: nil, keyEquivalent: "")
        guard let shortcuts = menu.copy() as? NSMenu else { return }
        shortcuts.delegate = self
        entry.submenu = shortcuts
        NSApp.mainMenu = main
    }

    @objc private func clearMarks() { desktop.clear() }

    func menuWillOpen(_ menu: NSMenu) {
        mischief.refresh(menu, duck: showDuck, cats: showCat, her: ameliaPanel != nil, fish: showFish, paused: hidden || reduced)
        updates.refresh(menu)
        menuOpen = true
        if let all = menu.items.first(where: { $0.action == #selector(toggle) }) {
            let multiple = [showCat, showFish, showDuck].filter { $0 }.count > 1
            all.isHidden = !hidden && !multiple
            all.title = multiple ? (hidden ? "Show All Pets" : "Hide All Pets")
                : showCat ? (wantsAmelia ? "Show Kittens" : "Show Caldas") : showFish ? "Show Finnegan" : "Show Ducky"
        }
        if let command = menu.items.first(where: { $0.action == #selector(toggleCaldas) }) {
            command.title = catVisibilityTitle
            command.isHidden = hidden
        }
        if let command = menu.items.first(where: { $0.action == #selector(toggleAmelia) }) {
            command.title = wantsAmelia ? "Hide Amélia" : "Show Amélia"
            command.isHidden = hidden || !showCat
        }
        if let command = menu.items.first(where: { $0.action == #selector(toggleFinnegan) }) {
            command.title = fishVisibilityTitle
            command.isHidden = hidden
        }
        if let command = menu.items.first(where: { $0.action == #selector(toggleDuck) }) {
            command.title = showDuck ? "Hide Ducky" : "Show Ducky"
            command.isHidden = hidden
        }
        if let list = menu.item(withTitle: "Ducky") {
            list.isHidden = !showDuck
            func refreshTricks(_ menu: NSMenu) {
                for item in menu.items where !item.isSeparatorItem {
                    if let children = item.submenu {
                        refreshTricks(children)
                        item.isHidden = children.items.allSatisfy { $0.isHidden }
                    } else if item.action == #selector(toggleQuacks) {
                        item.state = duckSounds ? .on : .off
                    } else if item.action == #selector(duckAction(_:)) {
                        let trick = DuckTrick.allCases[item.tag]
                        item.isHidden = (trick.kittenGame && !showCat) || (trick.fishGame && !showFish)
                        if trick == .kittens { item.title = wantsAmelia ? trick.rawValue : "Chase Caldas" }
                        if trick == .line { item.title = wantsAmelia ? trick.rawValue : "Lead Caldas" }
                        item.isEnabled = !reduced
                    }
                }
            }
            if let submenu = list.submenu { refreshTricks(submenu) }
        }
        if let fishMenu = menu.item(withTitle: "Finnegan") {
            fishMenu.isHidden = !showFish
            for item in fishMenu.submenu?.items ?? [] {
                let choice = Self.fishChoices[item.tag].1
                item.isHidden = (!showCat && choice.requiresCat) || (choice == .amelia && ameliaPanel == nil)
                    || (choice == .duet && !showDuck)
                item.isEnabled = !reduced
            }
        }
        for item in menu.items where item.tag == catOnlyTag { item.isHidden = !showCat }
        menu.item(withTitle: "Play with Amélia")?.isEnabled = !reduced
        menu.item(withTitle: "Play with Amélia")?.isHidden = !showCat || !wantsAmelia
        if let pair = menu.item(withTitle: "Together"), let options = pair.submenu {
            pair.isHidden = !showCat || !wantsAmelia
            let active = company.requested ?? company.meeting?.scene
            let hasLedge =
                !pair.isHidden && !reduced
                && habitat.map { screen in
                    perches(on: screen).contains { $0.right - $0.left > 149 * scales[selection] }
                } == true
            let room =
                habitat.map {
                    let floor = Perch.floor($0.visibleFrame, scales[selection])
                    return floor.right - floor.left >= 136 * scales[selection]
                } ?? false
            for group in options.items {
                if group.action == #selector(toggleMeetings) { group.state = company.automatic ? .on : .off }
                if group.action == #selector(stopTogether) { group.isEnabled = active != nil }
                if let section = group.submenu {
                    group.isEnabled = !reduced && room
                    group.isHidden = group.title == "With Finnegan" && !showFish
                    for item in section.items {
                        guard let key = item.representedObject as? String, let scene = Routine(rawValue: key) else {
                            continue
                        }
                        item.isEnabled = !scene.needsWindow || hasLedge
                        item.state = scene == active ? .on : .off
                    }
                }
            }
        }
        if showCat, let modes = menu.item(withTitle: "Movement")?.submenu {
            modes.item(withTitle: Movement.roam.rawValue)?.state = trackingPointer ? .off : .on
            modes.item(withTitle: Movement.follow.rawValue)?.state = follows ? .on : .off
            let herOption = modes.item(withTitle: Movement.followAmelia.rawValue)
            herOption?.isHidden = !wantsAmelia
            herOption?.state = sheFollows ? .on : .off
            modes.item(withTitle: Movement.walk.rawValue)?.isEnabled = !reduced
            modes.item(withTitle: Movement.nap.rawValue)?.isEnabled = !reduced
            let jump = modes.items.first {
                $0.action == #selector(moveCat(_:)) && Movement.allCases[$0.tag] == .jump
            }
            let available = display(at: NSEvent.mouseLocation).map { !perches(on: $0).isEmpty } ?? false
            jump?.title = available || reduced ? Movement.jump.rawValue : "No Window in Reach"
            jump?.isEnabled = available
        }
        menu.item(withTitle: "Clean Up Everything")?.isEnabled = desktop.hasMarks
        menu.item(withTitle: "Cat Sounds")?.state = sounds.enabled ? .on : .off
        let sizeItem = menu.items.first { $0.identifier?.rawValue == "size" }
        sizeItem?.title = showDuck ? "Pet Size" : showCat ? "Cat Size" : "Fish Size"
        for item in sizeItem?.submenu?.items ?? [] {
            item.state = item.tag == selection ? .on : .off
        }
    }
    func menuDidClose(_ menu: NSMenu) {
        menuOpen = false
        waitForMouseUp = NSEvent.pressedMouseButtons & 1 != 0
    }

    @objc private func resize(_ sender: NSMenuItem) {
        guard scales.indices.contains(sender.tag) else { return }
        nextScan = 0
        ledges = []
        lastDuck = 0
        selection = sender.tag
        UserDefaults.standard.set(selection, forKey: "sizeIndex")
        for item in sizes.items { item.state = item.tag == selection ? .on : .off }
        if hidden { toggle() }
    }

    @objc private func toggle() {
        hidden.toggle()
        if hidden { stop() } else { start() }
    }
}
