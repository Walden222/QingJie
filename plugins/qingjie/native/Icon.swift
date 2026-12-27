import AppKit
@main enum Icon {
    @MainActor static func main() throws {
        let dir = URL(fileURLWithPath:CommandLine.arguments[1])
        for size in [16,32,128,256,512] {
            for scale in [1,2] {
                let n = size*scale
                let ctx = bitmap(n,n)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
                logo(in:CGRect(x:0,y:0,width:n,height:n))
                NSGraphicsContext.restoreGraphicsState()
                let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                try png(ctx.makeImage()!)!.write(to:dir.appendingPathComponent(name))
            }
        }
    }
}
