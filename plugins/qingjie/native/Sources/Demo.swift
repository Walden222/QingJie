import AppKit

private func paint(_ color:NSColor,_ rect:CGRect,_ radius:CGFloat = 0) {
    color.setFill()
    NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius).fill()
}

func logo(in rect:CGRect) {
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.translateBy(x:rect.minX,y:rect.minY)
    ctx.scaleBy(x:rect.width/100,y:rect.height/100)
    let path = NSBezierPath(roundedRect:CGRect(x:5,y:5,width:90,height:90),xRadius:22,yRadius:22)
    NSGradient(starting:NSColor(srgbRed:0.0,green:0.48,blue:0.38,alpha:1),
               ending:NSColor(srgbRed:0.09,green:0.83,blue:0.58,alpha:1))?.draw(in:path,angle:65)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineCap(.round)
    ctx.setLineWidth(6)
    for fx:CGFloat in [-1,1] {
        for fy:CGFloat in [-1,1] {
            ctx.saveGState()
            ctx.translateBy(x:50,y:50)
            ctx.scaleBy(x:fx,y:fy)
            ctx.move(to:CGPoint(x:11,y:25))
            ctx.addLine(to:CGPoint(x:19,y:25))
            ctx.addQuadCurve(to:CGPoint(x:25,y:19),control:CGPoint(x:25,y:25))
            ctx.addLine(to:CGPoint(x:25,y:11))
            ctx.strokePath()
            ctx.restoreGState()
        }
    }
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fillEllipse(in:CGRect(x:40,y:40,width:20,height:20))
}

func demoFrame(hidden:Bool, size:CGSize, scale:CGFloat) -> Frame {
    let w = Int(size.width*scale), h = Int(size.height*scale)
    let ctx = bitmap(w,h)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
    defer { NSGraphicsContext.restoreGraphicsState() }
    ctx.scaleBy(x:CGFloat(w)/800,y:CGFloat(h)/450)
    let desktop = CGRect(x:0,y:0,width:800,height:450)
    NSGradient(starting:NSColor(srgbRed:0.67,green:0.88,blue:0.83,alpha:1),
               ending:NSColor(srgbRed:0.73,green:0.84,blue:0.99,alpha:1))?.draw(in:desktop,angle:40)
    let rear = CGRect(x:101,y:83,width:447,height:295)
    let front = CGRect(x:349,y:48,width:340,height:244)
    func panel(_ r:CGRect) {
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-CGFloat(h)*0.02),blur:CGFloat(h)*0.05,
                      color:NSColor.ink.withAlphaComponent(0.23).cgColor)
        paint(.white,r,16)
        ctx.restoreGState()
        for (i,c) in [NSColor.systemRed,.systemOrange,.jade].enumerated() {
            paint(c,CGRect(x:r.minX+17+CGFloat(i)*16,y:r.maxY-23,width:10,height:10),5)
        }
    }
    panel(rear)
    ctx.saveGState()
    let poster = CGRect(x:120,y:104,width:409,height:232)
    NSBezierPath(roundedRect:poster,xRadius:9,yRadius:9).addClip()
    NSGradient(starting:NSColor(srgbRed:1,green:0.92,blue:0.72,alpha:1),
               ending:NSColor(srgbRed:0.47,green:0.81,blue:0.88,alpha:1))?.draw(in:poster,angle:90)
    paint(NSColor(srgbRed:1,green:0.76,blue:0.33,alpha:1),CGRect(x:380,y:219,width:74,height:74),37)
    func ridge(_ color:NSColor,_ points:[CGPoint]) {
        ctx.setFillColor(color.cgColor)
        ctx.addLines(between:points)
        ctx.closePath()
        ctx.fillPath()
    }
    ridge(NSColor(srgbRed:0.18,green:0.66,blue:0.57,alpha:1),
          [CGPoint(x:100,y:80),CGPoint(x:100,y:171),CGPoint(x:260,y:280),CGPoint(x:550,y:80)])
    ridge(.pine,[CGPoint(x:140,y:80),CGPoint(x:500,y:240),CGPoint(x:550,y:213),CGPoint(x:550,y:80)])
    ridge(.ink,[CGPoint(x:80,y:80),CGPoint(x:80,y:206),CGPoint(x:388,y:80)])
    ctx.restoreGState()
    if !hidden {
        panel(front)
        for i in 0..<3 {
            let left = i != 1
            let y = CGFloat(207-65*i)
            let x:CGFloat = left ? 371 : 627
            paint(left ? .ink : .pine,CGRect(x:x,y:y,width:38,height:38),19)
            let b:CGFloat = left ? 420 : 454
            let width:CGFloat = i == 2 ? 98 : 160
            paint(left ? NSColor(white:0.91,alpha:1) : NSColor.jade.withAlphaComponent(0.28),
                  CGRect(x:b,y:y,width:width,height:38),12)
            paint(left ? NSColor.ink.withAlphaComponent(0.4) : .pine,
                  CGRect(x:b+14,y:y+15,width:width-33,height:8),4)
        }
    }
    let rects = (hidden ? [rear] : [front,rear]).map { $0.applying(CGAffineTransform(scaleX:size.width/800,y:size.height/450)) }
    return Frame(image:ctx.makeImage()!,size:size,windows:rects)
}
