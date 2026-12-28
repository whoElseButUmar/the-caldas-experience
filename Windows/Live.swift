import Foundation

// Win32 calls this engine only from the window thread. Positions are in
// work-area points with Y growing upwards, the same as the Mac simulation.
private final class Live {
    var cal = Motion()
    var walk = Wander()
    var pair = Company()
    var bird = Ducky()
    var fish = Finnegan()
    let pranks = Mischief()
    var frame = CGRect.zero
    var ledges = [Perch]()
    var marks = [Mark]()
    var cleaning: Cleaning?
    var focus: Int?
    var lastMark: UInt?
    var follows = 0
    var now = 0.0
    var calPose = Pose()
    var duet = false
    var sound = -1
    var nextPurr = 0.0, nextChirp = 0.0
    var flags = 0
    var shown = 15
    var inspect = false
    var lastSize = 0
    var cleaned = false
    var slots = [Float]()
    var model: Model?

    func clean(_ pt: CGPoint, active: Bool) {
        guard active else { cleaning = nil; focus = nil; cleaned = false; return }
        if cleaned { return }
        if focus == nil { focus = marks.lastIndex { $0.touches(pt) } }
        guard let i = focus else { return }
        let local = marks[i].local(pt)
        var tool = cleaning ?? Cleaning(point: local, direction: marks[i].direction(in: frame))
        if tool.move(local, on: &marks[i]) {
            marks.remove(at: i)
            cal.cleanedUp()
            focus = nil
            cleaning = nil
            cleaned = true
        } else { cleaning = tool }
    }

    func resetMarks() {
        marks.removeAll()
        focus = nil
        cleaning = nil
    }

    func act(_ group: Int, _ n: Int) {
        pranks.cancel()
        pair.interrupt()
        switch group {
        case 0: cal.play(Play.allCases[n])
        case 1: pair.herMotion.play(Play.allCases[n])
        case 2: cal.performAntic(Antic.allCases[n])
        case 3: pair.herMotion.performAntic(Antic.allCases[n])
        case 4:
            cal.play(nil); pair.herMotion.play(nil)
            walk.clearRequest(); pair.herWalk.clearRequest()
            pair.request(Routine.allCases[n])
        case 5: bird.request(DuckTrick.allCases[n])
        case 6: fish.request(Finnegan.Activity.allCases[n])
        case 7:
            let kind = Prank.allCases[n]
            if kind.kittenGame || kind == .prints { cal.play(nil); pair.herMotion.play(nil) }
            pranks.request(kind, now: now)
        case 8,9:
            let request: Wander.Request = [.explore,.dock,.window,.nap][n]
            if group == 8 { cal.play(nil); walk.ask(request) }
            else { pair.herMotion.play(nil); pair.herWalk.ask(request) }
        case 10:
            if n == 0 { cal.play(nil); pair.herMotion.play(nil) }
            if n == 1 { resetMarks() }
        default: break
        }
    }

    func advance(_ input: UnsafeMutablePointer<Double>) {
        now = input[0]
        let bounds = CGRect(x: 0,y: 0,width: input[1],height: input[2])
        let pt = CGPoint(x: input[3], y: input[4])
        let buttons = Int(input[5])
        let down = buttons & 1 != 0, hold = buttons & 2 != 0
        inspect = buttons & 4 != 0
        let reduced = buttons & 8 != 0
        let menu = buttons & 16 != 0
        let show = Int(input[6])
        let follow = Int(input[7])
        flags = Int(input[8])
        if bounds != frame || show != shown {
            pair.interrupt()
            pranks.cancel()
            frame = bounds
            shown = show
            for i in marks.indices { marks[i].fit(in: frame) }
        }
        if input[9] >= 0 {
            pranks.windows = (0..<Int(input[9])).map { i in
                let q = input.advanced(by: 16 + i*5)
                return Ledges.Window(id: UInt32(q[0]), rect: CGRect(x:q[1],y:q[2],width:q[3],height:q[4]))
            }
            ledges = Ledges.exposed(pranks.windows, in: frame, scale: 1)
        }
        let him = show & 1 != 0, her = show & 2 != 0, duck = show & 4 != 0, betta = show & 8 != 0
        let both = him && her
        let followHim = follow & 1 != 0 && him, followHer = follow & 2 != 0 && her
        if follows & 1 != 0 && !followHim { walk.leavePointer(at: cal.feet,frame: frame,scale: 1) }
        if follows & 2 != 0 && !followHer { pair.herWalk.leavePointer(at: pair.herMotion.feet,frame: frame,scale: 1) }
        follows = follow
        if input[10] != 0 {
            if followHim { cal.scroll(Float(input[10])) }
            if followHer { pair.herMotion.scroll(Float(input[10])) }
        }
        pair.automatic = flags & 4 != 0
        pranks.effects.removeAll(keepingCapacity:true)
        pranks.warp = nil
        pranks.pointer = pt
        pranks.settings(auto:flags & 1 != 0, carry:flags & 2 != 0)
        Mischief.inputBusy = buttons & 39 != 0
        Mischief.recentInput = buttons & 64 != 0
        if buttons & 128 != 0 { pranks.cancel() }
        clean(pt,active:hold && !down && !inspect && !menu)
        let free = !followHim && !followHer && pair.meeting == nil && pair.requested == nil
            && (!him || cal.action == nil && cal.antic == nil) && cleaning == nil
            && (!her || pair.herMotion.action == nil && pair.herMotion.antic == nil)
        let flight = pranks.step(now:now,frame:frame,scale:1,top:frame.height,pointer:pt,
            paused:reduced || menu || cleaning != nil,free:free,showDuck:duck,showCats:him,showHer:both,
            showFish:betta,duck:&bird,fish:&fish,wander:&walk,partner:&pair.herWalk)
        sound = -1
        if duck {
            let closed = !bird.quacking
            bird.step(now:now,frame:frame,scale:1,pointer:pt,touched:hold,
                caldas:him ? cal.feet : her ? pair.herMotion.feet : nil,
                amelia:both ? pair.herMotion.feet : nil, fish:betta ? fish.center : nil,
                canChase:free && pranks.game == nil,reduced:reduced,finSpread:fish.pose.spread,
                kittenSleeping:(him && walk.sleeping) || (her && pair.herWalk.sleeping),errand:flight)
            if closed && bird.quacking && flags & 16 != 0 { sound = 2 }
        }
        let hers = pair.herMotion.feet
        let hd = hypot(pt.x-cal.feet.x, pt.y-cal.feet.y-53)
        let sd = hypot(pt.x-hers.x,pt.y-hers.y-49)
        let touch = cleaning == nil && !menu && frame.contains(pt)
        let bothFollow = followHim && followHer
        let chooseHer = her && touch && (followHer ? !followHim || sd < hd :
            !pair.herWalk.inFlight && sd < 74 && (!him || sd < hd))
        let pet = hold && touch && (bothFollow || !chooseHer && (followHim || hd<94 || inspect))
        let tap = down && touch && !chooseHer && (followHim || hd<94)
        let game = pranks.game
        var plans = pranks.plans ?? Invitations()
        if game == nil && both && !reduced {
            plans = pair.plan(now:now,frame:frame,scale:1,ledges:ledges,pointer:pt,cat:cal,walk:walk,
                fish:betta ? fish : nil, petHim:pet,petHer:chooseHer && hold,
                unavailable:followHim || followHer || tap || down && chooseHer || cleaning != nil || duck && bird.chasing,
                midnight:buttons & 256 != 0)
        }
        if game == nil && duck && bird.chasing && !reduced && !pet && !tap && !followHim && !followHer {
            let floor = Perch.floor(frame,1)
            plans.scale = 1
            plans.roaming = true
            plans.duckFriend = bird.feet
            plans.duckInterest = Float(bird.greeting)
            plans.duckSleep = !bird.sayingHello
            if him { plans.his = bird.escape(for:cal.feet,other:her ? hers : nil,floor:floor) }
            if her { plans.hers = bird.escape(for:hers,other:him ? cal.feet : nil,floor:floor) }
        }
        if him {
            cal.allowsMoreMesses = marks.count < 12
            if !followHim && plans.his == nil && !pet && !tap && !reduced && cal.action == nil && cal.antic == nil {
                walk.notice(cal.encounter, now: now)
            }
            let route = followHim ? nil : walk.update(frame:frame,scale:1,ledges:ledges,now:now,
                busy:cal.action != nil || cal.antic != nil,touching:pet || tap,reduced:reduced,meeting:plans.his)
            cal.update(pointer:pt,frame:frame,scale:1,time:now,reduced:reduced,down:tap,hold:pet,
                inspect:inspect,route:route,pairedFollow:bothFollow,pointerGame:game != nil,
                gesture:game?.gesture(her:false) ?? plans.gesture(forHer:false,at:cal.feet))
        }
        if her {
            let route = followHer ? nil : pair.herWalk.update(frame:frame,scale:1,ledges:ledges,now:now,
                busy:pair.herMotion.action != nil || pair.herMotion.antic != nil && plans.hers == nil,
                touching:chooseHer && (hold || down),reduced:reduced,meeting:plans.hers)
            pair.herMotion.allowsMoreMesses = false
            pair.herMotion.update(pointer:pt,frame:frame,scale:1,time:now,reduced:reduced,down:chooseHer && down,
                hold:(chooseHer || bothFollow) && hold,inspect:inspect,route:route,pairedFollow:bothFollow,
                pointerGame:game != nil,gesture:game?.gesture(her:true) ?? plans.gesture(forHer:true,at:hers))
            if both { plans.resolve(&cal,&pair.herMotion) }
        }
        if betta {
            let seen = fish.step(now:now,frame:frame,scale:1,pointer:pt,
                cat:him ? cal : her ? pair.herMotion : nil, companion:both ? pair.herMotion : nil,
                duck:duck && bird.swimmingAfterFish ? CGPoint(x:bird.feet.x,y:bird.feet.y+52) : nil,
                friend:duck && bird.playingWithFish ? bird.feet : nil,reduced:reduced)
            cal.encounter = seen
            let delta = SIMD2<Float>(Float(fish.center.x-hers.x),Float(fish.center.y-hers.y))
            pair.herMotion.encounter = length(delta) < 267 && !reduced
                ? Encounter(offset:delta+fish.pose.snout,rush:fish.pose.effort,display:fish.pose.spread,curious:fish.courting) : nil
        } else { cal.encounter = nil; pair.herMotion.encounter = nil }
        if flags & 8 != 0 {
            for cat in [him ? cal : nil,her ? pair.herMotion : nil].compactMap({$0}) {
                if (cat.state == .petting || cat.action == .pet) && now > nextPurr {
                    sound = 0; nextPurr = now + 4
                } else if (cat.state == .doubleTap || cat.action == .highFive || cat.action == .snack) && now > nextChirp {
                    sound = 1; nextChirp = now + 5
                }
            }
        }
        pranks.render(now:now,top:frame.height,duck:bird,fish:fish,his:cal,hers:pair.herMotion)
        calPose = cal.pose
        if him && lastMark != cal.playID, let (kind,offset) = Mess.deposit(cal) {
            lastMark = cal.playID
            var mark = Mark(kind:kind,center:CGPoint(x:cal.feet.x+offset.x,y:cal.feet.y+offset.y),scale:1)
            mark.fit(in:frame)
            if let i = marks.lastIndex(where: { $0.kind==kind && $0.touches(mark.center) }) { marks[i] = mark }
            else {
                if marks.count >= 24 { marks.removeFirst(); focus = nil; cleaning = nil }
                marks.append(mark)
            }
        }
        if lastMark == cal.playID { calPose.trails = .zero; calPose.pile = 0 }
        let his = cal.feet, herFeet = pair.herMotion.feet
        duet = both && plans.shared?.shareCanvas == true && abs(herFeet.x-his.x)<100 && abs(herFeet.y-his.y)<1
        for (i,position) in [his,herFeet,bird.feet,fish.center].enumerated() {
            input[i*2] = position.x
            input[i*2+1] = position.y
        }
        input[8] = duet ? 1 : 0
        input[9] = Double(sound)
        input[10] = Double(pranks.warp?.x ?? -1)
        input[11] = Double(pranks.warp?.y ?? -1)
        input[12] = Double(marks.count + pranks.effects.count)
        input[13] = Double(ledges.count)
        input[14] = plans.shared?.behind == true ? 1 : 0
        input[15] = Double((cal.state == .asleep ? 1 : 0) | (pair.herMotion.state == .asleep ? 2 : 0)
                          | (bird.quiet ? 4 : 0) | (fish.settled ? 8 : 0))
    }
}
