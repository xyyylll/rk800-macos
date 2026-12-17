import Foundation

// Time awareness and the end-of-day ritual. Pure model: no AppKit, no network, no activity monitoring.
// Only what the user explicitly enters (an estimate, "done", "off work") is recorded.

struct WorkSpan:Codable,Equatable {
    var start:Date
    var end:Date?
}

func overlap(_ spans:[WorkSpan],_ from:Date,_ to:Date)->TimeInterval {
    spans.reduce(0) {$0+max(0,min($1.end ?? to,to).timeIntervalSince(max($1.start,from)))}
}

struct WorkTask:Codable,Equatable {
    var name:String?
    var estimate:TimeInterval
    var spans:[WorkSpan]
    // A forgotten span was auto-paused at its limit. Such a task stays out of the bias feedback.
    var capped=false
    var running:Bool {spans.last.map {$0.end == nil} ?? false}
    func worked(_ now:Date)->TimeInterval {
        spans.reduce(0) {$0+max(0,($1.end ?? now).timeIntervalSince($1.start))}
    }
}

struct WorkRecord:Codable,Equatable {
    var name:String?
    var estimate:TimeInterval
    var actual:TimeInterval
    var finished:Date
    var capped:Bool
    var spans:[WorkSpan]
}

struct ClockTime:Codable,Equatable {
    var hour:Int
    var minute:Int
    var label:String {String(format:"%02d:%02d",hour,minute)}
}

enum ClockOffLook:String, Codable, CaseIterable {
    case smile, tilt, glasses
}

// Persist only the shuffle state. A displayed portrait never survives a restart.
struct LookBag:Codable,Equatable {
    private(set) var last:ClockOffLook?
    private var remaining:[ClockOffLook]=[]

    mutating func draw() {
        if remaining.isEmpty {
            repeat {remaining=ClockOffLook.allCases.shuffled()} while remaining.last == last
        }
        last=remaining.removeLast()
    }
}

struct TimeLog:Codable {
    var version=1
    var task:WorkTask?
    var history:[WorkRecord]=[]
    var target:ClockTime?
    // Calendar date (yyyy-MM-dd) of the target occurrence that was already announced.
    var remindedFor:String?
    var offAt:Date?
    var looks:LookBag? // Absent in older version 1 files.
}

enum TimeCommand:Equatable {
    case start(minutes:Double,name:String?)
    case finish, cancel, pause, resume, status, clockOff
    case target(ClockTime?)
}

func spoken(_ seconds:TimeInterval)->String {
    guard seconds.isFinite, abs(seconds)<1e9 else {return "—"}
    let total=Int((seconds/60).rounded())
    if total<1 {return "不到 1 分钟"}
    if total<60 {return "\(total) 分钟"}
    return total%60 == 0 ? "\(total/60) 小时":"\(total/60) 小时 \(total%60) 分钟"
}

struct TimeKeeper {
    static let historyLimit=20, feedbackWindow=5, feedbackMinimum=3
    static let lead:TimeInterval=15*60
    static let longest=600.0
    // A working day ends at 04:00, so work past midnight still belongs to the evening it started in.
    static let dayTurn:TimeInterval=4*3600
    var log:TimeLog
    let calendar:Calendar

    init(log:TimeLog=TimeLog(),calendar:Calendar = .current) {
        self.log=log
        self.calendar=calendar
    }

    func day(_ date:Date)->String {
        let d=calendar.dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",d.year ?? 0,d.month ?? 0,d.day ?? 0)
    }
    func workdayStart(_ now:Date)->Date {
        calendar.startOfDay(for:now.addingTimeInterval(-Self.dayTurn)).addingTimeInterval(Self.dayTurn)
    }
    var clockedOff:Bool {log.offAt != nil && log.task?.running != true}
    func offToday(_ now:Date)->Bool {
        clockedOff && log.offAt! >= workdayStart(now)
    }
    private func title(_ task:WorkTask)->String {task.name.map {"「\($0)」"} ?? "这项任务"}
    static func limit(_ task:WorkTask)->TimeInterval {max(6*3600,2*task.estimate)}

    // A running span that was clearly forgotten is paused at its limit. Midnight itself never cuts work.
    @discardableResult
    mutating func settle(_ now:Date)->Bool {
        guard var task=log.task, let last=task.spans.last, last.end == nil else {return false}
        let end=last.start.addingTimeInterval(Self.limit(task))
        guard now>end else {return false}
        task.spans[task.spans.count-1].end=end
        task.capped=true
        log.task=task
        return true
    }

    // Whether a chat sentence should be taken as a command now. Without a matching timer
    // everyday sentences like 做完了 or 暂停一下 stay ordinary chat.
    func accepts(_ command:TimeCommand)->Bool {
        switch command {
        case .finish,.cancel,.status: return log.task != nil
        case .pause: return log.task?.running == true
        case .resume: return log.task?.running == false || clockedOff
        case .start,.clockOff,.target: return true
        }
    }

    mutating func apply(_ command:TimeCommand,now:Date)->String {
        settle(now)
        switch command {
        case .start(let minutes,let name): return start(minutes:minutes,name:name,now:now)
        case .finish: return finish(now)
        case .cancel: return cancel()
        case .pause: return pause(now)
        case .resume: return resume(now)
        case .status: return status(now)
        case .clockOff: return clockOff(now)
        case .target(let time): return setTarget(time)
        }
    }

    private mutating func start(minutes:Double,name:String?,now:Date)->String {
        guard minutes.isFinite, minutes>=1, minutes<=Self.longest else {return "预估请在 1 到 600 分钟之间。"}
        if let task=log.task {
            return "\(title(task))还在\(task.running ? "计时":"暂停")，先说「做完了」「取消计时」或「再开工」。"
        }
        let clean=name?.trimmingCharacters(in:.whitespacesAndNewlines)
        log.task=WorkTask(name:clean?.isEmpty == false ? clean:nil,estimate:minutes*60,spans:[WorkSpan(start:now)])
        log.offAt=nil
        return "收到。\(title(log.task!))预计 \(spoken(minutes*60))，开始计时。"
    }

    private mutating func finish(_ now:Date)->String {
        guard var task=log.task else {return "现在没有在计时。"}
        if task.running {task.spans[task.spans.count-1].end=now}
        let actual=task.worked(now)
        log.history.append(WorkRecord(name:task.name,estimate:task.estimate,actual:actual,finished:now,capped:task.capped,spans:task.spans))
        log.history=Array(log.history.suffix(Self.historyLimit))
        log.task=nil
        let gap=actual-task.estimate
        var line="\(title(task))实际用了 \(spoken(actual))，预估 \(spoken(task.estimate))"
        if abs(gap)<60 {line+="，几乎一致。"}
        else {line+="，\(gap>0 ? "多":"少")了 \(spoken(abs(gap)))。"}
        if task.capped {line+="中间有一段长时间没结束，已按上限自动暂停，这条不计入偏差统计。"}
        if let note=feedback() {line+=note}
        return line
    }

    private mutating func cancel()->String {
        guard let task=log.task else {return "现在没有在计时。"}
        log.task=nil
        return "已取消\(title(task))的计时，不计入记录。"
    }

    private mutating func pause(_ now:Date)->String {
        guard var task=log.task else {return "现在没有在计时。"}
        guard task.running else {return "\(title(task))已经暂停了。"}
        task.spans[task.spans.count-1].end=now
        log.task=task
        return "已暂停\(title(task))，累计用了 \(spoken(task.worked(now)))。"
    }

    private mutating func resume(_ now:Date)->String {
        log.offAt=nil
        guard var task=log.task else {return "好，开工。需要计时可以说「预计30分钟」。"}
        guard !task.running else {return "\(title(task))一直在计时。"}
        task.spans.append(WorkSpan(start:now))
        log.task=task
        return "继续\(title(task))，之前累计 \(spoken(task.worked(now)))。"
    }

    func status(_ now:Date)->String {
        var parts:[String]=[]
        if let task=log.task {
            let used=task.worked(now), left=task.estimate-used
            let state=task.running ? (left>=0 ? "还剩约 \(spoken(left))":"已超出预估 \(spoken(-left))"):"已暂停"
            parts.append("\(title(task))累计 \(spoken(used))，预估 \(spoken(task.estimate))，\(state)。")
        } else {parts.append("现在没有在计时。")}
        if let target=log.target {parts.append("下班目标 \(target.label)。")}
        return parts.joined()
    }

    private mutating func setTarget(_ time:ClockTime?)->String {
        if time != log.target {
            log.target=time
            log.remindedFor=nil
        }
        guard let time else {return "已取消下班目标，之后不再提醒。"}
        return "下班目标设为 \(time.label)，到点前 15 分钟提醒一次。"
    }

    private mutating func clockOff(_ now:Date)->String {
        if offToday(now) {return "已经下班了，好好休息。"}
        let from=workdayStart(now)
        var lines:[String]=[]
        let done=log.history.filter {$0.finished>=from}
        if !done.isEmpty {
            let today=done.reduce(0) {$0+overlap($1.spans,from,now)}
            lines.append("今天完成 \(done.count) 项，今天计时 \(spoken(today))。")
        }
        if var task=log.task {
            if task.running {task.spans[task.spans.count-1].end=now;log.task=task}
            let today=overlap(task.spans,from,now)
            let note=today>=60 && today<task.worked(now)-59 ? "，其中今天 \(spoken(today))":""
            lines.append("\(title(task))先暂停，累计 \(spoken(task.worked(now)))\(note)，不算完成，下次说「再开工」继续。")
        }
        log.offAt=now
        var bag=log.looks ?? LookBag()
        bag.draw()
        log.looks=bag
        if !done.isEmpty, let note=feedback() {lines.append(note)}
        lines.append(lines.isEmpty ? "辛苦了，晚安。":"辛苦了，明天见。")
        return lines.joined()
    }

    // Finished, uncapped records only; silent until there are enough of them.
    func feedback()->String? {
        let recent=log.history.filter {!$0.capped && $0.estimate>0}.suffix(Self.feedbackWindow)
        guard recent.count>=Self.feedbackMinimum else {return nil}
        let ratio=recent.reduce(0) {$0+$1.actual}/recent.reduce(0) {$0+$1.estimate}
        let times=String(format:"%.1f",ratio)
        let head="最近 \(recent.count) 次合计实际用时是合计预估的 \(times) 倍"
        if ratio>1.1 {return head+"，下次可以多留一点。"}
        if ratio<0.9 {return head+"，你比自己估得快。"}
        return head+"，预估很准。"
    }

    // The target occurrence that the reminder window [target-15min, target) currently falls in.
    func upcoming(_ now:Date)->Date? {
        guard let t=log.target else {return nil}
        for offset in [0,1] {
            guard let base=calendar.date(byAdding:.day,value:offset,to:now),
                  let at=calendar.date(bySettingHour:t.hour,minute:t.minute,second:0,of:base) else {continue}
            if now>=at-Self.lead && now<at {return at}
        }
        return nil
    }
    func reminderDue(_ now:Date)->Bool {
        guard let at=upcoming(now), log.remindedFor != day(at) else {return false}
        // Already clocked off for this stretch of work: stay quiet.
        if clockedOff, let off=log.offAt, off>at-12*3600 {return false}
        return true
    }
    mutating func markReminded(_ now:Date) {
        if let at=upcoming(now) {log.remindedFor=day(at)}
    }
}

enum TimeParser {
    private static func match(_ pattern:String,_ text:String)->[String?]? {
        guard let re=try? NSRegularExpression(pattern:pattern),
              let m=re.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) else {return nil}
        return (0..<m.numberOfRanges).map {Range(m.range(at:$0),in:text).map {String(text[$0])}}
    }
    private static let unit=#"(\d{1,3}(?:\.\d)?)\s*(分钟|分|min|mins|小时|个小时|h)"#
    private static let clock=#"(\d{1,2})\s*(?:[:：]\s*(\d{2})|点\s*(半|\d{1,2})?\s*分?)"#

    private static func minutes(_ value:String?,_ unit:String?)->Double? {
        guard let v=value.flatMap(Double.init) else {return nil}
        return ["小时","个小时","h"].contains(unit ?? "") ? v*60:v
    }
    private static func name(_ raw:String?)->String?? {
        let trimmed=(raw ?? "").trimmingCharacters(in:CharacterSet(charactersIn:" ，,：:、-—"))
        if trimmed.isEmpty {return .some(nil)}
        // A question is ordinary chat, never a task name.
        if trimmed.contains(where:{"?？吗呢吧".contains($0)}) {return nil}
        return .some(trimmed)
    }
    private static func clockTime(_ h:String?,_ m:String?,_ half:String?)->ClockTime? {
        guard var hour=h.flatMap(Int.init) else {return nil}
        var minute=m.flatMap(Int.init) ?? 0
        // "18:30" / "01:00" are already 24-hour. Only the spoken 点 form is read as evening: 6点半 → 18:30.
        if m == nil {
            if let half {minute = half == "半" ? 30:(Int(half) ?? -1)}
            if (1...11).contains(hour) {hour+=12}
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else {return nil}
        return ClockTime(hour:hour,minute:minute)
    }

    // Whole-message match only. Anything longer or looser stays ordinary chat.
    static func parse(_ raw:String)->TimeCommand? {
        var text=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        while let last=text.last, "。.!！~～ ".contains(last) {text.removeLast()}
        guard !text.isEmpty, text.count<=30, !text.contains("\n") else {return nil}
        if match(#"^(做完了|做完啦|完成了|完成啦|搞定了|搞定啦|弄完了)$"#,text) != nil {return .finish}
        if match(#"^(取消计时|撤销计时|误计|计错了|这次不算)$"#,text) != nil {return .cancel}
        if match(#"^(暂停计时|先暂停|暂停一下)$"#,text) != nil {return .pause}
        if match(#"^(再开工|重新开工|开工|开工了|继续计时|继续工作)$"#,text) != nil {return .resume}
        if match(#"^(还剩多久|还剩多少时间|计时状态|用了多久)[?？]?$"#,text) != nil {return .status}
        if match(#"^(下班了|下班啦|下班|收工了|收工)$"#,text) != nil {return .clockOff}
        if match(#"^(取消下班时间|取消下班目标|不设下班时间|清除下班时间)$"#,text) != nil {return .target(nil)}
        if let g=match("^"+clock+#"\s*下班$"#,text) ?? match(#"^下班(?:时间|目标)\s*(?:设为|设成|改为|定在|是)?\s*"#+clock+"$",text) {
            return clockTime(g[1],g[2],g[3]).map {.target($0)}
        }
        if let g=match(#"^(?:预计|预估|估计|计时)\s*"#+unit+#"\s*(.{0,20})$"#,text),
           let m=minutes(g[1],g[2]), case .some(let n)=name(g[3]) {return .start(minutes:m,name:n)}
        if let g=match(#"^(.{1,20}?)\s*(?:预计|预估|计时)\s*"#+unit+"$",text),
           let m=minutes(g[2],g[3]), case .some(let n)=name(g[1]) {return .start(minutes:m,name:n)}
        return nil
    }
}

struct TimeStore {
    let dir:URL
    var file:URL {dir.appendingPathComponent("time-ritual.json")}
    func load()throws->TimeLog {
        guard FileManager.default.fileExists(atPath:file.path) else {return TimeLog()}
        let decoder=JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let log=try decoder.decode(TimeLog.self,from:Data(contentsOf:file))
        guard log.version == 1 else {throw ChatFailure("计时记录版本无法识别。")}
        return log
    }
    func save(_ log:TimeLog)throws {
        let fm=FileManager.default
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let encoder=JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        // A permissions failure must not publish a new bag or offAt on disk.
        let data=try encoder.encode(log)
        let stage=dir.appendingPathComponent(".time-ritual-"+UUID().uuidString)
        try data.write(to:stage,options:.withoutOverwriting)
        do {
            try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:stage.path)
            guard rename(stage.path,file.path)==0 else {throw POSIXError(.init(rawValue:errno) ?? .EIO)}
        } catch {
            try? fm.removeItem(at:stage)
            throw error
        }
    }
}
