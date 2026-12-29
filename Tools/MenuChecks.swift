import AppKit

@testable import Caldas

@MainActor
@main struct MenuChecks {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = CaldasApp()
        app.finishLaunching()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let deadline = Date(timeIntervalSinceNow: 12)
        while app.mainMenu?.items.first?.submenu?.item(withTitle: "Ducky") == nil && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        guard let menu = app.mainMenu?.items.first?.submenu else { fatalError("Missing pet menu") }
        func visible() -> Set<Int> {
            Set(
                app.windows.compactMap { window -> Int? in
                    guard window is CompanionPanel, window.isVisible, window.alphaValue > 0 else { return nil }
                    return window.windowNumber
                })
        }
        func verify(_ count: Int) {
            let before = visible()
            precondition(before.count == count, "Expected \(count) panels before opening, got \(before.count)")
            delegate.menuWillOpen(menu)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.23))
            precondition(visible() == before, "Menu changed the visible pets")
            delegate.menuDidClose(menu)
            precondition(visible() == before)
        }
        func select(_ title: String) {
            let index = menu.indexOfItem(withTitle: title)
            precondition(index >= 0 && !menu.item(at: index)!.isHidden, "Missing command \(title)")
            menu.performActionForItem(at: index)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        verify(4)
        guard let games = menu.item(withTitle: "Finnegan")?.submenu else { fatalError("Missing Finnegan") }
        for name in ["Feed a Pellet", "Blow Bubbles", "Kiss the Pointer", "Play Peekaboo",
                     "Swim a Figure Eight", "Race Across the Screen", "Visit Amélia", "Dance with Ducky"] {
            let index = games.indexOfItem(withTitle: name)
            precondition(index >= 0 && games.items[index].isEnabled && !games.items[index].isHidden, name)
            games.performActionForItem(at: index)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.065))
            verify(4)
        }
        guard let tricks = menu.item(withTitle: "Desktop Mischief")?.submenu else { fatalError() }
        precondition(tricks.item(withTitle: "Allow Moving My Pointer")?.state == .off)
        precondition(tricks.item(withTitle: "Take a Window Bite")?.isHidden == false)
        precondition(tricks.item(withTitle: "Allow Automatic Window Bites") == nil)
        precondition(tricks.item(withTitle: "Automatic Mischief")?.state == .on)
        guard let players = tricks.item(withTitle: "Steal a Pointer Copy")?.submenu else { fatalError() }
        precondition(players.items.map(\.title) == ["Ducky", "Caldas", "Amélia", "Kitten Chase", "Finnegan"])
        // Exercise the actual menu targets without waiting on the user's live
        // desktop between selecting a player and inspecting the first frame.
        for title in [
            "Ducky", "Caldas", "Amélia", "Kitten Chase", "Finnegan", "Sneeze Out Pointers",
            "Blow a Pointer Bubble", "Leave Inky Paw Prints",
        ] {
            let group = players.item(withTitle: title) != nil ? players : tricks
            guard let item = group.item(withTitle: title), !item.isHidden,
                let controller = item.target as? Mischief
            else { fatalError("Missing player") }
            let deadline = Date(timeIntervalSinceNow: 5)
            while (NSEvent.pressedMouseButtons != 0
                || !NSEvent.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty)
                && Date() < deadline
            {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            }
            group.performActionForItem(at: group.index(of: item))
            let now = ProcessInfo.processInfo.systemUptime + 1.1
            var duck = Ducky()
            var fish = Finnegan()
            var his = Wander()
            var hers = Wander(startingFraction: 0.7)
            let screen = NSScreen.screens[0]
            let frame = screen.visibleFrame
            let pointer = CGPoint(x: frame.midX, y: frame.midY)
            var cat = Motion(spontaneous: false)
            var partner = Motion(spontaneous: false, amelia: true)
            for tick in 0...300 {
                let time = now + Double(tick) / 30
                let route = controller.step(
                    now: time, frame: frame, scale: 1, top: screen.frame.maxY,
                    pointer: pointer, paused: false, free: true, showDuck: true, showCats: true,
                    showHer: true, showFish: true, duck: &duck, fish: &fish, wander: &his, partner: &hers)
                if title == "Ducky" {
                    precondition(route != nil)
                    duck.step(
                        now: time, frame: frame, scale: 1, pointer: pointer, touched: false, caldas: nil,
                        amelia: nil, fish: nil, canChase: false, reduced: false, errand: route)
                } else if title == "Finnegan" {
                    _ = fish.step(now: time, frame: frame, scale: 1, pointer: pointer, cat: nil, reduced: false)
                } else if group === players {
                    guard let game = controller.game else { fatalError("Missed selection: \(title)") }
                    precondition(game.chase == (title == "Kitten Chase"))
                    if !game.chase { precondition(game.firstHer == (title == "Amélia")) }
                }
                if title == "Leave Inky Paw Prints" {
                    let a = his.update(
                        frame: frame, scale: 1, ledges: [], now: time, busy: false, touching: false, reduced: false)
                    let b = hers.update(
                        frame: frame, scale: 1, ledges: [], now: time, busy: false, touching: false, reduced: false)
                    cat.update(pointer: pointer, frame: frame, scale: 1, time: time, reduced: false, route: a)
                    partner.update(pointer: pointer, frame: frame, scale: 1, time: time, reduced: false, route: b)
                }
                controller.render(
                    now: time, top: screen.frame.maxY, duck: duck, fish: fish, his: cat, hers: partner)
                if visible().count > 4 {
                    break
                }
            }
            precondition(visible().count == 5, "Missing effect for \(title)")
            precondition(
                app.windows.filter { $0 is CompanionPanel && $0.isVisible }.allSatisfy(\.ignoresMouseEvents))
            delegate.menuWillOpen(menu)
            precondition(visible().count == 4)
            delegate.menuDidClose(menu)
        }
        select("Hide Finnegan")
        verify(3)
        precondition(tricks.item(withTitle: "Blow a Pointer Bubble")?.isHidden == true)
        select("Hide Amélia")
        verify(2)
        precondition(players.items.filter { !$0.isHidden }.map(\.title) == ["Ducky", "Caldas"])
        select("Show Amélia")
        verify(3)
        select("Hide Ducky")
        verify(2)
        precondition(players.items.filter { !$0.isHidden }.map(\.title) == ["Caldas", "Amélia", "Kitten Chase"])
        precondition(tricks.item(withTitle: "Allow Moving My Pointer")?.isHidden == false)
        select("Show Ducky")
        verify(3)
        select("Hide All Pets")
        verify(0)
        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
        verify(3)
        select("Hide Kittens")
        verify(1)
        precondition(players.items.filter { !$0.isHidden }.map(\.title) == ["Ducky"])
        precondition(tricks.item(withTitle: "Leave Inky Paw Prints")?.isHidden == true)
        select("Hide Ducky")
        verify(0)
        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
        verify(1)
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        precondition(visible().isEmpty)
        print("Kept four, three, one and zero pet panels through menu tracking and reopen")
    }
}
