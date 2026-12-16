import Foundation

// One random stream per pet. Tests and offline renders can replay a seed.
private struct Stream {
    var state:UInt64
    mutating func unit()->Double {
        state &+= 0x9E3779B97F4A7C15
        var z=state
        z=(z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z=(z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Double((z ^ (z >> 31)) >> 11) * 0x1p-53
    }
    mutating func draw(_ a:Double,_ b:Double)->Double { a+(b-a)*unit() }
}
private struct Gesture {
    var start = -100.0, rise = 0.3, hold = 0.5, fall = 0.3
    var end:Double {start+rise+hold+fall}
    func sample(_ t:Double)->Double {
        ease((t-start)/rise)-ease((t-start-rise-hold)/fall)
    }
}

struct Idle {
    private var rng:Stream
    private var t=0.0, rest=0.0, limit=0.0
    private var previousPointer:CGPoint?
    private var nextBlink=0.0, nextLook=0.0, nextFace=0.0
    private var blink=Gesture(), second=Gesture()
    private var gaze=Gesture(), face=Gesture(), recognition=Gesture()
    private var glanceX=0.0, glanceY=0.0, curiosity=0.0
    private var thinking=false, emphasis=0.0, repeats=0, right=false
    private var nextNap=Double.infinity, nap=Gesture()
    private var fatigue=0.0, eyeX=0.0, eyeY=0.0, browLift=0.0
    private var lidHeavy=0.0
    private(set) var blinkWeight=0.0
    private var lastPair = -30.0
    private(set) var output=Performance(.calm)
    var sleepy:Double {fatigue}
    var dozing:Double {lidHeavy}
    var delay:Double {limit}
    init(seed:UInt64 = .random(in:0...UInt64.max)) {
        rng=Stream(state:seed)
        limit=rng.draw(180,300)
        nextBlink=rng.draw(1.05,2.6)
        nextLook=rng.draw(2.8,5.0)
        nextFace=rng.draw(0.48,2.4)
    }

    // Skip just the inactivity wait; all facial animation still runs at 1×.
    mutating func skipWait() {
        rest=0
        limit=1.1
        previousPointer=nil
        nextNap = .infinity
        nextLook=t+4.0
        nextFace=t+6.0
    }

    // Keep an in-progress blink continuous across transitions and start a fresh rest interval.
    mutating func resetRest() {
        rest=0
        limit=rng.draw(180,300)
        previousPointer=nil
        nextNap = .infinity
        nextLook=t+rng.draw(2.8,5)
        nextFace=t+rng.draw(0.48,2.4)
        gaze=Gesture()
        face=Gesture()
        recognition=Gesture()
        nap=Gesture()
        fatigue=0
        lidHeavy=0
        eyeX=0
        eyeY=0
        browLift=0
        output=Performance(.calm)
    }

    mutating func advance(_ dt:Double, pointer:CGPoint?, natural:Bool, follow:Bool) {
        t+=dt
        let p=pointer.flatMap { Power.contains($0) ? $0 : nil }
        let entered=p != nil && previousPointer == nil
        let left=p == nil && previousPointer != nil
        let moved:Bool
        if let p,let q=previousPointer {moved=hypot(p.x-q.x,p.y-q.y)>0.009}
        else {moved=false}
        if entered || moved || left {
            if rest>=limit && fatigue>0.2 && (entered || moved) {
                recognition=Gesture(start:t+0.12,rise:0.35,hold:0.34,fall:0.76)
                nextBlink=t+rng.draw(1.7,3.25)
                nextFace=t+rng.draw(2.6,5.3)
            }
            if entered || left {
                nextLook=t+rng.draw(3.1,6.2)
                gaze=Gesture()
            }
            if rest>=limit {limit=rng.draw(180,300)}
            rest=0
            nextNap = .infinity
            previousPointer=p
        } else if natural { rest+=dt }
        let watching=follow && p != nil

        // Drowsiness affects lid speed, facial muscles and both lights. It never powers off.
        let sleepyGoal=ease((rest-limit)/4.8)
        fatigue+=(sleepyGoal-fatigue)*(1-exp(-dt*(sleepyGoal<fatigue ? 8.5:4)))
        if rest>=limit && nextNap.isInfinite {
            nextNap=t+rng.draw(3.9,5.5)
            nextFace=nextNap+4
        }
        if t>=nextNap {
            nap=Gesture(start:t,rise:rng.draw(1.0,1.65),hold:rng.draw(2.6,5.5),fall:rng.draw(0.95,1.6))
            nextNap=nap.end+rng.draw(3.5,9.8)
        }
        let napGoal=rest>=limit ? nap.sample(t) : 0
        lidHeavy+=(napGoal-lidHeavy)*(1-exp(-dt*(napGoal<lidHeavy ? 9:16)))

        // The quick downstroke and slower reopening are sampled once per blink.
        if t>=nextBlink {
            let slow=1+1.35*fatigue
            blink=Gesture(start:t,rise:rng.draw(0.071,0.098)*slow,hold:rng.draw(0.017,0.040)*slow,fall:rng.draw(0.13,0.195)*slow)
            let pair=t-lastPair>10 && fatigue<0.25 && rng.unit()<0.19
            if pair {
                second=Gesture(start:blink.end+rng.draw(0.076,0.165),rise:rng.draw(0.071,0.089),hold:0.019,fall:rng.draw(0.13,0.175))
                lastPair=t
            }
            nextBlink=(pair ? second.end:blink.end)+rng.draw(2.1,5.35)
        }
        blinkWeight=max(blink.sample(t),second.sample(t))
        guard natural else {return}
        if t>=nextLook && p==nil && rest>2.7 && rest<limit {
            gaze=Gesture(start:t,rise:rng.draw(0.16,0.27),hold:rng.draw(0.48,1.42),fall:rng.draw(0.31,0.55))
            if rng.unit()<0.72 {right.toggle()}
            glanceX=(right ? 1.0 : -1.0)*rng.draw(6.6,10.2)
            glanceY=rng.draw(-3.65,2.6)
            curiosity=rng.draw(0.12,0.42)
            nextLook=gaze.end+rng.draw(3.6,7.2)
        }
        if t>=nextFace && rest<limit {
            let previous=thinking
            thinking=t<2.5 ? false : (repeats>=2 ? !previous : rng.unit()<0.40)
            repeats=previous==thinking ? repeats+1 : 1
            emphasis=thinking ? rng.draw(0.52,0.78) : rng.draw(0.36,0.76)
            face=Gesture(start:t,rise:rng.draw(0.44,0.84),hold:rng.draw(0.55,1.35),fall:rng.draw(0.73,1.22))
            nextFace=face.end+rng.draw(3.1,6.65)
        }
        let look=gaze.sample(t)*(1-fatigue)
        var gx=glanceX*look, gy=glanceY*look+fatigue*2.8
        if follow,let p {
            let scale=max(0.76,hypot(p.x,p.y))
            gx=10.56*p.x/scale
            gy=5*p.y/scale-0.88*p.x/scale
        }
        let gain=1-exp(-dt*(watching ? 19.0:16.0))
        eyeX+=(gx-eyeX)*gain
        eyeY+=(gy-eyeY)*gain
        let thought=thinking ? emphasis*face.sample(t)*(1-fatigue):0
        let pleased=max(0.49*recognition.sample(t),(thinking ? 0:emphasis*face.sample(t))*(1-fatigue))
        let lift=curiosity*gaze.sample(t-0.074)*(1-fatigue)*(1-thought)
        browLift+=(lift-browLift)*(1-exp(-20*dt))
        let raised=browLift+0.29*recognition.sample(t+0.105)
        var f=Performance(.calm)
        func mix(_ a:Mix,_ b:Mood,_ w:Double)->Mix {a*(1-w)+b.unit*w}
        f.eyebrows=mix(mix(mix(f.eyebrows,.question,raised),.focus,thought),.sleep,0.7*fatigue)
        f.mouth=mix(mix(mix(f.mouth,.pleased,pleased),.focus,thought*0.76),.sleep,fatigue*0.83)
        f.lids=mix(mix(f.lids,.pleased,pleased*0.76),.focus,thought*0.66)
        f.lids=mix(f.lids,.sleep,0.32*fatigue+(1-0.32*fatigue)*lidHeavy)
        f.lamp=mix(f.lamp,.sleep,0.52*fatigue+0.48*lidHeavy)
        let x=eyeX/12
        f.gaze += (Mood.unimpressed.unit-Mood.calm.unit)*x + (Mood.pleased.unit-Mood.calm.unit)*(eyeY+x)
        output=f
    }
}
