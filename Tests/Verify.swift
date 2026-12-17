import Foundation

func verify(_ gpt:GPT,live:Bool) async throws {
    let vault=Vault(dir:FileManager.default.temporaryDirectory.appendingPathComponent("B1-Check-"+UUID().uuidString))
    var a=try vault.load()
    a.add("记住：我的小狗叫芝麻。",remember:true)
    a.complete("芝麻。")
    a.add("临时对话的代号是芒果。",remember:false)
    a.complete("收到。")
    a.start()
    try vault.save(a)
    var b=try vault.load()
    b.add("我的小狗叫什么？你喜欢狗吗？",remember:false)
    let input=b.input().description
    precondition(input.contains("芝麻") && !input.contains("芒果") && b.notes.count==1)
    let exported=String(decoding:try b.portable(card:gpt.card),as:UTF8.self)
    precondition(exported.contains("芝麻") && !exported.contains("芒果") && !exported.contains("OPENAI_API_KEY") && exported.contains("RK800"))
    var c=b
    c.notes.removeAll()
    precondition(!c.input().description.contains("芝麻"))
    let attrs=try FileManager.default.attributesOfItem(atPath:vault.file.path)
    precondition((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    var local=Archive()
    local.answerLocally("预计30分钟","收到。")
    local.add("你好",remember:false)
    precondition(!local.input().description.contains("预计30分钟") && local.input().count==1)
    print("PASS restore, pin, isolate, forget, portable export, permissions, local time turns")
    if live {
        let response=try await gpt.reply(b)
        print("记忆",response)
        guard response.contains("芝麻") else {throw ChatFailure("未命中书签")}
        b.complete(response)
        b.add("那汉克的狗呢？",remember:false)
        print("上下文",try await gpt.reply(b))
        for q in ["不想听建议，就坐一会儿吧。","康纳，我想听听你怎么理解搭档和指令发生冲突的时刻。慢慢说，能讲讲你为什么会犹豫吗？"] {
            var isolated=Archive()
            isolated.add(q,remember:false)
            print(q,try await gpt.reply(isolated))
        }
    }
}
