import Foundation

func verifyContact() {
    for hz in [30,60,120] {
        let dt=1/Double(hz)
        let eye=pt(0.1,-0.04)
        var pet=Companion(on:true,seed:41)
        var notices=0
        func step(_ p:CGPoint?, follow:Bool=true) {
            let old=pet.frame
            let visible=pet.contact.notice>0
            pet.advance(dt,cursor:p,follow:follow)
            if !visible && pet.contact.notice>0 {notices+=1}
            let f=pet.frame
            for (v,last) in [(f.lids,old.lids),(f.mouth,old.mouth),(f.eyebrows,old.eyebrows),(f.lamp,old.lamp)] {
                precondition(v.min() >= -1e-8 && abs(v.sum()-1)<1e-8)
                precondition(max((v-last).max(),(last-v).max())*Double(hz)<14)
            }
        }
        func hold(_ seconds:Double,_ p:CGPoint?=nil,follow:Bool=true) {
            for _ in 0..<Int(seconds*Double(hz)) {step(p,follow:follow)}
        }
        for i in 0..<2*hz {step(pt(sin(Double(i))*0.03,-0.57))}
        hold(0.5)
        for i in 0..<hz {step(pt(-0.45+0.90*Double(i)/Double(hz),-0.56))}
        hold(0.6)
        hold(3.85,eye);hold(0.5);hold(3.8,eye)
        pet.cancelInput()
        hold(0.8,eye);hold(0.5)
        precondition(notices==0 && !pet.contact.active)

        for i in 0..<2*hz {
            step(pt(-0.32*cos(Double.pi*Double(i)*1.5*dt),-0.53))
            if pet.contact.active {break}
        }
        precondition(pet.contact.reaction == .stroke)
        hold(0.95)
        precondition(pet.wake.blink>0.99 && pet.frame.mouth[Mood.pleased.rawValue]>0.99)
        precondition(pet.frame.lamp==Mood.question.unit && pet.contact.notice>0.99)
        var interrupted=pet
        interrupted.choose(.sleep)
        precondition(interrupted.wake.blink==pet.wake.blink && interrupted.frame.mouth==pet.frame.mouth)
        precondition(interrupted.contact.notice==0)
        hold(3)
        precondition(!pet.contact.active && notices==1 && pet.frame.lamp==Mood.calm.unit)
        hold(4.95,eye)
        precondition(pet.contact.reaction == .shy && pet.frame.gaze.value{$0.gaze.x} < -10)
        precondition(pet.contact.notice>0.99)
        hold(1.05,eye)
        precondition(pet.frame.gaze.value{$0.gaze.x}>0 && pet.frame.mouth[Mood.pleased.rawValue]>0.65)
        hold(7,eye)
        precondition(notices==2 && !pet.contact.active)
        hold(0.5)
        pet.setTint(.red)
        hold(5,eye)
        precondition(notices==3 && pet.frame.lamp==Mood.startled.unit)
        pet.toggle()
        precondition(pet.contact.notice==0)
        hold(6,eye)
        precondition(!pet.on && !pet.contact.active)
        pet.choose(.sleep);hold(7,eye)
        precondition(pet.frame.lids==Mood.sleep.unit && !pet.contact.active)
        pet.choose(nil);hold(6,eye,follow:false)
        precondition(notices==3 && !pet.contact.active)
        pet.showDoze()
        // The delay and closing speed vary with the idle stream.
        for _ in 0..<10*hz {
            step(nil)
            if pet.idle.dozing>0.9 {break}
        }
        precondition(pet.idle.dozing>0.9)
        hold(5,eye)
        precondition(pet.idle.sleepy<0.001 && notices==4)
        print(hz,"Hz: petting, gaze, rearm, notice, interruptions, wake, tint, false triggers passed")
    }
    var press=Press(start:.zero,origin:.zero,time:0)
    precondition(press.update(pt(1,1))==nil && press.isTap(at:0.25,inside:true))
    precondition(press.update(pt(10,2)) != nil && !press.isTap(at:0.3,inside:true))
    for size in [88.0,120,156,196] {
        for screen in [CGRect(x:0,y:38,width:1440,height:832),CGRect(x:-1280,y:-312,width:1280,height:720)] {
            let w=size+16
            for x in [screen.minX,screen.midX-w/2,screen.maxX-w] {
                for y in [screen.minY,screen.midY-w/2,screen.maxY-w] {
                    let dial=CGRect(x:x,y:y,width:w,height:w)
                    let (frame,side)=NoticeView.placement(dial:dial,visible:screen)
                    precondition(screen.contains(frame))
                    let plate=frame.insetBy(dx:18,dy:12)
                    let dx=max(0,abs(plate.midX-dial.midX)-plate.width/2)
                    let dy=max(0,abs(plate.midY-dial.midY)-plate.height/2)
                    precondition(hypot(dx,dy)>size/2)
                    precondition(side == (dial.midX>screen.midX ? -1:1))
                }
            }
        }
    }
    print("Tap vs drag, notice placement at 72 dial positions passed")
}
