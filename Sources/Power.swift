import Foundation

// Input uses a unit circle with y pointing down. Only a tap changes power.
struct Power {
    private(set) var on: Bool
    private(set) var state: WakeState
    private(set) var aim: CGPoint?
    private var outside = 0.0

    init(on: Bool = false) {
        self.on = on
        state = WakeState(progress: on ? 1 : 0, clock: 0)
    }

    static func contains(_ p: CGPoint) -> Bool { p.x*p.x + p.y*p.y <= 1 }
    mutating func tap() {
        on.toggle()
        aim = nil
        outside = 0
    }

    mutating func step(_ dt: Double, pointer: CGPoint?) {
        state.clock = (state.clock + dt).truncatingRemainder(dividingBy: Timing.duration)
        let speed = on ? 1/Timing.rise : -1/Timing.fall
        state.progress = min(1, max(0, state.progress + dt*speed))
        aim = on ? pointer.flatMap { Self.contains($0) ? $0 : nil } : nil
        var goal = CGPoint.zero
        if let p = aim {
            // Ease into the limit before reaching the rim. No direction survives an exit.
            let scale = max(0.76, hypot(p.x,p.y))
            goal = pt(p.x/scale,p.y/scale)
            outside = 0
        } else {
            outside += dt
        }
        let gain = 1-exp(-(aim == nil ? 12.0 : 19.0)*dt)
        state.pointerX += (goal.x-state.pointerX)*gain
        state.pointerY += (goal.y-state.pointerY)*gain
        if aim == nil && outside > 0.65 {
            state.pointerX = 0
            state.pointerY = 0
        }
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
