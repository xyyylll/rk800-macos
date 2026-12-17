import AppKit
import QuartzCore

private let prefs = UserDefaults.standard
private let sizes = [88, 120, 156, 196]

@MainActor final class Desktop: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let panel=NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    let view=Disc(frame:.zero)
    private let notice=ContactNotice()
    private let ritual=TimeDesk()
    var still:ClockOffLook? {pet.on ? ritual.still:nil}
    private var chat:ChatController!
    private var chattingMood:Mood?
    private var pendingTap:DispatchWorkItem?
    func cancelTap() {pendingTap?.cancel();pendingTap=nil}
    func click(_ count:Int) {
        cancelTap()
        if count==2 {toggleChat();return}
        if count>2 {return}
        let work=DispatchWorkItem { [weak self] in self?.tap() }
        pendingTap=work
        DispatchQueue.main.asyncAfter(deadline:.now()+NSEvent.doubleClickInterval,execute:work)
    }
    func chatHover(_ inside:Bool){chat?.hover(inside)}
    func toggleChat(notes:Bool=false) {
        cancelTap()
        if chat.visible && !notes {chat.hide();return}
        interruptInput()
        if !panel.isVisible {panel.orderFrontRegardless();updatePlayback()}
        chat.show(notes:notes)
    }
    private func respond(_ mood:Mood?) {
        guard pet.on,!paused,pet.demoTime == nil,pet.colorTime == nil,
              pet.selected==chattingMood else {chattingMood=nil;return}
        if mood != nil || chattingMood != nil {pet.choose(mood)}
        chattingMood=mood
    }
    func windowDidMove(_ notification:Notification) {chat?.layout()}
    private var status:NSStatusItem!
    private var link:CADisplayLink?
    private var lastTime=0.0
    var pet = Companion(on:prefs.bool(forKey:"power"),
                        tint:Mode(rawValue:prefs.object(forKey:"tint") as? Int ?? -1),score:prefs.integer(forKey:Personality.key))
    private var tracking = !prefs.bool(forKey:"noFollow")
    private var size=Double(sizes.contains(prefs.integer(forKey:"size")) ? prefs.integer(forKey:"size") : 120)
    private var paused=false
    private var metrics:[Double]=[]
    private var sampleStart=0.0
    private var measured=0.0
    private var probeURL:URL?
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let arg=CommandLine.arguments.firstIndex(of:"--measure"), CommandLine.arguments.count>arg+1 {
            probeURL=URL(fileURLWithPath:CommandLine.arguments[arg+1])
        }
        chat=ChatController(disc:panel)
        chat.pressed={ [weak self] in self?.toggleChat() }
        chat.reaction={ [weak self] in self?.respond($0) }
        chat.localReply={ [weak self] in self?.ritual.reply(to:$0) }
        ritual.canShow={ [weak self] in self.map {$0.panel.isVisible && !$0.chat.visible} ?? false }
        ritual.refresh={ [weak self] in
            self?.showRitual()
            self?.view.needsDisplay=true
        }
        view.owner=self
        panel.title="RK800 · B1"
        panel.acceptsMouseMovedEvents=true
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel("RK800 · 单击开关，双击聊天，右键切换表情")
        view.setAccessibilityHelp("自然待机时，在头发上轻扫两个来回，或在眼睛附近停留 4 秒。")
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
        panel.isFloatingPanel=true;panel.level = .floating;panel.hidesOnDeactivate=false
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.isMovableByWindowBackground=false
        panel.contentView=view
        panel.isReleasedWhenClosed=false
        panel.delegate=self
        panel.animationBehavior = .none
        let f=screenAtPointer().visibleFrame
        var c=CGPoint(x:f.maxX-size/2-34,y:f.midY+f.height*0.16)
        if let saved=prefs.string(forKey:"center") {c=NSPointFromString(saved)}
        move(c)
        view.needsDisplay=true
        panel.orderFrontRegardless()
        view.layoutSubtreeIfNeeded()
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"circle.circle",accessibilityDescription:"RK800")
        status.button?.toolTip="RK800 · B1 · 单击开关，双击聊天，右键切换表情"
        let m=NSMenu();m.delegate=self;status.menu=m
        let timer=view.displayLink(target:self,selector:#selector(frame(_:)))
        link=timer
        updateRate()
        timer.add(to:.main,forMode:.common)
        sampleStart=CACurrentMediaTime()
        ritual.startClock()
    }
    private func showRitual() {
        let line=ritual.message() ?? (still == nil ? Message(pet):nil)
        notice.update(chat.visible ? nil:line,beside:panel)
    }
    func screenAtPointer() -> NSScreen {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
    private func move(_ p:CGPoint) {
        let screen=NSScreen.screens.first { $0.frame.contains(p) } ?? screenAtPointer()
        let f=screen.visibleFrame, w=size+16
        let x=max(f.minX,min(p.x-w/2,f.maxX-w))
        let y=max(f.minY,min(p.y-w/2,f.maxY-w))
        panel.setFrame(CGRect(x:x.rounded(),y:y.rounded(),width:w,height:w),display:true,animate:false)
        chat?.layout()
        prefs.set(NSStringFromPoint(center),forKey:"center")
    }
    private var center:CGPoint {CGPoint(x:panel.frame.midX,y:panel.frame.midY)}
    func interruptInput() {
        ritual.dismissStill()
        view.cursor=nil
        pet.cancelInput()
        notice.hide()
    }
    func settle() {move(center);interruptInput();updateRate()}
    func applicationDidChangeScreenParameters(_ notification: Notification) {settle()}
    func windowDidChangeScreen(_ notification: Notification) {updateRate()}
    private func updateRate() {
        let maximum=Float(max(1,min(panel.screen?.maximumFramesPerSecond ?? 60,120)))
        link?.preferredFrameRateRange=CAFrameRateRange(minimum:min(60,maximum),maximum:maximum,preferred:maximum)
    }
    private func resume() {
        paused=false
        prefs.set(pet.on,forKey:"power")
        if !panel.isVisible {panel.orderFrontRegardless()}
        updatePlayback()
    }
    func tap() {ritual.dismissStill();cancelTap();chat?.hide();chattingMood=nil;pet.toggle();resume()}
    @objc private func frame(_ sender:CADisplayLink) {
        let now=CACurrentMediaTime()
        let dt=lastTime>0 ? now-lastTime : 0
        lastTime=now
        // Keep the underlying pose and interaction timers untouched until the still ends.
        guard still == nil else {return}
        let prior=pet.personality.score
        pet.advance(min(0.08,dt),cursor:view.hovering,follow:tracking)
        if prior != pet.personality.score {prefs.set(pet.personality.score,forKey:Personality.key)}
        showRitual()
        view.needsDisplay=true
        if dt>0 && now-sampleStart>0.5 {metrics.append(dt)}
        if now-sampleStart>=5.5 && !metrics.isEmpty {
            let sorted=metrics.sorted()
            measured=Double(metrics.count)/metrics.reduce(0,+)
            if let url=probeURL {
                let info:[String:Any]=["callbacks":metrics.count,"duration":metrics.reduce(0,+),"callback_hz":measured,
                    "p50_ms":1000*sorted[sorted.count/2],"p95_ms":1000*sorted[sorted.count*95/100],
                    "display_max_hz":panel.screen?.maximumFramesPerSecond ?? 0,
                    "window_visible":panel.isVisible,"window_size":panel.frame.width,"app":"RK800"]
                if let data=try? JSONSerialization.data(withJSONObject:info,options:[.prettyPrinted,.sortedKeys]){
                    try? data.write(to:url,options:.withoutOverwriting)
                }
                probeURL=nil
            }
            metrics.removeAll(keepingCapacity:true);sampleStart=now
        }
    }
    private func updatePlayback(){
        if paused || !panel.isVisible {interruptInput()}
        link?.isPaused = paused || !panel.isVisible
        lastTime=0;sampleStart=CACurrentMediaTime();metrics.removeAll()
    }
    func menuWillOpen(_ menu:NSMenu){interruptInput()}
    func menuNeedsUpdate(_ menu:NSMenu){populate(menu)}
    func makeMenu()->NSMenu {let m=NSMenu();populate(m);return m}
    private func populate(_ m:NSMenu) {
        m.removeAllItems()
        let fps = measured>0 && panel.isVisible && !paused ? "   ·   \(Int(measured.rounded())) Hz" : ""
        m.addItem(withTitle:"RK800   /   CYBERLIFE"+fps,action:nil,keyEquivalent:"")
        func add(_ title:String,_ tag:Int,_ checked:Bool=false,_ key:String=""){
            let item=m.addItem(withTitle:title,action:#selector(command(_:)),keyEquivalent:key)
            item.tag=tag;item.target=self;item.state=checked ? .on : .off
        }
        m.addItem(.separator())
        add(chat.visible ? "收起聊天":"与康纳聊天",40)
        add("长期记忆…",41)
        m.addItem(.separator())
        m.addItem(ritual.menuItem())
        m.addItem(.separator())
        add(pet.on ? "关机 · 显示铭牌" : "开机 · 唤醒康纳",16)
        add("仅在圆盘内跟随鼠标",10,tracking)
        let faces=NSMenu()
        m.addItem(withTitle:"选择表情",action:nil,keyEquivalent:"").submenu=faces
        for k in -1..<Mood.allCases.count {
            let mood=Mood(rawValue:k)
            let i=faces.addItem(withTitle:mood?.title ?? "自然待机",action:#selector(command(_:)),keyEquivalent:"")
            i.tag=31+k;i.target=self
            i.state=(pet.demoTime==nil && mood==pet.selected) ? .on:.off
        }
        add(pet.demoTime == nil ? "演示七种表情" : "结束表情演示",17)
        add("演示犯困与唤醒",18)
        add(paused ? "继续动画" : "暂停动画",11)
        m.addItem(.separator())
        add(pet.colorTime != nil ? "结束灯效演示" : "演示三色灯效 · 9 秒",12)
        add("灯色跟随表情",19,pet.tint == nil)
        m.addItem(.separator())
        for item in Mode.allCases {add(item.label,20+item.rawValue,pet.tint==item)}
        m.addItem(.separator())
        let sub=NSMenu()
        let subitem=m.addItem(withTitle:"表盘大小",action:nil,keyEquivalent:"")
        subitem.submenu=sub
        for value in sizes {
            let i=sub.addItem(withTitle:"\(value) pt",action:#selector(command(_:)),keyEquivalent:"")
            i.tag=value;i.target=self;i.state=Double(value)==size ? .on : .off
        }
        add("移回当前屏幕",13)
        add(panel.isVisible ? "隐藏表盘" : "显示表盘",14)
        m.addItem(.separator());add("退出 RK800",15,false,"q")
    }
    @objc private func command(_ item:NSMenuItem){
        interruptInput()
        cancelTap()
        if (30...37).contains(item.tag) || [17,18].contains(item.tag) {chattingMood=nil}
        switch item.tag {
        case 40:toggleChat()
        case 41:toggleChat(notes:true)
        case 10:tracking.toggle();prefs.set(!tracking,forKey:"noFollow")
        case 11:paused.toggle();updatePlayback()
        case 12:pet.colors();resume()
        case 16:tap()
        case 17:
            if pet.demoTime != nil {pet.choose(nil)}
            else {pet.showAll();prefs.removeObject(forKey:"tint")}
            resume()
        case 18:
            pet.showDoze()
            resume()
        case 30...37:
            pet.choose(Mood(rawValue:item.tag-31))
            resume()
        case 13:
            let s=screenAtPointer().visibleFrame
            move(CGPoint(x:s.maxX-size/2-34,y:s.midY));panel.orderFrontRegardless();updatePlayback()
        case 14:chat.hide();if panel.isVisible {panel.orderOut(nil)} else {panel.orderFrontRegardless()};updatePlayback()
        case 15:NSApp.terminate(nil)
        case 19...22:
            let tone=Mode(rawValue:item.tag-20)
            pet.setTint(tone)
            prefs.set(tone?.rawValue,forKey:"tint")
            resume()
        default:
            if sizes.contains(item.tag){let p=center;size=Double(item.tag);prefs.set(item.tag,forKey:"size");move(p);view.needsDisplay=true}
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
        panel.orderFrontRegardless();updatePlayback();return true
    }
    func applicationWillTerminate(_ notification: Notification) {cancelTap();chat?.hide();link?.invalidate();ritual.stopClock()}
}
