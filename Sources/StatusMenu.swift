import AppKit

/// The top of the menu bar menu: everything for everyday listening in one glance,
/// laid out like the Sound module in Control Center.
final class MenuPanel:NSView {
    let title=NSTextField(labelWithString:"ADI-2 DAC")
    let nativeLabel=NSTextField(labelWithString:"")
    let native=MenuToggle()
    let statusText=NSTextField(labelWithString:"")
    lazy var status=StatusLabel(label:statusText)
    let reading=NSTextField(labelWithString:"—")
    let unit=NSTextField(labelWithString:"dB")
    let mute=NSButton()
    let slider=TrackingSlider(value:0,minValue:-114.5,maxValue:0,target:nil,action:nil)
    let outputs=MenuSegments(labels:["Line Out","Phones","IEM"])
    static let width:CGFloat=300
    /// Where a menu without check marks starts its titles, and where it ends its separators. Everything keeps to these two lines.
    static let leading:CGFloat={ if #available(macOS 26,*) { return 16 };return 14 }(), trailing:CGFloat=16

    init() {
        super.init(frame:NSRect(x:0,y:0,width:Self.width,height:10))
        title.font = .systemFont(ofSize:13,weight:.semibold)
        nativeLabel.font = .systemFont(ofSize:11);nativeLabel.textColor = .secondaryLabelColor
        reading.font=Theme.rounded(34,.medium);reading.textColor = .labelColor
        unit.font = .systemFont(ofSize:13,weight:.medium);unit.textColor = .secondaryLabelColor
        mute.bezelStyle = .circular;mute.isBordered=true;mute.setButtonType(.momentaryPushIn);mute.imagePosition = .imageOnly
        mute.widthAnchor.constraint(equalToConstant:30).isActive=true;mute.heightAnchor.constraint(equalToConstant:30).isActive=true
        slider.cell=MenuSliderCell();slider.minValue = -114.5;slider.maxValue=0
        slider.isContinuous=true;slider.controlSize = .regular;slider.heightAnchor.constraint(equalToConstant:24).isActive=true
        // Menu windows are never key, so stock controls draw their accent in the inactive gray.

        func line(_ views:[NSView],spacing:CGFloat=8)->NSStackView {
            let s=NSStackView(views:views);s.orientation = .horizontal;s.spacing=spacing;s.alignment = .centerY;return s
        }
        let spacer=NSView();spacer.setContentHuggingPriority(.init(1),for:.horizontal)
        let header=line([title,spacer,nativeLabel,native],spacing:6)
        let spacer2=NSView();spacer2.setContentHuggingPriority(.init(1),for:.horizontal)
        let value=line([reading,unit],spacing:4);value.alignment = .firstBaseline
        let levelRow=line([value,spacer2,mute])
        // The output comes first: the level below it is that output's.
        let stack=NSStackView(views:[header,status,outputs,levelRow,slider])
        stack.orientation = .vertical;stack.alignment = .leading;stack.spacing=8
        stack.setCustomSpacing(2,after:header)
        stack.setCustomSpacing(12,after:status)
        stack.setCustomSpacing(10,after:outputs)
        stack.setCustomSpacing(2,after:levelRow)
        stack.translatesAutoresizingMaskIntoConstraints=false;addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo:leadingAnchor,constant:Self.leading),
            stack.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-Self.trailing),
            stack.topAnchor.constraint(equalTo:topAnchor,constant:10),
            stack.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-8),
            widthAnchor.constraint(equalToConstant:Self.width)
        ])
        for v in [header,outputs,levelRow,slider] { v.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive=true }
        status.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        status.widthAnchor.constraint(lessThanOrEqualTo:stack.widthAnchor).isActive=true
        setFrameSize(fittingSize)
    }
    required init?(coder:NSCoder) { nil }
    // Controls inside a menu must not let a drag move anything but themselves.
    override var mouseDownCanMoveWindow: Bool { false }
}

/// A switch that keeps its accent color inside a menu, where NSSwitch always draws as inactive.
final class MenuToggle:NSControl {
    var state:NSControl.StateValue = .off { didSet { needsDisplay=true;setAccessibilityValue(state == .on) } }
    override var isEnabled:Bool { didSet { needsDisplay=true } }
    override var intrinsicContentSize:NSSize { NSSize(width:32,height:18) }
    override var mouseDownCanMoveWindow:Bool { false }
    override func draw(_ dirtyRect:NSRect) {
        let track=NSRect(x:0,y:(bounds.height-18)/2,width:32,height:18)
        let on=state == .on
        // Label colors are translucent themselves; replacing their alpha would paint the track solid black or white.
        NSGraphicsContext.current?.cgContext.setAlpha(isEnabled ? 1 : 0.4)
        (on ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor).setFill()
        NSBezierPath(roundedRect:track,xRadius:9,yRadius:9).fill()
        let knob=NSRect(x:on ? track.maxX-16 : track.minX+2,y:track.minY+2,width:14,height:14)
        NSColor.white.setFill();NSBezierPath(ovalIn:knob).fill()
    }
    override func mouseDown(with event:NSEvent) { _ = toggle() }
    private func toggle()->Bool {
        guard isEnabled else { return false }
        state = state == .on ? .off : .on;sendAction(action,to:target);return true
    }
    override func isAccessibilityElement()->Bool { true }
    override func accessibilityRole()->NSAccessibility.Role? { .checkBox }
    override func accessibilityPerformPress()->Bool { toggle() }
}

/// A menu line that is on or off: its name on the left like any other title, a switch on the right like the one at the top.
/// Unlike a check mark it leaves the margin empty, and flipping it keeps the menu open, so EQ can be compared by ear.
final class MenuSwitchRow:NSView {
    let toggle=MenuToggle()
    private let name:NSTextField
    var isEnabled=true { didSet { toggle.isEnabled=isEnabled;name.textColor=isEnabled ? .labelColor : .tertiaryLabelColor } }
    init(_ title:String,_ target:AnyObject,_ action:Selector) {
        name=NSTextField(labelWithString:title)
        super.init(frame:NSRect(x:0,y:0,width:MenuPanel.width,height:24));autoresizingMask=[.width]
        name.font = .menuFont(ofSize:0);toggle.target=target;toggle.action=action;toggle.setAccessibilityLabel(title);name.setAccessibilityElement(false)
        for v in [name,toggle] {
            v.translatesAutoresizingMaskIntoConstraints=false
            addSubview(v)
            v.centerYAnchor.constraint(equalTo:centerYAnchor).isActive=true
        }
        name.leadingAnchor.constraint(equalTo:leadingAnchor,constant:MenuPanel.leading).isActive=true
        toggle.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-MenuPanel.trailing).isActive=true
    }
    required init?(coder:NSCoder) { nil }
    var title:String { get { name.stringValue } set { name.stringValue=newValue;toggle.setAccessibilityLabel(newValue) } }
    // The whole line is the target, as with every other line of the menu.
    override func hitTest(_ point:NSPoint)->NSView? { super.hitTest(point) == nil ? nil : toggle }
    override var mouseDownCanMoveWindow:Bool { false }
}

/// The dial's ring laid flat: detents light up to the knob, in the accent color NSSlider drops in a menu.
final class MenuSliderCell:NSSliderCell {
    var muted=false { didSet { if muted != oldValue { controlView?.needsDisplay=true } } }
    override func drawBar(inside rect:NSRect,flipped:Bool) {
        let knob=knobRect(flipped:flipped).midX, count=54, pitch=(rect.width-2)/CGFloat(count-1),
            lit:NSColor=muted ? .systemRed : isEnabled ? .controlAccentColor : .tertiaryLabelColor
        for i in 0..<count {
            let x=rect.minX+CGFloat(i)*pitch
            (x+1<=knob ? lit : Theme.tick).setFill()
            NSBezierPath(roundedRect:NSRect(x:x,y:rect.midY-5,width:2,height:10),xRadius:1,yRadius:1).fill()
        }
    }
}

/// Segmented picker drawn by hand: a menu window is never key, so the stock one always looks disabled.
final class MenuSegments:NSControl {
    let labels:[String]
    var selectedSegment=0 { didSet { needsDisplay=true;setAccessibilityValue(labels.indices.contains(selectedSegment) ? labels[selectedSegment] : nil) } }
    override var isEnabled:Bool { didSet { needsDisplay=true } }
    init(labels:[String]) { self.labels=labels;super.init(frame:.zero) }
    required init?(coder:NSCoder) { nil }
    override var intrinsicContentSize:NSSize { NSSize(width:NSView.noIntrinsicMetric,height:28) }
    override var mouseDownCanMoveWindow:Bool { false }
    fileprivate func rect(_ i:Int)->NSRect {
        let inner=bounds.insetBy(dx:2,dy:2),w=inner.width/CGFloat(labels.count)
        return NSRect(x:inner.minX+w*CGFloat(i),y:inner.minY,width:w,height:inner.height)
    }
    override func draw(_ dirtyRect:NSRect) {
        NSColor.quaternaryLabelColor.setFill();NSBezierPath(roundedRect:bounds,xRadius:8,yRadius:8).fill()
        for (i,label) in labels.enumerated() {
            let r=rect(i),selected=i == selectedSegment
            if selected { Theme.selection.setFill();NSBezierPath(roundedRect:r,xRadius:6,yRadius:6).fill() }
            let color:NSColor=isEnabled ? .labelColor : .tertiaryLabelColor
            let text=NSAttributedString(string:label,
                attributes:[.font:NSFont.systemFont(ofSize:13,weight:selected ? .semibold : .regular),.foregroundColor:color])
            let size=text.size();text.draw(at:NSPoint(x:r.midX-size.width/2,y:r.midY-size.height/2))
        }
    }
    override func mouseDown(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        if let i=labels.indices.first(where:{ rect($0).contains(p) }) { _ = select(i) }
    }
    fileprivate func select(_ i:Int)->Bool {
        guard isEnabled, labels.indices.contains(i) else { return false }
        if i != selectedSegment { selectedSegment=i;sendAction(action,to:target) }
        return true
    }
    // VoiceOver sees a radio group with one radio button per output, each pressable on its own.
    private lazy var segmentElements:[Segment]=labels.indices.map { Segment(owner:self,index:$0) }
    override func isAccessibilityElement()->Bool { true }
    override func accessibilityRole()->NSAccessibility.Role? { .radioGroup }
    override func accessibilityChildren()->[Any]? { segmentElements }
    fileprivate final class Segment:NSAccessibilityElement {
        weak var owner:MenuSegments?
        let index:Int
        init(owner:MenuSegments,index:Int) { self.owner=owner;self.index=index;super.init();setAccessibilityParent(owner) }
        override func accessibilityRole()->NSAccessibility.Role? { .radioButton }
        override func accessibilityLabel()->String? { owner?.labels[index] }
        override func accessibilityValue()->Any? { owner?.selectedSegment == index ? 1 : 0 }
        override func isAccessibilityEnabled()->Bool { owner?.isEnabled ?? false }
        override func accessibilityFrame()->NSRect {
            guard let owner, let window=owner.window else { return .zero }
            return window.convertToScreen(owner.convert(owner.rect(index),to:nil))
        }
        override func accessibilityPerformPress()->Bool { owner?.select(index) ?? false }
    }
}

extension AppDelegate {
    func buildMenu() {
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        statusKnob=StatusKnob(item.button)
        item.button?.image=StatusKnob.image(position:0.5,amplitude:0)
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.regular)
        item.button?.setAccessibilityLabel(L("Noon 音量控制", "Noon volume control"))
        let menu=NSMenu();menu.autoenablesItems=false;menu.showsStateColumn=false;menu.delegate=self;item.menu=menu

        let panel=MenuPanel();menuPanel=panel;slider=panel.slider
        panel.slider.target=self;panel.slider.action=#selector(slide)
        panel.mute.target=self;panel.mute.action=#selector(toggleMute)
        panel.native.target=self;panel.native.action=#selector(menuNativeChanged)
        panel.outputs.target=self;panel.outputs.action=#selector(menuOutputChanged)
        let top=NSMenuItem();top.view=panel;menu.addItem(top)

        menu.addItem(.separator())
        eqRow=MenuSwitchRow(L("等化器", "Equalizer"),self,#selector(toggleEQ));btRow=MenuSwitchRow("Bass／Treble",self,#selector(toggleBT))
        for row in [eqRow!,btRow!] { let line=NSMenuItem();line.view=row;menu.addItem(line) }
        presetParent=menuItem(L("DAC 預設", "DAC presets"),nil,menu);let presets=NSMenu();presets.autoenablesItems=false;presetParent.submenu=presets
        for n in 1...20 { presetItems.append(menuItem(L("\(n). 讀取中…", "\(n). Loading…"),#selector(menuPreset),presets,tag:n)) }
        _ = menuItem(L("編輯 EQ…", "Edit EQ…"),#selector(showEQ),menu)

        menu.addItem(.separator())
        _ = menuItem(L("開啟 Noon", "Open Noon"),#selector(show),menu)
        let prefs=menuItem(L("設定…", "Settings…"),#selector(showSettings),menu);prefs.keyEquivalent=","
        quitItem=menuItem(L("結束 Noon", "Quit Noon"),#selector(quit),menu);quitItem.keyEquivalent="q"

        let main=NSMenu(), mainItem=NSMenuItem();main.addItem(mainItem);let appMenu=NSMenu();mainItem.submenu=appMenu
        _ = menuItem(L("顯示控制面板", "Open control panel"),#selector(show),appMenu)
        let preferences=menuItem(L("設定…", "Settings…"),#selector(showSettings),appMenu);preferences.keyEquivalent=","
        appMenu.addItem(.separator())
        let quitMain=menuItem(L("結束 Noon", "Quit Noon"),#selector(quit),appMenu);quitMain.keyEquivalent="q"
        // Shortcuts live in the main menu even while the app shows none: without these, ⌘V does nothing in a field.
        // Their target is whatever has focus.
        func standard(_ title:String,_ items:[(String,Selector,String)?]) {
            let m=NSMenu(title:title), top=NSMenuItem(title:title,action:nil,keyEquivalent:"");top.submenu=m;main.addItem(top)
            for i in items {
                if let (title,action,key)=i {
                    m.addItem(NSMenuItem(title:title,action:action,keyEquivalent:key))
                } else {
                    m.addItem(.separator())
                }
            }
        }
        standard(L("編輯", "Edit"),[(L("還原", "Undo"),Selector(("undo:")),"z"),(L("重做", "Redo"),Selector(("redo:")),"Z"),nil,
            (L("剪下", "Cut"),#selector(NSText.cut(_:)),"x"),(L("拷貝", "Copy"),#selector(NSText.copy(_:)),"c"),
            (L("貼上", "Paste"),#selector(NSText.paste(_:)),"v"),(L("全選", "Select All"),#selector(NSText.selectAll(_:)),"a")])
        standard(L("視窗", "Window"),[(L("縮到最小", "Minimize"),#selector(NSWindow.performMiniaturize(_:)),"m"),
            (L("關閉", "Close"),#selector(NSWindow.performClose(_:)),"w")])
        NSApp.mainMenu=main
    }
    func refreshMenu(shown:Double) {
        guard let p=menuPanel else { return }
        let connected=bridge.connected, ready=bridge.synchronized
        p.nativeLabel.stringValue=L("原生音量", "Native volume")
        p.native.state=bridge.wanted ? .on : .off;p.native.isEnabled=canToggleNative
        p.native.setAccessibilityLabel(L("原生音量控制", "Native volume control"))
        p.statusText.stringValue=menuStatus;p.status.tone=tone
        p.reading.stringValue=connected ? Theme.formatDB(bridge.level ?? 0) : "—"
        p.reading.textColor=bridge.muted ? .secondaryLabelColor : .labelColor
        p.slider.minValue=bridge.range.minimum;p.slider.maxValue=bridge.range.maximum
        if !p.slider.tracking { p.slider.doubleValue=shown };p.slider.isEnabled=ready;(p.slider.cell as? MenuSliderCell)?.muted=bridge.muted
        p.mute.image=Theme.symbol(bridge.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",13)
        p.mute.contentTintColor=bridge.muted ? .systemRed : nil;p.mute.isEnabled=ready
        p.mute.toolTip=bridge.muted ? L("取消靜音", "Unmute") : L("靜音", "Mute")
        p.mute.setAccessibilityLabel(p.mute.toolTip)
        p.outputs.selectedSegment=[3,6,9].firstIndex(of:bridge.channel) ?? 0;p.outputs.isEnabled=connected
        p.outputs.setAccessibilityLabel(L("控制目標", "Control target"))
        let eqReady=connected && bridge.eqState != nil && !hasDraft
        eqRow.title=L("等化器", "Equalizer");eqRow.isEnabled=eqReady;btRow.isEnabled=eqReady
        // A flipped switch stays where it was put until the DAC has answered.
        if !bridge.hasPending { eqRow.toggle.state=bridge.eqEnabled ? .on : .off;btRow.toggle.state=bridge.btEnabled ? .on : .off }
        presetParent.title=L("DAC 預設：\(bridge.loadedPresetTitle)", "DAC preset: \(bridge.loadedPresetTitle)")
        presetParent.isEnabled=eqReady
        // Only native control moved the Mac's output, so only then is there one to restore.
        quitItem.title=bridge.wanted ? L("結束並還原輸出", "Quit and restore output") : L("結束 Noon", "Quit Noon")
    }
    /// What the switch above does right now, or what is wrong. The switch already says whether it is on.
    private var menuStatus:String {
        guard bridge.failureMessage == nil, bridge.connected, bridge.enabled || !bridge.wanted else {
            return bridge.connected && bridge.locked ? L("DAC 音量已鎖定", "DAC volume is locked") : bridge.controlSummary
        }
        if bridge.locked { return bridge.controlSummary }
        if bridge.channel == 9, bridge.iemPlugged == false { return L("IEM 未插入", "IEM is not plugged in") }
        return bridge.enabled ? L("音量鍵直接控制 DAC", "Volume keys control the DAC") : L("音量鍵不控制 DAC", "Volume keys don't control the DAC")
    }
    @objc func menuNativeChanged() { toggleBridge() }
    @objc func menuOutputChanged() {
        let channel=[3,6,9][max(0,menuPanel.outputs.selectedSegment)]
        guard !hasDraft else {
            menuPanel.outputs.selectedSegment=[3,6,9].firstIndex(of:bridge.channel) ?? 0
            item.menu?.cancelTracking()
            show()
            report(BridgeError.message(L("請先套用或重新讀取 EQ，再切換控制目標", "Apply or reload your EQ edits before changing the control target.")))
            return
        }
        bridge.select(channel:channel);refresh(force:true)
    }
    @objc func showEQ() { go(.equalizer) }
}
