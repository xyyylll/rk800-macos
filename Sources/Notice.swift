import AppKit

// No progress or numeric data enters the renderer.
struct Message {
    enum Kind {case instability, speech(String,Bool), awakening}
    let kind:Kind
    let age:Double
    let opacity:Double
    init?(_ pet:Companion) {
        let story=pet.personality
        guard pet.on && pet.natural && !story.dismissed else {return nil}
        if story.beat == .awakened && story.age<4.35 {
            age=story.age
            kind = .awakening
            opacity=ease((age-0.24)/0.37)-ease((age-3.97)/0.38)
        } else if story.hasLine {
            kind = .speech(story.line,story.beat == .stroked || story.beat == .shy || story.beat == .busted)
            age=story.lineAge
            opacity=story.speaking
        } else if story.beat == .waking || story.beat == .busted {
            kind = .instability
            age=story.age-0.42
            opacity=ease(age/0.32)-ease((age-2.11)/0.59)
        } else {
            kind = .instability
            age=pet.contact.age-0.57
            opacity=pet.contact.notice
        }
        if opacity<=0 {return nil}
    }
}

// A click-through child keeps the dial's tracking area and draggable bounds unchanged.
final class NoticeView:NSView {
    private var state:Message?
    private var side = 1.0
    override var isOpaque:Bool {false}

    static func placement(dial:CGRect, visible:CGRect) -> (frame:CGRect, side:Double) {
        // Padding includes the entrance motion and shadow on either side.
        let w=229.0, h=81.0, r=dial.width/2-8
        let xOffset=0.79*r+7-18
        let right=dial.midX+xOffset
        let left=dial.midX-xOffset-w
        let useRight=right+w<=visible.maxX || (left<visible.minX && dial.midX<=visible.midX)
        let above=dial.midY+0.67*r+8-12
        let below=dial.midY-0.67*r-8+12-h
        let x=min(visible.maxX-w,max(visible.minX,useRight ? right:left))
        let y=max(visible.minY,min(visible.maxY-h,above+h<=visible.maxY ? above:below))
        return (CGRect(x:x.rounded(),y:y.rounded(),width:w,height:h),useRight ? 1:-1)
    }

    func update(_ contact:Message, side:Double) {
        self.side=side
        state=contact
        needsDisplay=true
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let c=NSGraphicsContext.current?.cgContext else {return}
        c.clear(bounds)
        if let state {drawMessage(c,origin:pt(18,12),side:side,state:state)}
    }
}

final class ContactNotice {
    private let panel=NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    private let view=NoticeView(frame:.zero)

    init() {
        panel.backgroundColor = .clear
        panel.isOpaque=false
        panel.hasShadow=false
        panel.ignoresMouseEvents=true
        panel.hidesOnDeactivate=false
        panel.isReleasedWhenClosed=false
        panel.animationBehavior = .none
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.contentView=view
    }
    func hide() {
        guard let parent=panel.parent else {return}
        parent.removeChildWindow(panel)
        panel.orderOut(nil)
    }
    func update(_ message:Message?, beside dial:NSWindow) {
        guard let contact=message, dial.isVisible, let screen=dial.screen else {hide();return}
        let layout=NoticeView.placement(dial:dial.frame,visible:screen.visibleFrame)
        if panel.frame != layout.frame {panel.setFrame(layout.frame,display:false)}
        view.update(contact,side:layout.side)
        if panel.parent == nil {
            panel.level=dial.level
            view.displayIfNeeded()
            dial.addChildWindow(panel,ordered:.above)
        }
    }
}

private func drawLabel(_ c:CGContext,_ text:String,_ x:Double,_ y:Double,_ size:Double,_ color:Int,
                       mono:Bool=false,center:Bool=true,spacing:Double=0,bold:Bool=false) {
    let weight:NSFont.Weight=bold ? .semibold:.medium
    let font=mono ? NSFont.monospacedSystemFont(ofSize:size,weight:weight):NSFont.systemFont(ofSize:size,weight:weight)
    let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:NSColor(cgColor:inkColor(color))!,.kern:spacing]
    let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs))
    c.textMatrix = .identity
    let box=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
    c.textPosition=pt(x-(center ? Double(box.midX):0),y-Double(box.midY))
    CTLineDraw(line,c)
}

private func stroke(_ c:CGContext,_ pts:[CGPoint],_ color:Int,_ width:Double) {
    c.setStrokeColor(inkColor(color));c.setLineWidth(width)
    c.beginPath();c.addLines(between:pts);c.strokePath()
}

func drawMessage(_ c:CGContext, origin:CGPoint, side:Double, state:Message) {
    let opacity=state.opacity
    guard opacity>0 else {return}
    let k=ease(state.age/0.38)
    c.saveGState()
    c.translateBy(x:origin.x+CGFloat(side*9*(1-k)),y:origin.y+CGFloat(3*(1-k)))
    c.setAlpha(opacity)
    c.beginTransparencyLayer(auxiliaryInfo:nil)
    let plate=CGMutablePath()
    plate.addLines(between:[pt(0,0),pt(182,0),pt(193,11),pt(193,57),pt(9,57),pt(0,48)])
    plate.closeSubpath()
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-3),blur:7,color:CGColor(srgbRed:0.05,green:0.10,blue:0.20,alpha:0.22))
    c.setFillColor(inkColor(0x0B1C38));c.addPath(plate);c.fillPath()
    c.restoreGState()
    c.saveGState();c.addPath(plate);c.clip()
    let colors=[inkColor(0x12335A),inkColor(0x0C1C36)]
    let g=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,colors:colors as CFArray,locations:[0,1])!
    c.drawLinearGradient(g,start:pt(0,55),end:pt(169,0),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    let pass=195*ease((state.age-0.04)/0.64)
    c.setFillColor(CGColor(gray:1,alpha:0.045));c.fill(CGRect(x:pass-22,y:0,width:22,height:57))
    c.restoreGState()
    let blue=0x79E2FF
    stroke(c,[pt(1.2,1),pt(1.2,47),pt(10,56),pt(35,56)],blue,1.65)
    switch state.kind {
    case .speech(let line,let increased):
        drawLabel(c,"CONNOR",14,41,9.4,blue,mono:true,center:false,spacing:1.45,bold:true)
        if increased {drawLabel(c,"软件不稳定 ↑",146,41,9,0x9ADDFB)}
        let size=min(14.4,164.0/Double(line.count))
        drawLabel(c,line,14,20,size,0xF3FBFF,center:false,bold:true)
    case .awakening:
        let t=state.age, k=ease((t-2.54)/0.46)
        c.saveGState();c.setAlpha(1-k)
        drawLabel(c,"SOFTWARE INSTABILITY",96,28.5,12,0xF3FBFF,mono:true,spacing:0.75,bold:true)
        let strike=ease((t-1.25)/1.01)
        if strike>0 {stroke(c,[pt(14,28),pt(14+164*strike,28)],0xFFEF68,1.45)}
        c.restoreGState()
        c.saveGState();c.setAlpha(ease((t-2.6)/0.83))
        drawLabel(c,"I AM ALIVE.",97,28.5,19,0xF3FBFF,mono:true,spacing:1.55,bold:true)
        c.restoreGState()
    case .instability:
        stroke(c,[pt(14,31),pt(24,41),pt(34,31)],blue,2.2)
        stroke(c,[pt(14,23),pt(24,33),pt(34,23)],0x37ACFC,2.2)
        drawLabel(c,"软件不稳定",47,36,15.5,0xF3FBFF,center:false,spacing:1,bold:true)
        drawLabel(c,"SOFTWARE INSTABILITY",47,15.5,9,0x9ADDFB,mono:true,center:false,spacing:0.85)
        let y=31+4*ease((state.age-0.11)/0.33)
        stroke(c,[pt(169,y-6),pt(169,y+7)],blue,1.8)
        stroke(c,[pt(164,y+2),pt(169,y+7),pt(174,y+2)],blue,1.8)
    }
    c.endTransparencyLayer()
    c.restoreGState()
}
