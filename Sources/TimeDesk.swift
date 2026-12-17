import AppKit

extension Message {
    // A settled, fully visible plate. Used for one-line time notices; no entrance or fade is driven.
    init(still line:String) {kind = .speech(line,false);age=1;opacity=1}
}

// Native menu, dialogs and the existing notice plate for the time ritual.
// Works on its own from the context and status menus; chat shortcuts are optional.
@MainActor
final class TimeDesk:NSObject {
    private(set) var keeper:TimeKeeper
    private let store:TimeStore
    private(set) var storageOK=true
    private var banner:(text:String,until:Date)?
    private var timer:Timer?
    private var portrait:(look:ClockOffLook,until:Date)?
    private var summary:String?
    var still:ClockOffLook? {portrait?.look}

    func dismissStill() {
        guard portrait != nil else {return}
        portrait=nil
        refresh()
    }
    // Desktop decides whether a notice can be seen right now (dial visible, chat closed).
    var canShow:()->Bool = {true}
    var refresh:()->Void = {}
    var now:()->Date = Date.init

    nonisolated static var defaultDirectory:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("RK800")
    }
    init(directory:URL=TimeDesk.defaultDirectory,calendar:Calendar = .current) {
        store=TimeStore(dir:directory)
        var log=TimeLog()
        do {log=try store.load()} catch {storageOK=false}
        keeper=TimeKeeper(log:log,calendar:calendar)
        super.init()
    }

    func startClock() {
        timer?.invalidate()
        let t=Timer(timeInterval:20,repeats:true) {[weak self] _ in MainActor.assumeIsolated {self?.tick()}}
        t.tolerance=5
        RunLoop.main.add(t,forMode:.common)
        timer=t
        tick()
    }
    func stopClock() {timer?.invalidate();timer=nil}

    static let unsaved="计时记录没能保存，这次操作没有生效。请检查磁盘和文件权限。"

    // Memory only changes after the new state is on disk.
    @discardableResult
    private func commit(_ change:(inout TimeKeeper)->Void)->Bool {
        guard storageOK else {return false}
        var next=keeper
        change(&next)
        do {try store.save(next.log)} catch {storageOK=false;return false}
        keeper=next
        return true
    }
    // Returns the reply and whether it was saved.
    @discardableResult
    func perform(_ command:TimeCommand)->(text:String,saved:Bool) {
        var line=""
        let before=keeper.log.offAt
        guard commit({line=$0.apply(command,now:now())}) else {return (Self.unsaved,false)}
        // Publish only a committed edge, never a reminder, duplicate or restored log.
        if keeper.log.offAt != before {
            banner=nil
            summary=nil
            if command == .clockOff, let look=keeper.log.looks?.last {
                summary=line
                let seconds=6.0
                portrait=(look,now().addingTimeInterval(seconds))
                refresh()
                DispatchQueue.main.asyncAfter(deadline:.now()+seconds) {[weak self] in self?.tick()}
            } else {
                dismissStill()
            }
        }
        return (line,true)
    }
    // Chat entry: only whole-message commands that fit the current state are taken.
    // Everything else returns nil and stays ordinary chat.
    func reply(to text:String)->String? {
        guard let command=TimeParser.parse(text) else {return nil}
        var probe=keeper
        probe.settle(now())
        guard probe.accepts(command) else {return nil}
        return perform(command).text
    }

    func tick() {
        let t=now()
        if let p=portrait, p.until<=t {dismissStill()}
        var probe=keeper
        if probe.settle(t) {commit {$0.settle(t)}}
        if storageOK && keeper.reminderDue(t) && canShow() && commit({$0.markReminded(t)}) {
            flash("快到下班时间了。",seconds:12)
        }
        if let b=banner, b.until<=t {banner=nil;refresh()}
    }
    func message()->Message? {
        guard let b=banner, b.until>now() else {return nil}
        return Message(still:b.text)
    }
    func flash(_ text:String,seconds:Double=6) {
        banner=(text,now().addingTimeInterval(seconds))
        refresh()
        DispatchQueue.main.asyncAfter(deadline:.now()+seconds+0.05) {[weak self] in self?.tick()}
    }

    // MARK: Menu

    func menuItem()->NSMenuItem {
        let root=NSMenuItem(title:"时间与下班",action:nil,keyEquivalent:"")
        let m=NSMenu(title:"时间与下班")
        root.submenu=m
        let t=now()
        var probe=keeper
        if probe.settle(t) {commit {$0.settle(t)}}
        func add(_ title:String,_ action:Selector?,_ menu:NSMenu=m,tag:Int=0,on:Bool=false,enabled:Bool=true)->NSMenuItem {
            let i=menu.addItem(withTitle:title,action:enabled ? action:nil,keyEquivalent:"")
            i.target=self;i.tag=tag;i.state=on ? .on:.off
            return i
        }
        _=add(storageOK ? keeper.status(t):"计时记录无法读写",nil)
        m.addItem(.separator())
        let task=keeper.log.task
        if task == nil {
            let startMenu=NSMenu()
            m.addItem(withTitle:"开始计时",action:nil,keyEquivalent:"").submenu=startMenu
            for minutes in [15,30,45,60,90] {_=add("预计 \(spoken(Double(minutes)*60))",#selector(quickStart(_:)),startMenu,tag:minutes)}
            startMenu.addItem(.separator())
            _=add("自定义分钟与任务名…",#selector(customStart),startMenu)
        } else if let task {
            _=add("做完了",#selector(finish))
            _=add(task.running ? "暂停计时":"再开工 · 继续计时",task.running ? #selector(pause):#selector(resume))
            _=add("取消计时（不计入）",#selector(cancel))
        }
        let recent=NSMenu()
        m.addItem(withTitle:"最近记录",action:nil,keyEquivalent:"").submenu=recent
        if keeper.offToday(t), let summary {_=add(summary,nil,recent)}
        let history=keeper.log.history.suffix(5).reversed()
        if history.isEmpty {_=add("还没有完成的计时",nil,recent)}
        let f=DateFormatter();f.calendar=keeper.calendar;f.timeZone=keeper.calendar.timeZone;f.dateFormat="M/d HH:mm"
        for r in history {
            _=add("\(f.string(from:r.finished))  \(r.name ?? "任务") · 预估 \(spoken(r.estimate)) · 实际 \(spoken(r.actual))\(r.capped ? " · 超长已自动暂停":"")",nil,recent)
        }
        recent.addItem(.separator())
        _=add(keeper.feedback() ?? "至少完成 \(TimeKeeper.feedbackMinimum) 次后给出偏差反馈",nil,recent)
        m.addItem(.separator())
        let targetMenu=NSMenu()
        m.addItem(withTitle:"下班目标"+(keeper.log.target.map {" · \($0.label)"} ?? ""),action:nil,keyEquivalent:"").submenu=targetMenu
        _=add("不设置",#selector(clearTarget),targetMenu,on:keeper.log.target == nil)
        for (h,mm) in [(17,30),(18,0),(18,30),(19,0)] {
            let c=ClockTime(hour:h,minute:mm)
            _=add(c.label,#selector(presetTarget(_:)),targetMenu,tag:h*60+mm,on:keeper.log.target == c)
        }
        targetMenu.addItem(.separator())
        _=add("自定义时间…",#selector(customTarget),targetMenu)
        let off=keeper.offToday(t)
        _=add(off ? "已下班 · 再开工":"下班了",off ? #selector(resume):#selector(clockOff))
        for item in m.items where item.action != nil {item.isEnabled=storageOK}
        return root
    }

    private func alert(_ title:String,_ text:String) {
        NSApp.activate(ignoringOtherApps:true)
        let a=NSAlert()
        a.messageText=title;a.informativeText=text
        a.addButton(withTitle:"好")
        a.runModal()
    }
    // A plate only after the change is saved and did what the item promised; otherwise explain in an alert.
    private func run(_ command:TimeCommand,_ plate:String,title:String="未完成",expect:(TimeKeeper)->Bool = {_ in true}) {
        let result=perform(command)
        if result.saved && expect(keeper) {flash(plate)} else {alert(title,result.text)}
    }
    @objc private func quickStart(_ item:NSMenuItem) {
        run(.start(minutes:Double(item.tag),name:nil),"开始计时 · \(item.tag) 分钟",title:"未开始计时") {$0.log.task?.running == true}
    }
    @objc private func finish() {
        let result=perform(.finish)
        alert(result.saved ? "计时结束":"未完成",result.text)
    }
    @objc private func pause() {run(.pause,"计时已暂停")}
    @objc private func resume() {run(.resume,keeper.log.task == nil ? "好，开工":"继续计时")}
    @objc private func cancel() {run(.cancel,"已取消，不计入")}
    @objc func clockOff() {
        let result=perform(.clockOff)
        guard result.saved else {alert("未完成",result.text);return}
        flash(keeper.log.task == nil ? "今天辛苦了。":"计时已暂停，辛苦了。")
    }
    @objc private func clearTarget() {run(.target(nil),"已取消下班目标")}
    @objc private func presetTarget(_ item:NSMenuItem) {
        let c=ClockTime(hour:item.tag/60,minute:item.tag%60)
        run(.target(c),"下班目标 \(c.label)")
    }
    @objc private func customStart() {
        NSApp.activate(ignoringOtherApps:true)
        let a=NSAlert()
        a.messageText="开始计时"
        a.informativeText="输入预估分钟数（1–600），任务名可留空。"
        let minutes=NSTextField(frame:NSRect(x:0,y:30,width:220,height:24))
        minutes.placeholderString="分钟，例如 40"
        let name=NSTextField(frame:NSRect(x:0,y:0,width:220,height:24))
        name.placeholderString="任务名（可选）"
        let box=NSView(frame:NSRect(x:0,y:0,width:220,height:54))
        box.addSubview(minutes);box.addSubview(name)
        a.accessoryView=box
        a.addButton(withTitle:"开始");a.addButton(withTitle:"取消")
        a.window.initialFirstResponder=minutes
        guard a.runModal() == .alertFirstButtonReturn else {return}
        let value=Double(minutes.stringValue.trimmingCharacters(in:.whitespaces)) ?? 0
        guard value.isFinite, (1...TimeKeeper.longest).contains(value) else {
            alert("未开始计时","预估请填 1 到 600 之间的分钟数。")
            return
        }
        let label=String(name.stringValue.prefix(20))
        let idle=keeper.log.task == nil
        run(.start(minutes:value,name:label.isEmpty ? nil:label),"开始计时 · \(spoken(value*60))",title:"未开始计时") {idle && $0.log.task != nil}
    }
    @objc private func customTarget() {
        NSApp.activate(ignoringOtherApps:true)
        let a=NSAlert()
        a.messageText="下班目标时间"
        a.informativeText="到点前 15 分钟用铭牌提示一次；说过下班就不再提醒；跨零点的目标也只提醒一次。"
        let picker=NSDatePicker(frame:NSRect(x:0,y:0,width:120,height:28))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.calendar=keeper.calendar;picker.timeZone=keeper.calendar.timeZone
        let initial=keeper.log.target ?? ClockTime(hour:18,minute:30)
        picker.dateValue=keeper.calendar.date(bySettingHour:initial.hour,minute:initial.minute,second:0,of:now()) ?? now()
        a.accessoryView=picker
        a.addButton(withTitle:"设定");a.addButton(withTitle:"取消")
        guard a.runModal() == .alertFirstButtonReturn else {return}
        let c=keeper.calendar.dateComponents([.hour,.minute],from:picker.dateValue)
        let time=ClockTime(hour:c.hour ?? 18,minute:c.minute ?? 30)
        run(.target(time),"下班目标 \(time.label)")
    }
}
