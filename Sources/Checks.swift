import Foundation
func verifyPet() {
    for hz in [60,120] {
        let dt=1/Double(hz)
        var pet=Companion()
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
