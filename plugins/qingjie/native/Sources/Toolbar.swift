import AppKit

enum Command: Int {
    case color = 10, undo, save, cancel, copy
}

@MainActor
final class Toolbar: NSView {
    var onTool: ((Tool)->Void)?
    var onAction: ((Command)->Void)?
    private var buttons = [Int:NSButton]()
    private var nextX: CGFloat = 7
    static let palette: [NSColor] = [.systemRed, .systemOrange, .systemBlue, .pine, .white, .black]

    init() {
        super.init(frame:CGRect(x:0,y:0,width:416,height:46))
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.cgColor
        layer?.cornerRadius = 13
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.28
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width:0,height:-2)
        appearance = NSAppearance(named:.aqua)
        for tool in Tool.allCases {
            add(tool.rawValue,tool.symbol,tool.label + "  " + tool.key)
        }
        add(Command.color.rawValue, "circle.inset.filled","切换标注颜色  C")
        split()
        add(Command.undo.rawValue,"arrow.uturn.backward","撤销  ⌘Z")
        add(Command.save.rawValue,"square.and.arrow.down","另存为 PNG  ⌘S")
        split()
        add(Command.cancel.rawValue,"xmark","取消  Esc")
        add(Command.copy.rawValue,"checkmark","复制到剪贴板  ↩",title:"完成")
        setFrameSize(CGSize(width:nextX+5,height:46))
    }
    required init?(coder: NSCoder) { fatalError() }

    private func add(_ id:Int, _ symbol:String, _ tip:String, title:String = "") {
        let button = NSButton(title:title,target:self,action:#selector(pressed(_:)))
        button.isBordered = false
        button.setButtonType(.momentaryChange)
        button.wantsLayer = true
        button.layer?.cornerRadius = 8
        button.frame = CGRect(x:nextX,y:7,width:title.isEmpty ? 32 : 70,height:32)
        nextX = button.frame.maxX+3
        button.tag = id
        button.image = NSImage(systemSymbolName:symbol,accessibilityDescription:tip)?
            .withSymbolConfiguration(.init(pointSize:15, weight:.medium))
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        button.imageHugsTitle = true
        button.font = .systemFont(ofSize:13,weight:.semibold)
        button.contentTintColor = .ink
        button.focusRingType = .none
        button.toolTip = tip
        button.setAccessibilityLabel(tip)
        if !title.isEmpty {
            button.layer?.backgroundColor = NSColor.pine.cgColor
            button.contentTintColor = .white
            button.attributedTitle = NSAttributedString(string:" "+title, attributes:[.foregroundColor:NSColor.white,.font:button.font!])
        }
        buttons[id] = button
        addSubview(button)
    }

    private func split() {
        let line = NSView(frame:CGRect(x:nextX+3,y:13,width:1,height:20))
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor(white:0.86,alpha:1).cgColor
        addSubview(line)
        nextX += 10
    }
    @objc private func pressed(_ button:NSButton) {
        if let tool = Tool(rawValue:button.tag) { onTool?(tool) }
        if let cmd = Command(rawValue:button.tag) { onAction?(cmd) }
    }
    func refresh(_ tool:Tool, _ color:NSColor, undo:Bool) {
        for t in Tool.allCases {
            buttons[t.rawValue]?.layer?.backgroundColor = (tool == t ? NSColor.jade.withAlphaComponent(0.16) : .clear).cgColor
            buttons[t.rawValue]?.contentTintColor = (tool == t ? .pine : .ink)
        }
        let dot = buttons[Command.color.rawValue]
        dot?.contentTintColor = color
        dot?.layer?.backgroundColor = (color == NSColor.white ? NSColor.darkGray : .clear).cgColor
        buttons[Command.undo.rawValue]?.isEnabled = undo
    }
    func place(near r:CGRect, in b:CGRect) {
        let below = r.minY - frame.height - 11
        let above = r.maxY + 11
        var y = below >= 7 ? below : above
        if y+frame.height > b.maxY - 7 { y = r.minY + 12 }
        setFrameOrigin(CGPoint(x:clamp(r.maxX-frame.width,7,b.maxX-frame.width-7),
                               y:clamp(y,7,b.maxY-frame.height-7)))
    }
}
