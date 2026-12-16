import AppKit
import QuartzCore

// Static optical surfaces are prepared once, in premultiplied sRGB.
// At display time the compositor only changes opacities and one angle.
private typealias RGB = SIMD3<Double>
private let space = CGColorSpace(name: CGColorSpace.sRGB)!
private let pixelFormat = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
private func clamp(_ x: Double) -> Double { min(1, max(0,x)) }
private func blend(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a+(b-a)*clamp(t) }
private func falloff(_ x: Double) -> Double { exp(-x*x) }
private func color(_ r: Double,_ g: Double,_ b: Double) -> CGColor {
    CGColor(colorSpace: space, components:[r,g,b,1])!
}
func bitmap(_ n: Int) -> CGContext {
    CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,space:space,bitmapInfo:pixelFormat.rawValue)!
}
func engraving(_ ctx: CGContext,_ n:Int) {
    ctx.saveGState()
    ctx.scaleBy(x:Double(n)/1000,y:Double(n)/1000)
    ctx.setFillColor(color(0.98,0.99,1))
    ctx.saveGState()
    ctx.translateBy(x:241,y:477)
    ctx.scaleBy(x:1.0,y:1.0)
    func polygon(_ pts:[(Double,Double)]) {
        ctx.beginPath()
        for (i,p) in pts.enumerated() {
            if i==0 {ctx.move(to:CGPoint(x:p.0,y:p.1))}
            else {ctx.addLine(to:CGPoint(x:p.0,y:p.1))}
        }
        ctx.closePath();ctx.fillPath()
    }
    func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ t:Double) {
        ctx.move(to:CGPoint(x:x+t,y:y))
        for p in [(x+w-t,y),(x+w,y+t),(x+w,y+h-t),(x+w-t,y+h),(x+t,y+h),(x,y+h-t),(x,y+t)] {
            ctx.addLine(to:CGPoint(x:p.0,y:p.1))
        }
        ctx.closePath()
    }
    // Cut-corner telemetry numerals with open counters at small sizes.
    ctx.beginPath();box(0,56,86,86,11)
    ctx.addRect(CGRect(x:25,y:79,width:35,height:40));ctx.fillPath(using:.evenOdd)
    ctx.fill(CGRect(x:0,y:0,width:25,height:142))
    polygon([(30,62),(57,62),(89,0),(60,0)])
    ctx.fill(CGRect(x:107,y:0,width:25,height:142))
    polygon([(127,77),(165,142),(195,142),(153,72),(196,0),(165,0),(127,65)])
    ctx.beginPath()
    let x=215.0
    let path=[(10.0,0.0),(76,0),(86,10),(86,61),(77,71),(86,80),(86,132),(76,142),(10,142),(0,132),(0,80),(9,71),(0,61),(0,10)]
    for (k,p) in path.enumerated() {
        let point=CGPoint(x:x+p.0,y:p.1)
        if k==0 {ctx.move(to:point)} else {ctx.addLine(to:point)}
    }
    ctx.closePath()
    for y in [23,82] {ctx.addRect(CGRect(x:240,y:y,width:36,height:37))}
    ctx.fillPath(using:.evenOdd)
    for xx in [324.0,432.0] {
        ctx.beginPath();box(xx,0,86,142,11)
        ctx.addRect(CGRect(x:xx+25,y:23,width:36,height:96));ctx.fillPath(using:.evenOdd)
    }
    ctx.restoreGState()
    let word = NSMutableAttributedString()
    for (piece,weight) in [("CYBER","Medium"),("LIFE","Bold")] {
        let font=NSFont(name:"AvenirNext-"+weight,size:66) ?? NSFont.systemFont(ofSize:66,weight:.medium)
        word.append(NSAttributedString(string:piece,attributes:[.font:font,.kern:21.0,.foregroundColor:NSColor.white]))
    }
    let line=CTLineCreateWithAttributedString(word)
    ctx.textMatrix = .identity
    let b=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
    ctx.textPosition=CGPoint(x:500-b.midX,y:401-b.midY)
    CTLineDraw(line,ctx)
    ctx.restoreGState()
}
struct Surfaces {
    let dial, breath, arc, flash:CGImage
    init(_ mode: Mode, size n:Int=512) {
        func rgb(_ hex: Int) -> RGB {
            RGB(Double(hex >> 16), Double((hex >> 8) & 255), Double(hex & 255)) / 255
        }
        let led,peak: RGB
        switch mode {
        case .ice:    led=rgb(0x42BEFF); peak=rgb(0xA5F1FF)
        case .yellow: led=rgb(0xFFEF48); peak=rgb(0xFFF88A)
        case .red:    led=rgb(0xFF3735); peak=rgb(0xFF8680)
        }
        let layers=(0..<4).map{_ in bitmap(n)}
        let pixels=layers.map{$0.data!.assumingMemoryBound(to:UInt8.self)}
        @inline(__always) func put(_ index:Int,_ i:Int,_ rgb:RGB,_ a:Double) {
            let p=pixels[index]+i, alpha=clamp(a)*255
            p[0]=UInt8(clamp(rgb.x)*alpha+0.49);p[1]=UInt8(clamp(rgb.y)*alpha+0.49)
            p[2]=UInt8(clamp(rgb.z)*alpha+0.49);p[3]=UInt8(alpha+0.49)
        }
        for j in 0..<n {
            let y=1-(Double(j)+0.5)*2/Double(n)
            for k in 0..<n {
                let x=(Double(k)+0.5)*2/Double(n)-1
                let r=sqrt(x*x+y*y)
                if r>1.003 {continue}
                let i=(j*n+k)*4, edge=clamp((1-r)*Double(n)/2+0.5)
                let top=clamp(0.5+0.47*y-0.13*x)
                let light=0.65*falloff((x+0.23)/0.40)*top+0.28*falloff((x-0.47)/0.29)*(1-top)
                var metal=RGB(0.13,0.16,0.23)+RGB(0.50,0.54,0.61)*(0.26*top+light)
                metal *= 0.52+0.53*falloff((r-0.985)/0.011)
                metal += RGB(0.58,0.68,0.81)*(falloff((r-0.991)/0.0037)*(0.23+light))
                metal *= 1-0.78*falloff((r-0.962)/0.009)
                let d=r-0.86
                let core=falloff(d/0.023)
                let halo=falloff(d/0.084)
                var glass=RGB(0.019,0.038,0.168)+RGB(0.025,0.04,0.125)*(0.5*r+0.42*top)
                glass += led*(halo*0.18+falloff(d/0.044)*0.21)
                glass=blend(glass,led,0.90*core)
                glass += led*(0.055*falloff((r-0.70)/0.20))
                glass *= 1-0.70*falloff((r-0.951)/0.018)
                let face=blend(glass,metal,(r-0.954)*320+0.5)
                put(0,i,face,edge)
                if abs(d)>0.28 {continue}
                let bound=clamp((0.95-r)*36)
                let ray=falloff(atan2(y,x)/0.51)
                put(1,i,blend(led,peak,0.57*core),bound*(0.44*halo+0.48*core))
                put(2,i,blend(peak,RGB(repeating:1),0.96*core*ray),bound*ray*(core*0.79+0.58*falloff(d/0.059)+0.25*falloff(d/0.115)))
                put(3,i,blend(peak,RGB(repeating:1),0.85*core),bound*(0.75*core+0.52*halo))
            }
        }
        dial=layers[0].makeImage()!; breath=layers[1].makeImage()!
        arc=layers[2].makeImage()!;flash=layers[3].makeImage()!
    }
}
final class Instrument: CALayer {
    private let plate=CALayer(), lume=CALayer(), beam=CALayer(), pulse=CALayer()
    private var surfaces:[Mode:Surfaces]=[:]
    private var all:[CALayer]{[plate,lume,beam,pulse]}
    override init(){
        super.init()
        for l in all {l.minificationFilter = .trilinear;addSublayer(l)}
        setMode(.ice)
    }
    override init(layer:Any){super.init(layer:layer)}
    required init?(coder:NSCoder){fatalError()}
    func resize(_ side:Double){
        bounds=CGRect(x:0,y:0,width:side,height:side)
        for l in all {l.bounds=bounds;l.position=CGPoint(x:side/2,y:side/2)}
    }
    func setMode(_ mode:Mode) {
        if surfaces[mode]==nil {surfaces[mode]=Surfaces(mode)}
        let a=surfaces[mode]!
        for (layer,im) in zip(all,[a.dial,a.breath,a.arc,a.flash]){layer.contents=im}
    }
    func apply(_ l:Light) {
        beam.setAffineTransform(CGAffineTransform(rotationAngle:l.angle))
        lume.opacity=Float(l.glow);beam.opacity=Float(l.beam);pulse.opacity=Float(l.pulse)
    }
}
