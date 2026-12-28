import AppKit

@main struct MischiefChecks {
    static func main() {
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
        let w = Ledges.Window(id: 7, rect: frame.insetBy(dx: 120, dy: 80))
        let cover = Ledges.Window(id: 8, rect: CGRect(x: 100, y: 0, width: 60, height: 740))
        let find = { WindowBite.find($0, in: frame, scale: 1, from: .zero) }
        precondition(find([]) == nil && find([cover]) == nil)
        precondition(find([w])?.inward == 1 && find([cover, w])?.inward == -1)
        precondition(find([.init(id: 9, rect: frame)])?.id == 9)
        print("Passed \(count) pointer flights, cancellation, denied movement and window occlusion")
    }
}
