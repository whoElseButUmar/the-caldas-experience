import AppKit

final class CompanionView: NSView {
    private let canvas = CAMetalLayer()
    private var renderer: Renderer?

    func prepare() throws {
        let engine = try Renderer()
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

    func render(_ pose: Pose) {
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
        renderer.draw(pose, to: frame.texture, panelWidth: bounds.width, drawable: frame)
    }
}

@main
@MainActor
final class CaldasApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var catPanel: CompanionPanel?
    private var showCat: Bool { catPanel != nil }
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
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
    private var scrollMonitor: Any?
    private var follows = UserDefaults.standard.bool(forKey: "followPointer")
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

    private func prepareCat() throws {
        let view = CompanionView(frame: NSRect(x: 0, y: 0, width: 304, height: 168))
        try view.prepare()
        catPanel = CompanionPanel(view: view)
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
        let saved = UserDefaults.standard.integer(forKey: "sizeIndex")
        if UserDefaults.standard.object(forKey: "sizeIndex") != nil && scales.indices.contains(saved) {
            selection = saved
        }
        screens = NSScreen.screens
        prepareFish()
        if !showFish || !UserDefaults.standard.bool(forKey: "hideCaldas") {
            do { try prepareCat() } catch {
                NSAlert(error: error).runModal()
                if !showFish {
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
        NSStatusBar.system.removeStatusItem(status)
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        screens = NSScreen.screens
        nextScan = 0
        desktop.arrange(screens.map { $0.visibleFrame })
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if hidden { toggle() }
        return false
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
        reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func start() {
        guard !sleeping, !hidden, clock == nil else { return }
        monitorScroll()
        fish = Finnegan()
        lastSwim = 0
        motion = Motion()
        wander = Wander()
        nextScan = 0
        if showCat { desktop.restart() }
        lastPaint = 0
        tick()
        catPanel?.orderFrontRegardless()
    }

    private func monitorScroll() {
        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }
        guard showCat && follows && !hidden && !sleeping else { return }
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.showCat, !self.hidden else { return }
            self.motion.scroll(Float(event.scrollingDeltaY))
        }
    }

    private func stop() {
        clock?.invalidate()
        clock = nil
        if let scrollMonitor {
            NSEvent.removeMonitor(scrollMonitor)
            self.scrollMonitor = nil
        }
        desktop.pause(true)
        sounds.stop()
        fishPanel?.orderOut(nil)
        catPanel?.orderOut(nil)
    }

    private func setRate(_ hz: CGFloat) {
        if clock?.timeInterval == 1 / hz { return }
        clock?.invalidate()
        let timer = Timer(
            timeInterval: 1 / hz, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.08 / hz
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
        nextScan = now + (wander.needsFrequentScan ? 0.18 : 1.8)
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
        let pt = NSEvent.mouseLocation
        if (showCat && follows) || !screens.contains(where: { $0 == habitat }) {
            habitat = display(at: pt)
            ledges = []
            nextScan = 0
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
        guard let panel = catPanel, let companion = panel.contentView as? CompanionView else {
            swim(now: now, screen: screen, pointer: pt, scale: s, conserve: conserve)
            return
        }
        let down = NSEvent.pressedMouseButtons & 1 != 0 && !menuOpen
        let hold = NSEvent.modifierFlags.contains(.option)
        let cleaned = desktop.update(
            pt, option: hold && !down && !NSEvent.modifierFlags.contains(.shift), now: now, reduced: reduced)
        if cleaned { motion.cleanedUp() }
        motion.allowsMoreMesses = desktop.allowsMoreMesses
        let before = motion.state
        let inspect = NSEvent.modifierFlags.contains(.shift)
        let near = abs(pt.x - motion.feet.x) < 99 * s && (-15 * s...134 * s).contains(pt.y - motion.feet.y)
        let interact = !menuOpen && !desktop.cleaning && !wander.inFlight && screen.frame.contains(pt)
        let pet = follows ? hold : interact && hold && (near || inspect)
        let tap = follows ? down : interact && near && down
        var route: WanderStep?
        if !follows {
            if !reduced && !menuOpen && !wander.sleeping && now >= nextScan {
                scanWindows(on: screen, now: now)
            }
            if !pet && !tap && !reduced && motion.action == nil && motion.antic == nil {
                wander.notice(motion.encounter, now: now)
            }
            let scanning = wander.needsFrequentScan
            route = wander.update(
                frame: screen.visibleFrame, scale: s, ledges: ledges, now: now,
                busy: motion.action != nil || motion.antic != nil, touching: pet || tap, reduced: reduced)
            if !scanning && wander.needsFrequentScan { nextScan = 0 }
        }
        motion.update(
            pointer: pt, frame: screen.visibleFrame, scale: s, time: now,
            reduced: reduced, down: tap, hold: pet, inspect: inspect, route: route)
        sounds.respond(motion.state, action: motion.action, time: now)
        let pose = desktop.record(motion, scale: s, screen: screen.visibleFrame)
        let fast =
            route?.active == true || desktop.cleaning || motion.idle < 0.64 || motion.pose.run > 0.01
            || motion.action != nil
            || motion.antic != nil || motion.state == .stretching
            || motion.state == .yawning || motion.state == .washing || motion.state == .pouncing
        let activeRate: CGFloat = fast ? (conserve ? 30 : 60) : (conserve ? 15 : 30)
        setRate(activeRate)
        swim(now: now, screen: screen, pointer: pt, scale: s, conserve: conserve)
        let density = screen.backingScaleFactor
        func pixel(_ point: CGFloat) -> CGFloat { round(point * density) / density }
        let rect = NSRect(
            x: pixel(motion.feet.x - 152 * s), y: pixel(motion.feet.y - 24 * s),
            width: 304 * s, height: 168 * s)
        let changed = panel.frame != rect
        if changed { panel.setFrame(rect, display: false) }
        let rate: Double = motion.state == .asleep ? 8 : Double(activeRate)
        // The menu hides the panel. Continue tracking so it reappears in
        // the right place, but skip the GPU work until the menu closes.
        let needsFrame = changed || before != motion.state || (!reduced && now - lastPaint >= 0.84 / rate)
        if !menuOpen && (needsFrame || lastPaint == 0) {
            companion.render(pose)
            lastPaint = now
        }
        let alpha: CGFloat = menuOpen ? 0 : (motion.state == .dragging ? 0.53 : 1)
        if panel.alphaValue != alpha { panel.alphaValue = alpha }
    }

    private func swim(now: Double, screen: NSScreen, pointer pt: CGPoint, scale s: CGFloat, conserve: Bool) {
        if showFish, let fishPanel, let fishView {
            let oldCenter = fish.center
            motion.encounter = fish.step(
                now: now, frame: screen.visibleFrame, scale: s, pointer: pt, cat: showCat ? motion : nil,
                reduced: reduced)
            let fps: Double = fish.settled ? 15 : (conserve ? 24 : 30)
            if !showCat { setRate(reduced ? 2 : CGFloat(fps)) }
            if !menuOpen
                && (lastSwim == 0
                    || (reduced
                        ? oldCenter != fish.center || fishPanel.frame.width != 158 * s
                        : now - lastSwim >= 0.84 / fps))
            {
                let box = NSRect(
                    x: fish.center.x - 79 * s, y: fish.center.y - 63.8 * s, width: 158 * s, height: 127.6 * s)
                if fishPanel.frame != box { fishPanel.setFrame(box, display: false) }
                fishView.render(fish.pose)
                if !fishPanel.isVisible { fishPanel.orderFrontRegardless() }
                lastSwim = now
            }
            let opacity: CGFloat = menuOpen ? 0 : 1
            if fishPanel.alphaValue != opacity { fishPanel.alphaValue = opacity }
        }
    }

    @objc private func performTrick(_ item: NSMenuItem) {
        if hidden { toggle() }
        motion.play(Play.allCases.indices.contains(item.tag) ? Play.allCases[item.tag] : nil)
        lastPaint = 0
    }

    private func addPlayMenu(_ menu: NSMenu) {
        let toys = NSMenu()
        let label = menu.addItem(withTitle: "Play with Caldas", action: nil, keyEquivalent: "")
        label.submenu = toys
        for (i, choice) in Play.allCases.enumerated() {
            if i == 4 || i == 6 { toys.addItem(.separator()) }
            let item = toys.addItem(
                withTitle: choice.rawValue, action: #selector(performTrick(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
        }
        toys.addItem(.separator())
        let cancel = toys.addItem(
            withTitle: "Stop Playing", action: #selector(performTrick(_:)), keyEquivalent: "")
        cancel.tag = -1
        cancel.target = self
    }

    @objc private func chooseAntic(_ item: NSMenuItem) {
        if hidden { toggle() }
        guard Antic.allCases.indices.contains(item.tag) else { return }
        motion.performAntic(Antic.allCases[item.tag])
        lastPaint = 0
    }

    private func addAntics(_ menu: NSMenu) {
        let list = NSMenu()
        menu.addItem(withTitle: "Kitten Antics", action: nil, keyEquivalent: "").submenu = list
        for (group, title) in Antic.groups.enumerated() {
            let section = NSMenu()
            list.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = section
            for (index, trick) in Antic.allCases.enumerated() where index / 8 == group {
                let item = section.addItem(
                    withTitle: trick.rawValue, action: #selector(chooseAntic(_:)), keyEquivalent: "")
                item.target = self
                item.tag = index
            }
        }
        list.addItem(.separator())
        let stop = list.addItem(
            withTitle: "Stop Playing", action: #selector(performTrick(_:)), keyEquivalent: "")
        stop.tag = -1
        stop.target = self
    }

    @objc private func soundToggle(_ item: NSMenuItem) {
        sounds.toggle()
        item.state = sounds.enabled ? .on : .off
    }

    private enum Movement: String, CaseIterable {
        case roam = "Explore Freely"
        case follow = "Follow Pointer"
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

    @objc private func moveCat(_ item: NSMenuItem) {
        guard Movement.allCases.indices.contains(item.tag) else { return }
        let mode = Movement.allCases[item.tag]
        if hidden { toggle() }
        let screen = display(at: NSEvent.mouseLocation)
        if follows || screen != habitat {
            wander = Wander()
            ledges = []
        }
        habitat = screen
        follows = mode == .follow
        UserDefaults.standard.set(follows, forKey: "followPointer")
        monitorScroll()
        motion.play(nil)
        nextScan = 0
        lastPaint = 0
        switch mode {
        case .follow: break
        case .roam: wander.ask(.explore)
        case .walk: wander.ask(.dock)
        case .jump:
            if let screen { ledges = perches(on: screen) }
            wander.ask(.window)
        case .nap: wander.ask(.nap)
        }
    }

    private enum FishChoice: String, CaseIterable {
        case visit = "Visit Caldas"
        case circle = "Swim Around Caldas"
        case display = "Flare Fins"
        case surface = "Swim to the Surface"
        case rest = "Take a Break"
    }

    private func addFinnegan(_ menu: NSMenu) {
        let list = NSMenu()
        list.autoenablesItems = false
        menu.addItem(withTitle: "Finnegan", action: nil, keyEquivalent: "").submenu = list
        for (i, choice) in FishChoice.allCases.enumerated() {
            let item = list.addItem(
                withTitle: choice.rawValue, action: #selector(fishAction(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
        }
    }

    private var catVisibilityTitle: String {
        showCat ? "Hide Caldas" : "Show Caldas"
    }

    @objc private func toggleCaldas() {
        guard showFish else {
            toggle()
            return
        }
        if showCat {
            catPanel?.orderOut(nil)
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
        guard showCat else {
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
        } else {
            showFish = true
            prepareFish()
        }
        UserDefaults.standard.set(!showFish, forKey: "hideFinnegan")
    }

    @objc private func fishAction(_ item: NSMenuItem) {
        guard showFish, FishChoice.allCases.indices.contains(item.tag) else { return }
        if hidden { toggle() }
        switch FishChoice.allCases[item.tag] {
        case .visit: fish.request(.visit)
        case .circle: fish.request(.circle)
        case .display: fish.request(.display)
        case .surface: fish.request(.surface)
        case .rest: fish.request(.rest)
        }
    }

    private func installMenu() {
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
        menu.addItem(withTitle: fishVisibilityTitle, action: #selector(toggleFinnegan), keyEquivalent: "").target =
            self
        let sizeItem = menu.addItem(withTitle: "Cat Size", action: nil, keyEquivalent: "")
        sizeItem.identifier = NSUserInterfaceItemIdentifier("size")
        sizeItem.submenu = sizes
        for (i, title) in ["Tiny", "Small", "Medium", "Large"].enumerated() {
            let item = sizes.addItem(withTitle: title, action: #selector(resize(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = (selection == i ? .on : .off)
        }
        addFinnegan(menu)
        let catStart = menu.numberOfItems
        addMovement(menu)
        addPlayMenu(menu)
        addAntics(menu)
        menu.addItem(withTitle: "Clean Up Everything", action: #selector(clearMarks), keyEquivalent: "").target =
            self
        let sound = menu.addItem(withTitle: "Cat Sounds", action: #selector(soundToggle(_:)), keyEquivalent: "")
        sound.target = self
        sound.state = sounds.enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hold ⌥ to pet Caldas or clean up", action: nil, keyEquivalent: "").isEnabled =
            false
        for item in menu.items.dropFirst(catStart) { item.tag = catOnlyTag }
        menu.addItem(.separator())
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
        menuOpen = true
        desktop.pause(true)
        if let all = menu.items.first(where: { $0.action == #selector(toggle) }) {
            all.isHidden = !hidden && !(showCat && showFish)
            all.title =
                showCat && showFish
                ? (hidden ? "Show Both Pets" : "Hide Both Pets")
                : (showCat ? "Show Caldas" : "Show Finnegan")
        }
        if let command = menu.items.first(where: { $0.action == #selector(toggleCaldas) }) {
            command.title = catVisibilityTitle
            command.isHidden = hidden
        }
        if let command = menu.items.first(where: { $0.action == #selector(toggleFinnegan) }) {
            command.title = fishVisibilityTitle
            command.isHidden = hidden
        }
        if let fishMenu = menu.item(withTitle: "Finnegan") {
            fishMenu.isHidden = !showFish
            for item in fishMenu.submenu?.items ?? [] {
                let choice = FishChoice.allCases[item.tag]
                item.isHidden = !showCat && (choice == .visit || choice == .circle)
                item.isEnabled = !reduced
            }
        }
        for item in menu.items where item.tag == catOnlyTag { item.isHidden = !showCat }
        if showCat, let modes = menu.item(withTitle: "Movement")?.submenu {
            modes.item(withTitle: Movement.roam.rawValue)?.state = follows ? .off : .on
            modes.item(withTitle: Movement.follow.rawValue)?.state = follows ? .on : .off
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
        sizeItem?.title = showCat ? "Cat Size" : "Fish Size"
        for item in sizeItem?.submenu?.items ?? [] {
            item.state = item.tag == selection ? .on : .off
        }
    }
    func menuDidClose(_ menu: NSMenu) {
        menuOpen = false
        desktop.pause(!showCat || hidden || sleeping)
        lastSwim = 0
        lastPaint = 0
    }

    @objc private func resize(_ sender: NSMenuItem) {
        guard scales.indices.contains(sender.tag) else { return }
        nextScan = 0
        ledges = []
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
