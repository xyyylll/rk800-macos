import AppKit

final class Disc:NSView {
    weak var owner:Desktop?
    let art = CompanionArt()
    var cursor:CGPoint?
    private var press:Press?
    var hovering:CGPoint? {press == nil ? cursor : nil}
    private var area:NSTrackingArea?
    override func accessibilityPerformPress() -> Bool {
        owner?.tap()
        return owner != nil
    }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
    override var isOpaque:Bool {false}
    override func draw(_ rect:NSRect) {
        guard let c=NSGraphicsContext.current?.cgContext, let pet=owner?.pet else {return}
        c.clear(bounds)
        art.draw(c,center:pt(bounds.midX,bounds.midY),size:bounds.width-16,pet:pet,still:owner?.still)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old=area {removeTrackingArea(old)}
        let a=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.mouseMoved,.activeAlways,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(a)
        area=a
    }
    private func track(_ e:NSEvent) {
        let p=convert(e.locationInWindow,from:nil)
        let r=bounds.width/2-8
        let position=pt((p.x-bounds.midX)/r,(bounds.midY-p.y)/r)
        cursor=Power.contains(position) ? position : nil
        owner?.chatHover(cursor != nil && press == nil)
    }
    override func mouseEntered(with event:NSEvent) {track(event)}
    override func mouseMoved(with event:NSEvent) {track(event)}
    override func mouseExited(with event:NSEvent) {cursor=nil;owner?.chatHover(false)}
    override func mouseDown(with event:NSEvent) {
        if event.modifierFlags.contains(.control) {rightMouseDown(with:event);return}
        track(event)
        guard let w=window,cursor != nil else {return}
        if event.clickCount>=2 {owner?.cancelTap()}
        owner?.interruptInput()
        owner?.chatHover(false)
        press=Press(start:w.convertPoint(toScreen:event.locationInWindow),origin:w.frame.origin,time:event.timestamp)
    }
    override func mouseDragged(with event:NSEvent) {
        guard let w=window,let point=press?.update(w.convertPoint(toScreen:event.locationInWindow)) else {return}
        cursor=nil
        w.setFrameOrigin(point)
    }
    override func mouseUp(with event:NSEvent) {
        defer {press=nil}
        guard let w=window,var gesture=press else {return}
        _=gesture.update(w.convertPoint(toScreen:event.locationInWindow))
        track(event)
        if gesture.moved {owner?.settle()}
        else if gesture.isTap(at:event.timestamp,inside:cursor != nil) {owner?.click(event.clickCount)}
    }
    override func rightMouseDown(with event:NSEvent) {
        owner?.interruptInput()
        if let menu=owner?.makeMenu() {NSMenu.popUpContextMenu(menu,with:event,for:self)}
    }
}
