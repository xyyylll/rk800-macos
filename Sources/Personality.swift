import Foundation

// Only the accumulated value is stored. Idle timing, gestures and words are transient.
struct Personality {
    static let key="instability.v1"
    enum Beat { case resting, watching, caught, asking, waiting, nap, busted, waking, stroked, shy, awakened }
    private(set) var score:Int
    private(set) var beat=Beat.resting
    private(set) var age=0.0
    private(set) var output:Expression?
    private var start:Expression?
    private var now=0.0, quiet=0.0, delay=0.0
    private var previous:CGPoint?
    private var count=0, lastPet = -30.0, lastEye = -30.0, lastWake = -30.0
    private var side=1.0, talkAfter=0.0
    private var rng:UInt64
    private var nextBeat:Beat?
    private var previousBeat:Beat?
    private(set) var line=""
    private var lineAt = -30.0
    private(set) var dismissed=false
    private var wakeArmed=false
    var lineAge:Double {now-lineAt}
    var speaking:Double {wave(lineAge,0.23,2.36,0.4)}
    var hasLine:Bool {!line.isEmpty && lineAge<3.05}
    var blocksContact:Bool {beat == .awakened || beat == .nap || (beat == .busted && age<1.8)}
    var idleChoice:Beat? {nextBeat}

    init(score:Int, seed:UInt64) {
        self.score=min(100,max(0,score))
        rng=seed
        schedule()
    }
    private mutating func random()->Double {
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        return Double(rng>>11)*0x1p-53
    }
    private mutating func schedule() {
        quiet=0
        delay=23+random()*32
        var pool:[Beat]=[]
        if score>=40 {pool.append(.watching)}
        if score>=60 {pool.append(.asking)}
        if score>=80 {pool.append(.nap)}
        if pool.count>1 {pool.removeAll{$0==previousBeat}}
        nextBeat=pool.isEmpty ? nil:pool[Int(random()*Double(pool.count))]
    }
    // Offline scenes use the normal trigger path with a shorter initial wait.
    mutating func skipWait() {delay=0.65}
    mutating func dismiss() {
        dismissed=true
        line=""
        previous=nil
        quiet=0
    }
    mutating func interrupt() {
        dismiss()
        beat = .resting
        start=nil;output=nil;age=0
        wakeArmed=false
        count=0
        schedule()
    }
    private mutating func enter(_ value:Beat, from base:Expression) {
        start=output ?? base
        beat=value
        age=0
        dismissed=false
        if value == .resting {schedule()}
    }
    private mutating func say(_ text:String,after wait:Double) {
        guard now>=talkAfter else {return}
        line=text
        lineAt=now+wait
        talkAfter=now+45+random()*40
    }
    private mutating func gain(_ amount:Int, from base:Expression) {
        guard score<100 else {return}
        score=min(100,score+amount)
        if score==100 {
            enter(.awakened,from:base)
            line="我想留在这里。"
            lineAt=now+4.35
            talkAfter=now+75
        }
    }
    private mutating func wakeUp(_ base:Expression,caught:Bool) {
        enter(caught ? .busted:.waking,from:base)
        if caught {say("……我一直醒着。",after:0.62)}
        gain(now-lastWake<12 ? 1:2,from:base)
        lastWake=now
        wakeArmed=false
    }
    mutating func advance(_ dt:Double, base:Expression, pointer:CGPoint?, reaction:Contact.Reaction?,
                          sleepy:Double, enabled:Bool) {
        now+=dt;age+=dt
        let p=pointer.flatMap{ Power.contains($0) ? $0:nil }
        let entered=previous==nil && p != nil
        let moved:Bool
        if let p,let q=previous {moved=hypot(p.x-q.x,p.y-q.y)>0.009}
        else {moved=entered}
        if moved || p==nil {previous=p}
        quiet = enabled && p==nil && sleepy<0.01 && beat == .resting ? quiet+dt:0
        if sleepy>0.35 && !moved && beat == .resting {wakeArmed=true}
        if sleepy<0.03 {wakeArmed=false}
        if beat != .awakened,enabled,let reaction {
            switch reaction {
            case .stroke:
                let invited=beat == .asking
                count=now-lastPet<8 ? count+1:1
                lastPet=now
                enter(.stroked,from:base)
                if score>=60 && count%4==3 {say("我不认为这有助于完成任务。",after:0.26)}
                else if invited {say("……可以再来一次吗？",after:0.72)}
                else if score>=80 && count==1 && random()<0.15 {say("我没说要停。",after:0.75)}
                gain(max(1,4-count),from:base)
            case .shy:
                side=(p?.x ?? 0)>0 ? -1:1
                enter(.shy,from:base)
                if score>=80 && random()<0.28 {say("你也在分析我吗？",after:1.36)}
                gain(now-lastEye<12 ? 2:5,from:base)
                lastEye=now
            }
        } else {
            switch beat {
            case .resting:
                if enabled && wakeArmed && moved {wakeUp(base,caught:false)}
                else if quiet>=delay,let nextBeat {
                    previousBeat=nextBeat
                    enter(nextBeat,from:base)
                }
            case .watching:
                if enabled && entered && age>0.35 {
                    enter(.caught,from:base)
                    say("我只是在检查周围环境。",after:0.55)
                } else if age>4.5 {enter(.resting,from:base)}
            case .asking: if age>7.8 {enter(.waiting,from:base)}
            case .nap:
                if enabled && entered && age>0.5 {wakeUp(base,caught:age>1.48 && age<3.72)}
                else if age>6 {enter(.resting,from:base)}
            case .stroked: if age>3.65 {enter(.resting,from:base)}
            case .shy: if age>3.5 {enter(.resting,from:base)}
            case .caught,.busted,.waking,.waiting: if age>3.45 {enter(.resting,from:base)}
            case .awakened: if age>8.1 {enter(.resting,from:base)}
            }
        }
        if beat == .resting && age>0.49 {output=nil;start=nil}
        else {output=pose(base)}
    }
}

private func wave(_ t:Double,_ rise:Double,_ hold:Double,_ fall:Double)->Double {
    ease(t/rise)-ease((t-rise-hold)/fall)
}

struct Expression {
    var f:Performance
    var left:Double, right:Double
    var dip=0.0
    func blending(_ b:Expression,_ t:Double)->Expression {
        func mix(_ x:Mix,_ y:Mix)->Mix {x*(1-t)+y*t}
        var output=self
        output.f.lids=mix(f.lids,b.f.lids)
        output.f.gaze=mix(f.gaze,b.f.gaze)
        output.f.eyebrows=mix(f.eyebrows,b.f.eyebrows)
        output.f.mouth=mix(f.mouth,b.f.mouth)
        output.f.lamp=mix(f.lamp,b.f.lamp)
        output.f.brightness=f.lightStrength*(1-t)+b.f.lightStrength*t
        output.left=left*(1-t)+b.left*t
        output.right=right*(1-t)+b.right*t
        output.dip=dip*(1-t)+b.dip*t
        return output
    }
}

extension Personality {
    private func pose(_ base:Expression)->Expression {
        var f=base.f
        let a=age
        var l=base.left, r=base.right, dip=0.0
        func mix(_ x:Mix,_ y:Mood,_ k:Double)->Mix {x*(1-k)+y.unit*k}
        func look(_ x:Double,_ y:Double,_ w:Double=1) {
            let k=x/12
            let aim=Mood.calm.unit+(Mood.unimpressed.unit-Mood.calm.unit)*k+(Mood.pleased.unit-Mood.calm.unit)*(y+k)
            f.gaze=f.gaze*(1-w)+aim*w
        }
        func blink(_ w:Double) {l=w;r=w}
        func light(_ yellow:Double,_ intensity:Double=1) {
            f.lamp=mix(Mood.calm.unit,.question,yellow)
            f.brightness=intensity
        }
        func smile(_ amount:Double) {
            f.mouth=mix(f.mouth,.pleased,amount)
            f.lids=mix(f.lids,.pleased,amount*0.75)
        }
        switch beat {
        case .resting:break
        case .watching:
            f=Performance(.calm)
            look(10.6,-3.3,ease((a-0.16)/0.45))
            f.eyebrows=mix(f.eyebrows,.question,0.68*ease((a-0.3)/0.5))
            smile(0.37*ease((a-0.5)/0.6))
            blink(wave(a-2.4,0.08,0.04,0.2))
        case .caught:
            f=Performance(.calm)
            let surprise=wave(a,0.12,0.17,0.46)
            f.lids=mix(f.lids,.startled,surprise)
            f.mouth=mix(f.mouth,.question,surprise*0.83)
            f.eyebrows=mix(f.eyebrows,.focus,0.76*wave(a-0.34,0.32,1.36,0.66))
            look(-10,3,wave(a,0.17,0.72,0.32))
            light(wave(a-0.13,0.38,1.14,0.88))
            blink(wave(a-0.36,0.085,0.045,0.16))
            smile(0.27*wave(a-2.1,0.4,0.38,0.6))
        case .asking:
            let up=wave(a-0.25,0.32,0.57,0.36)+wave(a-2.48,0.29,0.48,0.36)+wave(a-5.04,0.28,0.45,0.35)
            look(-1.9,-6.6,up)
            f.eyebrows=mix(f.eyebrows,.question,0.46+0.48*up)
            smile(0.42+0.2*up)
            blink(wave(a-1.6,0.09,0.05,0.24)+wave(a-4.16,0.09,0.05,0.23))
        case .waiting:
            look(-9,3,wave(a,0.3,0.98,0.67))
            f.lids=mix(f.lids,.unimpressed,wave(a,0.38,0.85,0.7))
        case .nap:
            f=Performance(.calm)
            let open=wave(a-1.39,0.44,1.36,0.39)
            l=1;r=1-0.94*open
            look(9.6,-2.3)
            f.eyebrows=mix(f.eyebrows,.question,open*0.55)
            smile(0.37*open);light(0,0.39+0.31*open)
        case .busted:
            f=Performance(.calm)
            blink(1-ease((a-0.81)/0.38))
            f.eyebrows=mix(f.eyebrows,.question,0.77*wave(a-0.71,0.31,1.2,0.74))
            look(-8,2,wave(a-0.74,0.34,0.97,0.56))
            smile(0.65*ease((a-1.61)/0.72))
            light(wave(a-0.21,0.38,1,0.89),0.48+0.52*ease(a/0.8))
        case .waking:
            blink(1-ease(a/0.48));smile(0.77*wave(a-0.2,0.51,0.88,0.8))
            light(wave(a,0.42,0.51,0.8))
        case .stroked:
            light(wave(a,0.41,0.73,0.91))
            let turn=score>=60 ? (count-1)%4+1:1
            if turn==3 {
                f.lids=Mood.unimpressed.unit;f.mouth=Mood.unimpressed.unit
                f.eyebrows=mix(Mood.unimpressed.unit,.question,0.42)
                look(10.7,-1.5,wave(a-0.12,0.29,1.37,0.69))
                blink(wave(a-0.05,0.095,0.03,0.14))
            } else {
                let joy=wave(a-0.02,0.48,score>=20 ? 1.84:1.08,1.02)
                f.eyebrows=mix(f.eyebrows,.pleased,joy)
                smile(joy)
                look(0,-2,joy)
                let close=wave(a-(turn==2 ? 0.14:0.34),0.23,turn==4 ? 1.27:0.73,0.49)
                blink(close)
                if turn==2 {f.eyebrows=mix(f.eyebrows,.question,0.6*wave(a,0.18,0.24,0.48))}
            }
        case .shy:
            let away=wave(a-0.12,0.26,0.94,0.44)
            f.eyebrows=mix(f.eyebrows,.question,0.48*wave(a-1.2,0.48,0.36,0.82))
            look(side*11.4,3.1,away)
            f.lids=mix(f.lids,.unimpressed,away*0.42)
            smile(0.85*wave(a-1.3,0.66,0.48,0.93))
            blink(wave(a,0.082,0.06,0.14))
            light(wave(a,0.45,0.64,0.86))
        case .awakened:
            f=Performance(.calm)
            let bow=wave(a-0.34,1.03,1.51,1.35)
            let open=ease((a-2.77)/1.03)
            let glow=wave(a,0.45,0.34,0.58)+wave(a-1.43,0.55,0.37,0.89)
            light(glow,1-0.46*wave(a-1.98,0.72,0.18,0.94))
            dip=bow*5
            look(0,5,bow)
            blink(wave(a-0.61,0.56,1.54,1.12)+wave(a-6.3,0.13,0.04,0.2))
            f.eyebrows=mix(f.eyebrows,.question,0.52*wave(a-2.7,0.66,0.48,1.2))
            smile(0.96*ease((a-3.24)/1.26))
            f.lids=mix(f.lids,.startled,0.21*open)
        }
        let goal=Expression(f:f,left:l,right:r,dip:dip)
        guard let old=start else {return goal}
        let duration=beat == .caught || beat == .busted ? 0.155:beat == .nap ? 0.78:beat == .resting ? 0.49:0.32
        return old.blending(goal,ease(a/duration))
    }
}
