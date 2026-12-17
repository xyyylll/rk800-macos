import Foundation

private func pulse(_ t: Double, _ rise: Double, _ hold: Double, _ fall: Double) -> Double {
    ease(t/rise)-ease((t-rise-hold)/fall)
}

// 回眸: the pointer drifts in from one side, slows and settles on a cheek. While it rests
// there, the eyes leave it to look up at the person, the mouth follows a little later,
// then the eyes return to the pointer. No light, text or score. All values are a first tune.
struct CheekGlance {
    // `rest` is well under a point at every dial size, so the glance waits for a real stop.
    static let centerX=0.023, rest=0.006, settle=0.30, stale=0.6
    static let eyesRise=0.24, eyesHold=0.82, eyesFall=0.62
    static let mouthDelay=0.30, mouthRise=0.36, mouthHold=0.58, mouthFall=0.66
    static let release=0.26
    static var length:Double {mouthDelay+mouthRise+mouthHold+mouthFall}
    private var t=0.0, samples:[(t:Double,p:CGPoint)]=[]
    private var start = -100.0, cut=Double.infinity, rearm = -100.0
    private var stop:CGPoint?
    private(set) var count=0, side=0.0
    var age:Double {t-start}
    var history:Int {samples.count}
    private var fade:Double {cut.isFinite ? 1-ease((t-cut)/Self.release):1}
    var eyes:Double {pulse(age,Self.eyesRise,Self.eyesHold,Self.eyesFall)*fade}
    var smile:Double {pulse(age-Self.mouthDelay,Self.mouthRise,Self.mouthHold,Self.mouthFall)*fade}
    var active:Bool {age<Self.length && fade>0}

    // Two mirrored ellipses below the eyes, around the blush marks.
    static func side(_ p:CGPoint)->Double? {
        let dx=Double(p.x)-centerX
        let x=(abs(dx)-0.26)/0.15, y=(Double(p.y)-0.18)/0.11
        return x*x+y*y<=1 ? (dx>0 ? 1:-1) : nil
    }
    // A new move eases the glance out; a fresh approach may follow a second later.
    private mutating func interrupt() {
        guard active && cut.isInfinite else {return}
        cut=t
        rearm=min(rearm,t+1.0)
    }
    mutating func cancel() {interrupt();samples.removeAll();stop=nil}

    private func position(at time:Double)->CGPoint? {samples.last{$0.t<=time+1e-9}?.p}
    // Slow, mostly horizontal travel from the outer side that eases into the stop.
    private func approached(before still:Double, to p:CGPoint, side:Double)->Bool {
        let w=samples.filter{$0.t>=still-1.1 && $0.t<=still+1e-9}
        guard let first=w.first, still-first.t>=0.35 else {return false}
        let inward=side*Double(first.p.x-p.x), drop=abs(Double(first.p.y-p.y))
        var path=0.0, peak=0.0
        for (a,b) in zip(w,w.dropFirst()) {path+=hypot(b.p.x-a.p.x,b.p.y-a.p.y)}
        for s in w where s.t-first.t>=0.1 {
            if let q=position(at:s.t-0.1) {peak=max(peak,hypot(s.p.x-q.x,s.p.y-q.y)/0.1)}
        }
        guard inward>=0.14, drop<=1.2*inward, path>0, hypot(inward,drop)/path>=0.7 else {return false}
        guard peak>=0.2, peak<=2.4, let q=position(at:still-0.15) else {return false}
        return hypot(p.x-q.x,p.y-q.y)/0.15<=0.5*peak
    }

    mutating func advance(_ dt:Double, pointer:CGPoint?, allowed:Bool) {
        t+=dt
        // Yield at once when blocked, and forget the blocked path: no stale approach survives.
        guard let p=pointer, allowed else {cancel();return}
        samples.append((t,p))
        if let first=samples.first, first.t<t-1.6 {samples.removeAll{$0.t<t-1.6}}
        if let s=stop {
            // Rest is latched: another glance needs a fresh approach, never a longer stay.
            if hypot(p.x-s.x,p.y-s.y)>0.05 {stop=nil;interrupt()}
            return
        }
        guard !active, t>=rearm, let side=Self.side(p) else {return}
        var still=t
        for s in samples.reversed() {
            guard hypot(s.p.x-p.x,s.p.y-p.y)<=Self.rest, Self.side(s.p)==side else {break}
            still=s.t
        }
        guard t-still>=Self.settle-1e-9 else {return}
        stop=p
        guard t-still<Self.stale, approached(before:still,to:p,side:side) else {return}
        start=t;cut = .infinity;self.side=side;count+=1
        rearm=t+Self.length+1.0
    }
}

// Gesture coordinates are relative to the dial radius, with y pointing down.
struct Contact {
    enum Reaction { case stroke, shy }
    private var t=0.0
    private var anchor:Double?
    private var direction=0.0, lastMove = -10.0, lastHair = -10.0
    private var hairStart = -10.0, lastStroke = -10.0, glance = -10.0
    private var fix:CGPoint?
    private var contactStart=0.0, exited=0.0
    private var latched=false, attention=0.0, anticipation=0.0
    private var effectStart = -10.0
    private var dismissed=false
    private var strokes=0
    private(set) var reaction:Reaction?
    private var eyeTime=0.0
    private var hair=false, eyes=false
    private(set) var cheek=CheekGlance()
    var age:Double { t-effectStart }
    var notice:Double {dismissed ? 0 : pulse(age-0.57,0.27,1.84,0.56)}
    var active:Bool {reaction != nil && age<3.5}
    // Lose partial gestures on a press, drag, pause or menu. Completed reactions finish.
    mutating func cancelInput() {
        dismissed=true
        strokes=0
        anchor=nil
        direction=0
        fix=nil
        eyeTime=0
        latched=false
        exited=0
        cheek.cancel()
    }

    private static func isHair(_ p:CGPoint)->Bool {
        let x=Double(p.x), y=Double(p.y)
        return abs(x)<0.52 && y > -0.80+0.78*x*x && y < -0.37+0.67*x*x
    }
    private static func isEyes(_ p:CGPoint)->Bool {
        let x=(Double(p.x)-0.023)/0.37, y=(Double(p.y)+0.052)/0.137
        return x*x+y*y<=1
    }
    private mutating func begin(_ kind:Reaction) {
        dismissed=false
        reaction=kind
        effectStart=t
        strokes=0
        anchor=nil
        eyeTime=0
        fix=nil
        if kind == .shy {latched=true}
    }

    private mutating func petting(_ p:CGPoint?) {
        if t-lastHair>0.22 || t-lastMove>1.25 {anchor=nil;strokes=0;direction=0}
        guard let p, hair else {return}
        lastHair=t
        let x=Double(p.x)
        guard let a=anchor else {
            anchor=x;lastMove=t;hairStart=t
            return
        }
        let dx=x-a
        // Track the last extremum, not the accumulated distance of tiny jitter.
        if direction*dx>0 {anchor=x;lastMove=t;return}
        guard abs(dx)>=0.235, t-lastStroke>0.105 else {return}
        direction=dx>0 ? 1 : -1
        anchor=x;lastMove=t;lastStroke=t
        strokes+=1
        if strokes==1 {glance=t}
        if strokes>=3 && t-hairStart>=0.47 {begin(.stroke)}
    }

    private mutating func eyeContact(_ p:CGPoint?,dt:Double) {
        guard eyes, let p else {
            exited+=dt
            if exited>0.12 {latched=false;fix=nil;eyeTime=0}
            return
        }
        exited=0
        guard !latched else {return}
        if let q=fix, hypot(p.x-q.x,p.y-q.y)<0.12 {
            eyeTime=t-contactStart
            if eyeTime>=4 {
                begin(.shy)
            }
        } else {fix=p;contactStart=t;eyeTime=0}
    }
    // `mayGlance` is a gate from Companion. It is unrelated to the `glance` brow timestamp.
    mutating func advance(_ dt:Double, pointer:CGPoint?, follow:Bool, mayGlance:Bool=false) {
        t+=dt
        let p=pointer.flatMap {Power.contains($0) ? $0:nil}
        // Only a following, otherwise idle face may look away from the pointer.
        cheek.advance(dt,pointer:follow ? p:nil,allowed:mayGlance && !active && strokes==0 && attention<0.05)
        hair=p.map(Self.isHair) ?? false
        eyes=follow && (p.map(Self.isEyes) ?? false)
        if !active {
            if reaction != nil {reaction=nil;glance = -10;lastHair = -10}
            petting(p)
            if !active {eyeContact(p,dt:dt)}
        } else {
            if reaction == .stroke && age>0.93 {petting(p)}
            exited=eyes ? 0 : exited+dt
            if exited>0.12 {latched=false}
        }
        let target=ease((eyeTime-0.6)/2.8)
        anticipation=max(target,anticipation*exp(-dt*10))
        let focus = ((eyes && !latched) || strokes>0 || (active && age<2.6)) ? 1.0:0.0
        attention+=(focus-attention)*(1-exp(-dt*(focus>attention ? 6:4)))
    }

    func pose(_ base:Performance, sleepy:Double) -> Performance {
        var f=base
        func mix(_ a:Mix,_ b:Mix,_ k:Double)->Mix {a*(1-k)+b*k}
        let e=cheek.eyes, m=cheek.smile
        if e>0 || m>0 {
            // Eyes to the person, slightly raised. The aim ignores the pointer side.
            let aim=Mood.calm.unit+(Mood.pleased.unit-Mood.calm.unit)*(-3.6)
            f.gaze=mix(f.gaze,aim,e)
            f.eyebrows=mix(f.eyebrows,Mood.question.unit,0.44*e)
            f.lids=mix(f.lids,Mood.startled.unit,0.10*e)
            f.mouth=mix(f.mouth,Mood.pleased.unit,0.62*m)
            f.lids=mix(f.lids,Mood.pleased.unit,0.24*m)
        }
        guard active || attention>1e-7 || t-glance<1.61 else {return f}
        let focus=attention*(1-sleepy)
        f.lids=mix(f.lids,Mood.calm.unit,focus)
        f.mouth=mix(f.mouth,Mood.calm.unit,focus)
        f.eyebrows=mix(f.eyebrows,Mood.calm.unit,focus)
        let lift=pulse(t-glance,0.25,0.76,0.6)
        f.eyebrows=mix(f.eyebrows,Mood.question.unit,0.84*lift)
        if !active {
            // Tiny changes during the hold keep the four seconds of eye contact alive.
            f.eyebrows=mix(f.eyebrows,Mood.question.unit,0.34*anticipation)
            f.mouth=mix(f.mouth,Mood.pleased.unit,0.19*anticipation)
        }
        return f
    }
}
