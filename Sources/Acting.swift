import AppKit

private func mixPt(_ a:CGPoint,_ b:CGPoint,_ t:Double)->CGPoint {
    pt(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t)
}

private struct Lids {
    var a=pt(-40,1),b=pt(25,-5),u=pt(-25,-14),v=pt(14,-21)
    var browY=0.0, tilt=0.0, curve=0.0, tailX = -42.0
    var radius=9.35, innerX=25.0
    init(_ m:Mood,_ right:Bool) {
        switch m {
        case .calm: break
        case .focus:
            a=pt(-38,-7);b=pt(24,0);u=pt(-22,-13);v=pt(12,-7)
            browY=9;tilt=0.33;curve=6
        case .question:
            if !right {browY = -10;tilt = -0.13;curve = -6;tailX = -25;u.y -= 4;v.y -= 4}
            else {browY=5;tilt=0.12;u.y+=6;v.y+=6}
        case .pleased:
            a=pt(-37,3);b=pt(24,0);u=pt(-23,-14);v=pt(7,-16)
            browY=right ? 5:2;tilt = -0.06;curve = -1
        case .startled:
            u=pt(-25,-25);v=pt(11,-29);a.y+=2;b.y+=2
            browY=right ? 3 : -8;tilt = -0.075;curve=right ? 0 : -5;tailX=right ? -30 : -26;radius=12.7
        case .unimpressed:
            a=pt(-37,-1);b=pt(25,-3);u=pt(-18,-2);v=pt(12,-3)
            tilt=right ? 0.15:0.08;curve=9;browY=right ? 6:2
        case .sleep:
            a=pt(-39,2);b=pt(25,1);u=pt(-25,11);v=pt(14,10)
            browY=4;tilt = -0.03
        }
        if m == .focus {innerX=18}
    }
}

private struct Cubic {
    let a,u,v,b:CGPoint
    init(_ a:CGPoint,_ u:CGPoint,_ v:CGPoint,_ b:CGPoint){ self.a=a;self.u=u;self.v=v;self.b=b }
    init(_ a:CGPoint,_ q:CGPoint,_ b:CGPoint){ self.init(a,mixPt(a,q,2/3),mixPt(b,q,2/3),b) }
    func split(_ t:Double)->(Cubic,Cubic) {
        let x=mixPt(a,u,t),y=mixPt(u,v,t),z=mixPt(v,b,t)
        let l=mixPt(x,y,t),r=mixPt(y,z,t),p=mixPt(l,r,t)
        return (Cubic(a,x,l,p),Cubic(p,r,z,b))
    }
    var thirds:[Cubic] {
        let (left,rest)=split(1/3), (mid,right)=rest.split(0.5)
        return [left,mid,right]
    }
    var backwards:Cubic { Cubic(b,v,u,a) }
}

// Six homologous cubic spans keep the corners attached as a line opens into an oval.
private func lips(_ m:Mood)->[Cubic] {
    let line:Cubic
    switch m {
    case .calm:line=Cubic(pt(416,496),pt(434,497),pt(452,495))
    case .focus:line=Cubic(pt(414,498),pt(427,493),pt(447,496))
    case .pleased:line=Cubic(pt(410,492),pt(421,500),pt(445,501),pt(460,486))
    case .unimpressed:line=Cubic(pt(411,498),pt(432.5,499),pt(454,500))
    case .sleep:line=Cubic(pt(420,497),pt(434,500),pt(447,497))
    case .question:
        let l=pt(420,498),r=pt(454,498),t0=pt(431,491),t1=pt(447,491),d0=pt(423,501),d1=pt(449,500)
        return [Cubic(l,pt(422,489),t0),Cubic(t0,pt(439,491),t1),Cubic(t1,pt(452,491),r),
                Cubic(r,pt(454,501),d1),Cubic(d1,pt(436,500.5),d0),Cubic(d0,pt(420,501),l)]
    case .startled:
        let step=Double.pi/3, k=4.0/3*tan(step/4)
        func at(_ t:Double,_ d:Double)->CGPoint {pt(435+12*(cos(t)-d*sin(t)),497+13*(sin(t)+d*cos(t)))}
        return (0..<6).map { i in
            let t=Double.pi+Double(i)*step
            return Cubic(at(t,0),at(t,k),at(t+step,-k),at(t+step,0))
        }
    }
    return line.thirds + line.thirds.reversed().map{$0.backwards}
}

final class Acting {
    private let head=portraitBase(fixedOnly:true)
    private lazy var lowered=portraitBase(fixedOnly:true,look:.smile)
    private lazy var tilted=portraitBase(fixedOnly:true,look:.tilt)
    private func base(_ look:ClockOffLook?)->CGImage {
        switch look {
        case .smile: return lowered
        case .tilt: return tilted
        case .glasses, nil: return head
        }
    }
    private let mouthShapes=Mood.allCases.map(lips)
    private let eyes=[false,true].map{right in Mood.allCases.map{Lids($0,right)}}
    let glass:[Surfaces]
    init(textureSize:Int=1024) {
        glass=Mode.allCases.map{Surfaces($0,size:textureSize)}
    }
    private let colors=[0x42BEFF,0xFFEF48,0xFF3735]
    func draw(_ c:CGContext,center:CGPoint,size:Double,frame f:Performance,clock:Double,blink:Double=0,faceOnly:Bool=false,otherBlink:Double?=nil,dip:Double=0,still:ClockOffLook?=nil) {
        c.saveGState()
        c.translateBy(x:center.x,y:center.y);c.scaleBy(x:size/600,y:size/600)
        c.interpolationQuality = .high
        let box=CGRect(x:-300,y:-300,width:600,height:600)
        let power=f.lightStrength
        let levels=Mode.allCases.map{mode in f.lamp.value{$0.mode==mode ? 1:0}}
        let phase=clock*2*Double.pi/Reel.length
        let breath=0.046*sin(phase*4)
        let glow=max(0,f.lamp.value{$0.glow}+breath*power)
        let angle=1.13-phase*2+0.15*sin(phase*3)
        if !faceOnly {
            // Only optical surfaces blend. One opaque rim, one head, one set of features.
            var sum=0.0
            for (i,w) in levels.enumerated() where w>1e-9 {
                let lens=glass[i]
                c.saveGState()
                if sum>0 {
                    // The rim is untinted. Isolate the three optical layers before mixing.
                    c.addEllipse(in:CGRect(x:-286,y:-286,width:572,height:572));c.clip()
                    c.setAlpha(w/(w+sum));c.beginTransparencyLayer(auxiliaryInfo:nil)
                }
                c.draw(lens.dial,in:box)
                c.setAlpha(glow);c.draw(lens.breath,in:box)
                c.saveGState();c.rotate(by:angle)
                c.setAlpha((0.82+breath)*power);c.draw(lens.arc,in:box);c.restoreGState()
                if sum>0 {c.endTransparencyLayer()}
                c.restoreGState();sum+=w
            }
            if power<1 {
                c.setAlpha(1-power);c.setFillColor(inkColor(0x091337))
                c.fillEllipse(in:CGRect(x:-285,y:-285,width:570,height:570))
            }
        }
        c.setAlpha(1);c.translateBy(x:0,y:-dip);c.draw(base(still),in:box)
        c.scaleBy(x:1,y:-1);c.translateBy(x:-426,y:-402)
        c.setLineJoin(.round);c.setLineCap(.round)
        if let still {c.concatenate(still.headTransform)}
        let small=max(0,min(1,(180-size)/92))
        let diode=CGRect(x:326,y:342,width:15,height:17)
        func lampRGB(_ values:[Int],_ weights:[Double])->CGColor {
            func channel(_ shift:Int)->Double {
                var v=0.0
                for i in values.indices { v+=Double((values[i]>>shift)&255)*weights[i] }
                return min(1,max(0,v/255))
            }
            return CGColor(srgbRed:channel(16),green:channel(8),blue:channel(0),alpha:1)
        }
        let asleep=f.lamp[Mood.sleep.rawValue]
        c.setStrokeColor(lampRGB([0x24344D,0x405A77],[1-asleep,asleep]))
        c.setLineWidth(6.9+small*2.1);c.strokeEllipse(in:diode)
        c.setStrokeColor(lampRGB(colors,levels));c.setAlpha(power)
        c.setLineWidth(4.9+small*1.7);c.strokeEllipse(in:diode);c.setAlpha(1)
        if let still {
            drawStill(c,still,small)
            c.restoreGState()
            return
        }
        for right in [false,true] {drawEye(c,right,f,right ? (otherBlink ?? blink) : blink,small)}
        if small<0.9 {
            c.setStrokeColor(ink);c.setLineWidth(1.5)
            c.move(to:pt(410,362));c.addQuadCurve(to:pt(428,389),control:pt(423,374));c.strokePath()
        }
        c.setStrokeColor(ink);c.setLineWidth(4.1+small*1.4)
        for i in 0..<6 {
            func vertex(_ key:KeyPath<Cubic,CGPoint>)->CGPoint {
                var x=0.0,y=0.0
                for m in Mood.allCases where f.mouth[m.rawValue]>0 {
                    let p=mouthShapes[m.rawValue][i][keyPath:key],w=f.mouth[m.rawValue]
                    x+=w*p.x;y+=w*p.y
                }
                return pt(x,y)
            }
            if i==0 {c.move(to:vertex(\.a))}
            c.addCurve(to:vertex(\.b),control1:vertex(\.u),control2:vertex(\.v))
        }
        c.closePath();c.strokePath();c.restoreGState()
    }
    private func drawStill(_ c:CGContext,_ look:ClockOffLook,_ small:Double) {
        c.setStrokeColor(ink)
        if look == .smile {
            // Relaxed closed lids, distinct from the drooping sleep expression.
            c.setLineWidth(4.7+small*1.6)
            c.move(to:pt(344,404));c.addQuadCurve(to:pt(403,402),control:pt(375,384))
            c.move(to:pt(458,401));c.addQuadCurve(to:pt(518,401),control:pt(483,382))
            c.strokePath()
        } else {
            for right in [false,true] {
                drawEye(c,right,Performance(.calm),0,small,brows:false)
            }
        }
        if small<0.9 && look != .glasses {
            c.setLineWidth(1.5)
            c.move(to:pt(410,362));c.addQuadCurve(to:pt(428,389),control:pt(423,374));c.strokePath()
        }
        c.setFillColor(ink)
        c.setLineWidth(1.65+small)
        func brow(_ a:CGPoint,_ u:CGPoint,_ v:CGPoint,_ b:CGPoint) {
            c.move(to:a);c.addCurve(to:b,control1:u,control2:v)
            c.addCurve(to:a,control1:pt(v.x,v.y+10),control2:pt(u.x,u.y+3))
            c.closePath();c.drawPath(using:.fillStroke)
        }
        switch look {
        case .smile:
            brow(pt(338,376),pt(356,362),pt(394,356),pt(404,366))
            brow(pt(455,363),pt(466,353),pt(503,360),pt(523,372))
        case .tilt:
            brow(pt(349,361),pt(363,340),pt(392,332),pt(404,347))
            brow(pt(458,350),pt(469,346),pt(511,357),pt(523,372))
        case .glasses:
            brow(pt(346,362),pt(360,352),pt(386,354),pt(405,350))
            brow(pt(456,351),pt(468,334),pt(505,338),pt(524,352))
            drawGlasses(c,small)
        }
        c.setStrokeColor(ink);c.setLineWidth(4.1+small*1.4)
        switch look {
        case .smile:
            c.move(to:pt(400,492));c.addCurve(to:pt(466,491),control1:pt(414,515),control2:pt(451,516))
        case .tilt:
            c.move(to:pt(407,490));c.addQuadCurve(to:pt(459,491),control:pt(428,505))
        case .glasses:
            c.move(to:pt(414,496));c.addQuadCurve(to:pt(469,485),control:pt(453,501))
        }
        c.strokePath()
    }

    private func drawGlasses(_ c:CGContext,_ small:Double) {
        // Clear lenses. Mirror the two rims about the bridge, leaving the LED exposed.
        c.saveGState()
        c.setStrokeColor(inkColor(0x090d16))
        c.translateBy(x:431,y:403);c.rotate(by:-0.025)
        for sign in [-1.0,1.0] {
            c.saveGState();c.scaleBy(x:sign,y:1)
            c.setLineWidth(4.6+small*1.7)
            c.move(to:pt(11,-16))
            c.addCurve(to:pt(93,-32),control1:pt(11,-39),control2:pt(58,-37))
            c.addQuadCurve(to:pt(105,-17),control:pt(106,-31))
            c.addCurve(to:pt(80,34),control1:pt(102,20),control2:pt(97,34))
            c.addQuadCurve(to:pt(34,33),control:pt(54,37))
            c.addQuadCurve(to:pt(11,-16),control:pt(13,30));c.closePath();c.strokePath()
            c.setLineWidth(8+small*1.5)
            c.move(to:pt(0,-21));c.addQuadCurve(to:pt(17,-27),control:pt(10,-21))
            c.addCurve(to:pt(109,-30),control1:pt(29,-39),control2:pt(78,-36))
            c.addLine(to:pt(113,-26));c.addLine(to:pt(104,-14));c.strokePath()
            c.setFillColor(inkColor(0x090d16))
            c.move(to:pt(90,-32));c.addLine(to:pt(113,-27));c.addLine(to:pt(104,-13))
            c.closePath();c.fillPath()
            c.restoreGState()
        }
        c.restoreGState()
    }

    private func drawEye(_ c:CGContext,_ right:Bool,_ f:Performance,_ blink:Double,_ small:Double,brows:Bool=true) {
        let sign=right ? -1.0:1.0
        let presets=eyes[right ? 1:0]
        let lidMix=f.lids*(1-blink)+Mood.sleep.unit*blink
        func lidPoint(_ key:KeyPath<Lids,CGPoint>)->CGPoint {
            pt(lidMix.value{presets[$0.rawValue][keyPath:key].x},lidMix.value{presets[$0.rawValue][keyPath:key].y})
        }
        func brow(_ key:KeyPath<Lids,Double>)->Double {f.eyebrows.value{presets[$0.rawValue][keyPath:key]}}
        let a=lidPoint(\.a), b=lidPoint(\.b),u=lidPoint(\.u),v=lidPoint(\.v)
        let open=max(0,1-lidMix[Mood.sleep.rawValue])
        c.saveGState()
        c.translateBy(x:right ? 488:379,y:right ? 387:391)
        c.scaleBy(x:sign,y:1);c.rotate(by:right ? -0.028 : -0.075)
        c.setStrokeColor(ink);c.setFillColor(ink)
        let lid=CGMutablePath()
        lid.move(to:a);lid.addCurve(to:b,control1:u,control2:v)
        if open>0 {
            c.saveGState()
            let gap=40*open
            c.addPath(lid);c.addLine(to:pt(b.x,b.y+gap))
            c.addCurve(to:pt(a.x,a.y+gap),control1:pt(v.x,v.y+gap),control2:pt(u.x,u.y+gap))
            c.closePath();c.clip()
            let x=sign*f.gaze.value{$0.gaze.x}, y=f.gaze.value{$0.gaze.y}
            let r=f.lids.value{presets[$0.rawValue].radius}+small*1.45
            c.fillEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
            c.setFillColor(paper);c.fillEllipse(in:CGRect(x:x-3*sign-1.7,y:y-4.5,width:3.6,height:3.6))
            c.restoreGState()
        }
        let thick=5.2+small*1.7
        c.addPath(lid);c.addCurve(to:a,control1:pt(v.x,v.y+thick+0.6),control2:pt(u.x,u.y+thick))
        c.closePath();c.fillPath()
        c.setLineWidth(1.65+small*0.9);c.addPath(lid);c.strokePath()
        if open>0 && small<0.97 {
            c.saveGState();c.setAlpha((1-small)*0.85*open);c.setLineWidth(1.55)
            c.move(to:pt(-2,u.y-7));c.addQuadCurve(to:pt(21,b.y-12),control:pt(13,v.y-6));c.strokePath()
            c.restoreGState()
        }
        let surprised=lidMix[Mood.startled.rawValue],under=surprised+lidMix[Mood.unimpressed.rawValue]
        if under>0 {
            let y=12+6*surprised/under
            c.saveGState();c.setAlpha(under);c.setLineWidth(1.6)
            c.move(to:pt(-11,y));c.addQuadCurve(to:pt(10,y-1),control:pt(-1,y+2));c.strokePath()
            c.restoreGState()
        }
        guard brows else {c.restoreGState();return}
        c.translateBy(x:0,y:brow(\.browY)+1.2*blink);c.rotate(by:brow(\.tilt))
        let tailX=brow(\.tailX),curve=brow(\.curve)
        let tail=pt(tailX,-24),inner=pt(brow(\.innerX),-38)
        c.move(to:tail)
        c.addCurve(to:inner,control1:pt(max(-23,tailX+10),-38+curve*0.5),control2:pt(12,-53+curve))
        c.addCurve(to:tail,control1:pt(9,-42+curve*0.7),control2:pt(max(-18,tailX+14),-33+curve*0.5))
        c.closePath();c.setLineWidth(1.65+small);c.drawPath(using:.fillStroke)
        c.restoreGState()
    }
}
