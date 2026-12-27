import AppKit

final class ShotPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    init(screen: NSScreen, canvas: Canvas) {
        super.init(contentRect:screen.frame,styleMask:[.borderless,.nonactivatingPanel],
                   backing:.buffered,defer:false)
        isReleasedWhenClosed = false
        isOpaque = true
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        level = .screenSaver
        sharingType = .none
        setFrame(screen.frame,display:false)
        contentView = canvas
        makeFirstResponder(canvas)
    }
}

@MainActor
final class Canvas: NSView {
    enum Drag {
        case fresh(CGPoint,CGRect?), move(CGPoint,CGRect), resize(Grip,CGRect), draw(Mark)
    }
    let source: Frame
    let mode: String
    let bar = Toolbar()
    var choose: ((Canvas)->Void)?
    var complete: ((Command,CGImage?)->Void)?
    private(set) var selection: CGRect?
    private var hover: CGRect?
    private(set) var marks = [Mark]()
    private var drag: Drag?
    private var tool: Tool = .move
    private var colorIndex = 0
    private var color: NSColor { Toolbar.palette[colorIndex] }
    private var tracking: NSTrackingArea?
    private var lastPoint: CGPoint = .zero
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(_ source:Frame, mode:String) {
        self.source = source
        self.mode = mode
        super.init(frame:source.bounds)
        addSubview(bar)
        bar.isHidden = true
        bar.onTool = { [weak self] t in self?.use(t) }
        bar.onAction = { [weak self] cmd in self?.run(cmd) }
    }
    required init?(coder:NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:.zero, options:[.mouseMoved,.mouseEnteredAndExited,.activeAlways,.inVisibleRect],
                                  owner:self,userInfo:nil)
        tracking = area
        addTrackingArea(area)
    }
    private func refresh() {
        bar.isHidden = selection == nil || drag != nil
        if let r = selection, drag == nil {
            bar.refresh(tool,color,undo:!marks.isEmpty)
            bar.place(near:r,in:bounds)
        }
        needsDisplay = true
    }
    func reset() {
        selection = nil
        drag = nil
        hover = nil
        marks.removeAll()
        tool = .move
        refresh()
    }
    func use(_ t:Tool) {
        tool = t
        refresh()
        window?.makeFirstResponder(self)
    }
    func all() {
        choose?(self)
        drag = nil
        selection = bounds
        hover = nil
        refresh()
    }
    func run(_ cmd:Command) {
        if cmd == .cancel { complete?(.cancel,nil); return }
        guard drag == nil else { return }
        switch cmd {
        case .copy,.save:
            if selection == nil, let hover { choose?(self); selection = hover }
            guard let r = selection else { NSSound.beep(); return }
            complete?(cmd,source.render(r,marks:marks))
        case .undo: _ = marks.popLast(); refresh()
        case .color: colorIndex = (colorIndex+1) % Toolbar.palette.count; refresh()
        case .cancel: break
        }
    }
    @discardableResult func key(_ event:NSEvent) -> Bool {
        let cmd = event.modifierFlags.contains(.command)
        let key = event.charactersIgnoringModifiers?.uppercased() ?? ""
        switch Int(event.keyCode) {
        case 53: run(.cancel)
        case 36,76: run(.copy)
        case 51,117: run(.undo)
        case 123...126:
            if let r = selection, drag == nil {
                let n:CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
                let k = event.keyCode
                selection = moved(r, dx:k == 123 ? -n : (k == 124 ? n : 0),
                                  dy:k == 125 ? -n : (k == 126 ? n : 0),in:bounds)
                refresh()
            }
        default:
            if cmd {
                switch key {
                case "A": all()
                case "C": run(.copy)
                case "S": run(.save)
                case "Z": run(.undo)
                case "W": run(.cancel)
                default: return false
                }
            } else if key == "C" { run(.color) }
            else if let t = Tool.allCases.first(where:{ $0.key == key }) { use(t) }
            else { return false }
        }
        return true
    }
    override func keyDown(with event:NSEvent) { if !key(event) { super.keyDown(with:event) } }
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), key(event) { return true }
        return super.performKeyEquivalent(with:event)
    }
    override func cancelOperation(_ sender:Any?) { run(.cancel) }
    override func rightMouseDown(with event:NSEvent) { run(.cancel) }
    private func position(_ e:NSEvent) -> CGPoint { bounded(convert(e.locationInWindow,from:nil),in:bounds) }
    func track(_ p:CGPoint) {
        lastPoint = p
        guard drag == nil else { return }
        if selection == nil {
            let rect = source.windows.first { $0.contains(p) }
            if rect != hover { hover = rect; needsDisplay = true }
        }
        var cursor = NSCursor.crosshair
        if !bar.isHidden && bar.frame.contains(p) { cursor = .arrow }
        else if let r = selection, let grip = handle(p,r) {
            cursor = grip.x == 0 ? .resizeUpDown : grip.y == 0 ? .resizeLeftRight : .crosshair
        } else if tool == .move, selection?.contains(p) == true { cursor = .openHand }
        cursor.set()
    }
    override func mouseEntered(with event:NSEvent) { track(position(event)) }
    override func mouseMoved(with event:NSEvent) { track(position(event)) }
    override func mouseExited(with event:NSEvent) { hover = nil; needsDisplay = true }
    override func mouseDown(with event:NSEvent) { begin(position(event),clicks:event.clickCount) }
    override func mouseDragged(with event:NSEvent) { update(position(event)) }
    override func mouseUp(with event:NSEvent) { end(position(event)) }

    private func handle(_ p:CGPoint,_ r:CGRect) -> Grip? {
        Grip.all.first { g in
            let h = g.point(r)
            return max(abs(h.x-p.x),abs(h.y-p.y)) <= 5
        }
    }
    func begin(_ p:CGPoint, clicks:Int = 1) {
        choose?(self)
        window?.makeKey()
        window?.makeFirstResponder(self)
        if let r = selection, let grip = handle(p,r) {
            drag = .resize(grip,r)
        } else if let r = selection, r.contains(p) {
            if clicks >= 2 && tool == .move { run(.copy); return }
            if tool == .move { drag = .move(p,r); NSCursor.closedHand.set() }
            else { drag = .draw(Mark(tool:tool,color:color,points:[p])) }
        } else {
            reset()
            drag = .fresh(p,source.windows.first { $0.contains(p) })
        }
        refresh()
    }
    func update(_ p:CGPoint) {
        let p = bounded(p,in:bounds)
        switch drag {
        case let .fresh(start,_): selection = rectangle(start,p)
        case let .move(start,original):
            selection = moved(original,dx:p.x-start.x,dy:p.y-start.y,in:bounds)
        case let .resize(g,original): selection = g.resized(original,to:p)
        case var .draw(mark):
            guard let r = selection else { return }
            let point = bounded(p,in:r)
            if mark.tool != .pen && mark.points.count > 1 { mark.points[1] = point }
            else if mark.points.last != point { mark.points.append(point) }
            drag = .draw(mark)
        case nil: return
        }
        needsDisplay = true
    }
    func end(_ p:CGPoint) {
        guard drag != nil else { return }
        update(p)
        if case let .fresh(a,region) = drag, hypot(a.x-p.x,a.y-p.y) < 3 {
            selection = region
        }
        if let r = selection, min(r.width,r.height) < 2 { selection = nil }
        if case let .draw(mark) = drag, mark.tool == .pen || mark.points.count >= 2 { marks.append(mark) }
        drag = nil
        refresh()
        track(p)
    }

    private func bubble(_ string:String, x:CGFloat, y:CGFloat, center:Bool = false) {
        let attr: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:13,weight:.medium),.foregroundColor:NSColor.white]
        let text = string as NSString
        let size = text.size(withAttributes:attr)
        let w = ceil(size.width)+24, h:CGFloat = 30
        let box = NSRect(x:clamp(center ? x-w/2 : x,6,bounds.width-w-6).rounded(),
                         y:clamp(y,6,bounds.height-h-6).rounded(),width:w,height:h)
        NSColor(white:0.065,alpha:0.9).setFill()
        NSBezierPath(roundedRect:box,xRadius:8,yRadius:8).fill()
        text.draw(at:CGPoint(x:box.minX+12,y:box.midY-size.height/2),withAttributes:attr)
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.draw(source.image,in:bounds)
        let region = selection ?? hover
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.43).cgColor)
        ctx.beginPath()
        ctx.addRect(bounds)
        if let r = region { ctx.addRect(r) }
        ctx.fillPath(using:.evenOdd)
        if let r = region, !r.isEmpty {
            ctx.saveGState()
            ctx.clip(to:r)
            marks.forEach { $0.draw(ctx) }
            if case let .draw(mark) = drag { mark.draw(ctx) }
            ctx.restoreGState()
            ctx.setStrokeColor(NSColor.jade.cgColor)
            ctx.setLineWidth(1.8)
            ctx.stroke(r)
            if selection != nil {
                for g in Grip.all {
                    let p = g.point(r)
                    let handle = CGRect(x:p.x-3.5,y:p.y-3.5,width:7,height:7)
                    ctx.setFillColor(NSColor.white.cgColor)
                    ctx.fillEllipse(in:handle)
                    ctx.setLineWidth(1.5)
                    ctx.strokeEllipse(in:handle)
                }
            }
            let px = source.pixels(r)
            let y = r.maxY+38 < bounds.height ? r.maxY+7 : r.maxY-39
            bubble("\(Int(px.width)) × \(Int(px.height)) px",x:r.minX+3,y:y)
        }
        if selection == nil && drag == nil {
            let y = lastPoint.y > bounds.height-120 ? 44.0 : bounds.height-80.0
            bubble(mode+"    ·    拖动框选    单击选窗口    点完成复制    右键取消",x:bounds.midX,y:y,center:true)
        }
    }
}
