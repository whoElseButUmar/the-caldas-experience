import AppKit

@main struct MischiefChecks {
    static func kittenGames() {
        var games = 0
        for rate: Double in [15, 30, 60] {
            for s: CGFloat in [0.625, 1, 1.5, 2] {
                for reversed in [true, false] {
                    for mode in 0..<5 {
                        let frame = CGRect(x: reversed ? -1440 : 0, y: -215, width: 1440, height: 850)
                        let p = CGPoint(
                            x: frame.midX + (mode % 2 == 0 ? -48 : 48),
                            y: frame.minY + (mode == 0 ? 55 * s : mode == 2 ? 140 * s : 515))
                        var game = HeistRehearsal(
                            frame: frame, scale: s, pointer: p, amelia: mode == 1,
                            chase: mode == 2 || mode == 3, reversed: reversed, alone: mode == 4)
                        let initial = game.game.firstHer
                        var carried = Set<Bool>()
                        var transfer = false
                        var maxError: CGFloat = 0
                        let sign: CGFloat = reversed ? -1 : 1
                        var previous = game.arrow
                        var grabbedAt: CGPoint?
                        while !game.game.finished && game.now < 46 {
                            game.step(1 / rate)
                            let phase = game.game.phase
                            if mode != 4 {
                                let gap = sign * (game.her.feet.x - game.him.feet.x) / s
                                precondition(gap > 120, "Kittens collided at \(game.now), gap \(gap), mode \(mode)")
                            }
                            if game.game.caught {
                                if grabbedAt == nil {
                                    grabbedAt = game.arrow
                                    precondition(
                                        hypot(game.arrow.x - previous.x, game.arrow.y - previous.y) < 22 * s)
                                }
                                carried.insert(game.game.belongsToHer)
                            }
                            if phase == .steal {
                                transfer = true
                                let a = game.game.mouth(game.him)
                                let b = game.game.mouth(game.her)
                                maxError = max(maxError, hypot(a.x - b.x, a.y - b.y) / s)
                            }
                            precondition(frame.contains(game.arrow))
                            previous = game.arrow
                        }
                        precondition(
                            game.game.finished && game.game.dropped != nil, "Timeout in \(game.game.phase)")
                        precondition(transfer == game.game.chase && maxError < 32)
                        precondition(carried == (transfer ? [true, false] : [initial]))
                        precondition(abs(game.arrow.x - grabbedAt!.x) > 60 * s)
                        games += 1
                    }
                }
            }
        }
        print("Passed \(games) solo grabs and chases with both starting orders, transfers, jumps and drops")
    }

    static func main() {
        kittenGames()
        var count = 0
        for rate: Double in [15, 24, 30, 60] {
            for scale: CGFloat in [0.625, 1, 1.5, 2] {
                for x: CGFloat in [-1920, 0] {
                    let frame = CGRect(x: x, y: -250, width: 1920, height: 1030)
                    for fraction: CGFloat in [0.04, 0.42, 0.56, 0.94] {
                        let p = CGPoint(x: frame.minX + frame.width * fraction, y: frame.midY)
                        var path = Errand(now: 0, frame: frame, scale: scale, pointer: p, bite: nil)
                        var bird = Ducky()
                        let grip = path.bill(path.pickup)
                        var carry = PointerCarry(expected: grip)
                        var live = grip
                        for i in 0...Int(11 * rate) {
                            let now = Double(i) / rate
                            let flight = path.steer(now: now, duck: bird)
                            bird.step(
                                now: now, frame: frame, scale: scale, pointer: live, touched: false,
                                caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false,
                                errand: flight)
                            guard let contact = path.contact, now >= contact else { continue }
                            if now - contact >= 1.5 { break }
                            let bill = path.bill(bird.feet)
                            let ok = carry.move(to: bill, in: frame, live: live, busy: false) {
                                live = $0
                                return true
                            }
                            precondition(
                                ok, "Lost grip at \(rate) Hz, scale \(scale), \(now-contact)s, \(bill), \(live)")
                        }
                        precondition(
                            path.contact != nil && abs(live.x - grip.x) >= 69,
                            "Missed pickup at \(rate) Hz, scale \(scale), \(fraction), \(live), \(bird.feet)")
                        count += 1
                    }
                }
            }
        }
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 750)
        let p = CGPoint(x: 200, y: 200)
        var carry = PointerCarry(expected: p)
        let q = CGPoint(x: 203, y: 202)
        for (point, live, busy) in [(q, q, false), (q, p, true), (CGPoint.zero, p, false)] {
            precondition(!carry.move(to: point, in: frame, live: live, busy: busy) { _ in fatalError() })
        }
        precondition(!carry.move(to: q, in: frame, live: p, busy: false) { _ in false })
        precondition(carry.expected == p)
        let descent = CGPoint(x: p.x, y: p.y - 61)
        precondition(!carry.move(to: descent, in: frame, live: p, busy: false) { _ in fatalError() })
        precondition(!carry.move(to: descent, in: frame, live: q, busy: false, descending: true) { _ in fatalError() })
        precondition(carry.move(to: descent, in: frame, live: p, busy: false, descending: true) { $0 == descent })
        let w = Ledges.Window(id: 7, rect: frame.insetBy(dx: 120, dy: 80))
        let cover = Ledges.Window(id: 8, rect: CGRect(x: 100, y: 0, width: 60, height: 740))
        let find = { WindowBite.find($0, in: frame, scale: 1, from: .zero) }
        precondition(find([]) == nil && find([cover]) == nil)
        precondition(find([w])?.inward == 1 && find([cover, w])?.inward == -1)
        precondition(find([.init(id: 9, rect: frame)])?.id == 9)
        print("Passed \(count) pointer flights, cancellation, denied movement and window occlusion")
    }
}
