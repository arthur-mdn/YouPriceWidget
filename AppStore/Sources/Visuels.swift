import AppKit
import CoreGraphics
import Foundation
import ImageIO
typealias F = CGFloat
typealias R = CGRect
typealias P = CGPoint
typealias C = NSColor
let white=C.white
func col(_ hex:Int, _ alpha:F=1)->C { C(srgbRed:F(hex>>16)/255,green:F((hex>>8)&255)/255,blue:F(hex&255)/255,alpha:alpha) }
let navy = col(0x062242),blue = col(0x005CCD),sky=col(0x89C6FF),ice=col(0xD4EEFF),mist=col(0xF5FAFF)
let cs=CGColorSpace(name:CGColorSpace.sRGB)!
var g:CGContext { NSGraphicsContext.current!.cgContext }
func canvas(_ file:String,_ w:Int,_ h:Int,alpha:Bool=false,unit:F?=nil,_ render:()->Void) {
 autoreleasepool {
 let fmt = alpha ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast
 let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:cs,bitmapInfo:fmt.rawValue)!
 NSGraphicsContext.saveGraphicsState()
 NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
 ctx.translateBy(x:0,y:F(h))
 let k = F(w)/(unit ?? F(w))
 ctx.scaleBy(x:k,y:-k)
 ctx.interpolationQuality = .high
 ctx.setShouldAntialias(true)
 render()
 NSGraphicsContext.restoreGraphicsState()
 let out=URL(fileURLWithPath:file)
 let jpg=file.hasSuffix(".jpg")
 let dst=CGImageDestinationCreateWithURL(out as CFURL,(jpg ? "public.jpeg":"public.png") as CFString,1,nil)!
 CGImageDestinationAddImage(dst,ctx.makeImage()!,[kCGImageDestinationLossyCompressionQuality:0.93] as CFDictionary)
 if !CGImageDestinationFinalize(dst){fatalError(file)}
 }
}
func grad(_ colors:[C])->CGGradient { CGGradient(colorsSpace:cs,colors:colors.map{$0.cgColor} as CFArray,locations:nil)! }
func linear(_ colors:[C],_ a:P,_ b:P) {g.drawLinearGradient(grad(colors),start:a,end:b,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])}
func light(_ x:F,_ y:F,_ r:F,_ c:C){let pt=P(x:x,y:y);g.drawRadialGradient(grad([c,c.withAlphaComponent(0)]),startCenter:pt,startRadius:0,endCenter:pt,endRadius:r,options:[])}
func round(_ r:R,_ radius:F)->CGPath {CGPath(roundedRect:r,cornerWidth:radius,cornerHeight:radius,transform:nil)}
func box(_ r:R,_ radius:F,_ color:C){g.setFillColor(color.cgColor);g.addPath(round(r,radius));g.fillPath()}
func font(_ size:F,_ weight:NSFont.Weight = .heavy)->NSFont {
 let base = NSFont.systemFont(ofSize:size,weight:weight)
 return NSFont(descriptor:base.fontDescriptor.withDesign(.rounded)!,size:size)!
}
func label(_ str:String,_ x:F,_ y:F,_ size:F,_ maxW:F,_ color:C,_ weight:NSFont.Weight = .heavy,kern:F = -0.035,left:Bool=false){
 let attr:[NSAttributedString.Key:Any]=[.font:font(size,weight),.foregroundColor:color,.kern:kern*size]
 let txt=NSAttributedString(string:str,attributes:attr)
 let k=min(1,maxW/txt.size().width)
 g.saveGState()
 g.translateBy(x:x,y:y)
 g.scaleBy(x:k,y:k)
 txt.draw(at:P(x:left ? 0 : -txt.size().width/2,y:-txt.size().height/2))
 g.restoreGState()
}
func ring(_ x:F,_ y:F,_ rad:F,_ width:F,_ c:C){
 g.setStrokeColor(c.cgColor);g.setLineWidth(width);g.strokeEllipse(in:R(x:x-rad,y:y-rad,width:rad*2,height:rad*2))
}
func draw(_ im:CGImage,_ rect:R) {
 g.saveGState()
 g.translateBy(x:rect.minX,y:rect.maxY)
 g.scaleBy(x:1,y:-1)
 g.draw(im,in:R(origin:.zero,size:rect.size));g.restoreGState()
}
func read(_ path:String)->CGImage {
 let src=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil)!
 return CGImageSourceCreateImageAtIndex(src,0,nil)!
}
// À exécuter depuis le dossier Sources sur une copie du kit.
let target = CommandLine.arguments.count > 1 ? CommandLine.arguments[1]+"/" : "../"
try FileManager.default.createDirectory(atPath:target+"Planches",withIntermediateDirectories:true)
let formats:[(String,String,Int,Int)]=[
 ("iphone","Medias/iPhone-Moyen",1206,2622),
 ("max","Medias/iPhone-Grand",1320,2868),
 ("duo","Medias/Duo-Exterieur",1398,2034),
 ("open","Medias/Duo-Interieur",2853,2007),
 ("pad","iPad-A-valider/Captures",2064,2752)
]
let names=["01-Forfait","02-Compteurs","03-Jauge","04-Verrouillage","05-Voyage"]
let copy=[
 ("Votre forfait,","en un coup d’œil.",""),
 ("Internet, SMS","et appels.","Ensemble ou séparément."),
 ("Combien de Go","reste-t-il ?","Affichez le solde ou la consommation."),
 ("Sur l’écran","verrouillé.","Deux formats, sans numéro affiché."),
 ("Votre forfait","en voyage.","Une enveloppe commune à l’UE et aux DOM.")
]
func shadow(_ blur:F,_ y:F,_ c:C){ g.setShadow(offset:CGSize(width:0,height:y),blur:blur*g.ctm.a,color:c.cgColor) }
func tickRing(_ x:F,_ y:F,_ radius:F,_ opacity:F) {
 g.saveGState();g.translateBy(x:x,y:y)
 g.setLineCap(.round)
 for i in 0..<90 {
    let a=F(i)*2*F.pi/90
    let major=i%5==0
    let r0=radius-(major ? 42:18)
    g.setStrokeColor(col(0xFFFFFF,opacity*(major ? 1:0.65)).cgColor)
    g.setLineWidth(major ? 6:4)
    g.move(to:P(x:cos(a)*r0,y:sin(a)*r0))
    g.addLine(to:P(x:cos(a)*radius,y:sin(a)*radius))
    g.strokePath()
 }
 g.restoreGState()
}
func bubble(_ x:F,_ y:F,_ radius:F,_ strength:F=1) {
 let r=R(x:x-radius,y:y-radius,width:2*radius,height:2*radius)
 g.saveGState()
 g.addEllipse(in:r);g.clip()
 linear([col(0x96E4FF,0.68*strength),col(0x188EFF,0.04),col(0x47B1FF,0.35*strength)],P(x:x-radius*0.52,y:y-radius),P(x:x+radius*0.65,y:y+radius))
 light(x-radius*0.66,y-radius*0.87,radius*0.65,col(0xFFFFFF,strength*0.76))
 light(x+radius*0.44,y+radius*0.94,radius*0.52,col(0xB9FCFF,strength*0.75))
 g.restoreGState()
 ring(x,y,radius,2.4,col(0xD6F4FF,0.52*strength))
}
func art(_ num:Int,_ W:F,_ H:F){
 let X=W/2
 let big = W > H
 let u=P(x:0,y:0),v=P(x:0.23*W,y:H)
 switch num{
 case 0:
    linear([col(0xEFF9FF),col(0xACCFFF),col(0x278DFF),col(0x065CD0)],u,v)
    light(X,H*0.42,W*0.63,col(0xDEFBFF,0.78))
    let r=big ? W*0.44:W*0.61
    bubble(X,H*0.53+r*0.68,r)
    tickRing(X,H*0.53+r*0.68,r-25,0.85)
    for i in 1...4 {ring(X,H*0.53+r*0.68,r+F(i)*26,1.8,col(0xE2F8FF,0.46))}
 case 1:
    linear([col(0x061831),col(0x073062),col(0x0863CE)],u,v)
    light(W*(big ? 0.84:0.15),H*0.78,W*0.79,col(0x0F94FF,0.95))
    for j in 0...8 {ring(W*0.78,H*0.71,W*0.45+F(j)*30,1.7,col(0xADDFFF,0.27))}
    bubble(W*0.94,H*0.53,W*0.31,0.76)
    bubble(W*0.04,H*0.88,W*0.18,0.83)
 case 2:
    linear([col(0xF5FBFF),col(0xDDEEFF),col(0xAFD8FF)],u,v)
    light(X,H*0.6,W*0.54,col(0xFCFFFF,0.9))
    if big {g.saveGState();g.translateBy(x:355,y:-117)}
    let rad=min(W*0.65,H*0.367)
    let yy=H*0.631
    for i in 0..<4 {ring(X,yy,rad+F(i)*24,2,col(0x83BFFF,0.6))}
    ring(X,yy,rad-42,46,col(0x8AC6FF,0.54))
    g.saveGState()
    g.setStrokeColor(col(0x218DFD,0.84).cgColor)
    g.setLineWidth(46)
    g.setLineCap(.round)
    g.addArc(center:P(x:X,y:yy),radius:rad-42,startAngle:-F.pi*0.5,endAngle:F.pi*0.46,clockwise:false)
    g.strokePath();g.restoreGState()
    tickRing(X,yy,rad-94,0.95)
    if big {g.restoreGState()}
 case 3:
    linear([col(0x000D29),col(0x042C58),col(0x061028)],u,v)
    if big {g.saveGState();g.translateBy(x:350,y:-160)}
    let cy=H*(big || H>1700 ? 0.618:0.718),rr=min(W*0.85,H*0.54)
    light(X,cy-rr*0.32,rr*1.35,col(0x037CFF,0.82))
    light(X,cy-rr*0.4,rr*1.01,col(0x4AD4FF,0.8))
    for i in 0..<7 {ring(X,cy+rr*0.26,rr*0.92+F(i)*25,1.8,col(0x8BCBFF,0.25))}
    let p=P(x:X,y:cy+rr*0.28)
    let r=rr*0.99
    g.saveGState()
    g.addEllipse(in:R(x:p.x-r,y:p.y-r,width:2*r,height:2*r));g.clip()
    linear([col(0xB1F5FF),col(0x1482FD),col(0x07419A),col(0x021D53),col(0x050E27)],P(x:X,y:p.y-r),P(x:X,y:p.y-r*0.35))
    light(X-0.65*r,p.y-r,0.85*r,col(0x61ECFF,0.5))
    light(X+0.9*r,p.y+0.6*r,1.1*r,col(0x1362DF,0.65))
    g.restoreGState()
    ring(p.x,p.y,r,3,col(0xC6EFFF,0.5))
    if big {g.restoreGState()}
 case 4:
    linear([col(0xF2FAFF),col(0xB8E5FF),col(0x219EFF)],u,v)
    light(W*0.7,H*0.48,W*0.72,col(0xC4F1FF,0.91))
    let r=min(W*0.68,H*0.57)
    g.saveGState();g.translateBy(x:X,y:H*0.52+r*0.52);g.rotate(by:-0.32)
    bubble(0,0,r)
    g.setStrokeColor(col(0xFFFFFF,0.7).cgColor);g.setLineWidth(2.2)
    for i in 1...5{
        let d=r*sin(F(i)*F.pi/10)
        g.strokeEllipse(in:R(x:-d,y:-r,width:d*2,height:2*r))
    }
    for i in -5...5{
        let a=F(i)*F.pi/12,yy=r*sin(a),d=r*cos(a)
        g.move(to:P(x:-d,y:yy));g.addQuadCurve(to:P(x:d,y:yy),control:P(x:0,y:yy+0.24*d));g.strokePath()
    }
    g.restoreGState()
 default:break
 }
}
func pic(_ name:String,_ x:F,_ y:F,_ width:F,sh:F=0.25,angle:F=0){
 let im=read("raw/"+name+".png")
 let h=width*F(im.height)/F(im.width)
 g.saveGState();g.translateBy(x:x,y:y);g.rotate(by:angle)
 if sh>0 {shadow(width*0.064,22,col(0x001539,sh))}
 draw(im,R(x:-width/2,y:-h/2,width:width,height:h));g.restoreGState()
}
func screen(_ name:String,_ x:F,_ y:F,_ w:F,cutTop:F=0,cutBottom:F=0,cutRight:F=0,radius:F=72,edge:F=10){
 let original=read("raw/"+name+".png")
 let crop=R(x:0,y:cutTop,width:F(original.width)-cutRight,height:F(original.height)-cutTop-cutBottom)
 let im=original.cropping(to:crop)!
 let h=w*F(im.height)/F(im.width)
 let r=R(x:x-w/2,y:y,width:w,height:h)
 g.saveGState()
 let outer=r.insetBy(dx:-edge,dy:-edge)
 shadow(54,34,col(0x012964,0.34))
 box(outer,radius+edge,white)
 g.restoreGState()
 g.saveGState()
 g.addPath(round(outer,radius+edge));g.clip()
 linear([white,col(0xA1C9F0),col(0xFAFDFF),col(0xA9D6FF),white],P(x:r.minX,y:y),P(x:r.maxX,y:y+h*0.64))
 g.restoreGState()
 g.saveGState();g.addPath(round(r,radius));g.clip()
 draw(im,r);g.restoreGState()
}
func padPane(_ name:String,_ x:F,_ y:F,_ w:F) {
 screen("pad-"+name,x,y,w,cutTop:1020,cutBottom:940,radius:46,edge:8)
}
func renderPoster(_ device:String,_ num:Int,_ W:F,_ H:F){
 let wide=device=="open",tall=device=="iphone" || device=="max",pad=device=="pad",outer=device=="duo"
 let X=W/2
 let dark=num==1 || num==3
 let first=dark ? white : navy,second=dark ? sky:blue
 let t=copy[num]
 art(num,W,H)
 let base:F = tall ? (num==0 ? 195:219) : (wide ? 107:130)
 let fs:F = tall ? 117 : (wide ? 94 : 99)
 let line=fs*1.03
 let willSplit=wide && num>0 && num<4
 let cx:F=willSplit ? 74:X
 let textWidth=willSplit ? 585:W*0.9
 let fs2=willSplit ? 85:fs
 let yy=willSplit ? H*0.375:base
 label(t.0,cx,yy,fs2,textWidth,first,.heavy,left:willSplit)
 label(t.1,cx,yy+line,fs2,textWidth,second,.heavy,left:willSplit)
 if !t.2.isEmpty {
    if willSplit {
        label(t.2,cx,yy+line+102,40,550,iceIf(dark),.medium,kern:-0.02,left:true)
    } else {
        label(t.2,cx,yy+line+(tall ? 132:105),tall ? 49:42,W*0.88,iceIf(dark),.medium,kern:-0.018)
    }
 }
 let mid=H*(tall ? 0.615:0.641)
 switch num {
 case 0,4:
    let im=num==0 ? "1":"5"
    if tall {
        let start=H*(num==0 ? 0.265:0.304)
        screen(device+"-"+im,X,start,num==0 ? 903:695,cutTop:111,cutBottom:47,radius:65,edge:10)
    } else if outer {
        screen(device+"-"+im,X,num==0 ? 360:438,num==0 ? 592:600,cutBottom:num==0 ? 60:234,cutRight:252,radius:25,edge:9)
    } else if pad {
        let hero = num==0 ? "dark-used-m" : "dark-eu-m"
        pic(hero,X,587,788,sh:0.27)
        padPane(im,X,894,908)
    } else {
        screen(device+"-"+im,X,num==0 ? 314:410,1196,cutTop:num==0 ? 360:422,cutBottom:num==0 ? 430:420,cutRight:252,radius:53,edge:10)
    }
 case 1:
    let center=wide ? W*0.726:X
    let cyc=wide ? H/2:mid
    let ww:F=wide ? 680 : (tall ? 878:812)
    let side=(ww-ww*0.054)/2
    let dy=ww*0.266
    pic("light-all-m",center,cyc-dy,ww,sh:0.4)
    pic("dark-call-s",center-dy,cyc+dy,side,sh:0.46)
    pic("light-sms-s",center+dy,cyc+dy,side,sh:0.36)
 case 2:
    let center=wide ? W*0.727:X
    let cyc=wide ? H/2:mid
    let ww:F=wide ? 658 : (tall ? 823:747)
    let d=ww*(tall ? 0.335:0.289)
    pic("light-used-m",center-ww*0.03,cyc-d,ww,sh:0.29,angle:-0.055)
    pic("dark-left-m",center+ww*0.03,cyc+d,ww,sh:0.33,angle:0.052)
 case 3:
    let center=wide ? W*0.732:X
    let cyc=wide ? H*0.501:mid
    let ww:F=wide ? 614 : (tall ? 772:685)
    pic("round",center,cyc-ww*0.284,ww*0.486,sh:0.18)
    pic("rect",center,cyc+ww*0.32,ww,sh:0.13)
 default: break
 }
}
func iceIf(_ d:Bool)->C {d ? col(0xE2F2FF):col(0x193E65)}
for (id,folder,w,h) in formats where CommandLine.arguments.count<=2 || CommandLine.arguments.contains(id){
    try FileManager.default.createDirectory(atPath:target+folder,withIntermediateDirectories:true)
    let W:F=id=="open" ? 1440:1000
    for n in names.indices {
        canvas(target+folder+"/"+names[n]+".png",w,h,unit:W){renderPoster(id,n,W,W*F(h)/F(w))}
    }
}
for (id,folder,w,h) in formats {
    let dst = id == "pad" ? "iPad-A-valider/Originaux" : "Originaux/"+String(folder.split(separator:"/").last!)
    try! FileManager.default.createDirectory(atPath:target+dst, withIntermediateDirectories:true)
    for (n,title) in [(1,"Internet"),(2,"Trois-compteurs"),(3,"Compact"),(4,"Verrouillage"),(5,"UE-DOM")]{
        let im = read("raw/"+id+"-\(n).png")
        canvas(target+dst+"/0\(n)-"+title+".png",w,h) {draw(im,R(x:0,y:0,width:w,height:h))}
    }
    let wt = id=="open" ? 640:392
    let ht = Int(round(F(h)*F(wt)/F(w)))
    let bw = 5*wt+6*24
    let bh = ht+48
    canvas(target+"Planches/"+id+".jpg",bw,bh) {
        box(R(x:0,y:0,width:bw,height:bh),0,col(0xE2EBF5))
        for (i,key) in names.enumerated() {
            let frame = R(x:24+(wt+24)*i,y:24,width:wt,height:ht)
            g.saveGState();g.addPath(round(frame,18));g.clip()
            draw(read(target+folder+"/"+key+".png"),frame)
            g.restoreGState()
        }
    }
}
