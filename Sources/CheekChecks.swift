import Foundation

// 回眸 checks. Paths are in dial units, y down. Right cheek ≈ (0.283,0.18), left ≈ (-0.237,0.18).
struct CheekTrace {
    var rows:[String]=["t,x,y,eyes,smile,gaze_x,gaze_y,mouth_pleased,brow_question,count"]
}
let cheekRight=pt(0.283,0.18), cheekLeft=pt(-0.237,0.18)

private struct Rig {
    let hz:Int
    var pet:Companion
    var time=0.0
    var cursor:CGPoint?
    var follow=true
    // Strict: 回眸 alone must not add score or show text. Off for baseline interactions.
    var strict=true
    var lastEyes=0.0
    // Frames after an interrupting choice whose gaze is also bounded.
    var watchGaze=0
    var last:Performance
    var trace:CheekTrace?
    var stopAt:Double?
    var firstTrigger:Double?, firstEyes:Double?, firstSmile:Double?
    var eyesSeries=[Double](), smileSeries=[Double](), gazeSeries=[Double]()
    var dt:Double {1/Double(hz)}
    init(hz:Int, seed:UInt64=41, trace:Bool=false) {
        self.hz=hz
        pet=Companion(on:true,seed:seed)
        last=pet.frame
        self.trace=trace ? CheekTrace():nil
    }
    var count:Int {pet.contact.cheek.count}
    var eyes:Double {pet.contact.cheek.eyes}
    var smile:Double {pet.contact.cheek.smile}
    var gazeX:Double {pet.frame.gaze.value{$0.gaze.x}}
    var gazeY:Double {pet.frame.gaze.value{$0.gaze.y}}
    mutating func step(_ p:CGPoint?) {
        cursor=p
        let score=pet.personality.score
        pet.advance(dt,cursor:p,follow:follow)
        time+=dt
        let f=pet.frame
        // Mixes stay normalized and continuous.
        for (v,o) in [(f.lids,last.lids),(f.mouth,last.mouth),(f.eyebrows,last.eyebrows),(f.lamp,last.lamp)] {
            precondition(v.min() >= -1e-8 && abs(v.sum()-1)<1e-8)
            precondition(max((v-o).max(),(o-v).max())*Double(hz)<14)
        }
        let dg=hypot(f.gaze.value{$0.gaze.x}-last.gaze.value{$0.gaze.x},f.gaze.value{$0.gaze.y}-last.gaze.value{$0.gaze.y})
        // Bound only the glance's own gaze motion; other paths keep their upstream behaviour.
        if eyes>0 || lastEyes>0 || watchGaze>0 {precondition(dg*Double(hz)<60,"glance gaze jump \(dg) hz=\(hz) t=\(time)")}
        lastEyes=eyes
        watchGaze=max(0,watchGaze-1)
        if strict {precondition(pet.personality.score==score && Message(pet)==nil,"回眸 adds no reward or text")}
        last=f
        if firstTrigger==nil && count>0 {firstTrigger=time}
        if firstEyes==nil && eyes>0.05 {firstEyes=time}
        if firstSmile==nil && smile>0.05 {firstSmile=time}
        eyesSeries.append(eyes);smileSeries.append(smile);gazeSeries.append(gazeX)
        if trace != nil {
            let s=String(format:"%.4f,%@,%@,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%d",time,
                         p.map{String(format:"%.4f",$0.x)} ?? "",p.map{String(format:"%.4f",$0.y)} ?? "",
                         eyes,smile,f.gaze.value{$0.gaze.x},f.gaze.value{$0.gaze.y},
                         f.mouth[Mood.pleased.rawValue],f.eyebrows[Mood.question.rawValue],count)
            trace!.rows.append(s)
        }
    }
    mutating func hold(_ seconds:Double,_ p:CGPoint?) {for _ in 0..<Int((seconds*Double(hz)).rounded()) {step(p)}}
    // Glide with an easing profile. `easeOut` slows into the stop; `linear` stops dead.
    mutating func glide(_ a:CGPoint,_ b:CGPoint,_ seconds:Double,easeOut:Bool=true) {
        let n=Int((seconds*Double(hz)).rounded())
        for i in 1...n {
            let u=Double(i)/Double(n)
            let k=easeOut ? 1-pow(1-u,3):u
            step(pt(a.x+(b.x-a.x)*k,a.y+(b.y-a.y)*k))
        }
        stopAt=time
    }
    mutating func approach(_ side:Double,seconds:Double=1.1) {
        let goal=side>0 ? cheekRight:cheekLeft
        let from=pt(CheekGlance.centerX+side*0.93,0.24)
        hold(0.2,nil);hold(0.3,from)
        glide(from,goal,seconds)
    }
}

// Times are relative to the frame the pointer actually stopped (end of the glide).
// Triggers and eye lift are recorded from the start of the approach, so an early fire shows as negative.
struct GlanceTiming {
    var trigger=0.0, eyesOnset=0.0, mouthOnset=0.0, eyesPeak=0.0, mouthPeak=0.0, end=0.0
    var gazeBefore=0.0, gazeAtPeak=0.0, gazeYAtPeak=0.0, gazeAfter=0.0, gazeYAfter=0.0
    var followX=0.0, followY=0.0, peakEyes=0.0, peakSmile=0.0
}

private func measure(hz:Int, side:Double, trace:Bool=false)->(GlanceTiming,[Double],[Double],CheekTrace?) {
    let goal=side>0 ? cheekRight:cheekLeft
    // Control: same stop point reached without an approach, so plain following only.
    var control=Rig(hz:hz)
    control.hold(0.5,nil);control.hold(10,goal)
    precondition(control.count==0)
    var r=Rig(hz:hz,trace:trace)
    r.approach(side)
    let stopped=r.stopAt!
    let n0=r.eyesSeries.count
    r.hold(10,goal)
    precondition(r.count==1,"one glance per stop, got \(r.count)")
    var m=GlanceTiming()
    m.trigger=r.firstTrigger!-stopped
    m.eyesOnset=r.firstEyes!-stopped
    m.mouthOnset=r.firstSmile!-stopped
    let k0=Int(((r.firstTrigger!)/r.dt).rounded())-1
    m.gazeBefore=r.gazeSeries[k0]
    let e=Array(r.eyesSeries[n0...]), s=Array(r.smileSeries[n0...])
    let ie=e.firstIndex(of:e.max()!)!, im=s.firstIndex(of:s.max()!)!
    m.peakEyes=e[ie];m.peakSmile=s[im]
    m.eyesPeak=Double(ie+1)*r.dt;m.mouthPeak=Double(im+1)*r.dt
    var lastLive=0
    for i in e.indices where e[i]>0 || s[i]>0 {lastLive=i}
    m.end=Double(lastLive+1)*r.dt
    m.gazeAfter=r.gazeX;m.gazeYAfter=r.gazeY
    m.followX=control.gazeX;m.followY=control.gazeY
    // Gaze at the eyes' first full frame.
    var probe=Rig(hz:hz);probe.approach(side)
    for _ in 0..<5*hz where probe.eyes<0.999 {probe.step(goal)}
    precondition(probe.eyes>=0.999,"no glance within 5 s")
    m.gazeAtPeak=probe.gazeX;m.gazeYAtPeak=probe.gazeY
    return (m,r.eyesSeries,r.smileSeries,r.trace)
}

func cheekTiming(hz:Int, side:Double)->GlanceTiming {measure(hz:hz,side:side).0}
func cheekTrace(hz:Int, side:Double)->CheekTrace {measure(hz:hz,side:side,trace:true).3!}

// Direct regression: same non-nil cheek point, follow on, only `allowed` toggles.
private func verifyGate(hz:Int) {
    let dt=1/Double(hz)
    var g=CheekGlance()
    let from=pt(0.953,0.24)
    for _ in 0..<Int(0.3*Double(hz)) {g.advance(dt,pointer:from,allowed:true)}
    let n=Int(1.1*Double(hz))
    for i in 1...n {
        let k=1-pow(1-Double(i)/Double(n),3)
        g.advance(dt,pointer:pt(from.x+(cheekRight.x-from.x)*k,from.y+(cheekRight.y-from.y)*k),allowed:true)
    }
    for _ in 0..<5*hz where g.count==0 {g.advance(dt,pointer:cheekRight,allowed:true)}
    precondition(g.count==1,"no glance within 5 s")
    for _ in 0..<Int(0.3*Double(hz)) {g.advance(dt,pointer:cheekRight,allowed:true)}
    precondition(g.eyes>0.9 && g.history>0)
    var previous=g.eyes
    for _ in 0..<Int(((CheekGlance.release+dt)*Double(hz)).rounded(.up)) {
        g.advance(dt,pointer:cheekRight,allowed:false)
        precondition(g.eyes<=previous+1e-12 && (previous-g.eyes)*Double(hz)<8,"fades, no snap")
        precondition(g.history==0,"blocked path is dropped")
        previous=g.eyes
    }
    precondition(g.eyes==0 && g.smile==0 && !g.active)
    for _ in 0..<Int(5*Double(hz)) {
        g.advance(dt,pointer:cheekRight,allowed:true)
        precondition(g.eyes==0 && g.count==1,"resting after unblock never fires")
    }
    // Blocked through the whole approach, unblocked on arrival: no fire.
    var h=CheekGlance()
    for _ in 0..<Int(0.3*Double(hz)) {h.advance(dt,pointer:from,allowed:false)}
    for i in 1...n {
        let k=1-pow(1-Double(i)/Double(n),3)
        h.advance(dt,pointer:pt(from.x+(cheekRight.x-from.x)*k,from.y+(cheekRight.y-from.y)*k),allowed:false)
    }
    for _ in 0..<Int(5*Double(hz)) {h.advance(dt,pointer:cheekRight,allowed:true)}
    precondition(h.count==0,"approach seen while blocked")
    // Blocked mid-approach for a few frames: only the unblocked tail counts. It is too short here.
    var j=CheekGlance()
    for _ in 0..<Int(0.3*Double(hz)) {j.advance(dt,pointer:from,allowed:true)}
    for i in 1...n {
        let k=1-pow(1-Double(i)/Double(n),3)
        let late=Double(i)/Double(n)>0.55
        j.advance(dt,pointer:pt(from.x+(cheekRight.x-from.x)*k,from.y+(cheekRight.y-from.y)*k),allowed:late)
    }
    for _ in 0..<Int(5*Double(hz)) {j.advance(dt,pointer:cheekRight,allowed:true)}
    precondition(j.count==0,"pre-block path ignored")
}

func verifyCheek() {
    // Zones mirror around the face centre and never overlap hair or eye contact.
    for i in -100...100 {
        for j in -100...100 {
            let p=pt(Double(i)/100,Double(j)/100)
            guard let s=CheekGlance.side(p) else {continue}
            let q=pt(2*CheekGlance.centerX-Double(p.x),p.y)
            precondition(CheekGlance.side(q) == -s)
            let x=(Double(p.x)-0.023)/0.37, y=(Double(p.y)+0.052)/0.137
            precondition(x*x+y*y>1,"eye overlap at \(p)")
            let hx=Double(p.x), hy=Double(p.y)
            precondition(!(abs(hx)<0.52 && hy > -0.80+0.78*hx*hx && hy < -0.37+0.67*hx*hx),"hair overlap")
        }
    }
    var timings:[Int:GlanceTiming]=[:]
    for hz in [30,60,120] {
        let dt=1/Double(hz)
        // (1) Both sides: one glance, eyes first, mouth later, then back to the pointer.
        let (r,re,rs,_)=measure(hz:hz,side:1)
        let (l,le,ls,_)=measure(hz:hz,side:-1)
        for m in [r,l] {
            // Strictly after the last moving frame. Sub-0.3 pt creep before it may count toward the settle.
            precondition(m.trigger>0,"fires only after the pointer has stopped: \(m.trigger)")
            precondition(m.trigger<=CheekGlance.settle+2*dt)
            precondition(m.eyesOnset>m.trigger && m.eyesOnset>0,"visible lift after the stop")
            precondition(m.mouthOnset-m.eyesOnset>=0.2,"eyes lead the mouth")
            precondition(m.mouthPeak-m.eyesPeak>=0.15)
            precondition(m.peakEyes>0.99 && m.peakSmile>0.99)
            precondition(abs(m.gazeAtPeak)<0.3 && m.gazeYAtPeak < -2.4,"eyes leave the pointer, up to the viewer")
            precondition(abs(m.gazeAfter-m.followX)<0.01 && abs(m.gazeYAfter-m.followY)<0.01,"back to the same follow as the control")
        }
        precondition(r.gazeBefore>3 && l.gazeBefore < -3)
        precondition(abs(r.trigger-l.trigger)<1e-9 && re.count==le.count)
        for (a,b) in zip(re,le) {precondition(abs(a-b)<1e-12)}
        for (a,b) in zip(rs,ls) {precondition(abs(a-b)<1e-12)}
        timings[hz]=r

        // (2) False triggers.
        func none(_ name:String,_ body:(inout Rig)->Void) {
            var rig=Rig(hz:hz)
            body(&rig)
            rig.hold(4,rig.cursor)
            precondition(rig.count==0,"\(hz) Hz false trigger: \(name)")
        }
        none("fast swipe through") {r in r.hold(0.3,pt(0.95,0.2));r.glide(pt(0.95,0.2),pt(-0.95,0.18),0.2,easeOut:false)}
        none("fast approach, dead stop") {r in r.hold(0.3,pt(0.95,0.2));r.glide(pt(0.95,0.2),cheekRight,0.2,easeOut:false)}
        none("fast flick that eases") {r in r.hold(0.3,pt(0.95,0.2));r.glide(pt(0.95,0.2),cheekRight,0.25)}
        none("steady slide, dead stop") {r in r.hold(0.3,pt(0.95,0.2));r.glide(pt(0.95,0.2),cheekRight,1.2,easeOut:false)}
        none("landed: appears on cheek") {r in r.hold(0.5,nil);r.hold(2,cheekLeft)}
        none("jump inside dial") {r in r.hold(1,pt(0.7,-0.6));r.hold(2,cheekRight)}
        none("from below, not a side") {r in r.hold(0.3,pt(0.29,0.9));r.glide(pt(0.29,0.9),cheekRight,1.1)}
        none("from the inner side") {r in r.hold(0.3,pt(-0.1,0.18));r.glide(pt(-0.1,0.18),pt(0.20,0.18),1.1)}
        none("edge jitter") {r in
            r.hold(0.3,pt(0.95,0.2))
            let edge=pt(CheekGlance.centerX+0.26+0.15,0.18)
            r.glide(pt(0.95,0.2),edge,1.1)
            for i in 0..<Int(4*Double(hz)) {r.step(pt(edge.x+(i%2==0 ? 0.012:-0.012),edge.y))}
        }
        none("still jitter after landing") {r in
            r.hold(0.3,nil)
            for i in 0..<Int(3*Double(hz)) {r.step(pt(cheekRight.x+0.008*sin(Double(i)),cheekRight.y))}
        }
        none("follow off") {r in r.follow=false;r.approach(1)}
        none("manual mood") {r in r.pet.choose(.focus);r.hold(1.5,nil);r.approach(1)}

        // (3) Long rest and nudges never repeat. Re-entry from either side does.
        var rig=Rig(hz:hz)
        rig.approach(1);rig.hold(12,cheekRight)
        precondition(rig.count==1)
        rig.glide(cheekRight,pt(0.36,0.2),0.4);rig.glide(pt(0.36,0.2),cheekRight,0.6);rig.hold(3,cheekRight)
        precondition(rig.count==1,"nudge must not repeat")
        rig.glide(cheekRight,pt(0.95,0.24),0.5);rig.hold(0.6,pt(0.95,0.24))
        rig.glide(pt(0.95,0.24),cheekRight,1.1);rig.hold(3,cheekRight)
        precondition(rig.count==2,"re-entry after leaving")
        rig.glide(cheekRight,pt(-0.9,0.24),0.9);rig.hold(0.6,pt(-0.9,0.24))
        rig.glide(pt(-0.9,0.24),cheekLeft,1.1);rig.hold(3,cheekLeft)
        precondition(rig.count==3 && rig.pet.contact.cheek.side == -1)

        // (4) Cancel: a new move, a press, a mood, power off. Each eases out from the current pose.
        func midway(_ seconds:Double=0.5)->Rig {
            var r=Rig(hz:hz);r.approach(1)
            for _ in 0..<5*hz where r.count==0 {r.step(cheekRight)}
            precondition(r.count==1,"no glance within 5 s")
            r.hold(seconds,cheekRight)
            precondition(r.eyes>0.9)
            return r
        }
        var moved=midway()
        moved.glide(cheekRight,pt(0.5,-0.45),0.3)
        precondition(moved.eyes==0 && moved.smile==0 && !moved.pet.contact.cheek.active)
        moved.hold(0.5,pt(0.5,-0.45))
        precondition(moved.gazeX>5,"follows the pointer again")
        var pressed=midway()
        pressed.pet.cancelInput()
        pressed.hold(CheekGlance.release+dt,cheekRight)
        precondition(pressed.eyes==0 && pressed.count==1)
        pressed.hold(3,cheekRight)
        precondition(pressed.count==1,"press then rest must not retrigger")
        var chosen=midway()
        let before=chosen.pet.frame
        chosen.pet.choose(.pleased)
        precondition(chosen.pet.frame.mouth==before.mouth && chosen.pet.frame.lids==before.lids)
        precondition(chosen.pet.frame.gaze==before.gaze,"gaze starts from the visible glance")
        chosen.watchGaze=Int(0.4*Double(hz))
        chosen.hold(3,cheekRight)
        precondition(chosen.count==0 && chosen.pet.frame.mouth==Mood.pleased.unit)
        precondition(abs(chosen.gazeX-10.56*Double(cheekRight.x)/0.76)<0.05,"live follow after the bridge")
        var off=midway()
        let offBefore=off.pet.frame.gaze
        off.pet.toggle()
        precondition(off.pet.frame.gaze==offBefore)
        off.watchGaze=Int(0.4*Double(hz))
        off.hold(3,cheekRight)
        precondition(!off.pet.on && off.count==0)

        // (5) Gate lost midway yields at once; a path seen while blocked cannot fire later.
        verifyGate(hz:hz)
        var blocked=Rig(hz:hz)
        blocked.hold(0.3,pt(0.95,0.24))
        blocked.follow=false
        blocked.glide(pt(0.95,0.24),cheekRight,1.1)
        blocked.hold(0.1,cheekRight)
        blocked.follow=true
        blocked.hold(4,cheekRight)
        precondition(blocked.count==0,"approach made while blocked")
        // Blocked by an existing interaction mid-approach: eye contact attention.
        var eyed=Rig(hz:hz)
        eyed.hold(0.3,nil);eyed.hold(1.0,pt(0.1,-0.04))
        eyed.glide(pt(0.1,-0.04),pt(0.6,0.2),0.3);eyed.glide(pt(0.6,0.2),cheekRight,0.9)
        eyed.hold(3,cheekRight)
        precondition(eyed.count==0,"no glance while eye-contact attention fades")

        // (6) Existing interactions keep priority and still fire.
        var shy=Rig(hz:hz);shy.strict=false
        var shyText=false
        shy.approach(1);shy.hold(3,cheekRight)
        let shyScore=shy.pet.personality.score
        shy.glide(cheekRight,pt(0.1,-0.04),0.5)
        for _ in 0..<Int(4.6*Double(hz)) {shy.step(pt(0.1,-0.04));shyText=shyText || Message(shy.pet) != nil}
        precondition(shy.pet.contact.reaction == .shy && shy.count==1 && shy.pet.personality.score>shyScore && shyText)
        var pet=Rig(hz:hz);pet.strict=false
        var petText=false
        pet.approach(-1);pet.hold(3,cheekLeft)
        for i in 0..<2*hz {
            pet.step(pt(-0.32*cos(Double.pi*Double(i)*1.5*dt),-0.53))
            if pet.pet.contact.active {break}
        }
        let petScore=pet.pet.personality.score
        for _ in 0..<hz {pet.step(nil);petText=petText || Message(pet.pet) != nil}
        precondition(pet.pet.contact.reaction == .stroke && pet.count==1 && petScore>0 && petText)
        var dozy=Rig(hz:hz);dozy.strict=false
        dozy.pet.showDoze()
        for _ in 0..<10*hz {dozy.step(nil);if dozy.pet.idle.dozing>0.9 {break}}
        dozy.approach(1);dozy.hold(5,cheekRight)
        precondition(dozy.pet.idle.sleepy<0.001 && dozy.count==0 && dozy.pet.personality.score>0,"wake-up wins, no glance from a dozy start")
        var peek=Rig(hz:hz);peek.strict=false
        peek.pet=SceneTake.caught.makePet();peek.last=peek.pet.frame
        for _ in 0..<120*hz where peek.pet.personality.beat != .watching {peek.step(nil)}
        precondition(peek.pet.personality.beat == .watching,"no peek within 120 s")
        peek.approach(1);peek.hold(4,cheekRight)
        precondition(peek.pet.personality.beat != .watching && peek.count==0,"peek-caught keeps priority")
        print(hz,"Hz: 回眸 both sides, eyes→mouth, 12 false-trigger paths, rest/nudge/re-entry, 4 cancels, gate yield, priority passed")
    }
    let a=timings[30]!, b=timings[120]!
    precondition(abs(a.eyesOnset-b.eyesOnset)<0.07 && abs(a.mouthOnset-b.mouthOnset)<0.07)
    print("回眸 timing consistent across 30/60/120 Hz")
}
