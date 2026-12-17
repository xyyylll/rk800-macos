import Foundation
func verifyPet() {
    verifyPersonality()
    verifyContact()
    verifyCheek()
    for hz in [60,120] {
        let dt=1/Double(hz)
        verifyRest(hz:hz)
        var pet=Companion(seed:3)
        func run(_ length:Double, _ pt:CGPoint?=nil) {
            for _ in 0..<Int(length*Double(hz)) {pet.advance(dt,cursor:pt)}
        }
        run(1,pt(0.5,0))
        precondition(!pet.on)
        pet.toggle()
        run(2,pt(0.9,0.1))
        precondition(pet.frame.gaze.value{$0.gaze.x}>8)
        run(1,pt(-0.9,-0.9))
        precondition(pet.on && pet.power.aim == nil && pet.wake.pointerX==0)
        for old in Mood.allCases {
            for new in Mood.allCases {
                pet.choose(old)
                run(1.55)
                let start=pet.frame
                pet.choose(new)
                precondition(pet.frame.lids==start.lids && pet.frame.mouth==start.mouth)
                var previous=start
                for _ in 0..<2*hz {
                    pet.advance(dt,cursor:nil)
                    let f=pet.frame
                    for (v,last) in [(f.lids,previous.lids),(f.mouth,previous.mouth),(f.eyebrows,previous.eyebrows),(f.lamp,previous.lamp)] {
                        precondition(v.min() >= -1e-8 && abs(v.sum()-1)<1e-8)
                        precondition((v-last).max()*Double(hz)<7)
                    }
                    previous=f
                }
                precondition(pet.frame.lamp==new.unit && pet.frame.lids==new.unit)
            }
        }
        pet.showAll()
        var seen=Set<Int>()
        for _ in 0..<20*hz {
            pet.advance(dt,cursor:nil)
            seen.insert(pet.mood.rawValue)
        }
        precondition(seen.count==7 && pet.demoTime==nil && pet.selected==nil && pet.on)
        pet.choose(.sleep);run(2);precondition(pet.wake.face==1 && pet.on)
        pet.toggle();run(0.5);pet.toggle();run(2)
        precondition(pet.wake.progress==1 && pet.selected==nil)
        pet.toggle();run(2);precondition(!pet.on && pet.wake.serial==1 && pet.wake.face==0)
        pet.choose(.focus);run(3.5);precondition(pet.frame.lamp==Mood.focus.unit)
        print(hz,"Hz: 42 directed transitions, seven moods, gaze, interrupted power + sleep passed")
    }
}

private func verifyRest(hz:Int) {
    let dt=1/Double(hz)
    var pet=Companion(on:true,seed:3)
    func advance(_ duration:Double, _ cursor:CGPoint?=nil, follow:Bool=true) {
        for _ in 0..<Int(duration*Double(hz)) {
            pet.advance(dt,cursor:cursor,follow:follow)
        }
    }
    var samples=Set<Int>()
    for n in 1...6 {
        pet=Companion(on:true,seed:UInt64(n))
        let delay=pet.idle.delay
        samples.insert(Int(delay))
        precondition((180...300).contains(delay))
        var last=pet.frame, lastBlink=0.0, maxNap=0.0
        var smiled=false, considered=false, left=false, right=false, paired=false
        var lastClose = -10.0
        for i in 1...Int((delay+11)*Double(hz)) {
            let t=Double(i)*dt
            pet.advance(dt,cursor:nil)
            let f=pet.frame
            if t<delay {precondition(pet.idle.sleepy<1e-8)}
            maxNap=max(maxNap,pet.idle.dozing)
            for (a,b) in [(f.lids,last.lids),(f.mouth,last.mouth),(f.eyebrows,last.eyebrows),(f.lamp,last.lamp)] {
                precondition(a.min() >= -1e-9 && abs(a.sum()-1)<1e-8)
                precondition((a-b).max()*Double(hz)<10)
            }
            let blink=pet.wake.blink
            if blink>0.8 && lastBlink<=0.8 {
                if t-lastClose<0.8 {paired=true}
                lastClose=t
            }
            precondition(abs(blink-lastBlink)*Double(hz)<30)
            let x=f.gaze.value{$0.gaze.x}
            left = left || x < -5
            right = right || x > 5
            smiled = smiled || f.mouth[Mood.pleased.rawValue] > 0.3
            considered = considered || f.eyebrows[Mood.focus.rawValue] > 0.4
            last=f
            lastBlink=blink
        }
        precondition(smiled && considered && left && right && paired && maxNap>0.99)
        advance(1,pt(-0.85,0))
        precondition(pet.idle.sleepy<0.002 && pet.idle.dozing<0.002 && pet.frame.lightStrength>0.99)
        precondition(pet.frame.gaze.value{$0.gaze.x} < -10)
        advance(1,pt(0.8,0.8))
        precondition(pet.power.aim==nil && abs(pet.frame.gaze.value{$0.gaze.x})<0.002)
    }
    precondition(samples.count>1)
    pet.setTint(.yellow)
    pet.showDoze()
    advance(7.6)
    precondition(pet.natural && pet.on && pet.idle.dozing>0.94 && pet.frame.lightStrength<0.35)
    precondition(pet.frame.lamp==Mood.focus.unit)
    var interrupted=pet
    let old=interrupted.frame
    interrupted.choose(.startled)
    precondition(interrupted.frame.lids==old.lids && interrupted.frame.lightStrength==old.lightStrength)
    for _ in 0..<2*hz {interrupted.advance(dt,cursor:nil)}
    precondition(interrupted.frame.lids==Mood.startled.unit)
    advance(1,pt(0.95,0),follow:false)
    precondition(pet.frame.lightStrength>0.99 && abs(pet.frame.gaze.value{$0.gaze.x})<0.001)
    precondition(pet.idle.delay>=180)
    pet.choose(.sleep)
    advance(305)
    advance(1,pt(0.4,0.4))
    precondition(pet.frame.lids==Mood.sleep.unit && pet.idle.sleepy==0)
    pet.choose(nil)
    advance(2)
    precondition(pet.natural && pet.frame.lids[Mood.sleep.rawValue]<0.01)
    pet.showDoze()
    advance(7.6)
    pet.toggle()
    advance(2)
    precondition(!pet.on && pet.wake.serial==1 && pet.wake.face==0)
    pet.toggle()
    advance(3)
    precondition(pet.natural && pet.frame.lightStrength>0.99)
    print(hz,"Hz: randomized gestures, doze, return, manual sleep, tint and power interruptions passed")
}
