import Foundation

// Saved starting states for an offline demo. No defaults are read or written.
enum SceneTake:Int,CaseIterable {
    case gaze, caught, ask, strokes, nap, alive
    var name:String { ["对视","偷看被发现","主动求摸摸","连续摸头","装睡","觉醒"][rawValue] }
    var duration:Double { [9.6,6.2,7.6,13.8,7.1,12.2][rawValue] }
    var initial:Int { [37,42,65,71,89,97][rawValue] }
    var target:Personality.Beat? { [nil,.watching,.asking,nil,.nap,nil][rawValue] }
    func makePet()->Companion {
        for seed in 1...128 {
            var pet=Companion(on:true,seed:UInt64(seed),score:initial)
            if let goal=target {
                if pet.personality.idleChoice != goal {continue}
                pet.skipIdleWait()
            }
            return pet
        }
        preconditionFailure("No eligible idle gesture")
    }
    func point(_ t:Double)->CGPoint {
        let home=pt(1.68,0.61)
        var path:[(Double,CGPoint)]=[(0,home)]
        switch self {
        case .gaze:
            path += [(1.52,home),(2.21,pt(0.04,-0.04)),(7.85,pt(0.04,-0.04)),(8.59,home)]
        case .caught,.nap:
            let a=self == .nap ? 2.69:1.98
            path += [(a,home),(a+0.59,pt(0.62,0.1)),(a+1.52,pt(0.62,0.1)),(a+2.29,home)]
        case .ask,.strokes,.alive:
            let start=self == .ask ? 2.21:0.57
            for i in 0..<(self == .strokes ? 4:1) {
                let a=start+Double(i)*3.02
                path += [(a,home),(a+0.52,pt(0.32,-0.53)),(a+0.93,pt(-0.32,-0.59)),
                         (a+1.36,pt(0.32,-0.51)),(a+1.77,pt(-0.32,-0.54)),(a+2.39,home)]
            }
        }
        for (a,b) in zip(path,path.dropFirst()) where t<=b.0 {
            let u=ease((t-a.0)/(b.0-a.0))
            return pt(a.1.x+(b.1.x-a.1.x)*u,a.1.y+(b.1.y-a.1.y)*u)
        }
        return home
    }
}
