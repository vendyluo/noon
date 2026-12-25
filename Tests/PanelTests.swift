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
  assert(delegate.bridge.channel==6 && delegate.menuPanel.reading.stringValue=="−30.0" && delegate.eqItem.isEnabled && delegate.panel == nil)

  // A panel built late shows the current target, not its construction defaults.
  delegate.buildWindow()
  assert(delegate.outputs.selectedSegment==1 && delegate.targetTitle.stringValue=="Phones" && delegate.floor.stringValue=="-114.5" && delegate.dial.value == -30)

  // Polling an unchanged device must not redraw the dial or the EQ curve.
  // Asked of the layers: NSView.needsDisplay stays false in a window that was never shown.
  func settle(_ v:NSView) { delegate.window?.layoutIfNeeded();delegate.window?.displayIfNeeded();v.display();assert(!v.layer!.needsDisplay()) }
  settle(delegate.dial)
  delegate.refresh(force:true);assert(!delegate.dial.layer!.needsDisplay(),"An unchanged poll redraws the dial")
  midi.hardware(6,12,-310);delegate.refresh(force:true);assert(delegate.dial.layer!.needsDisplay() && delegate.dial.value == -31)
  delegate.navigation.selectRowIndexes(IndexSet(integer:1),byExtendingSelection:false);delegate.displayPage(1)
  let curve=delegate.editor.curve
  settle(curve)
  delegate.refresh(force:true);assert(!curve.layer!.needsDisplay(),"An unchanged poll redraws the EQ curve")
  midi.hardware(7,6,10);delegate.refresh(force:true);assert(curve.layer!.needsDisplay())

  // Closing with the cursor in an untouched EQ field is not an edit.
  delegate.window?.makeFirstResponder(delegate.editor.frequencies[0]);assert(delegate.editor.frequencies[0].currentEditor() != nil && !delegate.hasDraft)
  delegate.releaseWindow();assert(!delegate.hasDraft && delegate.editor.draft==delegate.bridge.eqState)
  autoreleasepool { delegate.buildWindow() }

  // Closing releases the window; the page, the EQ draft and the window frame come back with the next one.
  delegate.editor.gains[2].stringValue="-1.0";delegate.editor.changed()
  let draft=delegate.editor.draft,frame=NSRect(x:120,y:90,width:1200,height:700)
  delegate.window?.setFrame(frame,display:false);delegate.window?.close()
  let deadline=Date().addingTimeInterval(5)
  while delegate.window != nil && Date()<deadline { _ = RunLoop.main.run(mode:.default,before:Date().addingTimeInterval(0.05)) }
  assert(delegate.window == nil && delegate.panel?.view.window == nil,"Closing keeps the window")
  delegate.refresh(force:true)
  assert(delegate.hasDraft && !delegate.eqItem.isEnabled && delegate.presetItems.allSatisfy { !$0.isEnabled })
  delegate.buildWindow()
  assert(delegate.window?.frame==frame && delegate.window?.contentViewController===delegate.panel)
  assert(delegate.navigation.selectedRow==1 && delegate.pageTitle.stringValue=="等化器" && delegate.pages[1].window===delegate.window)
  assert(delegate.editor.draft==draft && delegate.editor.dirty && delegate.editor.gains[2].stringValue=="-1.0" && midi.writes.isEmpty)
  print("PASS: menu works before the panel exists; late panel shows live state; unchanged polls redraw nothing; closing lets go of the window and keeps page, frame and EQ draft")
 }
}
