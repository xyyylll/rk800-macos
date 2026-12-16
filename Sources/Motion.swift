import Foundation

enum Mode: Int, CaseIterable {
    case ice = 0, yellow = 1, red = 2
    var label: String { ["冰蓝", "柠檬黄", "正红"][rawValue] }
}
struct Light {
    let angle, glow, beam, pulse: Double
}
struct Motion {
    var angle = Double.pi / 2
    var velocity = 0.0
    var elapsed = 0.0
    var sinceMove = 99.0
    var sinceTap = 99.0
    private var lastPoint: CGPoint?
    private var target: Double?
    mutating func tap() { sinceTap = 0 }
    mutating func resetTracking() { lastPoint = nil; target = nil; sinceMove = 99 }
    static func delta(_ a: Double) -> Double { atan2(sin(a), cos(a)) }

    // Screen coordinates are y-up. Integrate in seconds so refresh-rate changes
    // and the boundary between +pi and -pi never make the highlight jump.
    mutating func step(dt seconds: Double, cursor: CGPoint?, radius: Double) -> Light {
        let dt = max(0, min(seconds, 0.05))
        elapsed += dt
        sinceMove += dt
        sinceTap += dt
        if let c = cursor {
            let r = hypot(c.x, c.y)
            let moved = lastPoint.map { hypot(c.x-$0.x, c.y-$0.y) > 0.6 } ?? true
            if moved {
                if r > radius * 0.22 { target = atan2(c.y, c.x); sinceMove = 0 }
                lastPoint = c
            }
        } else if lastPoint != nil { resetTracking() }
        let tracking = target != nil && sinceMove < 2.6
        if tracking, let aim = target {
            let err = Self.delta(aim - angle)
            // Critically damped angular response with bounded speed.
            let speed = max(-9.0, min(9.0, err * 9.2))
            velocity += (speed-velocity) * (1-exp(-dt*32))
            if velocity*err > 0 && abs(velocity*dt) > abs(err) { velocity = err/max(dt,0.000001) }
        } else {
            let drift = -0.54 - 0.13 * sin(elapsed*0.93)
            velocity += (drift-velocity) * (1-exp(-dt*3.6))
        }
        angle = Self.delta(angle + velocity*dt)
        let breath = 0.5 - 0.5*cos(2 * Double.pi * elapsed / 3.9)
        let flash = (1-exp(-sinceTap*21))*exp(-sinceTap*3.3)
        return Light(angle:angle, glow:0.14+0.43*breath, beam:min(1,0.69+0.18*breath+0.12*exp(-sinceMove*1.8)), pulse:min(1,flash*1.55))
    }
}
