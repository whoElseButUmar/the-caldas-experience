import Foundation

// Exercise the same calls that the Win32 window thread makes, without a GPU.
@main
struct WindowsChecks {
    // Run the live desktop controller with synthetic window geometry and a virtual cursor.
    static func chases() {
        for rate in [15, 30, 60] {
            for kind in [Prank.bite, .heist, .finnegan] {
                let game = Mischief()
                let screen = CGRect(x: rate == 30 ? 0 : -1240, y: 33, width: 1220, height: 740)
                var pointer = CGPoint(x: screen.midX, y: screen.midY)
                var duck = Ducky(), fish = Finnegan(), a = Wander(), b = Wander()
                let him = Motion(), her = Motion(amelia: true)
                let window = screen.insetBy(dx: 205, dy: 56)
                game.windows = [.init(id: 11, rect: window)]
                let left = duck.feet.x < window.midX
                game.settings(auto: false, carry: false)
                game.request(kind, now: 0)
                var first: Double?
                var caught = false
                var healed = false
                var range = CGRect.null
                for i in 0...(rate * 52) {
                    let now = Double(i) / Double(rate)
                    game.effects.removeAll(keepingCapacity: true)
                    let path = game.step(now: now, frame: screen, scale: 1, top: 800, pointer: pointer,
                        paused: false, free: true, showDuck: true, showCats: false, showHer: false,
                        showFish: true, duck: &duck, fish: &fish, wander: &a, partner: &b)
                    duck.step(now: now, frame: screen, scale: 1, pointer: pointer, touched: false,
                              caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false, errand: path)
                    _ = fish.step(now: now, frame: screen, scale: 1, pointer: pointer, cat: nil, reduced: false)
                    game.render(now: now, top: 800, duck: duck, fish: fish, his: him, hers: her)
                    precondition(game.warp == nil)
                    guard let effect = game.effects.last else {
                        if let first {
                            if kind == .bite {
                                precondition(abs(now - first - 3) <= 1.01 / Double(rate))
                                healed = true
                            }
                            break
                        }
                        continue
                    }
                    if first == nil { first = now }
                    if kind == .bite {
                        let mark = game.effects[0]
                        precondition(mark.0 == .bite && mark.1.y == window.midY)
                        precondition(mark.1.x == (left ? window.minX : window.maxX))
                        precondition(mark.3 == (left ? 1 : -1))
                        precondition(abs(mark.2 - (now - first!)) < 1.01 / Double(rate))
                        if mark.2 < 0.65 {
                            precondition(game.effects.count == 2 && effect.0 == .chip)
                        } else {
                            precondition(game.effects.count == 1)
                        }
                        continue
                    }
                    precondition(effect.0 == .pointer)
                    let point = effect.1
                    range = range.union(CGRect(origin: point, size: CGSize(width: 1, height: 1)))
                    if now - first! > 16 {
                        caught = true
                        pointer = point
                    }
                }
                if kind == .bite { precondition(healed); continue }
                precondition(caught && game.effects.isEmpty, "Failed to catch \(kind) at \(rate) Hz")
                precondition(range.width > 620 && range.height > 350, "Short chase \(kind) \(range)")
            }
        }
        print("Checked three-second bites on both edges and pointer chases at 15, 30 and 60 Hz.")
    }

    static func virtualPointer() {
        for kind in [Prank.heist, .finnegan] {
            for stop in 0...3 {
                let game = Mischief()
                var duck = Ducky(), fish = Finnegan(), a = Wander(), b = Wander()
                let him = Motion(), her = Motion(amelia: true)
                let screen = CGRect(x: 0, y: 0, width: 1220, height: 740)
                var p = CGPoint(x: 535, y: 362)
                var first: Double?
                var returned = false
                game.settings(auto: false, carry: true)
                game.request(kind, now: 0)
                for tick in 0...1200 {
                    let now = Double(tick) / 30
                    let interrupt = first.map { now - $0 >= 8 } ?? false
                    if interrupt && stop == 0 { p.x += 8 }
                    Mischief.inputBusy = interrupt && stop == 1
                    Mischief.recentInput = interrupt && stop == 2
                    game.warp = nil
                    game.pointer = p
                    let route = game.step(now: now, frame: screen, scale: 1, top: 740, pointer: p,
                        paused: false, free: true, showDuck: true, showCats: false, showHer: false,
                        showFish: true, duck: &duck, fish: &fish, wander: &a, partner: &b)
                    duck.step(now: now, frame: screen, scale: 1, pointer: p, touched: false, caldas: nil,
                              amelia: nil, fish: nil, canChase: false, reduced: false, errand: route)
                    _ = fish.step(now: now, frame: screen, scale: 1, pointer: p, cat: nil, reduced: false)
                    game.render(now: now, top: 740, duck: duck, fish: fish, his: him, hers: her)
                    if let next = game.warp {
                        precondition(hypot(next.x - p.x, next.y - p.y) <= 18 && screen.contains(next))
                        if first == nil { first = now }
                        p = next
                    }
                    if let first, (interrupt && stop != 3 || now - first > 20.1 || stop == 3 && now - first >= 19.9 && route == nil && fish.pointerRun == nil) {
                        precondition(game.warp == nil && route == nil && fish.pointerRun == nil)
                        returned = true
                        break
                    }
                    if first != nil { precondition(route != nil || fish.pointerRun != nil) }
                }
                Mischief.inputBusy = false
                Mischief.recentInput = false
                precondition(returned, "Failed virtual pointer carry for \(kind)")
            }
        }
        print("Verified pointer movement, click, keyboard and timeout releases with a virtual cursor.")
    }

    static func main() {
        virtualPointer()
        chases()
        var time = 0.0
        var frame = [Double](repeating: 0, count: 336)
        var uniforms = [Float](repeating: 0, count: 1024)
        var label = [UInt8](repeating: 0, count: 512)
        var frames = 0, shared = 0
        let counts: [Int32] = [11, 11, 32, 32, 39, 41, 22, 9, 4, 4, 2]
        for (group, count) in counts.enumerated() {
            let id = Int32(group)
            precondition(petCall(4, id, -1, nil) == count)
            for command in 0..<count {
                let bytes = petCall(4, id, command, nil)
                precondition(bytes > 1 && bytes <= label.count)
                precondition(petCall(4, id, command, &label) == bytes)
                precondition(petCall(5, id, command, nil) == 0)
                for step in 0..<(group == 4 ? 990 : 330) {
                    time += 1.0 / 30
                    // Four visible pets, one available ledge, pointer carrying disabled.
                    let input = [time, 1280, 768, 635, 72, 0, 15, 0, 0, 1, 0]
                    frame.replaceSubrange(input.indices, with: input)
                    frame.replaceSubrange(16...20, with: [12, 140, 40, 890, 330])
                    precondition(petCall(2, 0, 0, &frame) == 0)
                    precondition(frame.prefix(16).allSatisfy { $0.isFinite } && frame[10] < 0)
                    if frame[8] > 0 { shared += 1 }
                    if step % 17 == 0 {
                        for pet: Int32 in 0...3 {
                            uniforms[0] = 400
                            uniforms[1] = 230
                            let size = petCall(3, pet, Int32(step % 4), &uniforms)
                            precondition(size > 0 && size <= 4096 && size % 4 == 0)
                            precondition(uniforms.prefix(Int(size) / 4).allSatisfy { $0.isFinite })
                        }
                    }
                    frames += 1
                }
            }
        }
        precondition(shared > 0)
        print("Evaluated \(frames) frames, including \(shared) with both kittens in one render target.")
    }
}
