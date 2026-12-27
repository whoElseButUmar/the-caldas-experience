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
        renderer.draw(pose, to: frame.texture, drawable: frame)
    }
}

@main
@MainActor
final class CaldasApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let companion = CompanionView(frame: NSRect(x: 0, y: 0, width: 304, height: 168))
    private lazy var panel = CompanionPanel(view: companion)
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let visibility = NSMenuItem(title: "Hide Pipkin", action: #selector(toggle), keyEquivalent: "")
    private let sizes = NSMenu()
    private let scales: [CGFloat] = [0.625, 1, 1.5, 2]
    private var selection = 1
    private var hidden = false
    private var clock: Timer?
    private var motion = Motion()
    private var pond: NSWindow?
    private var reduced = false
    private var lastPaint: TimeInterval = 0
    private var screens: [NSScreen] = []
    private var sleeping = false
    private var menuOpen = false
    private var scrollMonitor: Any?
    private let sounds = CatSounds()
    private let desktop = Desktop()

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
        do { try companion.prepare() } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
            return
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
        desktop.arrange(screens.map { $0.visibleFrame })
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPond()
        return true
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
        reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        (pond?.contentView as? PondView)?.reduced = reduced
    }

    private func start() {
        guard !sleeping, !hidden, clock == nil else { return }
        scrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, !self.hidden else { return }
            self.motion.scroll(Float(event.scrollingDeltaY))
        }
        motion = Motion()
        desktop.restart()
        lastPaint = 0
        tick()
        panel.orderFrontRegardless()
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
        panel.orderOut(nil)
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

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let pt = NSEvent.mouseLocation
        guard let screen = screens.first(where: { $0.frame.contains(pt) }) ?? NSScreen.main else {
            setRate(10)
            return
        }
        let s = scales[selection]
        let down = NSEvent.pressedMouseButtons & 1 != 0 && !menuOpen
        let hold = NSEvent.modifierFlags.contains(.option)
        let cleaned = desktop.update(
            pt, option: hold && !down && !NSEvent.modifierFlags.contains(.shift), now: now, reduced: reduced)
        if cleaned { motion.cleanedUp() }
        motion.allowsMoreMesses = desktop.allowsMoreMesses
        let before = motion.state
        motion.update(
            pointer: pt, frame: screen.visibleFrame, scale: s, time: now, reduced: reduced, down: down, hold: hold,
            inspect: NSEvent.modifierFlags.contains(.shift))
        sounds.respond(motion.state, action: motion.action, time: now)
        let pose = desktop.record(motion, scale: s, screen: screen.visibleFrame)
        let fast =
            desktop.cleaning || motion.idle < 0.64 || motion.pose.run > 0.01 || motion.action != nil
            || motion.antic != nil || motion.state == .stretching
        let process = ProcessInfo.processInfo
        let conserve =
            process.isLowPowerModeEnabled
            || process.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        let activeRate: CGFloat = fast ? (conserve ? 30 : 60) : (conserve ? 15 : 30)
        setRate(activeRate)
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
        let alpha: CGFloat = menuOpen ? 0 : (motion.state == .dragging && pond?.isKeyWindow != true ? 0.53 : 1)
        if panel.alphaValue != alpha { panel.alphaValue = alpha }
    }

    private func request(_ choice: Play?) {
        if hidden { toggle() }
        motion.play(choice)
        lastPaint = 0
    }

    @objc private func performTrick(_ item: NSMenuItem) {
        request(Play.allCases.indices.contains(item.tag) ? Play.allCases[item.tag] : nil)
    }

    private func addPlayMenu(_ menu: NSMenu) {
        let toys = NSMenu()
        let label = menu.addItem(withTitle: "Play with Pipkin", action: nil, keyEquivalent: "")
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
            withTitle: "Back to Following", action: #selector(performTrick(_:)), keyEquivalent: "")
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
            withTitle: "Back to Following", action: #selector(performTrick(_:)), keyEquivalent: "")
        stop.tag = -1
        stop.target = self
    }

    @objc private func soundToggle(_ item: NSMenuItem) {
        sounds.toggle()
        item.state = sounds.enabled ? .on : .off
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
        visibility.target = self
        menu.addItem(visibility)
        let sizeItem = menu.addItem(withTitle: "Cat Size", action: nil, keyEquivalent: "")
        sizeItem.submenu = sizes
        for (i, title) in ["Tiny", "Small", "Medium", "Large"].enumerated() {
            let item = sizes.addItem(withTitle: title, action: #selector(resize(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = (selection == i ? .on : .off)
        }
        menu.addItem(withTitle: "Open Pond", action: #selector(openPond), keyEquivalent: "").target = self
        addPlayMenu(menu)
        addAntics(menu)
        menu.addItem(withTitle: "Clean Up Everything", action: #selector(clearMarks), keyEquivalent: "").target =
            self
        let sound = menu.addItem(withTitle: "Cat Sounds", action: #selector(soundToggle(_:)), keyEquivalent: "")
        sound.target = self
        sound.state = sounds.enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hold ⌥ to pet Pipkin or clean up", action: nil, keyEquivalent: "").isEnabled =
            false
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit The Caldas Experience", action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        status.menu = menu
        let main = NSMenu()
        let entry = main.addItem(withTitle: "The Caldas Experience", action: nil, keyEquivalent: "")
        guard let shortcuts = menu.copy() as? NSMenu else { return }
        shortcuts.delegate = self
        shortcuts.item(at: 2)?.keyEquivalent = "o"
        shortcuts.insertItem(
            withTitle: "Close Pond", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w", at: 3)
        entry.submenu = shortcuts
        NSApp.mainMenu = main
    }

    @objc private func clearMarks() { desktop.clear() }

    func menuWillOpen(_ menu: NSMenu) {
        menuOpen = true
        desktop.pause(true)
        menu.item(withTitle: "Clean Up Everything")?.isEnabled = desktop.hasMarks
        menu.item(at: 0)?.title = visibility.title
        menu.item(withTitle: "Cat Sounds")?.state = sounds.enabled ? .on : .off
        for item in menu.item(at: 1)?.submenu?.items ?? [] {
            item.state = item.tag == selection ? .on : .off
        }
    }
    func menuDidClose(_ menu: NSMenu) {
        menuOpen = false
        desktop.pause(hidden || sleeping)
        lastPaint = 0
    }

    @objc private func resize(_ sender: NSMenuItem) {
        guard scales.indices.contains(sender.tag) else { return }
        selection = sender.tag
        UserDefaults.standard.set(selection, forKey: "sizeIndex")
        for item in sizes.items { item.state = item.tag == selection ? .on : .off }
        if hidden { toggle() }
    }

    @objc private func toggle() {
        hidden.toggle()
        visibility.title = hidden ? "Show Pipkin" : "Hide Pipkin"
        if hidden { stop() } else { start() }
    }

    @objc private func openPond() {
        if hidden { toggle() }
        if pond == nil {
            let rect = NSRect(x: 0, y: 0, width: 780, height: 500)
            let window = NSWindow(
                contentRect: rect,
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false)
            window.title = "Pipkin’s Pond"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 340, height: 260)
            let view = PondView(frame: rect)
            view.reduced = reduced
            view.onPlay = { [weak self] choice in self?.request(choice) }
            view.onScroll = { [weak self] d in self?.motion.scroll(d) }
            window.contentView = view
            window.center()
            pond = window
        }
        NSApp.activate(ignoringOtherApps: true)
        pond?.makeKeyAndOrderFront(nil)
        if pond?.isMiniaturized == true { pond?.deminiaturize(nil) }
        pond?.makeFirstResponder(pond?.contentView)
    }
}
