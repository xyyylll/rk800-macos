import AppKit
import SwiftUI
import Combine

private final class ChatPanel:NSPanel {
    let input:Bool
    override var canBecomeKey:Bool {input}
    init(_ width:CGFloat,_ height:CGFloat,_ name:String,input:Bool=false) {
        self.input=input
        super.init(contentRect:NSRect(x:0,y:0,width:width,height:height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title=name
        level = .floating
        isOpaque=false
        backgroundColor = .clear
        hasShadow=true
        hidesOnDeactivate=false
        isReleasedWhenClosed=false
        isFloatingPanel=true
        acceptsMouseMovedEvents=true
        appearance=NSAppearance(named:.aqua)
        collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
    }
    override func cancelOperation(_ sender:Any?) {orderOut(nil)}
}

@MainActor
final class ChatController:NSObject,NSWindowDelegate {
    private let bar=ChatPanel(96,42,"聊天工具栏")
    private let bubble=ChatPanel(316,368,"康纳对话",input:true)
    private let model:ChatModel
    private unowned let disc:NSPanel
    private var sizeObserver:AnyCancellable?
    private var hideTask:Task<Void,Never>?
    var visible:Bool {bubble.isVisible}
    var pressed:()->Void = {}
    var reaction:((Mood?)->Void)? {get {model.reaction} set {model.reaction=newValue}}
    var localReply:((String)->String?)? {get {model.localReply} set {model.localReply=newValue}}

    init(disc:NSPanel) {
        self.disc=disc
        let folder=Bundle.main.bundleURL.deletingLastPathComponent()
        let home=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("RK800")
        let config=home.appendingPathComponent(".env.local")
        let key=FileManager.default.fileExists(atPath:config.path) ? config:folder.appendingPathComponent(".env.local")
        let client=GPT(card:Bundle.main.resourceURL!.appendingPathComponent("Connor.md"),keyFile:key)
        model=ChatModel(vault:Vault(dir:home),gpt:client)
        super.init()
        bar.contentView=NSHostingView(rootView:ChatPill(show:{[weak self] in self?.pressed()}))
        bubble.delegate=self
        let content=NSHostingView(rootView:ChatBubble(m:model,close:{[weak self] in self?.hide()}))
        content.sizingOptions=[]
        bubble.contentView=content
        sizeObserver=model.objectWillChange.receive(on:RunLoop.main).sink { [weak self] _ in
            guard let self, self.bubble.frame.height != self.model.bubbleHeight else {return}
            self.layout()
        }
        let edit=NSMenu(title:"编辑")
        for (name,action,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        let top=NSMenu()
        top.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu=edit
        NSApp.mainMenu=top
    }
    func layout() {
        guard let f=disc.screen?.visibleFrame else {return}
        let d=disc.frame
        let x=d.minX-f.minX>330 ? d.minX-320:d.maxX+4
        let h=model.bubbleHeight
        let rect=NSRect(x:min(f.maxX-322,max(f.minX+6,x)),y:min(f.maxY-h-6,max(f.minY+8,d.midY-68)),width:316,height:h)
        if bubble.frame != rect {bubble.setFrame(rect,display:true)}
        bar.setFrameOrigin(NSPoint(x:max(f.minX,min(f.maxX-96,d.midX-48)),y:d.minY>f.minY+48 ? d.minY-42:d.maxY))
    }
    func windowDidResignKey(_ n:Notification){
        if !model.isExporting {hide()}
    }
    func hover(_ inside:Bool) {
        guard !visible,disc.isVisible else {return}
        if inside {
            hideTask?.cancel()
            hideTask=nil
            if !bar.isVisible {layout();bar.orderFrontRegardless()}
        } else if bar.isVisible && hideTask==nil {
            hideTask=Task { [weak self] in
                repeat {
                    try? await Task.sleep(for:.milliseconds(350))
                    guard !Task.isCancelled,let self else {return}
                    if !self.bar.frame.insetBy(dx:-5,dy:-6).contains(NSEvent.mouseLocation) {
                        self.dismissPill()
                        return
                    }
                } while true
            }
        }
    }
    func dismissPill() {
        hideTask?.cancel()
        hideTask=nil
        bar.orderOut(nil)
    }
    func show(notes:Bool=false) {
        dismissPill()
        layout()
        model.showingNotes=notes
        bubble.makeKeyAndOrderFront(nil)
        model.focusToken+=1
    }
    func hide() {
        dismissPill()
        if bubble.isVisible {bubble.orderOut(nil)}
    }
}
