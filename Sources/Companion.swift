import AppKit

// Power and attention are independent from the selected expression.
// Actions interrupt from the current pose, including during shutdown.
struct Companion {
    private(set) var power: Power
    private var from = Performance(.calm)
    private var age = 2.0
    private(set) var selected: Mood?
    private(set) var demoTime: Double?
    private var attention = 0.0
    private var previousLamp = Mood.calm.unit
    private var lampAge = 1.0
    private(set) var tint: Mode?
    private(set) var colorTime: Double?
    private var tintBeforeDemo: Mode?

    init(on: Bool = false, tint: Mode? = nil) {
        power = Power(on:on)
        self.tint = tint
    }

    var wake: WakeState { power.state }
    var on: Bool { power.on }
    var mood: Mood { demoTime.map(Reel.caption) ?? selected ?? .calm }

    private var acting: Performance {
        if let t = demoTime, t >= 0 { return Reel.pose(t) }
        return from.moving(to:selected ?? .calm, seconds:age)
    }

    private var lamp: Mix {
        let original = acting.lamp
        var target = Mood.calm.unit*(1-wake.awake) + original*wake.awake
        if let tint {
            let tone: Mood = tint == .yellow ? .focus : tint == .red ? .startled : .calm
            target = tone.unit
        }
        let k = ease(lampAge/0.42)
        return previousLamp*(1-k)+target*k
    }

    var frame: Performance {
        var f = acting
        let base = wake.expression
        let natural = selected == nil && demoTime == nil
        let blend = wake.awake
        let idle = natural ? ease(age/1.1) : 0
        // Reuse the preview's subtle smile, blink and independent glances only at rest.
        func layer(_ pose: Mix, _ rest: Mix) -> Mix {
            pose*(blend*(1-idle)) + rest*(1-blend*(1-idle))
        }
        f.lids = layer(f.lids,base.lids)
        f.eyebrows = layer(f.eyebrows,base.eyebrows)
        f.mouth = layer(f.mouth,base.mouth)
        // A gaze is affine. Override its direction instead of adding two offsets.
        let tracking = max(attention,idle)
        let mix = 1 - blend*(1-tracking)
        f.gaze = f.gaze*(1-mix)+base.gaze*mix
        f.lamp = lamp
        return f
    }

    mutating func toggle() {
        power.tap()
        if !on { choose(nil) }
    }

    mutating func choose(_ mood: Mood?) {
        let old = wake.progress == 1 ? frame : acting
        if mood != nil && !on { power.tap() }
        let oldLamp = acting.lamp
        from = old
        // Preserve the unmodified lamp channel even when a manual tint is active.
        from.lamp = oldLamp
        selected = mood
        age = 0
        demoTime = nil
    }

    mutating func showAll() {
        if !on { power.tap() }
        setTint(nil)
        choose(.calm)
        // Enter from the current pose before starting the seven-pose timeline.
        demoTime = -1.5
    }

    mutating func setTint(_ value: Mode?) {
        previousLamp = lamp
        tint = value
        lampAge = 0
        colorTime = nil
    }
    mutating func colors() {
        if colorTime != nil { setTint(tintBeforeDemo); return }
        tintBeforeDemo = tint
        setTint(.ice)
        colorTime = 0
    }
    mutating func advance(_ dt: Double, cursor: CGPoint?) {
        power.step(dt, pointer:cursor)
        attention += ((power.aim == nil ? 0.0 : 1.0)-attention)*(1-exp(-16*dt))
        lampAge += dt
        if let t = colorTime {
            let next = t+dt
            if next >= 9 { setTint(tintBeforeDemo) }
            else {
                if Int(next/3) != Int(t/3) { setTint(Mode(rawValue:Int(next/3))) }
                colorTime = next
            }
        }
        if wake.progress == 1 || !on {
            age += dt
            if let t = demoTime {
                if t+dt >= Reel.length { choose(nil) }
                else { demoTime = t+dt }
            }
        }
    }
}

final class CompanionArt {
    private let art = WakeArt(textureSize:512)
    func draw(_ c:CGContext, center:CGPoint, size:Double, pet:Companion) {
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-2),blur:5,color:CGColor(gray:0,alpha:0.33))
        c.setFillColor(inkColor(0x121E36))
        c.fillEllipse(in:CGRect(x:Double(center.x)-size/2+1,y:Double(center.y)-size/2+1,width:size-2,height:size-2))
        c.restoreGState()
        art.draw(c,center:center,size:size,state:pet.wake,pose:pet.frame)
    }
}
