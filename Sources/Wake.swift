import AppKit

private func ramp(_ x:Double,_ lo:Double,_ hi:Double)->Double { ease((x-lo)/(hi-lo)) }

// A single reversible playhead controls the artwork. The dial clock is independent.
struct WakeState {
    var progress:Double
    var clock:Double
    var look:Double=0
    var smile:Double=0
    var blink:Double=0
    var otherBlink:Double?
    var dip=0.0
    var pointerX=0.0, pointerY=0.0
    var serial:Double { 1-ramp(progress,0.045,0.345) }
    var brand:Double { 1-ramp(progress,0,0.25) }
    var face:Double { ramp(progress,0.335,0.715) }
    var light:Double { ramp(progress,0.11,0.342)*(1-ramp(progress,0.342,0.56)) }
    var awake:Double { ramp(progress,0.652,0.971) }
    var expression:Performance {
        var f=Performance(.calm)
        f.lids=Mood.sleep.unit*(1-awake)+Mood.calm.unit*awake
        let up=ramp(progress,0.54,0.91)
        f.eyebrows=Mood.sleep.unit*(1-up)+Mood.calm.unit*up
        f.mouth=f.eyebrows
        let interest=0.35*look*awake
        f.eyebrows=f.eyebrows*(1-interest)+Mood.question.unit*interest
        let pleased=smile*awake
        f.mouth=f.mouth*(1-pleased)+Mood.pleased.unit*pleased
        f.lids=f.lids*(1-pleased)+Mood.pleased.unit*pleased
        let glance=(0.68*look+0.55*(1-ramp(progress,0.80,1)))*awake
        f.gaze=Mood.calm.unit*(1-glance)+Mood.question.unit*glance
        // The gaze channel alone is an affine position, independent of lid geometry.
        let dx=pointerX*awake*0.88,dy=pointerY*awake*5
        f.gaze += (Mood.unimpressed.unit-Mood.calm.unit)*dx + (Mood.pleased.unit-Mood.calm.unit)*dy
        return f
    }
}
struct Timing {
    static let duration=9.0, start=1.15, end=6.14, rise=1.36, fall=1.32
    static func loop(_ seconds:Double)->WakeState {
        let t=seconds.truncatingRemainder(dividingBy:duration)
        let p=max(0,min(1,(t-start)/rise,(end+fall-t)/fall))
        var s=WakeState(progress:p,clock:t)
        s.look=ramp(t,2.93,3.32)-ramp(t,3.69,4.13)
        s.blink=ramp(t,3.92,4.014)-ramp(t,4.042,4.214)
        s.smile=0.87*(ramp(t,4.09,4.80)-ramp(t,5.41,6.01))
        return s
    }
}
struct Controller {
    var state=Timing.loop(0)
    var playing=true,hover=false,slow=false,small=false
    private var time=0.0, target=false, dwell=0.0
    private var exitPose:WakeState?
    private var blendTime=0.0
    var fraction:Double { time/Timing.duration }
    mutating func scrub(to fraction:Double) {
        hover=false;playing=false;exitPose=nil
        time=Timing.duration*min(1,max(0,fraction))
        state=Timing.loop(time)
    }
    mutating func togglePlay() {
        if hover {
            // Rejoin the timeline at the same point, keeping the highlight moving.
            hover=false;exitPose=state;blendTime=0
            time=target ? Timing.start+state.progress*Timing.rise:Timing.end+(1-state.progress)*Timing.fall
            playing=true
        } else {playing.toggle()}
    }
    mutating func follow() {
        hover=true;playing=true;target=state.progress>0.5;dwell=0;exitPose=nil
    }
    mutating func step(_ dt:Double,distance:Double,pointer:CGPoint = .zero) {
        if !playing {return}
        let d=dt*(slow ? 0.5:1)
        let clock=(state.clock+d).truncatingRemainder(dividingBy:Timing.duration)
        if hover {
            // Hysteresis prevents retriggering when the cursor rests near the rim.
            if distance<=0.99 {target=true}
            if distance>=1.24 {target=false}
            let sign=target ? 1/Timing.rise : -1/Timing.fall
            state.progress=min(1,max(0,state.progress+d*sign))
            dwell=target && state.progress>=1 ? dwell+d:0
            let t=dwell.truncatingRemainder(dividingBy:5.2)
            state.smile+=(0.75*ramp(dwell,0.35,0.95)-state.smile)*(1-exp(-8*d))
            state.look*=exp(-6*d)
            let scale=max(0.7,distance)
            state.pointerX+=((target ? pointer.x/scale:0)-state.pointerX)*(1-exp(-14*d))
            state.pointerY+=((target ? pointer.y/scale:0)-state.pointerY)*(1-exp(-14*d))
            let close=ramp(t,2.35,2.44)-ramp(t,2.48,2.66)
            state.blink=close>0 ? close:state.blink*exp(-27*d)
        } else {
            time=(time+d).truncatingRemainder(dividingBy:Timing.duration)
            state=Timing.loop(time)
            if let old=exitPose {
                blendTime+=d
                let a=1-ease(blendTime/0.32)
                state.pointerX=old.pointerX*a;state.pointerY=old.pointerY*a
                state.smile+=(old.smile-state.smile)*a
                state.look+=(old.look-state.look)*a
                state.blink+=(old.blink-state.blink)*a
                if a<=0 {exitPose=nil}
            }
        }
        state.clock=clock
    }
}

final class WakeArt {
    private let actor:Acting
    private let lettering:CGImage
    private let glint:CGImage
    init(textureSize:Int=1024) {
        actor=Acting(textureSize:textureSize)
        let c=bitmap(1200)
        engraving(c,1200);lettering=c.makeImage()!
        let g=bitmap(512)
        let stops:[CGFloat]=[0,0.18,0.50,1]
        let colors=[CGColor(srgbRed:0.83,green:0.98,blue:1,alpha:1),
                    CGColor(srgbRed:0.40,green:0.84,blue:1,alpha:0.95),
                    CGColor(srgbRed:0.17,green:0.65,blue:1,alpha:0.50),
                    CGColor(srgbRed:0.08,green:0.42,blue:1,alpha:0)]
        let grad=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,colors:colors as CFArray,locations:stops)!
        g.drawRadialGradient(grad,startCenter:pt(256,256),startRadius:0,endCenter:pt(256,256),endRadius:256,options:[])
        glint=g.makeImage()!
    }
    func draw(_ c:CGContext,center:CGPoint,size:Double,state s:WakeState,pose:Performance?=nil,still:ClockOffLook?=nil) {
        c.saveGState()
        c.translateBy(x:center.x,y:center.y)
        let box=CGRect(x:-size/2,y:-size/2,width:size,height:size)
        c.interpolationQuality = .high
        let phase=2*Double.pi*s.clock/Timing.duration
        let frame = pose ?? s.expression
        let pulse = s.light
        let strength = frame.lightStrength
        // Keep a single metal rim. Only the tinted glass inside it crossfades.
        var total = 0.0
        for mode in Mode.allCases {
            let weight = frame.lamp.value { $0.mode == mode ? 1 : 0 }
            guard weight > 1e-9 else { continue }
            let optics = actor.glass[mode.rawValue]
            c.saveGState()
            if total > 0 {
                c.addEllipse(in:box.insetBy(dx:size*0.0235,dy:size*0.0235))
                c.clip()
                c.setAlpha(weight/(total+weight))
                c.beginTransparencyLayer(in:box,auxiliaryInfo:nil)
            }
            c.draw(optics.dial,in:box)
            c.setAlpha((0.31+0.11*sin(2*phase)+0.33*pulse)*strength)
            c.draw(optics.breath,in:box)
            c.rotate(by:1.09-phase+0.085*sin(phase*2))
            c.setAlpha((0.80+0.08*sin(phase*2)+0.10*pulse)*strength)
            c.draw(optics.arc,in:box)
            if total > 0 { c.endTransparencyLayer() }
            c.restoreGState()
            total += weight
        }
        if strength < 1 {
            c.saveGState()
            c.setAlpha(1-strength)
            c.setFillColor(inkColor(0x091337))
            c.fillEllipse(in:box.insetBy(dx:size*0.025,dy:size*0.025))
            c.restoreGState()
        }
        if s.serial>0 {
            // The cut is in empty space between the two actual engraving lines.
            let split = -size*0.05
            for (part,opacity) in [(CGRect(x:-size/2,y:split,width:size,height:size/2-split),s.serial),
                                   (CGRect(x:-size/2,y:-size/2,width:size,height:size/2+split),s.brand)] where opacity>0 {
                c.saveGState();c.clip(to:part);c.setAlpha(opacity);c.draw(lettering,in:box);c.restoreGState()
            }
        }
        if pulse>0 {
            c.saveGState()
            c.setBlendMode(.plusLighter)
            let span=size*(0.28+0.39*pulse)
            for (height,opacity) in [(0.235,0.17),(0.064,0.42),(0.011,0.95)] {
                let h=max(1.2,size*height)
                c.setAlpha(opacity*pulse)
                c.draw(glint,in:CGRect(x:-span/2,y:-h/2,width:span,height:h))
            }
            c.restoreGState()
        }
        if s.face>0 {
            // Fade a complete set of live ink paths as one isolated group.
            // No color interpolation or transforms are applied to the outline.
            if s.face<1 {
                c.setAlpha(s.face);c.beginTransparencyLayer(in:box,auxiliaryInfo:nil)
            }
            actor.draw(c,center:.zero,size:size,frame:frame,clock:s.clock,blink:s.blink,faceOnly:true,otherBlink:s.otherBlink,dip:s.dip,still:still)
            if s.face<1 {c.endTransparencyLayer()}
        }
        c.restoreGState()
    }
}
