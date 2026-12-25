import AppKit

final class FlippedDocumentView:NSView { override var isFlipped:Bool { true } }

extension NSToolbarItem.Identifier { static let target=NSToolbarItem.Identifier("ControlTarget") }

extension AppDelegate:NSTableViewDataSource,NSTableViewDelegate,NSToolbarDelegate {
    func numberOfRows(in tableView:NSTableView)->Int { Page.allCases.count }
    func tableView(_ tableView:NSTableView,viewFor tableColumn:NSTableColumn?,row:Int)->NSView? {
        let page=Page.allCases[row], cell=NSTableCellView(), icon=NSImageView(), text=NSTextField(labelWithString:page.title)
        icon.image=Theme.symbol(page.symbol,14,.regular)
        for v in [icon,text] { v.translatesAutoresizingMaskIntoConstraints=false;cell.addSubview(v) }
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo:cell.leadingAnchor,constant:14),
            icon.centerYAnchor.constraint(equalTo:cell.centerYAnchor),
            text.leadingAnchor.constraint(equalTo:cell.leadingAnchor,constant:32),
            text.centerYAnchor.constraint(equalTo:cell.centerYAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo:cell.trailingAnchor,constant:-4)
        ])
        cell.textField=text;cell.imageView=icon;return cell
    }
    func tableViewSelectionDidChange(_ notification:Notification) { displayPage(navigation.selectedRow) }
    func displayPage(_ index:Int) {
        guard pages.indices.contains(index) else { return }
        window?.title=Page.allCases[index].title
        if index == Page.settings.rawValue { refreshLogin() }
        pageHost.subviews.forEach { $0.removeFromSuperview() }
        let page=pages[index];page.translatesAutoresizingMaskIntoConstraints=false;pageHost.addSubview(page)
        NSLayoutConstraint.activate([
            page.leadingAnchor.constraint(equalTo:pageHost.leadingAnchor),
            page.trailingAnchor.constraint(equalTo:pageHost.trailingAnchor),
            page.topAnchor.constraint(equalTo:pageHost.topAnchor),
            page.bottomAnchor.constraint(equalTo:pageHost.bottomAnchor)
        ])
    }
    func go(_ page:Page) {
        if panel == nil { buildPanel() }
        navigation.selectRowIndexes(IndexSet(integer:page.rawValue),byExtendingSelection:false)
        displayPage(page.rawValue)
        show()
    }
    @objc func showSettings() { go(.settings) }

    func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] { [.sidebarTrackingSeparator,.flexibleSpace,.target] }
    func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier id:NSToolbarItem.Identifier,willBeInsertedIntoToolbar flag:Bool)->NSToolbarItem? {
        guard id == .target else { return nil }
        // AppKit cannot host a view that has already been in another window's toolbar.
        outputs=NSSegmentedControl(labels:["Line Out","Phones","IEM"],trackingMode:.selectOne,target:self,action:#selector(selectOutput))
        for i in 0..<3 { outputs.setWidth(78,forSegment:i) }
        outputs.selectedSegment=[3,6,9].firstIndex(of:bridge.channel) ?? 0;outputs.setAccessibilityLabel(L("控制目標", "Control target"))
        let i=NSToolbarItem(itemIdentifier:id);i.view=outputs;i.label=L("控制目標", "Control target");i.visibilityPriority = .high;return i
    }

    func stack(_ views:[NSView],spacing:CGFloat=12)->NSStackView {
        let s=NSStackView(views:views);s.orientation = .vertical;s.alignment = .leading;s.spacing=spacing;return s
    }
    func text(_ value:String)->NSTextField {
        let t=NSTextField(wrappingLabelWithString:value);t.font = .systemFont(ofSize:13);t.textColor = .labelColor;t.isSelectable=false
        t.setContentCompressionResistancePriority(.defaultLow,for:.horizontal);return t
    }
    func row(_ views:[NSView],spacing:CGFloat=12)->NSStackView { let s=NSStackView(views:views);s.spacing=spacing;s.alignment = .centerY;return s }
    func spacer()->NSView { let v=NSView();v.setContentHuggingPriority(NSLayoutConstraint.Priority(1),for:.horizontal);return v }
    /// Heading, one inset group of rows, then its footnotes. Every line of text shares one leading edge, inside the group and out.
    func section(_ title:String?,_ rows:[NSView],notes:[NSTextField]=[])->NSView {
        let box=Theme.group(settingsRows(rows)), all=NSView()
        var above=all.topAnchor, gap:CGFloat=0
        func add(_ v:NSView,inset:CGFloat,after:CGFloat) {
            v.translatesAutoresizingMaskIntoConstraints=false;all.addSubview(v)
            NSLayoutConstraint.activate([
                v.topAnchor.constraint(equalTo:above,constant:gap),
                v.leadingAnchor.constraint(equalTo:all.leadingAnchor,constant:inset),
                v.trailingAnchor.constraint(equalTo:all.trailingAnchor,constant:-inset)
            ])
            above=v.bottomAnchor;gap=after
        }
        if let title { add(Theme.label(title,13,.semibold),inset:Theme.inset,after:8) }
        if !rows.isEmpty { add(box,inset:0,after:8) }
        for n in notes {
            n.translatesAutoresizingMaskIntoConstraints=false;all.addSubview(n)
            let full=n.widthAnchor.constraint(equalToConstant:Prose.measure);full.priority=NSLayoutConstraint.Priority(480)
            NSLayoutConstraint.activate([
                n.topAnchor.constraint(equalTo:above,constant:gap),
                n.leadingAnchor.constraint(equalTo:all.leadingAnchor,constant:Theme.inset),
                n.trailingAnchor.constraint(lessThanOrEqualTo:all.trailingAnchor,constant:-Theme.inset),
                n.widthAnchor.constraint(lessThanOrEqualToConstant:Prose.measure),
                full
            ])
            above=n.bottomAnchor;gap=8
        }
        above.constraint(equalTo:all.bottomAnchor).isActive=true
        return all
    }
    /// Words on the left take the slack; the control on the right keeps its size.
    func describedRow(_ words:NSView,_ controls:[NSView])->NSView {
        let line=NSView(), side=row(controls,spacing:8)
        for v in [words,side] {
            v.translatesAutoresizingMaskIntoConstraints=false
            line.addSubview(v)
            v.centerYAnchor.constraint(equalTo:line.centerYAnchor).isActive=true
        }
        for c in controls { c.setContentCompressionResistancePriority(.required,for:.horizontal);c.setContentHuggingPriority(.required,for:.horizontal) }
        side.setHuggingPriority(.required,for:.horizontal)
        NSLayoutConstraint.activate([
            words.leadingAnchor.constraint(equalTo:line.leadingAnchor),
            words.topAnchor.constraint(greaterThanOrEqualTo:line.topAnchor,constant:10),
            side.leadingAnchor.constraint(equalTo:words.trailingAnchor,constant:16),
            side.trailingAnchor.constraint(equalTo:line.trailingAnchor),
            side.topAnchor.constraint(greaterThanOrEqualTo:line.topAnchor,constant:8)
        ])
        return line
    }
    /// `bar` stays below the scrolling content, so the page's main action never leaves the window.
    func scrollPage(_ views:[NSView],maxWidth:CGFloat,bar:NSView?=nil)->NSView {
        let page=NSView(), scroll=NSScrollView();scroll.hasVerticalScroller=true;scroll.drawsBackground=false;scroll.autohidesScrollers=true
        let document=FlippedDocumentView(), content=stack(views,spacing:28)
        for v in [document,content,scroll] { v.translatesAutoresizingMaskIntoConstraints=false }
        scroll.documentView=document;document.addSubview(content);page.addSubview(scroll)
        // Below the priority that holds the window's size: the content follows the window, never the reverse.
        let fill=content.widthAnchor.constraint(equalTo:document.widthAnchor,constant:-2*Theme.margin);fill.priority=NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo:scroll.contentView.widthAnchor),
            document.topAnchor.constraint(equalTo:scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo:scroll.contentView.leadingAnchor),
            fill,
            content.widthAnchor.constraint(lessThanOrEqualToConstant:maxWidth),
            content.leadingAnchor.constraint(greaterThanOrEqualTo:document.leadingAnchor,constant:Theme.margin),
            content.centerXAnchor.constraint(equalTo:document.centerXAnchor),
            content.topAnchor.constraint(equalTo:document.topAnchor,constant:16),
            content.bottomAnchor.constraint(equalTo:document.bottomAnchor,constant:-28),
            scroll.topAnchor.constraint(equalTo:page.topAnchor),
            scroll.leadingAnchor.constraint(equalTo:page.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo:page.trailingAnchor)
        ])
        for v in views { v.widthAnchor.constraint(equalTo:content.widthAnchor).isActive=true }
        guard let bar else { scroll.bottomAnchor.constraint(equalTo:page.bottomAnchor).isActive=true;return page }
        let line=NSBox();line.boxType = .separator
        for v in [line,bar] { v.translatesAutoresizingMaskIntoConstraints=false;page.addSubview(v) }
        NSLayoutConstraint.activate([
            scroll.bottomAnchor.constraint(equalTo:line.topAnchor),
            line.leadingAnchor.constraint(equalTo:page.leadingAnchor),
            line.trailingAnchor.constraint(equalTo:page.trailingAnchor),
            line.heightAnchor.constraint(equalToConstant:1),
            bar.topAnchor.constraint(equalTo:line.bottomAnchor,constant:12),
            bar.leadingAnchor.constraint(equalTo:content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo:content.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo:page.bottomAnchor,constant:-14)
        ])
        return page
    }
    func buildSidebar(_ sideView:NSView) {
        let navScroll=NSScrollView();navScroll.drawsBackground=false;navScroll.documentView=navigation;navScroll.hasVerticalScroller=false
        navigation.addTableColumn(NSTableColumn(identifier:NSUserInterfaceItemIdentifier("section")))
        navigation.headerView=nil
        navigation.style = .sourceList
        navigation.rowSizeStyle = .custom
        navigation.rowHeight=32
        navigation.backgroundColor = .clear
        navigation.dataSource=self
        navigation.delegate=self
        navigation.allowsEmptySelection=false
        navigation.setAccessibilityLabel(L("功能分類", "Navigation"))
        // Live device summary, visible from every page.
        sideTarget.font = .systemFont(ofSize:13,weight:.semibold);sideReading.font=Theme.rounded(13,.medium);sideReading.alignment = .right
        sideTarget.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        connectionDetail.font = .systemFont(ofSize:11)
        connectionDetail.textColor = .secondaryLabelColor
        connectionDetail.isSelectable=false
        connectionDetail.maximumNumberOfLines=2
        connectionDetail.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let reading=row([sideTarget,spacer(),sideReading],spacing:6), footer=stack([reading,status,connectionDetail],spacing:4)
        for v in [reading,status,connectionDetail] as [NSView] { v.widthAnchor.constraint(equalTo:footer.widthAnchor).isActive=true }
        for v in [navScroll,footer] { v.translatesAutoresizingMaskIntoConstraints=false;sideView.addSubview(v) }
        NSLayoutConstraint.activate([
            navScroll.topAnchor.constraint(equalTo:sideView.topAnchor),
            navScroll.leadingAnchor.constraint(equalTo:sideView.leadingAnchor),
            navScroll.trailingAnchor.constraint(equalTo:sideView.trailingAnchor),
            navScroll.bottomAnchor.constraint(equalTo:footer.topAnchor,constant:-12),
            footer.leadingAnchor.constraint(equalTo:sideView.leadingAnchor,constant:Theme.inset),
            footer.trailingAnchor.constraint(equalTo:sideView.trailingAnchor,constant:-Theme.inset),
            footer.bottomAnchor.constraint(equalTo:sideView.bottomAnchor,constant:-16)
        ])
    }
    func buildWindow() {
        if panel == nil { buildPanel() }
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:720),
            styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.isMovableByWindowBackground=true;window.delegate=self;window.isReleasedWhenClosed=false
        window.title=Page.allCases[max(0,navigation.selectedRow)].title;window.subtitle="RME ADI-2 DAC"
        let toolbar=NSToolbar(identifier:"DetentToolbar");toolbar.delegate=self;toolbar.displayMode = .iconOnly;toolbar.allowsUserCustomization=false
        window.toolbar=toolbar;window.toolbarStyle = .unified
        // Taking the content view resizes the window to it, so the saved frame goes on last.
        window.contentViewController=panel
        window.minSize=NSSize(width:900,height:660)
        window.setFrame(NSRect(x:0,y:0,width:900,height:720),display:false)
        window.center()
        window.setFrameAutosaveName("DetentMain")
        self.window=window;refresh(force:true)
    }
    /// Runs once: the controls it configures live as long as the app.
    func buildPanel() {
        let split=NSSplitViewController(), side=NSViewController(), main=NSViewController()
        side.view=NSView();main.view=NSView();buildSidebar(side.view)
        let sideItem=NSSplitViewItem(sidebarWithViewController:side);sideItem.minimumThickness=200;sideItem.maximumThickness=232;sideItem.canCollapse=false
        split.addSplitViewItem(sideItem);split.addSplitViewItem(NSSplitViewItem(viewController:main))

        // Anything that stops the controls is said above the page; otherwise the page runs up under the toolbar.
        notice.isSelectable=false;notice.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        noticeIcon.setContentHuggingPriority(.required,for:.horizontal)
        noticeRow.setViews([noticeIcon,notice],in:.leading);noticeRow.spacing=8;noticeRow.alignment = .firstBaseline
        for v in [noticeRow,pageHost] { v.translatesAutoresizingMaskIntoConstraints=false;main.view.addSubview(v) }
        let top=pageHost.topAnchor.constraint(equalTo:main.view.topAnchor)
        pageTop=top
        pageBelowNotice=pageHost.topAnchor.constraint(equalTo:noticeRow.bottomAnchor,constant:4)
        NSLayoutConstraint.activate([
            noticeRow.topAnchor.constraint(equalTo:main.view.safeAreaLayoutGuide.topAnchor,constant:10),
            noticeRow.leadingAnchor.constraint(equalTo:pageHost.leadingAnchor,constant:Theme.margin),
            noticeRow.trailingAnchor.constraint(equalTo:pageHost.trailingAnchor,constant:-Theme.margin),
            top,
            pageHost.leadingAnchor.constraint(equalTo:main.view.safeAreaLayoutGuide.leadingAnchor),
            pageHost.trailingAnchor.constraint(equalTo:main.view.trailingAnchor),
            pageHost.bottomAnchor.constraint(equalTo:main.view.bottomAnchor)
        ])

        // Volume: the dial is the page. What it controls and the small steps sit directly under it.
        dial.target=self;dial.action=#selector(slide);dial.setAccessibilityLabel(L("DAC 音量，dB", "DAC volume, dB"))
        toggle.target=self;toggle.action=#selector(toggleBridge)
        mute.target=self;mute.action=#selector(muteFromCheckbox);mute.setButtonType(.pushOnPushOff);mute.imagePosition = .imageLeading
        stepButtons=[(#selector(quieter),"minus"),(#selector(louder),"plus")].map {
            let b=button("0.5 dB",$0.0)
            b.image=Theme.symbol($0.1,11,.semibold)
            b.imagePosition = .imageLeading
            return b
        }
        stepButtons[0].setAccessibilityLabel(L("降低 0.5 dB", "Down 0.5 dB"));stepButtons[1].setAccessibilityLabel(L("提高 0.5 dB", "Up 0.5 dB"))
        let actions=row([stepButtons[0],mute,stepButtons[1]],spacing:8)
        for b in [stepButtons[0],mute,stepButtons[1]] {
            b.controlSize = .large
            b.imageHugsTitle=true
            b.widthAnchor.constraint(greaterThanOrEqualToConstant:92).isActive=true
        }
        targetTitle.font = .systemFont(ofSize:15,weight:.semibold);targetDetail.font = .systemFont(ofSize:13);targetDetail.textColor = .secondaryLabelColor
        let target=row([targetTitle,targetDetail],spacing:6);target.alignment = .firstBaseline
        rangeCaption.font = .systemFont(ofSize:11);rangeCaption.textColor = .secondaryLabelColor
        let hero=stack([dial,target,actions,rangeCaption],spacing:14)
        hero.alignment = .centerX
        hero.setCustomSpacing(6,after:dial)
        hero.setCustomSpacing(10,after:actions)
        let nativeWords=stack([
            Theme.label(L("Mac 原生控制", "Native Mac control"),13,.medium),
            Prose(L("啟用後，可用鍵盤音量鍵與控制中心調整。關閉此視窗後，選單列仍會繼續控制音量。",
                "Use volume keys and Control Center when enabled. Menu bar control continues after you close this window."))
        ],spacing:3)
        let native=section(nil,[describedRow(nativeWords,[toggle])])
        // Everything for daily listening fits without scrolling, so a scroll over the dial can only mean the level.
        let volumePage=scrollPage([hero,native],maxWidth:640)

        editor=EQEditor(bridge:bridge) { [weak self] in self?.report($0) }
        let eqPage=scrollPage([editor.view],maxWidth:960,bar:editor.bar)

        for check in [launch,restore,showDB,hideDock,openOnLaunch] { check.controlSize = .small;check.target=self;check.action=#selector(preferenceChanged) }
        loginStatus.font = .systemFont(ofSize:11)
        loginStatus.textColor = .secondaryLabelColor
        loginStatus.lineBreakMode = .byWordWrapping
        loginStatus.maximumNumberOfLines=0
        loginStatus.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        languagePicker.addItems(withTitles:["繁體中文","English"])
        languagePicker.selectItem(at:Localization.language == "en" ? 1 : 0)
        languagePicker.target=self
        languagePicker.action=#selector(changeLanguage)
        appearancePicker.addItems(withTitles:[L("自動", "Auto"),L("淺色", "Light"),L("深色", "Dark")])
        appearancePicker.selectItem(at:["auto","light","dark"].firstIndex(of:settings.appearance) ?? 0)
        appearancePicker.target=self
        appearancePicker.action=#selector(changeAppearance)
        let startup=section(L("啟動", "Startup"),[
            settingRow(L("登入時啟動", "Open at login"),launch),
            describedRow(loginStatus,[button(L("登入項目設定…", "Login Items…"),#selector(openLoginSettings))]),
            settingRow(L("啟動時顯示控制面板", "Show control panel at launch"),openOnLaunch),
            settingRow(L("恢復原生音量控制", "Restore native volume control"),restore)])
        let presence=section(L("選單列與 Dock", "Menu bar & Dock"),[
            settingRow(L("選單列顯示音量", "Show volume in menu bar"),showDB),
            settingRow(L("隱藏 Dock 圖示", "Hide Dock icon"),hideDock)])
        let appearance=section(L("外觀與語言", "Appearance & language"),[
            settingRow(L("外觀", "Appearance"),appearancePicker),
            settingRow(L("介面語言", "Interface language"),languagePicker)])
        for f in [floor,ceiling] { f.widthAnchor.constraint(equalToConstant:72).isActive=true;f.alignment = .right;f.font=Theme.rounded(13) }
        rangeFeedback.isHidden=true
        rangeFeedback.font = .systemFont(ofSize:11)
        rangeFeedback.textColor = .secondaryLabelColor
        rangeFeedback.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        func decibels(_ f:NSTextField)->NSView { let r=row([f,Theme.label("dB",secondary:true)],spacing:6);r.alignment = .firstBaseline;return r }
        let range=section(L("目前輸出的音量範圍", "Volume range for this output"),[
            settingRow(L("滑桿下限", "Slider minimum"),decibels(floor)),
            settingRow(L("音量上限", "Volume ceiling"),decibels(ceiling)),
            row([rangeFeedback,spacer(),button(L("套用範圍", "Apply range"),#selector(applyRange))])
        ],notes:[Prose(L("各輸出分別記憶。上限僅在原生控制啟用時由軟體校正；硬體旋鈕可能短暫超過上限。",
                "Saved per output. The ceiling is enforced by software while native control is on; the hardware knob may briefly exceed it.")),
            Prose(L("控制目標只決定調整哪一組音量，不會切換 DAC 的實體插孔。", "The control target chooses which level to adjust. It does not switch the DAC’s physical output."))])
        let reference=section(L("建立你的聆聽基準", "Your listening reference"),[],notes:[
            text(L("固定其他增益，只用 DAC 調整", "Fix other gain stages; adjust with the DAC")),
            Prose(L("固定喇叭旋鈕、座位與播放器音量，再用 DAC 調整日常音量。Apple Watch 的「噪音」讀值可作粗略參考；dBA 不能直接換算成這裡的 dB。",
                "Keep speaker gain, seating and player volume fixed. Use the DAC for daily adjustments. Apple Watch Noise readings are a rough reference; dBA is not the dB shown here.")),
            Prose(L("DAC 音量設定 · 不是房間的聲壓讀值", "DAC level · Not the sound pressure in your room"))])
        floor.setAccessibilityLabel(L("滑桿下限 dB", "Slider minimum, dB"));ceiling.setAccessibilityLabel(L("音量上限 dB", "Volume ceiling, dB"))
        let device=section(L("裝置連線", "Device connection"),[
            describedRow(Prose(L("USB 重接或喚醒後會先讀取 DAC 狀態，再恢復控制。手動改選其他 Mac 輸出時，不會自動搶回。",
                "After USB reconnect or wake, device state is read before control resumes. Selecting another Mac output prevents automatic takeover.")),
                [button(L("重新同步", "Sync now"),#selector(resync)),button(L("重新綁定 DAC", "Pair DAC again"),#selector(rebind))])
        ])
        pages=[volumePage,eqPage,scrollPage([range,reference,device],maxWidth:640),scrollPage([startup,presence,appearance],maxWidth:640)]
        navigation.selectRowIndexes(IndexSet(integer:0),byExtendingSelection:false);displayPage(0)
        panel=split;refresh(force:true)
    }
    func showNotice(_ message:String?) {
        notice.stringValue=message.map(Localization.translated) ?? "";noticeRow.isHidden=message == nil
        noticeIcon.image=Theme.symbol("exclamationmark.triangle.fill",13);noticeIcon.contentTintColor=tone == .warning ? .systemOrange : .secondaryLabelColor
        let (off,on)=message == nil ? (pageBelowNotice,pageTop) : (pageTop,pageBelowNotice)
        off?.isActive=false;on?.isActive=true
    }
}
