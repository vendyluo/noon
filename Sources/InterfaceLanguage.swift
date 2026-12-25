import AppKit

extension AppDelegate {
    @objc func changeAppearance() {
        settings.appearance=["auto","light","dark"][max(0,appearancePicker.indexOfSelectedItem)]
        Theme.apply(appearance:settings.appearance)
    }
    @objc func changeLanguage() {
        Localization.language=languagePicker.indexOfSelectedItem==1 ? "en" : "zh-Hant"
        settings.defaults.set(Localization.language,forKey:"interfaceLanguage")
        let selected=max(0,navigation.selectedRow)
        navigation.reloadData();navigation.selectRowIndexes(IndexSet(integer:selected),byExtendingSelection:false)
        window?.title=Page.allCases[selected].title
        localizeInterface()
        refresh(force:true)
    }
    func localizeInterface() {
        func menu(_ m:NSMenu) {
            m.title=Localization.translated(m.title)
            for i in m.items {
                if !(1...20).contains(i.tag) { i.title=Localization.translated(i.title) }
                if let sub=i.submenu { menu(sub) }
            }
        }
        func walk(_ v:NSView) {
            // Assigning a string drops its colors, so labels without a translation (the EQ bands) are left alone.
            if let f=v as? NSTextField, !f.isEditable { let t=Localization.translated(f.stringValue);if t != f.stringValue { f.stringValue=t } }
            if let p=v as? NSPopUpButton {
                if p === editor.template { editor.fillTemplates() }
                else if p === editor.preset { editor.refresh() } // Its titles are built from live DAC state.
                else if p !== languagePicker, let m=p.menu { menu(m) }
            } else if let b=v as? NSButton { b.title=Localization.translated(b.title) }
            if let label=v.accessibilityLabel() { v.setAccessibilityLabel(Localization.translated(label)) }
            for child in v.subviews { walk(child) }
        }
        if let content=panel?.view { walk(content) }
        for page in pages { walk(page) }
        walk(outputs)
        for i in window?.toolbar?.items ?? [] { i.label=Localization.translated(i.label) }
        if let m=item?.menu { menu(m) }
        if let m=NSApp.mainMenu { menu(m) }
    }
    func settingRow(_ title:String,_ control:NSView)->NSView {
        let label=text(title),spacer=NSView(),line=row([label,spacer,control])
        label.font = .systemFont(ofSize:13)
        control.setAccessibilityLabel(title)
        spacer.setContentHuggingPriority(NSLayoutConstraint.Priority(1),for:.horizontal)
        spacer.widthAnchor.constraint(greaterThanOrEqualToConstant:16).isActive=true
        return line
    }
    /// Rows of one group, at least as tall as a control with room around it, with a hairline between them.
    func settingsRows(_ rows:[NSView])->NSStackView {
        let group=stack([],spacing:0)
        for (index,row) in rows.enumerated() {
            if index>0 {
                let line=NSBox()
                line.boxType = .separator
                line.heightAnchor.constraint(equalToConstant:1).isActive=true
                group.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo:group.widthAnchor).isActive=true
            }
            group.addArrangedSubview(row);row.widthAnchor.constraint(equalTo:group.widthAnchor).isActive=true
            row.heightAnchor.constraint(greaterThanOrEqualToConstant:40).isActive=true
        }
        return group
    }
}
