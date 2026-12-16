import Foundation

// Input uses a unit circle with y pointing down. Only a tap changes power.
struct Power {
    private(set) var on: Bool
    private(set) var state: WakeState
    private(set) var aim: CGPoint?
    private var awakeTime = 0.0
    private var still = 0.0
    private var last: CGPoint?
    private var outside = 0.0

    init(on: Bool = false) {
        self.on = on
        state = WakeState(progress: on ? 1 : 0, clock: 0)
    }

    static func contains(_ p: CGPoint) -> Bool { p.x*p.x + p.y*p.y <= 1 }
    mutating func tap() {
        on.toggle()
        aim = nil
        awakeTime = 0
        still = 0
        outside = 0
        last = nil
    }

    mutating func step(_ dt: Double, pointer: CGPoint?) {
        state.clock = (state.clock + dt).truncatingRemainder(dividingBy: Timing.duration)
        let speed = on ? 1/Timing.rise : -1/Timing.fall
        state.progress = min(1, max(0, state.progress + dt*speed))
        awakeTime = on && state.progress == 1 ? awakeTime + dt : 0
        aim = on ? pointer.flatMap { Self.contains($0) ? $0 : nil } : nil
        var goal = CGPoint.zero
        if let p = aim {
            if let q = last, hypot(q.x-p.x,q.y-p.y) < 0.012 {
                still += dt
            } else {
                last = p
                still = 0
            }
            // Ease into the limit before reaching the rim. No direction survives an exit.
            let scale = max(0.76, hypot(p.x,p.y))
            goal = pt(p.x/scale,p.y/scale)
            outside = 0
        } else {
            last = nil
            still = 0
            outside += dt
        }
        let gain = 1-exp(-(aim == nil ? 12.0 : 19.0)*dt)
        state.pointerX += (goal.x-state.pointerX)*gain
        state.pointerY += (goal.y-state.pointerY)*gain
        if aim == nil && outside > 0.65 {
            state.pointerX = 0
            state.pointerY = 0
        }

        // A blink and an occasional independent glance keep a stationary face alive.
        let t = awakeTime.truncatingRemainder(dividingBy: 17.6)
        func pulse(_ start: Double, _ rise: Double, _ hold: Double, _ fall: Double) -> Double {
            ease((t-start)/rise) - ease((t-start-rise-hold)/fall)
        }
        let blink = [2.46, 6.72, 10.08, 14.92].map { pulse($0,0.089,0.032,0.168) }.max()!
        state.blink = max(blink, state.blink*exp(-30*dt))
        let rest = aim == nil ? outside : still
        let look = ease((rest-3)/0.6) * pulse(7.35,0.34,0.53,0.48)
        state.look += (look-state.look)*(1-exp(-16*dt))
        let smile = 0.65*pulse(0.27,0.70,1.08,1.65) + 0.28*pulse(11.33,0.83,1.02,1.53)
        state.smile += (smile-state.smile)*(1-exp(-8*dt))
    }
}

struct Press {
    let start: CGPoint
    let origin: CGPoint
    let time: Double
    private(set) var moved = false

    mutating func update(_ p: CGPoint) -> CGPoint? {
        let dx = p.x-start.x, dy = p.y-start.y
        moved = moved || hypot(dx,dy) >= 4
        return moved ? pt(origin.x+dx,origin.y+dy) : nil
    }
    func isTap(at end: Double, inside: Bool) -> Bool {
        inside && !moved && end-time < 0.48
    }
}
