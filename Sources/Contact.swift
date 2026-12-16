import Foundation

private func pulse(_ t: Double, _ rise: Double, _ hold: Double, _ fall: Double) -> Double {
    ease(t/rise)-ease((t-rise-hold)/fall)
}

// Gesture coordinates are relative to the dial radius, with y pointing down.
struct Contact {
    enum Reaction { case stroke, shy }
    private var t=0.0
    private var anchor:Double?
    private var direction=0.0, lastMove = -10.0, lastHair = -10.0
    private var hairStart = -10.0, lastStroke = -10.0, glance = -10.0
    private var fix:CGPoint?
    private var contactStart=0.0, exited=0.0, glanceSign=1.0
    private var latched=false, attention=0.0, anticipation=0.0
    private var effectStart = -10.0
    private var dismissed=false
    private var strokes=0
    private(set) var reaction:Reaction?
    private var eyeTime=0.0
    private var hair=false, eyes=false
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
                glanceSign=p.x>0 ? -1:1
                begin(.shy)
            }
        } else {fix=p;contactStart=t;eyeTime=0}
    }
    mutating func advance(_ dt:Double, pointer:CGPoint?, follow:Bool) {
        t+=dt
        let p=pointer.flatMap {Power.contains($0) ? $0:nil}
        hair=p.map(Self.isHair) ?? false
        eyes=follow && (p.map(Self.isEyes) ?? false)
        if !active {
            if reaction != nil {reaction=nil;glance = -10;lastHair = -10}
            petting(p)
            if !active {eyeContact(p,dt:dt)}
        } else {
            exited=eyes ? 0 : exited+dt
            if exited>0.12 {latched=false}
        }
        let target=ease((eyeTime-0.6)/2.8)
        anticipation=max(target,anticipation*exp(-dt*10))
        let focus = ((eyes && !latched) || strokes>0 || (active && age<2.6)) ? 1.0:0.0
        attention+=(focus-attention)*(1-exp(-dt*(focus>attention ? 6:4)))
    }

    func blink(_ idle:Double) -> Double {
        guard active else {return idle}
        let base=idle*(1-pulse(age,0.17,1.81,0.6))
        let close=reaction == .stroke ? pulse(age-0.43,0.21,0.57,0.46) : pulse(age-0.02,0.088,0.032,0.15)
        return max(base,close)
    }

    func pose(_ base:Performance, sleepy:Double) -> Performance {
        guard active || attention>1e-7 || t-glance<1.61 else {return base}
        var f=base
        func mix(_ a:Mix,_ b:Mix,_ k:Double)->Mix {a*(1-k)+b*k}
        func look(_ x:Double,_ y:Double)->Mix {
            let k=x/12
            return Mood.calm.unit+(Mood.unimpressed.unit-Mood.calm.unit)*k+(Mood.pleased.unit-Mood.calm.unit)*(y+k)
        }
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
            return f
        }
        let a=age
        let light=pulse(a,0.44,0.67,0.81)
        f.lamp=mix(f.lamp,Mood.question.unit,light)
        if reaction == .stroke {
            let soften=pulse(a-0.08,0.55,1.0,1.05)
            let smile=pulse(a,0.64,1.31,1.14)
            f.eyebrows=mix(f.eyebrows,Mood.pleased.unit,soften)
            f.lids=mix(f.lids,Mood.pleased.unit,smile)
            f.lids=mix(f.lids,Mood.sleep.unit,0.54*soften)
            f.gaze=mix(f.gaze,look(0,-2),soften)
            f.mouth=mix(f.mouth,Mood.pleased.unit,smile)
        } else {
            let aside=pulse(a-0.12,0.23,1.03,0.35)
            let curious=0.34*(1-ease(a/0.6))+0.57*pulse(a-1.36,0.32,0.28,0.63)
            f.eyebrows=mix(f.eyebrows,Mood.question.unit,curious)
            f.gaze=mix(f.gaze,look(glanceSign*11.2,3.1),aside)
            f.lids=mix(f.lids,Mood.unimpressed.unit,0.35*aside)
            f.mouth=mix(f.mouth,Mood.pleased.unit,0.19*(1-ease(a/0.55))+0.77*pulse(a-1.28,0.62,0.42,0.96))
        }
        return f
    }
}
