import AppKit
@main struct PanelTests {
 static func main()throws {
  _ = NSApplication.shared
  let suite="local.Detent.PanelTests.\(UUID())",defaults=UserDefaults(suiteName:suite)!
  defer { defaults.removePersistentDomain(forName:suite);UserDefaults.standard.removePersistentDomain(forName:ProcessInfo.processInfo.processName) }
  Localization.language="zh-Hant"
  let midi=FakeMIDI(),audio=FakeAudio()
  let eq:[Int:Int]=[2:0,3:1,4:0,5:100,6:5,7:0,8:500,9:10,10:0,11:1000,12:10,13:0,14:5000,15:10,16:1,17:0,18:10000,19:10,20:1,21:-2,22:85,23:9,24:0,25:6500,26:7,28:0]
  midi.state[6]?[11]=0;midi.state[7]=eq;midi.state[8]=eq
  let delegate=AppDelegate();delegate.bridge=try Bridge(midi:midi,audio:audio,settings:Settings(defaults),now:{100},startTimer:false)

  // The menu works on its own before the control panel has ever been opened.
  delegate.buildMenu();delegate.refresh(force:true)
  assert(delegate.panel == nil && delegate.window == nil && delegate.editor == nil)
  assert(delegate.menuPanel.native.isEnabled && delegate.menuPanel.status.tone == .ready && delegate.menuPanel.reading.stringValue=="−10.0")
  delegate.menuPanel.outputs.selectedSegment=1;delegate.menuOutputChanged()
  assert(delegate.bridge.channel==6 && delegate.menuPanel.reading.stringValue=="−30.0" && delegate.eqRow.isEnabled && delegate.panel == nil)

  // The menu says what native control does, what is wrong, and offers to restore the output only if it moved it.
  func menuSays(_ status:String,_ quit:String) { delegate.refresh(force:true);assert(delegate.menuPanel.statusText.stringValue==status && delegate.quitItem.title==quit,delegate.menuPanel.statusText.stringValue+" / "+delegate.quitItem.title) }
  menuSays("音量鍵不控制 DAC","結束 Noon")
  try delegate.bridge.enable();menuSays("音量鍵直接控制 DAC","結束並還原輸出")
  delegate.bridge.disable();menuSays("音量鍵不控制 DAC","結束 Noon")
  midi.hardware(6,13,1);menuSays("DAC 音量已鎖定","結束 Noon");midi.hardware(6,13,0)
  midi.hardware(3,2,0);delegate.bridge.select(channel:9);menuSays("IEM 未插入","結束 Noon");midi.hardware(3,2,1);menuSays("音量鍵不控制 DAC","結束 Noon");delegate.bridge.select(channel:6);delegate.refresh(force:true)
  // Nothing stands in the margin: panel, switch lines and titles share one left edge, all switches one right edge, and no line has a check mark.
  func edges(_ v:NSView,in root:NSView)->NSRect { root.layoutSubtreeIfNeeded();return root.convert(v.alignmentRect(forFrame:v.bounds),from:v) }
  let rows:[MenuSwitchRow]=[delegate.eqRow,delegate.btRow], top=delegate.menuPanel!
  assert(edges(top.outputs,in:top).minX==MenuPanel.leading && delegate.item.menu!.items.allSatisfy { $0.state == .off } && !delegate.item.menu!.showsStateColumn)
  for row in rows { assert(edges(row.toggle,in:row).maxX==edges(top.native,in:top).maxX && row.toggle.isEnabled && edges(row.subviews[0],in:row).minX==edges(top.title,in:top).minX) }
  // A click anywhere on the line flips the switch, which waits for the DAC without jumping back.
  assert(delegate.btRow.toggle.state == .on && delegate.eqRow.toggle.state == .off)
  assert(delegate.btRow.hitTest(NSPoint(x:30,y:12)) === delegate.btRow.toggle && delegate.btRow.hitTest(NSPoint(x:30,y:40)) == nil)
  let sent=midi.writes.count;midi.acknowledge=false;_ = delegate.btRow.toggle.accessibilityPerformPress();delegate.refresh(force:true)
  assert(delegate.btRow.toggle.state == .off && delegate.bridge.btEnabled && midi.writes.count>sent)
  midi.acknowledge=true;midi.snapshot();delegate.refresh(force:true);assert(delegate.btRow.toggle.state == .off && !delegate.bridge.btEnabled)
  _ = delegate.btRow.toggle.accessibilityPerformPress();delegate.refresh(force:true);assert(delegate.btRow.toggle.state == .on && delegate.bridge.btEnabled);midi.writes.removeAll()
  // A switch that is off is a pale track in light and a dim one in dark, never solid black or white.
  for (name,range) in [(NSAppearance.Name.aqua,0.55...0.9),(.darkAqua,0.1...0.5)] {
   let toggle=MenuToggle(frame:NSRect(x:0,y:0,width:32,height:18)), rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:32,pixelsHigh:18,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
   NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
   NSAppearance(named:name)!.performAsCurrentDrawingAppearance { (name == .aqua ? NSColor.white : .black).setFill();toggle.bounds.fill();toggle.draw(toggle.bounds) }
   NSGraphicsContext.restoreGraphicsState()
   let track=rep.colorAt(x:24,y:9)!.usingColorSpace(.genericGray)!.whiteComponent
   assert(range.contains(track),"The switch is \(track) in \(name.rawValue)")
  }

  // A panel built late shows the current target, not its construction defaults.
  delegate.buildWindow()
  assert(delegate.outputs.selectedSegment==1 && delegate.targetTitle.stringValue=="Phones" && delegate.floor.stringValue=="-114.5" && delegate.dial.value == -30)

  // The dial follows the device through its layers; polling an unchanged device must not redraw the EQ curve.
  // Asked of the layers: NSView.needsDisplay stays false in a window that was never shown.
  func settle(_ v:NSView) { delegate.window?.layoutIfNeeded();delegate.window?.displayIfNeeded();v.display();assert(!v.layer!.needsDisplay()) }
  midi.hardware(6,12,-310);delegate.refresh(force:true);assert(delegate.dial.value == -31 && delegate.dial.accessibilityValue() as? String=="−31.0 dB")
  delegate.navigation.selectRowIndexes(IndexSet(integer:1),byExtendingSelection:false);delegate.displayPage(1)
  let curve=delegate.editor.curve
  settle(curve)
  delegate.refresh(force:true);assert(!curve.layer!.needsDisplay(),"An unchanged poll redraws the EQ curve")
  midi.hardware(7,6,10);delegate.refresh(force:true);assert(curve.layer!.needsDisplay())

  // No page may widen the window past its minimum size, in either language.
  func fits(_ state:String) {
   for language in ["en","zh-Hant"] {
    Localization.language=language;delegate.localizeInterface();delegate.refresh(force:true)
    for page in Page.allCases.map(\.rawValue) {
     delegate.displayPage(page);delegate.window?.setFrame(NSRect(origin:.zero,size:delegate.window!.minSize),display:false);delegate.window?.layoutIfNeeded()
     assert(delegate.window?.frame.size==delegate.window?.minSize,"Page \(page) (\(language), \(state)) needs \(delegate.window!.frame.size)")
    }
   }
   delegate.displayPage(1)
  }
  fits("connected")
  // A scroll over the dial changes the volume, so at the smallest size the page under it must have nothing to scroll.
  for (language,message) in [("en",nil),("zh-Hant",nil),("en","DAC did not confirm the settings. Control has stopped. Sync and try again.")] {
   Localization.language=language;delegate.localizeInterface();delegate.refresh(force:true);delegate.showNotice(message);delegate.displayPage(0);delegate.window?.layoutIfNeeded()
   let scroll=delegate.pages[0].subviews.compactMap { $0 as? NSScrollView }.first!, room=scroll.contentView.bounds.height-scroll.contentView.contentInsets.top
   assert(scroll.documentView!.frame.height<=room,"The volume page (\(language)) needs \(scroll.documentView!.frame.height) of \(room)")
  }

  // Swipes add up slowly and stop with the fingers; a wheel notch is a step.
  func scroll(_ dy:Int32,_ unit:CGScrollEventUnit = .pixel,momentum:Bool=false) {
   let e=CGEvent(scrollWheelEvent2Source:nil,units:unit,wheelCount:1,wheel1:dy,wheel2:0,wheel3:0)!
   if momentum { e.setIntegerValueField(.scrollWheelEventMomentumPhase,value:2) }
   delegate.dial.scrollWheel(with:NSEvent(cgEvent:e)!)
  }
  midi.hardware(6,12,-300);delegate.refresh(force:true)
  for _ in 0..<30 { scroll(4) };assert(delegate.dial.value == -25 && midi.state[6]?[12] == -250,"\(delegate.dial.value)")
  for _ in 0..<30 { scroll(40,momentum:true) };assert(midi.state[6]?[12] == -250,"A flick keeps turning the volume up")
  scroll(-1,.line);assert(delegate.dial.value < -25)
  midi.writes.removeAll();delegate.displayPage(1)

  // Shortcuts reach a field through the main menu, which the app needs even though it shows no menu bar.
  let shortcuts=NSApp.mainMenu!.items.compactMap(\.submenu).flatMap(\.items)
  assert(Set(shortcuts.map(\.keyEquivalent)).isSuperset(of:[",","q","x","c","v","a","z","Z","m","w"]))
  assert(shortcuts.filter { ["x","c","v","a","z","Z","m","w"].contains($0.keyEquivalent) }.allSatisfy { $0.target == nil })
  Localization.language="en";delegate.localizeInterface()
  let titles=NSApp.mainMenu!.items.compactMap(\.submenu).flatMap { [$0.title]+$0.items.map(\.title) }
  assert(titles.contains("Edit") && titles.contains("Paste") && !titles.contains { $0.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) } },"\(titles)")
  Localization.language="zh-Hant";delegate.localizeInterface()

  // Closing with the cursor in an untouched EQ field is not an edit.
  delegate.window?.makeFirstResponder(delegate.editor.frequencies[0]);assert(delegate.editor.frequencies[0].currentEditor() != nil && !delegate.hasDraft)
  delegate.releaseWindow();assert(!delegate.hasDraft && delegate.editor.draft==delegate.bridge.eqState)
  autoreleasepool { delegate.buildWindow() }

  // A template is picked from its group, says what it is for, and stays in the draft: nothing is sent until Apply.
  let editor=delegate.editor!,groups=editor.template.itemArray.dropFirst().compactMap { $0.submenu }
  assert(groups.map { $0.items.count }==[4,4,4,4,4,12] && editor.template.pullsDown)
  for group in groups { for (i,entry) in group.items.enumerated() {
   let before=editor.draft!,t=EQTemplate.all[entry.tag-1];group.performActionForItem(at:i)
   assert(entry.title==t.name && editor.draft==t.applied(to:before) && editor.dirty && editor.message.stringValue.contains(t.name) && editor.message.stringValue.contains(t.note),"\(entry.title)")
  } }
  fits("EQ template");assert(midi.writes.isEmpty && !editor.pendingApply)
  editor.gains[1].stringValue="0.5";editor.changed();assert(!editor.message.stringValue.contains(EQTemplate.all.last!.name))
  editor.discardDraft();assert(!delegate.hasDraft)

  // Closing releases the window; the page, the EQ draft and the window frame come back with the next one.
  delegate.editor.gains[2].stringValue="-1.0";delegate.editor.changed()
  let draft=delegate.editor.draft,frame=NSRect(x:120,y:90,width:1200,height:700)
  delegate.window?.setFrame(frame,display:false);delegate.window?.close()
  let deadline=Date().addingTimeInterval(5)
  while delegate.window != nil && Date()<deadline { _ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.05)) }
  assert(delegate.window == nil && delegate.panel?.view.window == nil,"Closing keeps the window")
  delegate.refresh(force:true)
  assert(delegate.hasDraft && !delegate.eqRow.isEnabled && delegate.presetItems.allSatisfy { !$0.isEnabled })
  delegate.buildWindow()
  assert(delegate.window?.frame==frame && delegate.window?.contentViewController===delegate.panel)
  assert(delegate.navigation.selectedRow==1 && delegate.window?.title=="等化器" && delegate.pages[1].window===delegate.window)
  assert(delegate.editor.draft==draft && delegate.editor.dirty && delegate.editor.gains[2].stringValue=="-1.0" && midi.writes.isEmpty)
  fits("EQ draft")
  // An apply that the DAC confirms after the window is gone still ends the draft, so the menu works again.
  delegate.editor.discardDraft();delegate.editor.gains[2].stringValue="-1.0";delegate.editor.changed();midi.acknowledge=false;delegate.editor.applyChanges()
  assert(delegate.hasDraft && delegate.editor.pendingApply);delegate.releaseWindow()
  midi.acknowledge=true;midi.snapshot();delegate.refresh(force:true);assert(!delegate.hasDraft && delegate.eqRow.isEnabled)
  delegate.buildWindow()
  midi.present=false;midi.onTopology?();delegate.refresh(force:true);assert(!delegate.bridge.connected && !delegate.noticeRow.isHidden)
  fits("offline")
  print("PASS: menu works before the panel exists; late panel shows live state; unchanged polls do not redraw the curve; every page fits the minimum window in both languages; closing lets go of the window and keeps page, frame and EQ draft; the volume page never scrolls; swipes add up and momentum is ignored; standard shortcuts exist in both languages")
 }
}
