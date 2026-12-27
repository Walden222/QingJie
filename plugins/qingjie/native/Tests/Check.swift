import AppKit

private enum Failure: Error { case mismatch(String) }
private func pixel(_ image:CGImage,_ x:Int,_ y:Int) -> [UInt8] {
    let ctx = bitmap(1,1)!
    ctx.draw(image.cropping(to:CGRect(x:x,y:y,width:1,height:1))!,in:CGRect(x:0,y:0,width:1,height:1))
    let ptr = ctx.data!.assumingMemoryBound(to:UInt8.self)
    return [ptr[0],ptr[1],ptr[2],ptr[3]]
}

@MainActor
func tests() throws {
    let folder = URL(fileURLWithPath:CommandLine.arguments[1])
    var checks = 0
    func check(_ ok:Bool, _ msg:String) throws {
        if !ok { print("FAIL",msg); throw Failure.mismatch(msg) }
        checks += 1
    }
    func compare(_ view:NSView, _ name:String) throws {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw Failure.mismatch("rep") }
        view.cacheDisplay(in:view.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name+".png"))
    }
    try check(ChatAnchor.supports("com.openai.codex"),"Codex host")
    try check(ChatAnchor.supports("com.openai.chat"),"ChatGPT host")
    try check(!ChatAnchor.supports("com.openai.chat.helper") && !ChatAnchor.supports(nil),"no unrelated apps")
    let testApp = FrontApp(pid:8,bundle:"org.test.front",name:"聊天")
    let apps:[(pid_t,String)] = [(8,"org.test.front"),(12,"org.test.front.helper"),(7,"org.test.rear"),(44,"org.test.agent")]
    let normal = try excludedIDs(apps:apps,own:44,hiding:nil)
    let hidden = try excludedIDs(apps:apps,own:44,hiding:testApp)
    try check(normal == [44],"normal excludes only us")
    try check(hidden == [8,12,44],"hidden app and its helper")
    do {
        _ = try excludedIDs(apps:[],own:44,hiding:testApp)
        throw Failure.mismatch("hidden mode fell back")
    } catch ShotError.missingTarget { checks += 1 }
    let external = CGRect(x:-1280,y:110,width:1280,height:720)
    let rect = windowRect(CGRect(x:-100,y:170,width:700,height:200),on:external,size:external.size)
    try check(rect == CGRect(x:1180,y:460,width:100,height:200),"multi display coordinate conversion")
    let ctx = bitmap(600,400)!
    ctx.setFillColor(NSColor.white.cgColor); ctx.fill(CGRect(x:0,y:0,width:600,height:400))
    ctx.setFillColor(NSColor.red.cgColor); ctx.fill(CGRect(x:0,y:200,width:600,height:200))
    let retina = Frame(image:ctx.makeImage()!,size:CGSize(width:300,height:200))
    let clip = CGRect(x:50,y:20,width:180,height:120)
    let base = retina.render(clip,marks:[])!
    try check(base.width == 360 && base.height == 240,"Retina resolution")
    try check(pixel(base,20,10)[1] < 3 && pixel(base,20,220)[1] > 250,"vertical origin")
    let cover = Mark(tool:.cover,color:.black,points:[CGPoint(x:60,y:40),CGPoint(x:94,y:65)])
    let result = retina.render(clip,marks:[cover])!
    try check(pixel(result,35,170) == [0,0,0,255],"opaque cover")
    try check(pixel(result,35,215)[1] > 250,"outside cover")
    try check(retina.render(.zero,marks:[]) == nil,"reject empty")
    try check(retina.pixels(CGRect(x:-8,y:-8,width:17,height:13)) == CGRect(x:0,y:390,width:18,height:10),"edge crop")
    try check(retina.pixels(CGRect(x:1.5,y:50.5,width:4.5,height:8.5)) == CGRect(x:3,y:282,width:9,height:17),"half points")
    try check(retina.pixels(retina.bounds).size == CGSize(width:600,height:400),"full screen")
    let pb = NSPasteboard.withUniqueName()
    defer { pb.releaseGlobally() }
    try check(copyImage(result,to:pb),"clipboard write")
    try check(pb.data(forType:.png) != nil && pb.data(forType:.tiff) != nil,"clipboard formats")
    let roundTrip = NSBitmapImageRep(data:pb.data(forType:.png)!)!
    try check(roundTrip.pixelsWide == 360 && roundTrip.pixelsHigh == 240,"PNG readback")
    let f = demoFrame(hidden:false,size:CGSize(width:960,height:600),scale:1)
    let b = demoFrame(hidden:true,size:f.size,scale:1)
    try check(f.windows.count == 2 && b.windows.count == 1,"mock occlusion")
    try check(pixel(f.image,550,330) != pixel(b.image,550,330),"mock revealed image")
    let v = Canvas(f,mode:"当前界面")
    let host = NSWindow(contentRect:f.bounds,styleMask:.borderless,backing:.buffered,defer:false)
    host.isReleasedWhenClosed = false
    host.contentView = v
    v.begin(CGPoint(x:520,y:215)); v.end(CGPoint(x:520,y:215))
    try check(v.selection == f.windows.first,"click selects topmost window")
    v.begin(CGPoint(x:750,y:500)); v.end(CGPoint(x:130,y:120))
    try check(v.selection == CGRect(x:130,y:120,width:620,height:380),"drag any direction")
    v.begin(CGPoint(x:750,y:500)); v.end(CGPoint(x:810,y:510))
    try check(v.selection?.width == 680 && v.selection?.height == 390,"corner handle")
    v.begin(CGPoint(x:300,y:250)); v.end(CGPoint(x:275,y:270))
    try check(v.selection?.origin == CGPoint(x:105,y:140),"move")
    v.use(.box); v.begin(CGPoint(x:430,y:186)); v.end(CGPoint(x:703,y:364))
    v.use(.arrow); v.begin(CGPoint(x:282,y:394)); v.end(CGPoint(x:445,y:340))
    v.use(.cover); v.begin(CGPoint(x:480,y:200)); v.end(CGPoint(x:590,y:240))
    try check(v.marks.count == 3,"annotations")
    v.run(.undo)
    try check(v.marks.count == 2,"undo")
    try compare(v,"overlay")
    var finished:Command?
    var saved:CGImage?
    v.complete = { c,i in finished = c; saved = i }
    v.run(.save)
    try check(finished == .save && saved?.width == 680 && saved?.height == 390,"save crop")
    try png(saved!)!.write(to:folder.appendingPathComponent("crop.png"))
    v.all()
    v.run(.copy)
    try check(finished == .copy && saved?.width == 960 && saved?.height == 600,"select all")
    let count = pb.changeCount
    v.run(.cancel)
    try check(finished == .cancel && saved == nil && count == pb.changeCount,"cancel")
    let original = CGRect(x:180,y:170,width:1120,height:720)
    let large = CGRect(x:0,y:0,width:1600,height:1000)
    var point = ScissorsPosition()
    let pos = point.origin(in:original,screens:[large])
    try check(original.contains(CGRect(origin:pos,size:ScissorsPosition.size)), "scissors inside host")
    try check(pos.y == original.minY+34,"near composer")
    let custom = CGPoint(x:520,y:221)
    point.remember(custom,in:original)
    try check(point.origin(in:original,screens:[large]) == custom,"drag retained")
    let shift = original.offsetBy(dx:-126,dy:38)
    try check(point.origin(in:shift,screens:[large]) == CGPoint(x:394,y:259),"moves with window")
    let narrow = CGRect(x:100,y:260,width:680,height:390)
    let newPoint = point.origin(in:narrow,screens:[large])
    try check(newPoint.y == narrow.minY+51 && narrow.contains(newPoint),"keeps bottom offset on resize")
    let off = CGRect(x:-520,y:-112,width:745,height:410)
    try check(large.contains(CGRect(origin:point.origin(in:off,screens:[large]),size:ScissorsPosition.size)),"stays reachable on partially visible window")
    try check(ScissorsPosition.bottomLeft(CGRect(x:-80,y:40,width:800,height:580),top:982).origin == CGPoint(x:-80,y:362),"correct screen coordinate conversion")
    let icon = ScissorsView()
    let dock = IconPanel(icon)
    try check(!dock.canBecomeKey && !dock.canBecomeMain,"does not take typing focus")
    try check(icon.cut.frame.maxX == icon.more.frame.minX,"no gap in split button")
    var clicked = 0, opened = 0
    icon.onCapture = {clicked += 1}
    icon.onOpen = {opened += 1}
    icon.cut.performClick(nil)
    try check(clicked == 1 && opened == 0,"scissors routes to capture")
    icon.more.performClick(nil)
    try check(clicked == 1 && opened == 1,"arrow opens menu separately")
    let menu = NSMenu()
    let delegate = App()
    delegate.populate(menu,chat:true)
    try check(menu.items[0].title == "截取当前界面" && menu.items[1].title == "隐藏对话窗口再截图","mode labels")
    try check(menu.items.allSatisfy{$0.keyEquivalent.isEmpty},"no global shortcut")
    try compare(icon,"scissors")
    dock.close()
    let guide = Guide()
    guide.update(allowed:false,requested:true)
    let labels = guide.contentView!.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
    try check(labels.contains(where: { $0.contains("退出并重开") }),"permission retry guidance")
    guide.update(allowed:true,requested:false)
    try compare(guide.contentView!,"guide")
    if let screen = NSScreen.main {
        let panel = ShotPanel(screen:screen,canvas:Canvas(b,mode:"示例"))
        try check(panel.canBecomeKey && panel.frame == screen.frame,"overlay covers entire display")
        panel.close()
    }
    try check(v.bar.frame.minX >= 0 && v.bar.frame.maxX <= f.size.width,"toolbar in bounds")
    print("PASS",checks,"checks")
}
