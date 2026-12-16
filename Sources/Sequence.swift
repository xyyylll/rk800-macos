import Foundation

typealias Mix = SIMD8<Double>
func ease(_ t:Double)->Double {
    let x=max(0,min(1,t))
    return x*x*x*(10+x*(-15+6*x))
}
extension Mood {
    var unit:Mix {var w=Mix.zero;w[rawValue]=1;return w}
    // Seconds from the previous pose, with a slower close and release for sleep.
    var duration:Double { [1.04,0.85,0.76,0.94,0.58,0.89,1.45][rawValue] }
}
extension SIMD8 where Scalar == Double {
    func value(_ get:(Mood)->Double)->Double {
        var result=0.0
        for m in Mood.allCases where self[m.rawValue] != 0 {result+=self[m.rawValue]*get(m)}
        return result
    }
    func between(_ m:Mood,_ phase:Double)->Mix{
        let f=ease(phase)
        return self*(1-f)+m.unit*f
    }
}
struct Performance {
    var gaze, lids, eyebrows, mouth, lamp:Mix
    // Manual color overrides preserve the original brightness of both lights.
    var brightness:Double?
    var lightStrength:Double { brightness ?? lamp.value { $0.strength } }
    init(_ mood:Mood) {
        gaze=mood.unit;lids=gaze;eyebrows=gaze;mouth=gaze;lamp=gaze
    }
    func moving(to target:Mood,seconds:Double)->Performance {
        let waking=lids[Mood.sleep.rawValue]>0.1
        let sleeping=target == .sleep
        let surprise=target == .startled
        let length=max(target.duration,waking ? 1.04:0)
        let t=seconds/length
        var f=self
        // Gaze settles first. Lid, brow and mouth lag by different amounts.
        f.gaze=gaze.between(target,t/(sleeping ? 0.68:0.48))
        f.lids=lids.between(target,(t-(waking ? 0.13:0.035))/(sleeping ? 0.78:(surprise ? 0.51:0.67)))
        f.eyebrows=eyebrows.between(target,(t-0.07)/0.77)
        f.mouth=mouth.between(target,(t-0.16)/0.79)
        f.lamp=lamp.between(target,t)
        return f
    }
}
struct Reel {
    static let length=18.0
    static let cues:[(Double,Mood)]=[(1.20,.focus),(3.82,.question),(6.48,.pleased),
                                    (9.10,.startled),(11.0,.unimpressed),(13.42,.sleep),(16.46,.calm)]
    static func cue(_ time:Double)->(Mood,Mood,Double) {
        let t=time.truncatingRemainder(dividingBy:length)
        var prior=Mood.calm,goal=prior,age=t
        for (start,next) in cues where t>=start {
            prior=goal;goal=next;age=t-start
        }
        return (prior,goal,age)
    }
    static func pose(_ t:Double)->Performance {
        let (first,last,elapsed)=cue(t)
        return Performance(first).moving(to:last,seconds:elapsed)
    }
    static func blink(_ t:Double)->Double {
        let phase=t.truncatingRemainder(dividingBy:length)
        for onset in [0.72,3.34,6.50,10.70,13.12] {
            let z=phase-onset
            if z>=0 && z<0.28 {return ease(z/0.088)-ease((z-0.116)/0.164)}
        }
        return 0
    }
    static func caption(_ t:Double)->Mood {
        let (a,b,age)=cue(t)
        return age<b.duration*0.48 ? a:b
    }
    static func holdTime(_ m:Mood)->Double {
        m == .calm ? 0 : cues.first{$0.1==m}!.0 + m.duration
    }
}

// A switch made halfway through a gesture starts at its current geometry and light.
struct Player {
    var time=0.0, clock=0.0, speed=1.0
    var manual:Mood?
    private var origin=Performance(.calm), age=0.0, heldBlink=0.0
    var paused=false
    var pose:Performance {
        if let m=manual {return origin.moving(to:m,seconds:age)}
        return Reel.pose(time)
    }
    var blink:Double {manual==nil ? Reel.blink(time):heldBlink*(1-ease(age/0.16))}
    var title:Mood {manual ?? Reel.caption(time)}
    mutating func choose(_ m:Mood) {
        origin=pose;heldBlink=blink;age=0;manual=m;paused=false;resumeAfterHold=false
    }
    mutating func play(){
        if let m=manual {
            if age<1.5 { resumeAfterHold=true;paused=false;return }
            time=Reel.holdTime(m);manual=nil
        }
        paused=false
    }
    var resumeAfterHold=false
    mutating func advance(_ dt:Double) {
        guard !paused else {return}
        let step=max(0,dt)*speed
        clock=(clock+step).truncatingRemainder(dividingBy:Reel.length)
        if manual != nil {
            age+=step
            if resumeAfterHold && age>=1.5 {resumeAfterHold=false;play()}
        } else {time=(time+step).truncatingRemainder(dividingBy:Reel.length)}
    }
}
