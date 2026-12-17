import AppKit

// Power and attention are independent from the selected expression.
// Actions interrupt from the current pose, including during shutdown.
struct Companion {
    private(set) var power: Power
    private(set) var idle: Idle
    private(set) var contact = Contact()
    private(set) var personality:Personality
    private var interruptedBlink = 0.0, interruptedRight=0.0, interruptedDip=0.0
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
    // Visible gaze when a choice interrupts 回眸. Plain switches never set it.
    private var glanceGaze: Mix?

    init(on: Bool = false, tint: Mode? = nil, seed: UInt64 = .random(in:0...UInt64.max), score:Int=0) {
        personality=Personality(score:score,seed:seed)
        idle = Idle(seed:seed)
        power = Power(on:on)
        self.tint = tint
    }

    var wake: WakeState {
        var state = power.state
        let pose=personality.output
        let fade=1-ease(age/0.21)
        let left=(pose?.left ?? idle.blinkWeight)+interruptedBlink*fade
        let right=(pose?.right ?? idle.blinkWeight)+interruptedRight*fade
        state.blink=min(1,max(0,left))*state.awake
        state.otherBlink=min(1,max(0,right))*state.awake
        state.dip=((pose?.dip ?? 0)+interruptedDip*fade)*state.awake
        return state
    }
    var natural: Bool { selected == nil && demoTime == nil }
    var on: Bool { power.on }
    var mood: Mood { demoTime.map(Reel.caption) ?? selected ?? .calm }

    // Mix the actual pose, including gaze and sleep, before applying the lamp override.
    private var acting: Performance {
        personality.output?.f ?? contact.pose(basePose, sleepy:idle.sleepy)
    }

    private var basePose: Performance {
        if let t = demoTime, t >= 0 { return Reel.pose(t) }
        let k = natural ? ease(age/1.1) : 0
        if k == 1 { return idle.output }
        var pose = from.moving(to:selected ?? .calm, seconds:age)
        if k > 0 {
            let rest = idle.output
            pose.lids = pose.lids*(1-k) + rest.lids*k
            pose.eyebrows = pose.eyebrows*(1-k) + rest.eyebrows*k
            pose.mouth = pose.mouth*(1-k) + rest.mouth*k
            pose.lamp = pose.lamp*(1-k) + rest.lamp*k
            pose.gaze = pose.gaze*(1-k) + rest.gaze*k
        }
        if let initial=from.brightness {
            let k=ease(age/0.6)
            pose.brightness=initial*(1-k)+pose.lamp.value{$0.strength}*k
        }
        return pose
    }

    private func lamp(for original: Mix) -> Mix {
        var target = original
        if let tint {
            let tone: Mood = tint == .yellow ? .focus : tint == .red ? .startled : .calm
            target = tone.unit
        }
        let k = ease(lampAge/0.42)
        return previousLamp*(1-k)+target*k
    }

    var frame: Performance {
        var f = acting
        let state = wake
        let opening = state.expression
        let k = state.awake
        if k < 1 {
            f.lids = f.lids*k + opening.lids*(1-k)
            f.eyebrows = f.eyebrows*k + opening.eyebrows*(1-k)
            f.mouth = f.mouth*k + opening.mouth*(1-k)
            f.lamp = f.lamp*k + Mood.calm.unit*(1-k)
        }
        // Idle already has the preview's pointer response. Other poses use the power gaze.
        let tracked = attention * (natural ? 1-ease(age/1.1) : 1)
        let gazeBlend = k*(1-tracked)
        f.gaze = f.gaze*gazeBlend + opening.gaze*(1-gazeBlend)
        if let g = glanceGaze {
            let w = ease(age/CheekGlance.release)
            f.gaze = g*(1-w) + f.gaze*w
        }
        f.brightness = k*f.lightStrength+(1-k)
        f.lamp = lamp(for:f.lamp)
        return f
    }

    mutating func toggle() {
        power.tap()
        if !on { choose(nil) }
    }

    mutating func choose(_ mood: Mood?) {
        let old = acting
        glanceGaze = contact.cheek.eyes > 0 ? frame.gaze : nil
        let previous=wake
        interruptedBlink = previous.blink-idle.blinkWeight
        interruptedRight = (previous.otherBlink ?? previous.blink)-idle.blinkWeight
        interruptedDip = previous.dip
        personality.interrupt()
        contact = Contact()
        if mood != nil && !on { power.tap() }
        from = old
        idle.resetRest()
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
        previousLamp = frame.lamp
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
    mutating func showDoze() {
        if !on { power.tap() }
        choose(nil)
        idle.skipWait()
    }
    mutating func cancelInput() { contact.cancelInput();personality.dismiss() }
    mutating func skipIdleWait() { personality.skipWait() }

    mutating func advance(_ dt: Double, cursor: CGPoint?, follow: Bool = true, allowContact: Bool = true) {
        power.step(dt, pointer:follow ? cursor : nil)
        if on && power.state.progress == 1 {
            idle.advance(dt, pointer:cursor, natural:natural, follow:follow)
            if natural && allowContact {
                let enabled=colorTime == nil
                let p=enabled && !personality.blocksContact ? cursor:nil
                let before=contact
                let calm=enabled && personality.beat == .resting && personality.output == nil
                    && idle.sleepy<0.01 && idle.dozing<0.01
                contact.advance(dt,pointer:p,follow:follow,mayGlance:calm)
                let reaction=dt>0 && contact.age==0 ? contact.reaction:nil
                let blink=idle.blinkWeight
                let base=Expression(f:(reaction == nil ? contact:before).pose(basePose,sleepy:idle.sleepy),left:blink,right:blink)
                personality.advance(dt,base:base,pointer:cursor,reaction:reaction,sleepy:idle.sleepy,enabled:enabled)
                if personality.beat == .awakened {contact.cancelInput()}
            }
        }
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
            if age >= CheekGlance.release { glanceGaze = nil }
            if let t = demoTime {
                if t+dt >= Reel.length { choose(nil) }
                else { demoTime = t+dt }
            }
        }
    }
}

final class CompanionArt {
    private let art = WakeArt(textureSize:512)
    func draw(_ c:CGContext, center:CGPoint, size:Double, pet:Companion, still:ClockOffLook?=nil) {
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-2),blur:5,color:CGColor(gray:0,alpha:0.33))
        c.setFillColor(inkColor(0x121E36))
        c.fillEllipse(in:CGRect(x:Double(center.x)-size/2+1,y:Double(center.y)-size/2+1,width:size-2,height:size-2))
        c.restoreGState()
        if let still {
            art.draw(c,center:center,size:size,state:WakeState(progress:1,clock:0),still:still)
        } else {
            art.draw(c,center:center,size:size,state:pet.wake,pose:pet.frame)
        }
    }
}
