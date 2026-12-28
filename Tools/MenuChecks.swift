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
            Set(app.windows.compactMap { window -> Int? in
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
        guard let tricks = menu.item(withTitle: "Desktop Mischief")?.submenu else { fatalError() }
        precondition(tricks.item(withTitle: "Allow Moving My Pointer")?.state == .off)
        precondition(tricks.item(withTitle: "Automatic Mischief")?.state == .on)
        let sneeze = tricks.indexOfItem(withTitle: "Sneeze Out Pointers")
        precondition(sneeze >= 0)
        tricks.performActionForItem(at: sneeze)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.65))
        precondition(visible().count == 5, "Missing sneeze effect")
        delegate.menuWillOpen(menu)
        precondition(visible().count == 4, "The effect did not clear on menu open")
        delegate.menuDidClose(menu)
        for title in ["Blow a Pointer Bubble", "Leave Inky Paw Prints", "Steal a Pointer Copy"] {
            let index = tricks.indexOfItem(withTitle: title)
            precondition(index >= 0)
            tricks.performActionForItem(at: index)
            let end = Date(timeIntervalSinceNow: 10)
            while visible().count == 4 && Date() < end {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            }
            precondition(visible().count > 4, "Missing effect for \(title)")
            precondition(app.windows.filter { $0 is CompanionPanel && $0.isVisible }.allSatisfy(\.ignoresMouseEvents))
            delegate.menuWillOpen(menu)
            precondition(visible().count == 4)
            delegate.menuDidClose(menu)
        }
        select("Hide Finnegan")
        verify(3)
        precondition(tricks.item(withTitle: "Blow a Pointer Bubble")?.isHidden == true)
        select("Hide All Pets")
        verify(0)
        _ = delegate.applicationShouldHandleReopen(app, hasVisibleWindows: false)
        verify(3)
        select("Hide Kittens")
        verify(1)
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
