import AppKit

extension NSColor {
    static let jade = NSColor(srgbRed: 0.02, green: 0.77, blue: 0.49, alpha: 1)
    static let pine = NSColor(srgbRed: 0.01, green: 0.49, blue: 0.34, alpha: 1)
    static let ink = NSColor(srgbRed: 0.08, green: 0.15, blue: 0.17, alpha: 1)
}

func clamp(_ x: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
    min(max(x, lo), max(lo, hi))
}

func rectangle(_ a: CGPoint, _ b: CGPoint) -> CGRect {
    CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x-b.x), height: abs(a.y-b.y))
}

func bounded(_ p: CGPoint, in rect: CGRect) -> CGPoint {
    CGPoint(x: clamp(p.x, rect.minX, rect.maxX), y: clamp(p.y, rect.minY, rect.maxY))
}

func moved(_ r: CGRect, dx: CGFloat, dy: CGFloat, in b: CGRect) -> CGRect {
    CGRect(x: clamp(r.minX+dx, b.minX, b.maxX-r.width),
           y: clamp(r.minY+dy, b.minY, b.maxY-r.height), width: r.width, height: r.height)
}

// ScreenCaptureKit uses a global top-left origin. Each canvas uses its own bottom-left origin.
func windowRect(_ window: CGRect, on display: CGRect, size: CGSize) -> CGRect? {
    let r = window.intersection(display)
    guard !r.isNull, r.width >= 24, r.height >= 24, display.width > 0, display.height > 0 else { return nil }
    let sx = size.width/display.width, sy = size.height/display.height
    return CGRect(x: (r.minX-display.minX)*sx, y: (display.maxY-r.maxY)*sy,
                  width: r.width*sx, height: r.height*sy)
}

struct Grip {
    let x: Int
    let y: Int
    static let all = [-1, 0, 1].flatMap { x in [-1, 0, 1].map { Grip(x:x,y:$0) } }.filter { $0.x != 0 || $0.y != 0 }
    func point(_ r: CGRect) -> CGPoint {
        CGPoint(x: r.midX+CGFloat(x)*r.width/2, y: r.midY+CGFloat(y)*r.height/2)
    }
    func resized(_ r: CGRect, to p: CGPoint) -> CGRect {
        let l = x == -1 ? min(p.x,r.maxX-2) : r.minX
        let b = y == -1 ? min(p.y,r.maxY-2) : r.minY
        let h = x == 1 ? max(p.x,r.minX+2) : r.maxX
        let t = y == 1 ? max(p.y,r.minY+2) : r.maxY
        return CGRect(x:l, y:b, width:h-l, height:t-b)
    }
}

enum Tool: Int, CaseIterable {
    case move, box, arrow, pen, cover
    var symbol: String { ["arrow.up.and.down.and.arrow.left.and.right","rectangle","arrow.up.right","pencil.tip","rectangle.fill"][rawValue] }
    var label: String { ["移动选区","矩形","箭头","画笔","黑色遮挡"][rawValue] }
    var key: String { ["V","R","A","P","B"][rawValue] }
}

struct Mark {
    let tool: Tool
    let color: NSColor
    var points: [CGPoint]
    func draw(_ ctx: CGContext) {
        guard let a = points.first, let b = points.last else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineWidth(3)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        switch tool {
        case .move: break
        case .box: ctx.stroke(rectangle(a,b))
        case .cover:
            ctx.setShouldAntialias(false)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fill(rectangle(a,b).integral)
        case .pen:
            if points.count > 1 { ctx.addLines(between: points); ctx.strokePath() }
            else { ctx.fillEllipse(in: CGRect(x:a.x-1.5,y:a.y-1.5,width:3,height:3)) }
        case .arrow:
            let length = hypot(b.x-a.x,b.y-a.y)
            let head = min(length*0.55, 15)
            ctx.translateBy(x:b.x,y:b.y)
            ctx.rotate(by:atan2(b.y-a.y,b.x-a.x))
            ctx.move(to:CGPoint(x:-length,y:0))
            ctx.addLine(to:CGPoint(x:-head*0.62,y:0))
            ctx.strokePath()
            ctx.addLines(between:[.zero,CGPoint(x:-head,y:head*0.48),CGPoint(x:-head*0.72,y:0),CGPoint(x:-head,y:-head*0.48)])
            ctx.closePath()
            ctx.fillPath()
        }
    }
}

struct Frame {
    let image: CGImage
    let size: CGSize
    var windows: [CGRect] = []
    var bounds: CGRect { CGRect(origin:.zero, size:size) }
    var sx: CGFloat { CGFloat(image.width)/size.width }
    var sy: CGFloat { CGFloat(image.height)/size.height }

    func pixels(_ r: CGRect) -> CGRect {
        let r = r.intersection(bounds)
        guard !r.isNull, !r.isEmpty else { return .zero }
        let x = (r.minX*sx).rounded(), y = ((size.height-r.maxY)*sy).rounded()
        return CGRect(x:x, y:y, width:(r.maxX*sx).rounded()-x, height:((size.height-r.minY)*sy).rounded()-y)
    }
    func render(_ r: CGRect, marks: [Mark]) -> CGImage? {
        let crop = pixels(r)
        guard crop.width >= 1, crop.height >= 1, let base = image.cropping(to:crop) else { return nil }
        if marks.isEmpty { return base }
        guard let ctx = bitmap(base.width, base.height) else { return nil }
        ctx.draw(base, in:CGRect(origin:.zero, size:crop.size))
        ctx.translateBy(x:-crop.minX, y:crop.maxY-CGFloat(image.height))
        ctx.scaleBy(x:sx, y:sy)
        marks.forEach { $0.draw(ctx) }
        return ctx.makeImage()
    }
}

func bitmap(_ width: Int, _ height: Int) -> CGContext? {
    CGContext(data:nil, width:width, height:height, bitsPerComponent:8, bytesPerRow:0,
              space:CGColorSpace(name:CGColorSpace.sRGB)!, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
}

func png(_ image: CGImage) -> Data? {
    NSBitmapImageRep(cgImage:image).representation(using:.png, properties:[:])
}

func copyImage(_ image: CGImage, to pasteboard: NSPasteboard = .general) -> Bool {
    guard let data = png(image) else { return false }
    let item = NSPasteboardItem()
    guard item.setData(data, forType:.png) else { return false }
    if let tiff = NSBitmapImageRep(cgImage:image).tiffRepresentation {
        item.setData(tiff, forType:.tiff)
    }
    pasteboard.clearContents()
    return pasteboard.writeObjects([item])
}
