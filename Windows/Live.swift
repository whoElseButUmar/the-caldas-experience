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

    var cleaned = false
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
        case 6:
            let game = Finnegan.Activity.allCases[n]
            if game == .duet { bird.request(.echo) }
            fish.request(game)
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
        let inspect = buttons & 4 != 0
        let reduced = buttons & 8 != 0
        let menu = buttons & 16 != 0
        let show = Int(input[6])
        let follow = Int(input[7])
        flags = Int(input[8])
        if bounds != frame || show != shown {
            if pair.requested == nil { pair.interrupt() }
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
        if follow & 4 != 0 && bird.trick != .imprint { bird.request(.imprint) }
        if follows & 4 != 0 && follow & 4 == 0 { bird.request(.waddle) }
        follows = follow
        if input[10] != 0 {
            if followHim { cal.scroll(Float(input[10])) }
            if followHer { pair.herMotion.scroll(Float(input[10])) }
        }
        pair.automatic = flags & 4 != 0
        pranks.effects.removeAll(keepingCapacity:true)
        pranks.warp = nil
        pranks.pointer = pt
        pranks.settings(auto:flags & 1 != 0, carry:flags & 2 != 0, bites:flags & 32 != 0)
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
                friend:duck && bird.playingWithFish ? bird.feet : nil,duckFeet:duck ? bird.feet : nil,
                reduced:reduced,followPointer:follow & 8 != 0)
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
        let still = !duet && !down && !hold
        let resting = still && !cal.brisk && cal.idle > 0.5 && cal.antic == nil && cal.action == nil ? 16 : 0
        let other = pair.herMotion
        let restingHer = still && !other.brisk && other.idle > 0.5 && other.antic == nil && other.action == nil ? 32 : 0
        // Low bits mark sleepers. The next four mark awake pets at half rate.
        let restingBird = bird.brisk ? 0 : 64
        let drifting = fish.brisk ? 0 : 128
        let asleep = (cal.state == .asleep ? 1 : 0) | (other.state == .asleep ? 2 : 0)
        let quiet = (bird.quiet ? 4 : 0) | (fish.settled ? 8 : 0)
        input[15] = Double(resting | restingHer | restingBird | drifting | asleep | quiet)
    }
}

// Fixed-layout data across the Swift/C++ boundary. Only the caller owns the
// destination. A nil destination queries the required size for a resource.
private let live = Live()

private func grid<T: GridPose>(_ type: T.Type, _ tier: Int) -> [UInt32] {
    var result = [UInt32]()
    for part in 0..<T.parts {
        let (cols, rows) = T.resolution(part, tier)
        let du = UInt32(960 / cols), dv = UInt32(960 / rows) << 10
        for y in 0..<rows {
            for x in 0..<cols {
                let a = (UInt32(part) << 20) + UInt32(y) * dv + UInt32(x) * du
                let b = a + du
                result += [a, b, a + dv, b, b + dv, a + dv]
            }
        }
    }
    for i in 0..<T.fibers(tier) {
        let a = 0x40000000 | UInt32(tier << 24) | UInt32(i << 2)
        result += [a,a+1,a+2]
    }
    return result
}

private func uniforms(_ her: Bool, _ tier: Int, _ dst: UnsafeMutableRawPointer) -> Int32 {
    let pose = her ? live.pair.herMotion.pose : live.calPose
    let bones = pose.skeleton()
    let dims = dst.assumingMemoryBound(to: Float.self)
    let w = dims[0], h = dims[1]
    let shift = live.duet ? Float(live.pair.herMotion.feet.x - live.cal.feet.x)/80 : 0
    let placement = Q(her ? shift : -shift,0,0,her ? 0.923 : 1)
    let otherRoot = Q(-placement.x,0,0,her ? 1 : 0.923)
    let other = live.duet ? (her ? live.calPose : live.pair.herMotion.pose).skeleton() : nil
    func neighbor(_ part: Part) -> Q {
        guard let other else { return .zero }
        return other[part.rawValue].columns.3 * otherRoot.w + Q(otherRoot.x,0,0,0)
    }
    let arch = 0.205 * pose.gather - 0.052 * pose.gallop + 0.023 * pose.moving
    let ridge = (bones[Part.armL.rawValue].columns.0.y - bones[Part.armR.rawValue].columns.0.y) * pose.moving * 0.71
    let lag = pose.moving * (0.049 * sin(2 * pose.phase - 1.1) + 0.134 * pose.gallop * sin(pose.phase))
    var paw = neighbor(.pawR)
    paw.w = pose.nest
    let widths: [Float] = [1.8,1.27,1.12,1]
    let values = [
        Q(pose.gaze.x,pose.gaze.y,pose.pupil,pose.lid),
        Q(3.8,2.1,0.185,1.49),
        Q(pose.wind,(1-0.74*pose.jump)*(1-pose.airborne),w,h),
        Q(max(pose.wash,max(pose.toeWash,pose.furWash)),pose.jump,pose.mouth,pose.lick),
        Q(pose.wink,pose.pile,pose.jawAngle,pose.yawn),
        Q(arch,max(0,ridge),max(0,-ridge),lag),
        Q(widths[tier],tier<2 ? 1 : 0,her ? 1 : 0,0),
        placement,neighbor(.head),neighbor(.bib),paw
    ]
    let offset = values.count*16
    values.withUnsafeBytes { dst.copyMemory(from:$0.baseAddress!,byteCount:$0.count) }
    bones.withUnsafeBytes { (dst+offset).copyMemory(from:$0.baseAddress!,byteCount:$0.count) }
    return Int32(offset + bones.count*64)
}

private func options(_ group: Int) -> [String] {
    switch group {
    case 0,1: return Play.allCases.map(\.rawValue)
    case 2,3:
        return Antic.allCases.map {
            let name = group == 3 ? $0.rawValue.replacingOccurrences(of:"His ",with:"Her ") : $0.rawValue
            return Antic.groups[Antic.allCases.firstIndex(of:$0)!/8]+"|"+name
        }
    case 4: return Routine.allCases.map { item in
        let title = Routine.groups.first { $0.1.contains(item) }!.0
        return title+"|"+item.title.replacingOccurrences(of:"Dock",with:"Taskbar")
    }
    case 5: return DuckTrick.allCases.map {
        let group = $0.group.map { $0+"|" } ?? ""
        return group + $0.rawValue.replacingOccurrences(of:"Dock",with:"Taskbar")
    }
    case 6: return ["Forage","Cruise","Drift","Swim to the Surface","Rest","Inspect the Pointer",
                    "Fan Out Fins","Visit a Kitten","Circle a Kitten","Tease a Kitten","Dart Away",
                    "Follow a Kitten","Chase a Toy","Doze","Blow Bubbles","Feed a Pellet",
                    "Swim a Figure Eight","Kiss the Pointer","Race Across the Screen","Play Peekaboo",
                    "Visit Amélia","Dance with Ducky"]
    case 7: return Prank.allCases.map { ($0.takesPointer ? "Steal the Pointer|" : "") + $0.rawValue }
    case 8,9: return ["Explore Freely","Walk Along the Taskbar","Jump onto a Window","Nap by the Taskbar"]
    case 10: return ["Stop Playing","Clean Up Everything"]
    default: return []
    }
}

@_cdecl("pet_call")
public func petCall(_ op: Int32, _ index: Int32, _ arg: Int32, _ dst: UnsafeMutableRawPointer?) -> Int32 {
    let i = Int(index), j = Int(arg)
    func emit<T>(_ values: [T]) -> Int32 {
        values.withUnsafeBytes {
            if let dst, let base = $0.baseAddress { dst.copyMemory(from: base, byteCount:$0.count) }
            return Int32($0.count)
        }
    }
    switch op {
    case 0:
        if live.model == nil { live.model = Model() }
        if i==0 { return emit(live.model!.vertices) }
        if i==1 { return emit(live.model!.elements) }
        if i==2 { return emit(live.model!.hairs) }
        live.model = nil
    case 1: return emit(i==2 ? grid(DuckPose.self,j) : grid(FinPose.self,j))
    case 2:
        live.advance(dst!.assumingMemoryBound(to: Double.self))
    case 3:
        if i<2 { return uniforms(i==1,j,dst!) }
        if i==2 { return emit([live.bird.pose]) }
        return emit([live.fish.pose])
    case 4:
        let names = options(i)
        if j<0 { return Int32(names.count) }
        if names.indices.contains(j) { return emit(Array(names[j].utf8) + [0]) }
    case 5:
        guard options(i).indices.contains(j) else { return -1 }
        live.act(i,j)
    case 6:
        var row = [Double](repeating:0,count:12)
        if i < live.marks.count {
            let m = live.marks[i]
            row[0] = Double(Mess.allCases.firstIndex(of:m.kind)!)
            row[1] = m.center.x; row[2] = m.center.y
            row[3] = Double(m.cleared); row[4] = m.progress
            if i == live.focus, let tool = live.cleaning {
                row[5] = 1; row[6] = tool.point.x; row[7] = tool.point.y
                row[8] = tool.direction; row[9] = tool.loaded ? 1 : 0; row[10] = tool.angle
            }
        } else {
            let e = live.pranks.effects[i-live.marks.count]
            row[0] = Double(e.0.rawValue + 6)
            row[1] = e.1.x; row[2] = e.1.y; row[3] = e.2; row[4] = e.3
            if e.0 == .bite || e.0 == .chip { row[5] = Double(live.pranks.biteID ?? 0) }
        }
        return emit(row)
    case 7: return emit(Array(Voice.allCases[i].wave()))
    case 8: live.pranks.cancel()
    case 9:
        if i==0 { live.pair = Company(defaults: .standard) }
        if i==1 { live.pair.interrupt() }
    default: return -1
    }
    return 0
}
