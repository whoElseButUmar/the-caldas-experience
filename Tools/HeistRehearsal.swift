import Foundation

// Drive the same walk, jaw and transfer logic without moving the system pointer.
struct HeistRehearsal {
    let frame: CGRect
    let scale: CGFloat
    var him = Motion(spontaneous: false)
    var her = Motion(spontaneous: false, amelia: true)
    var first = Wander()
    var second = Wander(cautious: true)
    var game: KittenHeist
    var arrow: CGPoint
    var now = 0.0

    init(
        frame: CGRect, scale s: CGFloat, pointer: CGPoint, amelia: Bool, chase: Bool,
        reversed: Bool = false, alone: Bool = false
    ) {
        self.frame = frame
        scale = s
        first.startingFraction = reversed ? 0.68 : 0.32
        second.startingFraction = 1 - first.startingFraction
        let a = first.update(
            frame: frame, scale: s, ledges: [], now: 0, busy: false, touching: false, reduced: false)
        let b = second.update(
            frame: frame, scale: s, ledges: [], now: 0, busy: false, touching: false, reduced: false)
        game = KittenHeist(
            now: 0, frame: frame, scale: s, pointer: pointer, his: a.feet,
            hers: alone ? nil : b.feet, amelia: amelia, chase: chase)
        arrow = game.target
    }

    mutating func step(_ dt: Double) {
        now += dt
        let plan = game.plan(now: now, him: &first, her: &second)
        let a = first.update(
            frame: frame, scale: scale, ledges: [], now: now, busy: false,
            touching: false, reduced: false, meeting: plan.his)
        let b = second.update(
            frame: frame, scale: scale, ledges: [], now: now, busy: false,
            touching: false, reduced: false, meeting: plan.hers)
        him.update(
            pointer: arrow, frame: frame, scale: scale, time: now, reduced: false,
            route: a, pointerGame: true, gesture: game.gesture(her: false))
        her.update(
            pointer: arrow, frame: frame, scale: scale, time: now, reduced: false,
            route: b, pointerGame: true, gesture: game.gesture(her: true))
        if game.pair { plan.resolve(&him, &her) }
        arrow = game.arrow(him: him, her: her)
    }
}
