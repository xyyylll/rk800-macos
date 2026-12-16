import SwiftUI
import AppKit

private let chatBlue=Color(red:0.02,green:0.41,blue:0.76)
private let bubbleTint=Color(red:0.90,green:0.947,blue:0.99)

struct ChatPill:View {
    let show:()->Void
    var body:some View {
        HStack(spacing:11) {
            Button(action:show){Image(systemName:"square.and.pencil").frame(width:29,height:35)}.help("与康纳聊天")
            Divider().frame(height:17)
            Image(systemName:"waveform").foregroundStyle(.secondary).help("语音尚未开放")
        }.font(.system(size:17,weight:.medium)).buttonStyle(.plain)
            .frame(width:96,height:42).background(.regularMaterial,in:Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.6)))
    }
}

struct ChatBubble:View {
    @ObservedObject var m:ChatModel
    let close:()->Void
    @FocusState private var typing:Bool
    @State private var removing:Turn?

    private func line(_ s:String,_ mine:Bool)->some View {
        HStack {
            if mine {Spacer(minLength:34)}
            Text(s).font(.system(size:14)).lineSpacing(2).textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
                .padding(.horizontal,12).padding(.vertical,9)
                .background(mine ? bubbleTint:Color.white.opacity(0.92),in:RoundedRectangle(cornerRadius:15))
            if !mine {Spacer(minLength:34)}
        }.frame(maxWidth:.infinity)
    }

    private var header:some View {
        HStack(spacing:9) {
            Circle().stroke(m.waiting ? Color.yellow:chatBlue,lineWidth:2).frame(width:9,height:9)
            Text(m.showingNotes ? "长期记忆":"康纳").font(.system(size:14,weight:.semibold))
            Spacer()
            if m.showingNotes {
                Button("返回对话"){m.showingNotes=false;typing=true}
            } else {
                Menu {
                    Button("新对话"){m.select();typing=true}.disabled(m.waiting)
                    Menu("历史对话") {
                        ForEach(m.archive.threads.indices.reversed(),id:\.self){ i in
                            let t=m.archive.threads[i]
                            Button((m.archive.active==i ? "✓  ":"")+String(t.turns.first?.question.prefix(18) ?? "新对话")){
                                m.select(i);typing=true
                            }
                        }
                    }.disabled(m.waiting)
                    Divider()
                    Button("记忆 · \(m.archive.notes.count)"){m.showingNotes=true}
                    Button("导出人设和记忆…",action:m.export).disabled(!m.storageOK)
                } label:{Image(systemName:"ellipsis").frame(width:24,height:24)}
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("对话与记忆")
            }
            Button(action:close){Image(systemName:"xmark").frame(width:21,height:24)}.help("收起 · Esc")
        }.buttonStyle(.plain).padding(.horizontal,16).frame(height:44)
    }

    private var notes:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Text("右键点自己的消息，或用「记住：」开头即可收藏。发送时附带最近 24 条记忆，每条最多 320 字。")
                    .font(.system(size:12)).foregroundStyle(.secondary).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                ForEach(m.archive.pins.reversed()) { t in
                    HStack {
                        Text(m.archive.notes[t.id] ?? "").textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                        Spacer()
                        Button("移除"){removing=t}.buttonStyle(.plain).foregroundStyle(chatBlue).fixedSize()
                    }.padding(12).background(.white,in:RoundedRectangle(cornerRadius:13))
                }
                if let t=removing {
                    Text("移出记忆后，原对话仍会保留这条消息。")
                    HStack {
                        Button("取消"){removing=nil}
                        Button("确认移除"){m.bookmark(t);removing=nil}
                    }
                }
            }.padding(14)
        }
    }

    private var transcript:some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing:9) {
                    if m.archive.turns.isEmpty {line("我在听。",false)}
                    ForEach(m.archive.turns){ t in
                        line(t.question,true)
                            .contextMenu {
                                if m.archive.notes[t.id] == nil {
                                    Button("加入长期记忆"){m.bookmark(t)}
                                } else {Button("查看长期记忆"){m.showingNotes=true}}
                            }
                        if m.archive.notes[t.id] != nil {
                            HStack {Spacer();Label("已记住",systemImage:"bookmark.fill").font(.caption).foregroundStyle(chatBlue)}
                        }
                        if let answer=t.answer {
                            line(answer,false).id(t.id)
                        } else if !m.waiting && m.archive.turns.last?.id==t.id && !m.retryable {
                            Button("未收到回复，重新发送",action:m.request).disabled(!m.storageOK)
                        } else if m.archive.turns.last?.id != t.id {
                            Text("未收到回复").font(.caption)
                        }
                    }
                    if m.waiting {HStack{ProgressView().controlSize(.small);Text("正在分析…");Spacer()}}
                    Color.clear.frame(height:1).id("bottom")
                }.padding(.horizontal,13).padding(.top,10)
            }.defaultScrollAnchor(.bottom)
            .onAppear {reader.scrollTo("bottom",anchor:.bottom)}
            .onChange(of:m.waiting){_,busy in
                if !busy,let t=m.archive.turns.last, t.answer != nil {reader.scrollTo(t.id,anchor:.top)}
                else {reader.scrollTo("bottom",anchor:.bottom)}
            }
            .onChange(of:m.archive.active){_,_ in reader.scrollTo("bottom",anchor:.bottom)}
        }
    }

    private var composer:some View {
        VStack(spacing:4) {
            if m.text.count>2000 {Text("单条消息最多 2,000 字").font(.caption)}
            HStack(spacing:7) {
                TextField("和康纳说点什么…",text:$m.draft,axis:.vertical)
                    .lineLimit(1...3).focused($typing).textFieldStyle(.plain).onSubmit{m.send()}.font(.system(size:14))
                Button(action:m.send){
                    Image(systemName:"arrow.up").font(.system(size:14,weight:.semibold)).foregroundStyle(.white)
                        .frame(width:28,height:28).background(m.canSend ? chatBlue:Color.gray.opacity(0.45),in:Circle())
                }.buttonStyle(.plain).disabled(!m.canSend).help("发送至 OpenAI，附带近期对话和已保存的记忆")
            }.padding(.leading,13).padding(.trailing,7).padding(.vertical,7)
                .background(.white,in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).strokeBorder(.black.opacity(0.09)))
            if m.archive.turns.isEmpty {
                Text("本机保存 · 发送时将近期对话和记忆交给 OpenAI").font(.system(size:10)).foregroundStyle(.secondary)
            }
        }.padding(.horizontal,10).padding(.bottom,10).padding(.top,3)
    }

    var body:some View {
        VStack(spacing:0) {
            header
            Divider().opacity(0.5)
            if !m.notice.isEmpty {
                HStack{Text(m.notice).font(.caption);if m.retryable {Button("重试",action:m.request)}}.padding(6)
            }
            if m.showingNotes {notes} else {transcript;composer}
        }
        .frame(width:316,height:m.bubbleHeight)
        .background(.regularMaterial,in:RoundedRectangle(cornerRadius:23))
        .overlay(RoundedRectangle(cornerRadius:23).strokeBorder(.white.opacity(0.65)))
        .onAppear{typing=true}
        .onChange(of:m.focusToken){_,_ in typing = !m.showingNotes}
        .onChange(of:m.showingNotes){_,_ in removing=nil}
        .onExitCommand(perform:close)
    }
}
