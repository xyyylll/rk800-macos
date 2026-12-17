import AppKit

// Regression checks for the time ritual. Fixed calendar and temporary directories only; no user data is read.
func verifyTimeRitual() {
    var cal=Calendar(identifier:.gregorian)
    cal.timeZone=TimeZone(identifier:"Asia/Shanghai")!
    func at(_ d:Int,_ h:Int,_ m:Int,_ month:Int=12)->Date {
        cal.date(from:DateComponents(year:2026,month:month,day:d,hour:h,minute:m))!
    }
    let minute=60.0

    // Parser: whole-message commands only.
    let accepted:[(String,TimeCommand)]=[
        ("预计30分钟",.start(minutes:30,name:nil)),("预计 45 分钟 写周报",.start(minutes:45,name:"写周报")),
        ("写周报预计1.5小时",.start(minutes:90,name:"写周报")),("计时 20 min",.start(minutes:20,name:nil)),
        ("做完了",.finish),("做完了！",.finish),("取消计时",.cancel),("暂停一下",.pause),("再开工",.resume),
        ("还剩多久？",.status),("下班了",.clockOff),("下班啦~",.clockOff),
        ("18:30下班",.target(ClockTime(hour:18,minute:30))),("6点半下班",.target(ClockTime(hour:18,minute:30))),
        ("下班时间设为 0:05",.target(ClockTime(hour:0,minute:5))),("01:00下班",.target(ClockTime(hour:1,minute:0))),
        ("下班时间 1:30",.target(ClockTime(hour:1,minute:30))),("17:00下班",.target(ClockTime(hour:17,minute:0))),
        ("7点下班",.target(ClockTime(hour:19,minute:0))),("12点下班",.target(ClockTime(hour:12,minute:0))),("取消下班时间",.target(nil)),
    ]
    for (text,command) in accepted {precondition(TimeParser.parse(text) == command,"parse \(text)")}
    for text in ["我今天做完了很多事","下班了吗","下班了？","下班后去哪","预计明天会下雨","你觉得30分钟够吗",
                 "预计30分钟能做完吗","记住：下班了要买菜","做完了吗","康纳，暂停一下好吗","下班\n了",
                 String(repeating:"预计30分钟",count:7)] {
        precondition(TimeParser.parse(text) == nil,"chat \(text)")
    }

    // 1. Work across midnight counts in full.
    var k=TimeKeeper(calendar:cal)
    _=k.apply(.start(minutes:30,name:"夜间修复"),now:at(17,23,50))
    precondition(!k.settle(at(18,0,5)))
    let done=k.apply(.finish,now:at(18,0,20))
    precondition(k.log.history.last!.actual==30*minute && !k.log.history.last!.capped,done)
    precondition(done.contains("实际用了 30 分钟") && done.contains("几乎一致"),done)

    // 2. A forgotten timer is paused at max(6 h, 2 × estimate) and kept out of feedback.
    k=TimeKeeper(calendar:cal)
    _=k.apply(.start(minutes:30,name:nil),now:at(17,9,0))
    precondition(k.settle(at(18,10,0)) && k.log.task!.capped && !k.log.task!.running)
    precondition(k.log.task!.worked(at(18,10,0))==6*3600)
    let capped=k.apply(.finish,now:at(18,10,1))
    precondition(capped.contains("不计入偏差统计") && k.log.history.last!.actual==6*3600,capped)
    for _ in 0..<2 {
        _=k.apply(.start(minutes:30,name:nil),now:at(18,11,0))
        _=k.apply(.finish,now:at(18,11,40))
    }
    precondition(k.feedback()==nil)
    _=k.apply(.start(minutes:30,name:nil),now:at(18,12,0))
    let third=k.apply(.finish,now:at(18,12,40))
    precondition(third.contains("最近 3 次合计实际用时是合计预估的 1.3 倍") && !third.contains("平均"),third)

    // 3. Clock-off pauses; time off does not count; the next day resumes on request.
    k=TimeKeeper(calendar:cal)
    _=k.apply(.start(minutes:120,name:"方案"),now:at(17,20,0))
    let off=k.apply(.clockOff,now:at(17,21,0))
    precondition(!k.log.task!.running && k.clockedOff && off.contains("累计 1 小时") && !off.contains("今天计时"),off)
    precondition(k.apply(.clockOff,now:at(17,21,5)).contains("已经下班"))
    precondition(k.accepts(.resume) && !k.accepts(.pause))
    _=k.apply(.resume,now:at(18,10,0))
    let late=k.apply(.clockOff,now:at(18,10,30))
    precondition(late.contains("累计 1 小时 30 分钟，其中今天 30 分钟") && !late.contains("今天计时"),late)
    _=k.apply(.resume,now:at(18,14,0))
    let mixed=k.apply(.finish,now:at(18,14,30))
    precondition(k.log.history.last!.actual==120*minute,mixed)
    let wrap=k.apply(.clockOff,now:at(18,18,0))
    precondition(wrap.hasPrefix("今天完成 1 项，今天计时 1 小时。"),wrap)

    // Non-finite or huge input never reaches Int conversion.
    for bad in [Double.infinity,.nan,1e300,0,601] {
        var probe=TimeKeeper(calendar:cal)
        precondition(probe.apply(.start(minutes:bad,name:nil),now:at(17,9,0)).contains("1 到 600") && probe.log.task==nil)
        _=spoken(bad*60)
    }
    precondition(TimeParser.parse("预计999999分钟")==nil)

    // Next morning after a clock-off with nothing paused: not still "off".
    k=TimeKeeper(calendar:cal)
    _=k.apply(.clockOff,now:at(17,22,0))
    precondition(k.offToday(at(17,23,0)) && !k.offToday(at(18,9,0)))

    // 4. Nothing to report: a quiet good night, no empty summary.
    k=TimeKeeper(calendar:cal)
    precondition(k.apply(.clockOff,now:at(17,22,0))=="辛苦了，晚安。")

    // 5. Chat only takes commands that fit the state.
    k=TimeKeeper(calendar:cal)
    for c in [TimeCommand.finish,.pause,.cancel,.status,.resume] {precondition(!k.accepts(c))}
    precondition(k.accepts(.clockOff) && k.accepts(.start(minutes:5,name:nil)))
    _=k.apply(.start(minutes:10,name:nil),now:at(17,9,0))
    precondition(k.accepts(.finish) && k.accepts(.pause) && !k.accepts(.resume))
    precondition(k.apply(.start(minutes:10,name:nil),now:at(17,9,1)).contains("还在计时"))
    precondition(k.apply(.cancel,now:at(17,9,2)).contains("不计入") && k.log.history.isEmpty)

    // 6. Reminders: once per target occurrence, before the target only, across midnight.
    k=TimeKeeper(calendar:cal)
    _=k.apply(.target(ClockTime(hour:0,minute:5)),now:at(17,20,0))
    precondition(!k.reminderDue(at(17,23,49)) && k.reminderDue(at(17,23,50)))
    k.markReminded(at(17,23,50))
    precondition(k.log.remindedFor=="2026-12-18")
    for t in [at(17,23,55),at(18,0,0),at(18,0,5),at(18,0,10)] {precondition(!k.reminderDue(t))}
    precondition(k.reminderDue(at(18,23,51)))
    k=TimeKeeper(calendar:cal)
    _=k.apply(.target(ClockTime(hour:18,minute:30)),now:at(17,9,0))
    precondition(!k.reminderDue(at(17,18,14)) && k.reminderDue(at(17,18,15)) && !k.reminderDue(at(17,18,31)))
    k.markReminded(at(17,18,20))
    _=k.apply(.target(ClockTime(hour:18,minute:30)),now:at(17,18,21))
    precondition(!k.reminderDue(at(17,18,25)))
    _=k.apply(.target(ClockTime(hour:18,minute:45)),now:at(17,18,26))
    precondition(k.reminderDue(at(17,18,35)))
    _=k.apply(.clockOff,now:at(17,18,36))
    precondition(!k.reminderDue(at(17,18,40)) && k.reminderDue(at(18,18,40)))
    _=k.apply(.target(nil),now:at(18,9,0))
    precondition(!k.reminderDue(at(18,18,40)))

    // 7. Storage: round trip, permissions, unknown versions.
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("B1-Time-"+UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:root)}
    let store=TimeStore(dir:root.appendingPathComponent("ok"))
    try! store.save(k.log)
    precondition(try! store.load().target==nil && (try! store.load().history.count)==k.log.history.count)
    let mode=(try! FileManager.default.attributesOfItem(atPath:store.file.path))[.posixPermissions] as! NSNumber
    precondition(mode.intValue==0o600)
    var future=TimeLog();future.version=2
    try! store.save(future)
    precondition((try? store.load()) == nil)

    MainActor.assumeIsolated {
        // 8. Restart: a running timer survives a new process and keeps real elapsed time.
        var clock=at(17,23,50)
        let dir=root.appendingPathComponent("desk")
        let a=TimeDesk(directory:dir,calendar:cal)
        a.now={clock}
        precondition(a.reply(to:"做完了")==nil && a.reply(to:"今天好累")==nil)
        precondition(a.reply(to:"预计30分钟 收尾")!.contains("开始计时"))
        clock=at(18,0,20)
        let b=TimeDesk(directory:dir,calendar:cal)
        b.now={clock}
        precondition(b.keeper.log.task?.running == true)
        precondition(b.reply(to:"做完了")!.contains("实际用了 30 分钟"))

        // 9. One reminder per occurrence through the desk, and only when it can be seen.
        var visible=false
        b.canShow={visible}
        _=b.perform(.target(ClockTime(hour:18,minute:30)))
        clock=at(18,18,20)
        b.tick()
        precondition(b.message()==nil && b.keeper.log.remindedFor==nil)
        visible=true
        b.tick()
        precondition(b.message() != nil && b.keeper.log.remindedFor=="2026-12-18")
        clock=at(18,18,29)
        b.tick()
        precondition(b.message()==nil)
        let reopened=TimeDesk(directory:dir,calendar:cal)
        reopened.now={clock}
        reopened.tick()
        precondition(reopened.message()==nil)

        precondition(reopened.keeper.log.looks==nil && reopened.still==nil)

        // 10. The v1 fixture has no bag. Alternate chat and the menu action,
        // reopening between draws to check both persistence and non-replay.
        let legacy=TimeStore(dir:root.appendingPathComponent("legacy"))
        try! FileManager.default.createDirectory(at:legacy.dir,withIntermediateDirectories:true)
        try! Data(#"{"version":1,"history":[],"target":{"hour":18,"minute":30}}"#.utf8).write(to:legacy.file)
        var round=Set<ClockOffLook>(), previous:ClockOffLook?
        var desk=TimeDesk(directory:legacy.dir,calendar:cal)
        precondition(desk.keeper.log.target?.minute==30 && desk.keeper.log.looks==nil)
        desk.now={clock}
        precondition(desk.perform(.start(minutes:15,name:nil)).saved)
        for i in 0..<30 {
            if i%2 == 0 {
                precondition(desk.reply(to:"下班了")!.contains("先暂停"))
            } else {
                desk.clockOff()
                precondition(desk.message() != nil)
            }
            let look=desk.still!
            let saved=try! legacy.load()
            precondition(saved.looks?.last==look && saved.task?.running==false)
            precondition(previous != look && round.insert(look).inserted)
            if i%3==2 {
                precondition(round==Set(ClockOffLook.allCases))
                round.removeAll()
            }
            previous=look
            clock.addTimeInterval(5)
            precondition(desk.reply(to:"收工")!.contains("已经下班"))
            precondition(desk.still==look && desk.keeper.log.looks==saved.looks)
            clock.addTimeInterval(2)
            desk.tick()
            precondition(desk.still==nil)
            desk=TimeDesk(directory:legacy.dir,calendar:cal)
            desk.now={clock}
            precondition(desk.still==nil && desk.keeper.log.looks==saved.looks)
            precondition(desk.perform(.clockOff).saved && desk.still==nil)
            precondition(desk.reply(to:"再开工")!.hasPrefix("继续这项任务"))
            precondition(desk.keeper.log.task?.running==true)
        }
        _=desk.perform(.clockOff)
        precondition(desk.still != nil)
        _=desk.perform(.resume)
        precondition(desk.still==nil)
        _=desk.perform(.clockOff)
        let prior=desk.still!
        clock.addTimeInterval(86400)
        precondition(desk.perform(.clockOff).saved && desk.still != prior)

        // 11. A failed save changes nothing in memory and reports no success.
        let conflict=TimeStore(dir:root.appendingPathComponent("conflict"))
        let failedDesk=TimeDesk(directory:conflict.dir,calendar:cal)
        failedDesk.now={clock}
        try! FileManager.default.createDirectory(at:conflict.file,withIntermediateDirectories:true)
        precondition(!failedDesk.perform(.clockOff).saved && failedDesk.still==nil)
        precondition(failedDesk.keeper.log.offAt==nil && failedDesk.keeper.log.looks==nil)

        let blocked=root.appendingPathComponent("blocked")
        let c=TimeDesk(directory:blocked,calendar:cal)
        c.now={clock}
        try! Data().write(to:blocked)
        let failed=c.perform(.start(minutes:30,name:nil))
        precondition(!failed.saved && failed.text==TimeDesk.unsaved && c.keeper.log.task==nil)
        precondition(c.reply(to:"预计30分钟")==TimeDesk.unsaved && c.keeper.log.task==nil)
    }

    verifyClockOffContours()
    print("Time ritual: parser, midnight, forgotten timer, clock-off, reminders, storage, restart, failure, looks passed")
}

// Register the same ear and face paths used for the fill, clipping and final ink.
// Check that removing translation and rotation alone suffices (no inverse scale).
private func verifyClockOffContours() {
    var points=[CGPoint]()
    for path in [PortraitContour.ears,PortraitContour.face] {
        path.applyWithBlock { element in
            let e=element.pointee
            let n:Int
            switch e.type {
            case .moveToPoint,.addLineToPoint: n=1
            case .addQuadCurveToPoint: n=2
            case .addCurveToPoint: n=3
            case .closeSubpath: n=0
            @unknown default: preconditionFailure()
            }
            for i in 0..<n {points.append(e.points[i])}
        }
    }
    precondition(!points.isEmpty)
    for look in ClockOffLook.allCases {
        let t=look.headTransform
        let angle=atan2(t.b,t.a)
        let undo=CGAffineTransform(rotationAngle:-angle).translatedBy(x:-t.tx,y:-t.ty)
        let error=points.map {p -> CGFloat in
            let q=p.applying(t).applying(undo)
            return hypot(q.x-p.x,q.y-p.y)
        }.max()!
        precondition(error<1e-9)
        print("Portrait \(look.rawValue): \(points.count) registered points, max error \(error)")
    }
}
