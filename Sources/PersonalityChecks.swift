import Foundation

func verifyPersonality() {
    for hz in [30,60,120] {
        let dt=1/Double(hz)
        for scene in SceneTake.allCases {
            var pet=scene.makePet()
            var heard=Set<String>()
            var wink=false, milestone=false
            var changes=[Int]()
            for i in 0..<Int(scene.duration*Double(hz)) {
                let p=scene.point(Double(i)*dt)
                let old=pet.personality.score
                pet.advance(dt,cursor:Power.contains(p) ? p:nil)
                if old != pet.personality.score {changes.append(pet.personality.score-old)}
                if let m=Message(pet) {
                    switch m.kind {
                    case .speech(let text,_): heard.insert(text)
                    case .awakening:milestone=true
                    case .instability:break
                    }
                }
                let state=pet.wake
                if state.blink>0.95 && (state.otherBlink ?? 1)<0.2 {wink=true}
                for v in [pet.frame.lids,pet.frame.eyebrows,pet.frame.mouth,pet.frame.lamp] {
                    precondition(v.min() >= -1e-8 && abs(v.sum()-1)<1e-8)
                }
            }
            let expected:[[Int]]=[[5],[],[3],[3,2,1,1],[2],[3]]
            precondition(changes == expected[scene.rawValue],"\(scene) gains \(changes)")
            precondition(heard.count == (scene == .gaze ? 0:1),"\(scene) lines \(heard)")
            precondition(milestone == (scene == .alive) && wink == (scene == .nap))
            if scene == .alive {
                let saved=pet.personality.score
                pet=Companion(on:true,seed:11,score:saved)
                for i in 0..<6*hz {
                    pet.advance(dt,cursor:scene.point(Double(i)*dt))
                    precondition(pet.personality.beat != .awakened && pet.personality.score==100)
                }
            }
        }
        print(hz,"Hz: six interactions, dialogue cooldown, diminishing gains and one-time awakening passed")
    }
    // The real, unshortened idle interval and all unlock boundaries.
    for (score,choices) in [(0,0),(19,0),(39,0),(40,1),(59,1),(60,2),(79,2),(80,3),(100,3)] {
        var pool=Set<Personality.Beat>()
        for seed in 1...64 {
            if let pick=Personality(score:score,seed:UInt64(seed)).idleChoice {pool.insert(pick)}
        }
        precondition(pool.count==choices)
    }
    var pet=Companion(on:true,seed:19,score:100)
    var seen=false
    for _ in 0..<3600 {
        pet.advance(1/60,cursor:nil)
        if pet.personality.beat != .resting {seen=true}
        precondition(pet.personality.score==100 && Message(pet)==nil)
    }
    precondition(seen)
    pet.choose(.sleep)
    for _ in 0..<600 {pet.advance(1/60,cursor:pt(0,-0.04))}
    precondition(pet.frame.lightStrength==Mood.sleep.strength && pet.personality.beat == .resting)
    pet.toggle()
    for _ in 0..<300 {pet.advance(1/60,cursor:pt(0,-0.04))}
    precondition(pet.personality.score==100 && Message(pet)==nil)
    var wake=Companion(on:true,seed:5)
    wake.showDoze()
    for _ in 0..<480 {wake.advance(1/60,cursor:nil)}
    for _ in 0..<120 {wake.advance(1/60,cursor:pt(0.8,0.0),follow:false)}
    precondition(wake.personality.score==2 && Message(wake) != nil)
    wake.cancelInput()
    precondition(Message(wake)==nil)
    print("Unlocks, ordinary idle timing, preserved progress, wake and dismissal passed")
}
