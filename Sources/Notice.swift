import AppKit

// A click-through child keeps the dial's tracking area and draggable bounds unchanged.
final class NoticeView:NSView {
    private var state = Contact()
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

    func update(_ contact:Contact, side:Double) {
        self.side=side
        state=contact
        needsDisplay=true
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let c=NSGraphicsContext.current?.cgContext else {return}
        c.clear(bounds)
        notice(c,origin:pt(18,12),side:side,state:state)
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
    func update(_ contact:Contact, beside dial:NSWindow) {
        guard contact.notice>0, dial.isVisible, let screen=dial.screen else {hide();return}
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

private func notice(_ c:CGContext, origin:CGPoint, side:Double, state:Contact) {
    let opacity=state.notice
    guard opacity>0 else {return}
    let k=ease((state.age-0.57)/0.38)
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
    let pass=195*ease((state.age-0.61)/0.64)
    c.setFillColor(CGColor(gray:1,alpha:0.045));c.fill(CGRect(x:pass-22,y:0,width:22,height:57))
    c.restoreGState()
    let blue=0x79E2FF
    stroke(c,[pt(1.2,1),pt(1.2,47),pt(10,56),pt(35,56)],blue,1.65)
    stroke(c,[pt(14,31),pt(24,41),pt(34,31)],blue,2.2)
    stroke(c,[pt(14,23),pt(24,33),pt(34,23)],0x37ACFC,2.2)
    drawLabel(c,"软件不稳定",47,36,15.5,0xF3FBFF,center:false,spacing:1,bold:true)
    drawLabel(c,"SOFTWARE INSTABILITY",47,15.5,9,0x9ADDFB,mono:true,center:false,spacing:0.85)
    let y=31+4*ease((state.age-0.68)/0.33)
    stroke(c,[pt(169,y-6),pt(169,y+7)],blue,1.8)
    stroke(c,[pt(164,y+2),pt(169,y+7),pt(174,y+2)],blue,1.8)
    c.endTransparencyLayer()
    c.restoreGState()
}
