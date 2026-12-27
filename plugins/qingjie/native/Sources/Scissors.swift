import AppKit

struct ScissorsPosition {
    // X is proportional to the host window. Y is relative to its bottom edge,
    // where the composer stays when the window grows or shrinks.
    static let size = CGSize(width:46, height:28)
    var fraction: CGFloat = 0.55
    var elevation: CGFloat = 48
    func origin(in host:CGRect, screens:[CGRect]) -> CGPoint {
        let p = CGPoint(x:host.minX + host.width * fraction - Self.size.width/2,
                        y:host.minY + elevation - Self.size.height/2)
        return Self.confine(p, to:host, screens:screens)
    }
    static func confine(_ point:CGPoint, to host:CGRect, screens:[CGRect]) -> CGPoint {
        let work = screens.map { host.intersection($0) }
            .filter { !$0.isNull && $0.width >= size.width + 8 && $0.height >= size.height + 8 }
        let mid = CGPoint(x:point.x + size.width/2,y:point.y + size.height/2)
        let region = work.first(where:{$0.contains(mid)}) ??
            work.max(by:{$0.width*$0.height < $1.width*$1.height}) ?? host
        return CGPoint(x:clamp(point.x,region.minX+4,region.maxX-size.width-4).rounded(),
                       y:clamp(point.y,region.minY+4,region.maxY-size.height-4).rounded())
    }
    mutating func remember(_ origin:CGPoint,in host:CGRect) {
        fraction = (origin.x+Self.size.width/2-host.minX)/host.width
        elevation = origin.y+Self.size.height/2-host.minY
    }
    static func bottomLeft(_ r:CGRect, top:CGFloat) -> CGRect {
        CGRect(x:r.minX,y:top-r.maxY,width:r.width,height:r.height)
    }
}

final class IconPanel: NSPanel {
    override var canBecomeKey:Bool { false }
    override var canBecomeMain:Bool { false }
    init(_ bar:ScissorsView) {
        super.init(contentRect:bar.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        title = "轻截 · 对话框剪刀"
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isFloatingPanel = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        level = .floating
        sharingType = .none
        contentView = bar
    }
}

final class ScissorsPart: NSButton {
    weak var group: ScissorsView?
    private var tracking: NSTrackingArea?
    private var over = false
    private var down: CGPoint?
    private var start: CGPoint = .zero
    private var didMove = false
    override var isFlipped:Bool { false }
    override var acceptsFirstResponder:Bool {false}
    override var mouseDownCanMoveWindow:Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.pointingHand) }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {removeTrackingArea(tracking)}
        let area = NSTrackingArea(rect:.zero,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil)
        tracking = area
        addTrackingArea(area)
    }
    override func mouseEntered(with event:NSEvent) {over = true; needsDisplay = true}
    override func mouseExited(with event:NSEvent) {over = false; needsDisplay = true}
    override func rightMouseDown(with event:NSEvent) {group?.onOpen?()}
    override func mouseDown(with event:NSEvent) {
        guard let window else {return}
        down = window.convertPoint(toScreen:event.locationInWindow)
        start = window.frame.origin
        didMove = false
        group?.pressed = true
        needsDisplay = true
    }
    override func mouseDragged(with event:NSEvent) {
        guard let window,let down else {return}
        let p = window.convertPoint(toScreen:event.locationInWindow)
        let dx = p.x-down.x, dy = p.y-down.y
        guard didMove || hypot(dx,dy) >= 4 else {return}
        didMove = true
        group?.onMove?(CGPoint(x:start.x+dx,y:start.y+dy),false)
    }
    override func mouseUp(with event:NSEvent) {
        guard down != nil else { return }
        down = nil
        group?.pressed = false
        needsDisplay = true
        if didMove {
            if let window {group?.onMove?(window.frame.origin,true)}
        } else if bounds.contains(convert(event.locationInWindow,from:nil)) {
            sendAction(action,to:target)
        }
    }
    override func draw(_ dirtyRect:NSRect) {
        if tag == 0 { NSColor.labelColor.withAlphaComponent(0.045).setFill(); bounds.fill() }
        if over || down != nil {
            NSColor.labelColor.withAlphaComponent(down != nil ? 0.16 : 0.085).setFill()
            bounds.fill()
        }
        let p = NSBezierPath()
        p.lineWidth = 1.45
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        let x = bounds.midX, y = bounds.midY
        if tag == 0 {
            for sign:CGFloat in [-1,1] {
                p.appendOval(in:CGRect(x:x+sign*3.85-2.75,y:y-7.55,width:5.5,height:6.5))
                p.move(to:CGPoint(x:x+sign*1.5,y:y-2.7))
                p.line(to:CGPoint(x:x-sign*3.8,y:y+7.7))
            }
        } else {
            p.move(to:CGPoint(x:x-3.5,y:y+1.5))
            p.line(to:CGPoint(x:x-0.5,y:y-1.5))
            p.line(to:CGPoint(x:x+2.5,y:y+1.5))
        }
        NSColor.labelColor.withAlphaComponent(0.84).setStroke()
        p.stroke()
    }
}

@MainActor
final class ScissorsView: NSView {
    var onCapture:(()->Void)?
    var onOpen:(()->Void)?
    var onMove:((CGPoint,Bool)->Void)?
    var pressed = false
    let cut = ScissorsPart(frame:CGRect(x:0,y:0,width:29,height:28))
    let more = ScissorsPart(frame:CGRect(x:29,y:0,width:17,height:28))
    init() {
        super.init(frame:CGRect(origin:.zero,size:ScissorsPosition.size))
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        for (i,b) in [cut,more].enumerated() {
            b.tag = i
            b.isBordered = false
            b.group = self
            b.setAccessibilityLabel(i==0 ? "截取当前界面" : "截图选项，隐藏对话窗口")
            b.toolTip = i==0 ? "截取当前界面 · 按住拖动可调整位置" : "隐藏截图及更多选项"
            b.target = self
            b.action = #selector(tapped(_:))
            addSubview(b)
        }
        updateColor()
    }
    required init?(coder:NSCoder) {fatalError()}
    override func viewDidChangeEffectiveAppearance() {super.viewDidChangeEffectiveAppearance();updateColor()}
    private func updateColor() {
        let dark = effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        layer?.backgroundColor = NSColor(white:dark ? 0.22 : 0.93,alpha:1).cgColor
        layer?.borderColor = NSColor(white:dark ? 1 : 0,alpha:0.065).cgColor
    }
    @objc private func tapped(_ sender:NSButton) {
        if sender === cut {onCapture?()} else {onOpen?()}
    }
}

@MainActor
final class ChatAnchor: NSObject {
    let view = ScissorsView()
    let panel: IconPanel
    private(set) var client: FrontApp?
    private(set) var host = CGRect.zero
    private var poll: Timer?
    private var position = ScissorsPosition()
    private let defaults: UserDefaults
    var blocked: ()->Bool = {false}
    var held = false
    private let key = "ChatScissorsPosition.2"
    var enabled:Bool {
        get { !defaults.bool(forKey:"HideScissors") }
        set {defaults.set(!newValue,forKey:"HideScissors");refresh()}
    }
    init(defaults:UserDefaults) {
        self.defaults = defaults
        panel = IconPanel(view)
        super.init()
        if let coords = defaults.array(forKey:key) as? [Double], coords.count == 2 {
            position = ScissorsPosition(fraction:coords[0],elevation:coords[1])
        }
        view.onMove = { [weak self] point,finished in
            guard let self, !self.host.isEmpty else {return}
            let origin = ScissorsPosition.confine(point,to:self.host,screens:NSScreen.screens.map(\.visibleFrame))
            self.panel.setFrameOrigin(origin)
            if finished {
                self.position.remember(origin,in:self.host)
                self.defaults.set([Double(self.position.fraction),Double(self.position.elevation)],forKey:self.key)
            }
        }
    }
    func start() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            nc.addObserver(self,selector:#selector(switched(_:)),name:name,object:nil)
        }
        let timer = Timer(timeInterval:0.2,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        timer.tolerance = 0.035
        RunLoop.main.add(timer,forMode:.common)
        self.poll = timer
        refresh()
    }
    @objc private func tick(){refresh()}
    @objc private func switched(_ note:Notification){refresh()}
    func reset() {
        defaults.removeObject(forKey:key)
        position = ScissorsPosition()
        enabled = true
        refresh()
    }
    func hide() {
        if panel.isVisible {panel.orderOut(nil)}
    }
    static func supports(_ id: String?) -> Bool {
        id == "com.openai.codex" || id == "com.openai.chat"
    }
    func refresh() {
        guard !held, !view.pressed else {return}
        guard enabled, !blocked(), let active = NSWorkspace.shared.frontmostApplication,
              Self.supports(active.bundleIdentifier), !active.isHidden, !active.isTerminated,
              let frame = Self.windowBounds(pid:active.processIdentifier) else {
            hide()
            client = nil
            return
        }
        host = frame
        client = FrontApp(active)
        let point = position.origin(in:frame,screens:NSScreen.screens.map(\.visibleFrame))
        if panel.frame.origin != point {panel.setFrameOrigin(point)}
        if !panel.isVisible {panel.orderFrontRegardless()}
    }
    // Use only the host's window rectangle. No AX access, keyboard monitoring,
    // screen capture or inspection of messages is needed to place the control.
    private static func windowBounds(pid:pid_t) -> CGRect? {
        guard let top = NSScreen.screens.first?.frame.maxY,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] else {return nil}
        for row in list {
            guard row[kCGWindowOwnerPID as String] as? Int32 == pid,
                  row[kCGWindowLayer as String] as? Int == 0,
                  (row[kCGWindowAlpha as String] as? CGFloat ?? 1) > 0.05,
                  let b = row[kCGWindowBounds as String] as? [String:CGFloat],
                  let x = b["X"],let y = b["Y"],let w = b["Width"],let h = b["Height"],
                  w >= 320,h >= 210 else {continue}
            let frame = ScissorsPosition.bottomLeft(CGRect(x:x,y:y,width:w,height:h),top:top)
            if NSScreen.screens.contains(where:{$0.frame.intersects(frame)}) {return frame}
        }
        return nil
    }
}
