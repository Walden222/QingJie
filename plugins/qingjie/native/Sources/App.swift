import AppKit
import UniformTypeIdentifiers

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private lazy var anchor = ChatAnchor(defaults:defaults)
    private var saving = false
    private var item: NSStatusItem!
    private var guide: Guide?
    private var panels = [ShotPanel]()
    private var preparing = false
    private var inDemo = false
    private var menuFront: FrontApp?
    private var toast: NSPanel?
    private var activeCanvas: Canvas?
    private var session = UUID()
    private let defaults = UserDefaults.standard
    private var requested: Bool { defaults.bool(forKey:"RequestedPermissionV2") }
    private var available: Bool { CGPreflightScreenCaptureAccess() }
    private var front: FrontApp? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else { return nil }
        return FrontApp(app)
    }

    func applicationDidFinishLaunching(_ notification:Notification) {
        NSApp.setActivationPolicy(.accessory)
        anchor.blocked = { [weak self] in
            guard let self else { return true }
            return self.preparing || !self.panels.isEmpty || self.saving || NSApp.modalWindow != nil
        }
        anchor.view.onCapture = { [weak self] in
            guard let self,let client = self.anchor.client else {return}
            self.begin(false,front:client)
        }
        anchor.view.onOpen = { [weak self] in self?.chooseMode() }
        anchor.start()
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName:"scissors",accessibilityDescription:"轻截")
        item.button?.image?.isTemplate = true
        item.button?.imagePosition = .imageLeading
        item.button?.toolTip = "轻截 · 点击选择截图方式"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(displayChanged),
            name:NSWorkspace.screensDidSleepNotification,object:nil)
        if !defaults.bool(forKey:"Introduced") && !available {
            showGuide()
            defaults.set(true,forKey:"Introduced")
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        if panels.isEmpty && !preparing { showGuide() }
        return true
    }
    func applicationDidBecomeActive(_ notification:Notification) { syncGuide() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { false }
    private func chooseMode() {
        guard let client = anchor.client else {return}
        anchor.held = true
        defer { anchor.held = false; anchor.refresh() }
        let menu = NSMenu()
        menuFront = client
        populate(menu,chat:true)
        menu.popUp(positioning:nil,at:CGPoint(x:1,y:anchor.view.bounds.maxY+5),in:anchor.view)
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menuFront = front
        populate(menu,chat:false)
    }
    func populate(_ menu:NSMenu,chat:Bool) {
        menu.removeAllItems()
        func entry(_ title:String, _ icon:String, _ action:Selector) {
            let m = NSMenuItem(title:title,action:action,keyEquivalent:"")
            m.image = NSImage(systemSymbolName:icon,accessibilityDescription:nil)
            m.target = self
            menu.addItem(m)
        }
        let name = menuFront.map { "「" + String($0.name.prefix(18)) + "」" } ?? "前台应用"
        entry("截取当前界面","scissors",#selector(normal))
        entry(chat ? "隐藏对话窗口再截图" : "隐藏" + name + "再截图","eye.slash",#selector(hidden))
        menu.addItem(.separator())
        entry("重置剪刀位置","arrow.counterclockwise",#selector(resetIcon))
        if !chat {
            entry(anchor.enabled ? "收起对话框剪刀" : "显示对话框剪刀",anchor.enabled ? "eye.slash" : "eye",#selector(toggleIcon))
        }
        entry("使用说明…","questionmark.circle",#selector(showGuide))
        if !available { entry("开启截屏权限…","lock.open",#selector(askPermission)) }
        if !chat {
            menu.addItem(.separator())
            entry("退出轻截","power",#selector(quit))
        }
    }
    @objc private func resetIcon() {anchor.reset()}
    @objc private func toggleIcon() {anchor.enabled.toggle()}
    @objc private func normal() { begin(false, front:menuFront, fromMenu:true) }
    @objc private func hidden() { begin(true, front:menuFront, fromMenu:true) }
    @objc private func quit() { NSApp.terminate(nil) }
    func applicationDidChangeScreenParameters(_ notification:Notification) { displayChanged() }
    @objc private func displayChanged() {
        if !saving && (!panels.isEmpty || preparing) { finish(.cancel,nil) }
    }

    @objc private func showGuide() {
        guard !preparing, panels.isEmpty else { return }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        if guide == nil {
            let g = Guide()
            g.onDemo = { [weak self] hide in self?.practice(hide) }
            g.onPermission = { [weak self] in self?.askPermission() }
            guide = g
        }
        syncGuide()
        guide?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
    private func syncGuide() { guide?.update(allowed:available,requested:requested) }
    @objc private func askPermission() {
        if available { syncGuide(); return }
        if !requested {
            defaults.set(true,forKey:"RequestedPermissionV2")
            if CGRequestScreenCaptureAccess() { syncGuide(); return }
        }
        syncGuide()
        guard let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"),
              NSWorkspace.shared.open(url) else {
            alert("请在系统设置中允许截屏","打开「隐私与安全性」里的「录屏与系统录音」，开启「轻截」，然后重新打开应用。")
            return
        }
    }
    private func alert(_ title:String, _ info:String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = info
        a.addButton(withTitle:"知道了")
        NSApp.activate()
        a.runModal()
    }
    private func begin(_ hidden:Bool, front:FrontApp?, fromMenu:Bool = false) {
        guard panels.isEmpty, !preparing, NSApp.modalWindow == nil else { return }
        guard available else { showGuide(); return }
        if hidden && front == nil {
            alert("请先选中要隐藏的应用",ShotError.missingTarget.localizedDescription)
            return
        }
        anchor.hide()
        toast?.orderOut(nil)
        guide?.orderOut(nil)
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        preparing = true
        let token = UUID()
        session = token
        let target = hidden ? front : nil
        let mode = target.map { "已隐藏「" + String($0.name.prefix(18)) + "」" } ?? "当前界面"
        Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds:fromMenu ? 230_000_000 : 60_000_000)
                guard token == self.session else { return }
                let frames = try await snapshots(hiding:target)
                guard token == self.session else { return }
                self.present(frames,mode:mode)
            } catch {
                guard token == self.session else { return }
                self.preparing = false
                if !self.available { self.showGuide() }
                else { self.alert("无法开始截图",error.localizedDescription) }
            }
        }
    }
    private func practice(_ hidden:Bool) {
        guard panels.isEmpty, !preparing, let screen = guide?.screen ?? NSScreen.main else { return }
        let frame = demoFrame(hidden:hidden,size:screen.frame.size,scale:screen.backingScaleFactor)
        anchor.hide()
        inDemo = true
        guide?.orderOut(nil)
        present([(screen,frame)],mode:hidden ? "练习 · 已隐藏聊天窗口" : "练习 · 当前界面")
    }

    private func present(_ frames:[(NSScreen,Frame)],mode:String) {
        preparing = false
        var primary:ShotPanel?
        let mouse = NSEvent.mouseLocation
        for (screen,frame) in frames {
            let canvas = Canvas(frame,mode:mode)
            canvas.choose = { [weak self] current in
                guard let self else { return }
                if self.activeCanvas !== current { self.activeCanvas?.reset(); self.activeCanvas = current }
            }
            canvas.complete = { [weak self] command,image in self?.finish(command,image) }
            let panel = ShotPanel(screen:screen,canvas:canvas)
            panels.append(panel)
            panel.orderFrontRegardless()
            if screen.frame.contains(mouse) {
                primary = panel
                canvas.track(panel.convertPoint(fromScreen:mouse))
            }
        }
        (primary ?? panels.first)?.makeKeyAndOrderFront(nil)
    }

    private func finish(_ command:Command, _ image:CGImage?) {
        session = UUID()
        preparing = false
        if command != .cancel && image == nil { NSSound.beep(); return }
        if command == .save, let image {
            saving = true
            defer { saving = false }
            panels.forEach { $0.orderOut(nil) }
            let save = NSSavePanel()
            save.allowedContentTypes = [.png]
            save.canCreateDirectories = true
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
            save.nameFieldStringValue = "轻截 " + fmt.string(from:Date()) + ".png"
            NSApp.activate()
            let ok = save.runModal() == .OK
            guard !panels.isEmpty else { return }
            do {
                if ok, let url = save.url {
                    guard let data = png(image) else { throw ShotError.noImage }
                    try data.write(to:url,options:.atomic)
                } else { restore(); return }
            } catch {
                alert("保存失败",error.localizedDescription)
                restore()
                return
            }
        }
        if command == .copy, let image, !copyImage(image) {
            NSSound.beep()
            return
        }
        let screen = activeCanvas?.window?.screen ?? NSScreen.main
        panels.forEach { $0.orderOut(nil); $0.close() }
        panels.removeAll()
        activeCanvas = nil
        NSCursor.arrow.set()
        if inDemo { inDemo = false; showGuide() }
        else if NSApp.isActive { NSApp.deactivate() }
        anchor.refresh()
        if let image, let screen {
            feedback((command == .copy ? "已复制   ·   在输入框内右键粘贴" : "已保存 PNG") + "     \(image.width) × \(image.height)",on:screen)
        }
    }
    private func restore() {
        panels.forEach { $0.orderFrontRegardless() }
        (activeCanvas?.window ?? panels.first)?.makeKeyAndOrderFront(nil)
    }
    private func feedback(_ text:String,on screen:NSScreen) {
        toast?.orderOut(nil)
        let label = NSTextField(labelWithString:text)
        label.font = .systemFont(ofSize:13,weight:.medium)
        label.textColor = .white
        label.sizeToFit()
        let rect = CGRect(x:screen.frame.midX-label.frame.width/2-18,y:screen.visibleFrame.minY+110,
                          width:label.frame.width+36,height:40)
        let p = NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        p.contentView?.wantsLayer = true
        p.contentView?.layer?.backgroundColor = NSColor.ink.withAlphaComponent(0.94).cgColor
        p.contentView?.layer?.cornerRadius = 13
        label.setFrameOrigin(CGPoint(x:18,y:(40-label.frame.height)/2))
        p.contentView?.addSubview(label)
        p.orderFrontRegardless()
        toast = p
        DispatchQueue.main.asyncAfter(deadline:.now()+1.2) { [weak self, weak p] in
            p?.orderOut(nil)
            if self?.toast === p { self?.toast = nil }
        }
    }
}
