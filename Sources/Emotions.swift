import AppKit

enum Mood:Int, CaseIterable {
    case calm, focus, question, pleased, startled, unimpressed, sleep
    var title:String { ["平静","分析","疑惑","满意","惊讶","无语","休眠"][rawValue] }
    var tag:String { ["IDLE","ANALYZING","CURIOUS","PLEASED","SURPRISED","DEADPAN","SLEEP"][rawValue] }
    var mode:Mode {
        switch self {
        case .focus,.question: return .yellow
        case .startled: return .red
        default: return .ice
        }
    }
    var strength:Double {self == .sleep ? 0.29:1}
    var glow:Double { [0.28,0.38,0.52,0.68,0.60,0.15,0][rawValue] }
    var gaze:CGPoint { [pt(0,0),pt(-6,3),pt(9,-3),pt(0,1),pt(0,0),pt(12,-1),pt(0,0)][rawValue] }
}

struct StudyArt {
    // The exact same cached portrait feeds every pose, at every output size.
    let base=portraitBase(fixedOnly:true)
    let glass=Mode.allCases.map {Surfaces($0,size:1024)}
    func draw(_ c:CGContext,at p:CGPoint,diameter size:Double,mood:Mood,withDial:Bool=true) {
        c.saveGState()
        c.translateBy(x:p.x,y:p.y);c.scaleBy(x:size/600,y:size/600)
        c.interpolationQuality = .high
        let box=CGRect(x:-300,y:-300,width:600,height:600)
        let lens=glass[mood.mode.rawValue]
        if withDial {
            c.draw(lens.dial,in:box)
            c.setAlpha(mood.glow); c.draw(lens.breath,in:box)
            c.saveGState(); c.rotate(by:1.13)
            c.setAlpha(0.82*mood.strength);c.draw(lens.arc,in:box);c.restoreGState()
            if mood == .sleep {
                c.setAlpha(1-mood.strength);c.setFillColor(inkColor(0x091337))
                c.fillEllipse(in:CGRect(x:-285,y:-285,width:570,height:570))
            }
        }
        c.setAlpha(1);c.draw(base,in:box)
        c.scaleBy(x:1,y:-1);c.translateBy(x:-426,y:-402)
        c.setLineJoin(.round);c.setLineCap(.round)
        let small=max(0,min(1,(180-size)/92))
        temple(c,mood,small)
        for right in [false,true] { eye(c,mood,right,small) }
        if small<0.9 {
            c.setLineWidth(1.5);c.setStrokeColor(ink)
            c.move(to:pt(410,362));c.addQuadCurve(to:pt(428,389),control:pt(423,374));c.strokePath()
        }
        mouth(c,mood,small)
        c.restoreGState()
    }
    private func temple(_ c:CGContext,_ m:Mood,_ small:Double) {
        c.saveGState()
        let box=CGRect(x:326,y:342,width:15,height:17)
        let hue=[0x42BEFF,0xFFEF48,0xFF3735][m.mode.rawValue]
        // A dark seat keeps the yellow diode legible against ivory skin.
        c.setStrokeColor(inkColor(m == .sleep ? 0x405A77:0x24344D))
        c.setLineWidth(6.9+small*2.1);c.strokeEllipse(in:box)
        c.setStrokeColor(inkColor(hue));c.setAlpha(m.strength)
        c.setLineWidth(4.9+small*1.7);c.strokeEllipse(in:box)
        c.restoreGState()
    }
    private func eye(_ c:CGContext,_ m:Mood,_ right:Bool,_ small:Double) {
        let sign=right ? -1.0:1.0
        c.saveGState()
        c.translateBy(x:right ? 488:379,y:right ? 387:391)
        c.scaleBy(x:sign,y:1)
        c.rotate(by:right ? -0.028 : -0.075)
        c.setStrokeColor(ink);c.setFillColor(ink)
        // Two endpoints and two control points per lid. No eye geometry is stretched.
        var a=pt(-40,1),b=pt(25,-5),u=pt(-25,-14),v=pt(14,-21)
        var browY=0.0, tilt=0.0, curve=0.0, tailX = -42.0
        var radius=9.35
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
        let lid=CGMutablePath()
        lid.move(to:a);lid.addCurve(to:b,control1:u,control2:v)
        if m != .sleep {
            c.saveGState()
            let mask=lid.mutableCopy()!
            mask.addLine(to:pt(b.x,25));mask.addLine(to:pt(a.x,25));mask.closeSubpath()
            c.addPath(mask);c.clip()
            let x=sign*m.gaze.x,y=m.gaze.y
            let r=radius+small*1.45
            c.fillEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
            c.setFillColor(paper)
            c.fillEllipse(in:CGRect(x:x-3*sign-1.7,y:y-4.5,width:3.6,height:3.6))
            c.restoreGState()
        }
        let thick=5.2+small*1.7
        c.addPath(lid)
        c.addCurve(to:a,control1:pt(v.x,v.y+thick+0.6),control2:pt(u.x,u.y+thick))
        c.closePath();c.fillPath()
        c.setLineWidth(1.65+small*0.9);c.addPath(lid);c.strokePath()
        if m != .sleep && small<0.97 {
            c.saveGState();c.setAlpha((1-small)*0.85);c.setLineWidth(1.55)
            c.move(to:pt(-2,u.y-7));c.addQuadCurve(to:pt(21,b.y-12),control:pt(13,v.y-6));c.strokePath()
            c.restoreGState()
        }
        if m == .startled || m == .unimpressed {
            let low=m == .startled ? 18.0:12
            c.setLineWidth(1.6);c.move(to:pt(-11,low));c.addQuadCurve(to:pt(10,low-1),control:pt(-1,low+2));c.strokePath()
        }
        c.translateBy(x:0,y:browY);c.rotate(by:tilt)
        let tail=pt(tailX,-24),inner=pt(m == .focus ? 18:25,-38)
        c.move(to:tail)
        c.addCurve(to:inner,control1:pt(max(-23,tailX+10),-38+curve*0.5),control2:pt(12,-53+curve))
        c.addCurve(to:tail,control1:pt(9,-42+curve*0.7),control2:pt(max(-18,tailX+14),-33+curve*0.5))
        c.closePath();c.setLineWidth(1.65+small);c.drawPath(using:.fillStroke)
        c.restoreGState()
    }
    private func mouth(_ c:CGContext,_ m:Mood,_ small:Double) {
        c.saveGState()
        c.setStrokeColor(ink);c.setFillColor(paper);c.setLineWidth(4.1+small*1.4)
        switch m {
        case .calm:
            c.move(to:pt(416,496));c.addQuadCurve(to:pt(452,495),control:pt(434,497))
        case .focus:
            c.move(to:pt(414,498));c.addQuadCurve(to:pt(447,496),control:pt(427,493))
        case .question:
            c.move(to:pt(420,498));c.addQuadCurve(to:pt(431,491),control:pt(422,489))
            c.addLine(to:pt(447,491));c.addQuadCurve(to:pt(454,498),control:pt(452,491))
            c.addQuadCurve(to:pt(449,500),control:pt(454,501));c.addLine(to:pt(423,501))
            c.addQuadCurve(to:pt(420,498),control:pt(420,501));c.closePath()
        case .pleased:
            c.move(to:pt(410,492));c.addCurve(to:pt(460,486),control1:pt(421,500),control2:pt(445,501))
        case .startled:
            c.addEllipse(in:CGRect(x:423,y:484,width:24,height:26))
        case .unimpressed:
            c.move(to:pt(411,498));c.addLine(to:pt(454,500))
        case .sleep:
            c.move(to:pt(420,497));c.addQuadCurve(to:pt(447,497),control:pt(434,500))
        }
        c.strokePath();c.restoreGState()
    }
}
