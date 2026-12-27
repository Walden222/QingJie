import AppKit

@MainActor
final class Guide: NSWindow {
    var onDemo: ((Bool)->Void)?
    var onPermission: (()->Void)?
    private let permission = NSButton(title:"",target:nil,action:nil)
    private var status = NSTextField()
    private var detail = NSTextField()
    private let paper = NSColor(srgbRed:0.95,green:0.97,blue:0.97,alpha:1)

    init() {
        let rect = NSRect(x:0,y:0,width:568,height:446)
        super.init(contentRect:rect,styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        title = "轻截"
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        backgroundColor = paper
        appearance = NSAppearance(named:.aqua)
        isMovableByWindowBackground = true
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        standardWindowButton(.zoomButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        let root = contentView!
        root.wantsLayer = true
        root.layer?.backgroundColor = paper.cgColor
        let logoView = NSImageView(frame:NSRect(x:26,y:356,width:54,height:54))
        logoView.image = NSImage(size:logoView.frame.size,flipped:false) { rect in
            logo(in:rect)
            return true
        }
        root.addSubview(logoView)
        label("轻截",83,381,140,24,.bold)
        label("在对话框里点剪刀，按住可拖动",84,360,228,12,.regular,.secondaryLabelColor)
        let sampleBar = ScissorsView()
        sampleBar.setFrameOrigin(CGPoint(x:487,y:368))
        sampleBar.onCapture = { [weak self] in self?.onDemo?(false) }
        sampleBar.onOpen = { [weak self] in self?.onDemo?(true) }
        sampleBar.cut.toolTip = "练习截取当前界面"
        sampleBar.more.toolTip = "练习隐藏截图"
        label("体验按钮",390,373,87,12,.regular,.secondaryLabelColor,.right)
        root.addSubview(sampleBar)
        for i in 0...1 {
            let x:CGFloat = 30+CGFloat(i)*261
            let r = NSRect(x:x,y:133,width:247,height:205)
            card(r)
            let sample = demoFrame(hidden:i == 1,size:CGSize(width:224,height:126),scale:2)
            let view = NSImageView(frame:NSRect(x:x+12,y:211,width:223,height:115))
            view.image = NSImage(cgImage:sample.image,size:sample.size)
            view.imageScaling = .scaleAxesIndependently
            view.wantsLayer = true
            view.layer?.cornerRadius = 9
            view.layer?.masksToBounds = true
            root.addSubview(view)
            label(i == 0 ? "点剪刀，截当前界面" : "点箭头，选隐藏截图",x+15,180,220,16,.semibold)
            label(i == 0 ? "保留眼前的窗口" : "只截后面的内容",x+15,150,146,13,.regular,.secondaryLabelColor)
            let practice = NSButton(title:"试一试",target:self,action:#selector(practice(_:)))
            practice.frame = NSRect(x:x+161,y:145,width:74,height:28)
            practice.isBordered = false
            practice.wantsLayer = true
            practice.layer?.cornerRadius = 8
            practice.layer?.backgroundColor = NSColor.jade.withAlphaComponent(0.14).cgColor
            practice.attributedTitle = NSAttributedString(string:"示例练习",attributes:[.font:NSFont.systemFont(ofSize:13,weight:.medium),.foregroundColor:NSColor.pine])
            practice.tag = i
            practice.toolTip = "在示例图上练习，无需截屏权限"
            practice.setAccessibilityLabel(i == 0 ? "练习当前界面截图" : "练习隐藏截图")
            root.addSubview(practice)
        }
        card(NSRect(x:30,y:45,width:508,height:72))
        status = label("",46,83,330,14,.semibold)
        detail = label("",46,59,352,12,.regular,.secondaryLabelColor)
        permission.target = self
        permission.action = #selector(authorize)
        permission.bezelStyle = .rounded
        permission.frame = NSRect(x:396,y:64,width:132,height:34)
        permission.bezelColor = .pine
        root.addSubview(permission)
        label("框选后点「完成」复制，在输入框内右键粘贴。右键可取消截图。",30,13,508,12,.regular,.secondaryLabelColor,.center)
        center()
    }
    private func card(_ r:CGRect) {
        let v = NSView(frame:r)
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.white.cgColor
        v.layer?.cornerRadius = 15
        contentView?.addSubview(v)
    }
    @discardableResult private func label(_ s:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,
                                           _ color:NSColor = .ink,_ alignment:NSTextAlignment = .left) -> NSTextField {
        let field = NSTextField(labelWithString:s)
        field.font = .systemFont(ofSize:size,weight:weight)
        field.textColor = color
        field.alignment = alignment
        field.frame = CGRect(x:x,y:y,width:w,height:ceil(size*1.46))
        contentView?.addSubview(field)
        return field
    }
    func update(allowed:Bool, requested:Bool) {
        status.stringValue = allowed ? "截屏权限已开启" : (requested ? "轻截还没有读到截屏权限" : "首次使用需要截屏权限")
        detail.stringValue = allowed ? "回到聊天窗口即可看见剪刀。按住拖动可调整位置。" :
            (requested ? "已开启？请退出并重开轻截，仍无效时重新添加此应用。" : "在系统设置中允许「轻截」录屏。截图只在本机处理。")
        permission.title = allowed ? "知道了" : (requested ? "打开系统设置" : "开启截屏权限")
        permission.tag = allowed ? 1 : 0
    }
    @objc private func practice(_ sender:NSButton) { onDemo?(sender.tag == 1) }
    @objc private func authorize() { if permission.tag == 1 { close() } else { onPermission?() } }
}
