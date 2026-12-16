import AppKit
import ImageIO

// Offline stage at the main display's logical resolution. No window capture or live inputs.
private let width=1512, height=982
private func canvas(_ w:Int=width,_ h:Int=height)->CGContext {
    CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,
              space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
}
private func textLine(_ c:CGContext, _ t:String, _ x:Double, _ y:Double, _ size:Double,
                      bold:Bool=false, alignCenter:Bool=false, opacity:Double=1) {
    let font=NSFont.systemFont(ofSize:size,weight:bold ? .semibold:.medium)
    let line=CTLineCreateWithAttributedString(NSAttributedString(string:t,attributes:[.font:font,.foregroundColor:NSColor.white.withAlphaComponent(opacity)]))
    c.textMatrix = .identity
    let box=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
    c.textPosition=pt(x-(alignCenter ? box.midX : 0),y-box.midY)
    CTLineDraw(line,c)
}
private func rounded(_ c:CGContext,_ rect:CGRect,_ radius:Double,_ fill:CGColor) {
    c.setFillColor(fill)
    c.addPath(CGPath(roundedRect:rect,cornerWidth:radius,cornerHeight:radius,transform:nil))
    c.fillPath()
}
private func wallpaper() throws -> CGImage {
    let path="/System/Library/Desktop Pictures/Sonoma.heic"
    guard let collection=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil),
          let picture=CGImageSourceCreateImageAtIndex(collection,0,nil) else {throw CocoaError(.fileReadCorruptFile)}
    let c=canvas(width*2,height*2)
    c.scaleBy(x:2,y:2)
    let scale=max(1512.0/Double(picture.width),982.0/Double(picture.height))
    let w=Double(picture.width)*scale,h=Double(picture.height)*scale
    c.interpolationQuality = .high
    c.draw(picture,in:CGRect(x:(1512-w)/2,y:(982-h)/2,width:w,height:h))
    c.setFillColor(CGColor(gray:0.02,alpha:0.20))
    c.fill(CGRect(x:0,y:944,width:1512,height:38))
    let mid=963.0
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-0.5),blur:1,color:CGColor(gray:0,alpha:0.33))
    textLine(c,"",20,mid,18)
    textLine(c,"访达",53,mid,14,bold:true)
    for (i,name) in ["文件","编辑","显示","前往","窗口","帮助"].enumerated() {
        textLine(c,name,105+50*Double(i),mid,13.5)
    }
    func symbol(_ name:String,_ x:Double,_ size:Double) {
        guard let icon=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:size,weight:.medium)),
              let img=icon.cgImage(forProposedRect:nil,context:nil,hints:nil) else {return}
        let w=size*Double(img.width)/Double(img.height)
        let r=CGRect(x:x-w/2,y:mid-size/2,width:w,height:size)
        c.saveGState()
        c.clip(to:r,mask:img)
        c.setFillColor(CGColor(gray:1,alpha:1));c.fill(r)
        c.restoreGState()
    }
    symbol("circle.circle",1225,18);symbol("battery.100",1265,15)
    symbol("wifi",1305,15);symbol("magnifyingglass",1341,15);symbol("switch.2",1375,16)
    textLine(c,"周三  17:48",1422,mid,13)
    c.restoreGState()

    let services="/System/Library/CoreServices/"
    let apps=[services+"Finder.app","/Applications/Safari.app"] +
        ["Messages","Mail","Maps","Photos","FaceTime","Notes","Reminders","Music","App Store","System Settings","Utilities/Terminal"].map{"/System/Applications/"+$0+".app"}
    var icons=apps.map{NSWorkspace.shared.icon(forFile:$0)}
    if let bin=NSImage(contentsOfFile:services+"Dock.app/Contents/Resources/trashempty@2x.png"){icons.append(bin)}
    let high=Double(icons.count)*31+17.0
    let dock=CGRect(x:2.5,y:491-high/2,width:34,height:high)
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-1),blur:6,color:CGColor(gray:0,alpha:0.24))
    rounded(c,dock,11,CGColor(gray:0.93,alpha:0.40))
    c.restoreGState()
    c.setStrokeColor(CGColor(gray:1,alpha:0.36));c.setLineWidth(0.65)
    c.addPath(CGPath(roundedRect:dock,cornerWidth:11,cornerHeight:11,transform:nil));c.strokePath()
    for (i,icon) in icons.enumerated() {
        let last=i==icons.count-1
        let yy=Double(dock.maxY)-20.5-Double(i)*31-(last ? 7.0:0)
        if last {
            c.setFillColor(CGColor(gray:0,alpha:0.22))
            c.fill(CGRect(x:7,y:yy+19,width:25,height:0.75))
        }
        icon.size=NSSize(width:64,height:64)
        if let im=icon.cgImage(forProposedRect:nil,context:nil,hints:nil) {
            c.draw(im,in:CGRect(x:5,y:yy-15,width:30,height:30))
        }
        if [0,1,7].contains(i) {
            c.setFillColor(CGColor(gray:0.03,alpha:0.70))
            c.fillEllipse(in:CGRect(x:3.5,y:yy-1.25,width:2.5,height:2.5))
        }
    }
    return c.makeImage()!
}
private func arrow(_ c:CGContext,_ position:CGPoint,_ t:Double) {
    c.saveGState()
    c.translateBy(x:position.x,y:position.y)
    for click in [1.0,28.1] {
        let phase=(t-click)/0.35
        if phase >= 0 && phase<1 {
            let r=5+14*ease(phase)
            c.setStrokeColor(CGColor(gray:1,alpha:1-phase));c.setLineWidth(1.4)
            c.strokeEllipse(in:CGRect(x:-r,y:-r,width:r*2,height:r*2))
        }
    }
    c.setShadow(offset:CGSize(width:0,height:-1),blur:2,color:CGColor(gray:0,alpha:0.4))
    c.setLineJoin(.round);c.setLineWidth(1.35)
    c.setStrokeColor(CGColor(gray:1,alpha:1));c.setFillColor(CGColor(gray:0.06,alpha:1))
    c.move(to:.zero)
    for p in [pt(0,-16),pt(4.4,-11.9),pt(7.6,-18.5),pt(10.7,-17),pt(7.4,-10.6),pt(13.6,-10.2)] { c.addLine(to:p) }
    c.closePath();c.drawPath(using:.fillStroke)
    c.restoreGState()
}

func desktopDemo() throws {
    let back=try wallpaper()
    let art=CompanionArt()
    let wide=CommandLine.arguments.contains("--wide")
    let contact=CommandLine.arguments.contains("--proof")
    let proof=canvas(1512,4*328)
    let indices=[15,170,260,385,534,642,770,900,1092,1250,1404,1750]
    let path:[(Double,CGPoint)]=[
        (0,pt(1085,520)),(0.92,pt(1436,605)),(2.42,pt(1436,605)),
        (3.10,pt(1373,635)),(3.95,pt(1464,628)),(4.64,pt(1250,680)),
        (5.28,pt(1440,590)),(6.40,pt(1202,467)),(7.18,pt(917,387)),
        (26.4,pt(917,387)),(28.0,pt(1204,480)),(28.6,pt(1204,480)),(29.74,pt(976,500))]
    var pet=Companion(seed:3)
    var cachedBack:CGImage?
    var lastZoom = -1.0
    for i in 0..<(30*60) {
        try autoreleasepool {
            let t=Double(i)/60
            var pointer=path[0].1
            for (a,b) in zip(path,path.dropFirst()) {
                let u=ease((t-a.0)/(b.0-a.0))
                pointer.x += (b.1.x-a.1.x)*u
                pointer.y += (b.1.y-a.1.y)*u
            }
            let drag=ease((t-5.28)/1.12)
            let center=pt(1418-238*drag,623-123*drag)
            let relative=pt(Double(pointer.x-center.x)/60,Double(center.y-pointer.y)/60)
            if i==60 || i==1686 {pet.toggle()}
            if i==390 {pet.showAll()}
            pet.advance(1/60,cursor:t>5.28 && t<6.4 ? nil : relative,allowContact:false)
            if contact && !indices.contains(i) {return}
            let zoom=wide ? 0 : ease((t-6.8)/1.55)-ease((t-25.45)/1.6)
            let z=1+2.7*zoom
            let frame=canvas()
            // Interpolate camera translation together with scale so no screen edge is exposed.
            let dx = -3610*zoom
            let dy = -1348*zoom
            if lastZoom != zoom || cachedBack==nil {
                let bg=canvas()
                bg.interpolationQuality = .medium
                bg.draw(back,in:CGRect(x:dx,y:dy,width:1512*z,height:982*z))
                cachedBack=bg.makeImage()
                lastZoom=zoom
            }
            frame.draw(cachedBack!,in:CGRect(x:0,y:0,width:1512,height:982))
            frame.saveGState()
            frame.translateBy(x:dx,y:dy);frame.scaleBy(x:z,y:z)
            art.draw(frame,center:center,size:120,pet:pet)
            arrow(frame,pointer,t)
            frame.restoreGState()
            let alpha=ease((t-7.9)/0.46)-ease((t-25.2)/0.47)
            if !wide && alpha>0 {
                let m=pet.mood
                frame.saveGState()
                frame.setAlpha(alpha)
                rounded(frame,CGRect(x:650,y:143,width:212,height:52),26,CGColor(srgbRed:0.025,green:0.054,blue:0.13,alpha:0.65))
                textLine(frame,m.title,704,169,21,bold:true,alignCenter:true)
                for k in 0..<7 {
                    let weight=pet.frame.lids[k]
                    let radius=3.1+weight*1.55
                    let cx=751.0+Double(k)*14.0
                    frame.setFillColor(CGColor(gray:1,alpha:0.32+0.68*weight))
                    frame.fillEllipse(in:CGRect(x:cx-radius,y:169-radius,width:2*radius,height:2*radius))
                }
                frame.restoreGState()
            }
            if contact,let k=indices.firstIndex(of:i) {
                proof.draw(frame.makeImage()!,in:CGRect(x:k%3*504,y:328*(3-k/3),width:504,height:328))
            } else {
                try FileHandle.standardOutput.write(contentsOf:Data(bytesNoCopy:frame.data!,count:width*height*4,deallocator:.none))
            }
        }
    }
    if contact {
        let image=NSBitmapImageRep(cgImage:proof.makeImage()!)
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments.last!),options:.withoutOverwriting)
    }
}

// A quiet desktop, with the same artwork and click-through message geometry as the app.
func interactionMovie(showcase:Bool=false) throws {
    let bg=try wallpaper()
    let art=CompanionArt()
    let center=pt(340,578)
    let size=156.0, r=size/2
    let dial=CGRect(x:center.x-r-8,y:center.y-r-8,width:size+16,height:size+16)
    let layout=NoticeView.placement(dial:dial,visible:CGRect(x:38,y:0,width:1474,height:944))
    let frame=canvas()
    var cached:CGImage?
    var lastScale=0.0
    // Share the same lens, pointer and captions across both chapters.
    func draw(_ pet:Companion,_ q:CGPoint,zoom:Double,focusX:Double,
              caption:String,chapter:Int,alpha:Double,fade:Double,click:Double = -1) throws {
        let z=1+zoom*2.33, dx=(focusX-3.33*Double(center.x))*zoom, dy=(448-3.33*Double(center.y))*zoom
        if z != lastScale || cached==nil {
            let tile=canvas()
            tile.interpolationQuality = .medium
            tile.draw(bg,in:CGRect(x:dx,y:dy,width:1512*z,height:982*z))
            cached=tile.makeImage()
            lastScale=z
        }
        frame.draw(cached!,in:CGRect(x:0,y:0,width:1512,height:982))
        frame.saveGState()
        frame.translateBy(x:dx,y:dy);frame.scaleBy(x:z,y:z)
        art.draw(frame,center:center,size:size,pet:pet)
        if let message=Message(pet) {
            let origin=pt(layout.frame.minX+18,layout.frame.minY+12)
            drawMessage(frame,origin:origin,side:layout.side,state:message)
        }
        arrow(frame,pt(center.x+q.x*r,center.y-q.y*r),click)
        frame.restoreGState()
        if alpha>0 {
            frame.saveGState()
            frame.setAlpha(alpha)
            let plate=CGColor(srgbRed:0.018,green:0.055,blue:0.12,alpha:0.79)
            if showcase {
                let title=chapter==1 ? "开关机与表情" : "互动彩蛋"
                let x=686.0
                rounded(frame,CGRect(x:544,y:48,width:424,height:64),32,plate)
                textLine(frame,chapter==1 ? "01":"02",584,80,19,bold:true,alignCenter:true,opacity:0.78)
                textLine(frame,title,x-4,80,20,bold:true,alignCenter:true)
                frame.setFillColor(CGColor(srgbRed:0.38,green:0.85,blue:1,alpha:0.75))
                frame.fill(CGRect(x:769,y:67,width:1.5,height:26))
                textLine(frame,caption,864,80,23,bold:true,alignCenter:true)
            } else {
                let w=84+Double(caption.count)*24
                rounded(frame,CGRect(x:756-w/2,y:51,width:w,height:55),27.5,plate)
                textLine(frame,caption,756,78,22,bold:true,alignCenter:true)
            }
            frame.restoreGState()
        }
        if fade<1 {
            frame.setFillColor(CGColor(srgbRed:0.018,green:0.04,blue:0.09,alpha:1-fade))
            frame.fill(CGRect(x:0,y:0,width:1512,height:982))
        }
        try FileHandle.standardOutput.write(contentsOf:Data(bytesNoCopy:frame.data!,count:width*height*4,deallocator:.none))
    }
    if showcase {
        var pet=Companion(seed:41)
        let length=27.5
        var seen=Set<Int>()
        for i in 0..<Int(length*60) {
            try autoreleasepool {
                let t=Double(i)/60, remaining=length-t
                let press=t<13 ? 2.4:24.65
                let approach=ease((t-press+0.86)/0.76)-ease((t-press-0.09)/0.57)
                let q=pt(1.54-0.91*approach,0.68-0.36*approach)
                if i==144 || i==1479 {pet.toggle()}
                if i==246 {pet.showAll()}
                pet.advance(1/60,cursor:Power.contains(q) ? q:nil,allowContact:false)
                if pet.demoTime != nil {seen.insert(pet.mood.rawValue)}
                let title=t<1.64 ? "RK800":t<4.1 ? "单击开机":t<24 ? pet.mood.title:"单击关机"
                let zoom=ease((t-0.21)/1.43)
                try draw(pet,q,zoom:zoom,focusX:756,caption:title,chapter:1,
                         alpha:ease(t/0.5)*ease(remaining/0.38),fade:ease(remaining/0.32),click:t-press+1)
            }
        }
        precondition(seen.count==7 && pet.wake.serial==1 && !pet.on)
        cached=nil
    }
    for take in SceneTake.allCases {
        var pet=take.makePet()
        for i in 0..<Int((60*take.duration).rounded()) {
            try autoreleasepool {
                let t=Double(i)/60, remaining=take.duration-t
                let q=take.point(t)
                pet.advance(1/60,cursor:Power.contains(q) ? q:nil)
                let zoom=take == .gaze && !showcase ? ease((t-0.45)/1.69):take == .alive ? ease((remaining-0.45)/1.66):1.0
                let fadeIn=take == .gaze && !showcase ? 1:ease(t/0.24)
                let fadeOut=take == .alive ? 1:ease(remaining/0.24)
                try draw(pet,q,zoom:zoom,focusX:458,caption:take.name,chapter:2,
                         alpha:zoom*ease(t/0.42)*ease(remaining/0.36),fade:min(fadeIn,fadeOut))
            }
        }
    }
}
