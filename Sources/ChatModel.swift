import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ChatModel:ObservableObject {
    @Published var archive=Archive()
    @Published var draft=""
    @Published var waiting=false
    @Published var notice=""
    @Published var storageOK=true
    @Published var showingNotes=false
    @Published var retryable=false
    let vault:Vault
    let gpt:GPT
    @Published var focusToken=0
    var reaction:((Mood?)->Void)?
    // Returns a reply only for an explicit whole-message time command.
    var localReply:((String)->String?)?
    var isExporting=false
    private var release:Task<Void,Never>?
    init(vault:Vault,gpt:GPT) {
        self.vault=vault
        self.gpt=gpt
        do {archive=try vault.load()}
        catch {storageOK=false;notice="记录无法读取，已暂停写入并保留原文件。"}
    }
    var bubbleHeight:CGFloat {
        if showingNotes || !notice.isEmpty || !archive.turns.isEmpty {return 368}
        return draft.isEmpty ? 184:234
    }
    var canSend:Bool {storageOK && !waiting && !text.isEmpty && text.count <= 2000}
    var text:String {draft.trimmingCharacters(in:.whitespacesAndNewlines)}
    @discardableResult
    func commit(_ update:(inout Archive)->Void)->Bool {
        guard storageOK else {return false}
        var next=archive
        update(&next)
        do {
            try vault.save(next)
            archive=next
            notice=""
            retryable=false
            return true
        } catch {
            notice="本机记录未能保存，请检查磁盘和文件权限。"
            return false
        }
    }
    func select(_ index:Int?=nil) {
        guard !waiting else {return}
        if commit({ a in
            if let index {a.active=index} else {a.start()}
        }) {
            draft=""
            showingNotes=false
            react(nil)
        }
    }
    func bookmark(_ t:Turn) {
        commit { a in
            if a.notes[t.id] != nil { a.notes[t.id]=nil } else { a.pin(t) }
        }
    }
    func export() {
        isExporting=true
        defer {isExporting=false}
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.json]
        panel.nameFieldStringValue="Connor-Memory.json"
        panel.message="只导出康纳的人设和长期记忆。文件是明文，请妥善保存。"
        guard panel.runModal() == .OK, let destination=panel.url else {return}
        do {
            let data=try archive.portable(card:gpt.card)
            try data.write(to:destination,options:.withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:destination.path)
        } catch { notice="导出未完成，请选择一个新的文件名并检查写入权限。" }
    }
    func react(_ value:Mood?) {
        release?.cancel()
        reaction?(value)
        if value == .pleased || value == .question {
            release=Task { [weak self] in
                try? await Task.sleep(for:.seconds(2.3))
                if !Task.isCancelled {self?.reaction?(nil)}
            }
        }
    }
    func send() {
        guard canSend else {return}
        let message=text
        if let reply=localReply?(message) {
            if commit({$0.answerLocally(message,reply)}) {draft=""}
            return
        }
        let pin=["记住：","记住:","请记住：","请记住:"].contains{message.hasPrefix($0)}
        guard commit({$0.add(message,remember:pin)}) else {return}
        draft=""
        request()
    }
    func request() {
        guard !waiting,storageOK,let last=archive.turns.last,last.answer == nil else {return}
        let snapshot=archive
        waiting=true
        notice=""
        retryable=false
        react(.focus)
        Task {
            do {
                let reply=try await gpt.reply(snapshot)
                if !commit({$0.complete(reply)}) {archive.complete(reply)}
                react(.pleased)
            } catch {
                notice=(error as? ChatFailure)?.label ?? "网络连接中断。消息已留在本机。"
                retryable=true
                react(.question)
            }
            waiting=false
        }
    }
}
