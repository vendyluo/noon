import AppKit

/// Shared palette and measures. Every color resolves per appearance, so Light, Dark and Auto all stay legible.
enum Theme {
    static func dynamic(light:NSColor,dark:NSColor)->NSColor {
        NSColor(name:nil) { $0.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark : light }
    }
    static func rgb(_ hex:UInt32,_ alpha:CGFloat=1)->NSColor {
        NSColor(srgbRed:CGFloat(hex>>16&255)/255,green:CGFloat(hex>>8&255)/255,blue:CGFloat(hex&255)/255,alpha:alpha)
    }
    /// Page margin, and the inset of text inside a group.
    static let margin:CGFloat=24, inset:CGFloat=14
    /// Inset group, as in System Settings: one quiet fill, with no border, shadow or glass in the content layer.
    static let group=dynamic(light:NSColor(white:0,alpha:0.035),dark:NSColor(white:1,alpha:0.055))
    /// Opaque chip for text that sits on top of the EQ curve.
    static let chip=dynamic(light:.white,dark:rgb(0x3A3A3D))
    /// Raised segment of a picker that is drawn by hand.
    static let selection=dynamic(light:.white,dark:NSColor(white:1,alpha:0.22))
    static let track=dynamic(light:NSColor(white:0,alpha:0.08),dark:NSColor(white:1,alpha:0.09))
    static let tick=dynamic(light:NSColor(white:0,alpha:0.15),dark:NSColor(white:1,alpha:0.18))
    static let knobTop=dynamic(light:.white,dark:rgb(0x48484B))
    static let knobBottom=dynamic(light:rgb(0xF1F1F3),dark:rgb(0x343437))
    static let knobEdge=dynamic(light:NSColor(white:0,alpha:0.09),dark:NSColor(white:1,alpha:0.14))
    /// Five EQ bands, then Bass and Treble. Hues are spaced for both appearances.
    static let bands:[NSColor]=[
        dynamic(light:rgb(0xE5484D),dark:rgb(0xFF6369)), dynamic(light:rgb(0xF18A00),dark:rgb(0xFFA94D)),
        dynamic(light:rgb(0x2E9E5B),dark:rgb(0x4CC38A)), dynamic(light:rgb(0x0B84D8),dark:rgb(0x52A9FF)),
        dynamic(light:rgb(0x8E4EC6),dark:rgb(0xB283F0)), dynamic(light:rgb(0x7A6A55),dark:rgb(0xB8A890)),
        dynamic(light:rgb(0x5B6B7A),dark:rgb(0x9AABBD))]
    static func rounded(_ size:CGFloat,_ weight:NSFont.Weight = .regular)->NSFont {
        let base=NSFont.systemFont(ofSize:size,weight:weight)
        let descriptor=(base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor)
            .addingAttributes([.featureSettings:[[NSFontDescriptor.FeatureKey.typeIdentifier:kNumberSpacingType,
                NSFontDescriptor.FeatureKey.selectorIdentifier:kMonospacedNumbersSelector]]])
        return NSFont(descriptor:descriptor,size:size) ?? base
    }
    static func symbol(_ name:String,_ size:CGFloat,_ weight:NSFont.Weight = .medium)->NSImage? {
        NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:size,weight:weight))
    }
    static func label(_ value:String,_ size:CGFloat=13,_ weight:NSFont.Weight = .regular,secondary:Bool=false)->NSTextField {
        let t=NSTextField(labelWithString:value)
        t.font = .systemFont(ofSize:size,weight:weight)
        t.textColor=secondary ? .secondaryLabelColor : .labelColor
        return t
    }
    /// Pins `content` inside an inset group.
    static func group(_ content:NSView,padding:NSEdgeInsets=NSEdgeInsets(top:0,left:Theme.inset,bottom:0,right:Theme.inset))->NSView {
        let box=GroupBox();content.translatesAutoresizingMaskIntoConstraints=false;box.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo:box.leadingAnchor,constant:padding.left),
            content.trailingAnchor.constraint(equalTo:box.trailingAnchor,constant:-padding.right),
            content.topAnchor.constraint(equalTo:box.topAnchor,constant:padding.top),
            content.bottomAnchor.constraint(equalTo:box.bottomAnchor,constant:-padding.bottom)
        ])
        return box
    }
    /// Marks the one action a surface is asking for.
    static func setProminent(_ button:NSButton,_ prominent:Bool) {
        if #available(macOS 26,*) { button.tintProminence=prominent ? .primary : .automatic }
        else { button.bezelColor=prominent ? .controlAccentColor : nil }
    }
    static func apply(appearance:String) {
        NSApp.appearance=appearance == "light" ? NSAppearance(named:.aqua) : appearance == "dark" ? NSAppearance(named:.darkAqua) : nil
    }
    static func formatDB(_ db:Double)->String { String(format:"%.1f",db).replacingOccurrences(of:"-",with:"−") }
}

/// Explanatory small print: a readable line length, room between the lines, and no Chinese word split across two of them.
final class Prose:NSTextField {
    /// About 45 Chinese characters at 11 pt. The notes run to two lines, so a little over the usual 40 reads better than a third line.
    static let measure:CGFloat=500
    /// Words the system's dictionary takes for two.
    private static let terms=["讀值","旋鈕","播放器"]
    /// The words alone: the joiners are only for the line breaks, and translation looks a label up by its text.
    override var stringValue:String { get { super.stringValue.replacingOccurrences(of:"\u{2060}",with:"") } set { say(newValue) } }
    convenience init(_ value:String) {
        self.init(wrappingLabelWithString:"");isSelectable=false;font = .systemFont(ofSize:11);textColor = .secondaryLabelColor
        setContentCompressionResistancePriority(.defaultLow,for:.horizontal);say(value)
    }
    private func say(_ value:String) {
        let p=NSMutableParagraphStyle();p.lineSpacing=3;p.lineBreakMode = .byWordWrapping
        attributedStringValue=NSAttributedString(string:Prose.joined(value),
            attributes:[.font:NSFont.systemFont(ofSize:11),.foregroundColor:NSColor.secondaryLabelColor,.paragraphStyle:p])
    }
    /// Chinese may break between any two characters, so a word joiner goes inside each word.
    static func joined(_ value:String)->String {
        let s=NSMutableString(string:value), all=CFRange(location:0,length:s.length);var glued=Set<Int>()
        func glue(_ at:Int,_ length:Int) {
            guard s.substring(with:NSRange(location:at,length:length)).unicodeScalars.allSatisfy({ (0x3400...0x9FFF).contains($0.value) }) else { return }
            glued.formUnion((at..<at+length).dropFirst())
        }
        guard let t=CFStringTokenizerCreate(nil,value as CFString,all,kCFStringTokenizerUnitWord,Locale(identifier:"zh-Hant") as CFLocale) else { return value }
        while CFStringTokenizerAdvanceToNextToken(t).rawValue != 0 { let r=CFStringTokenizerGetCurrentTokenRange(t);glue(r.location,r.length) }
        for term in terms { let r=s.range(of:term);if r.location != NSNotFound { glue(r.location,r.length) } }
        for i in glued.sorted(by:>) { s.insert("\u{2060}",at:i) }
        return s as String
    }
    override func accessibilityValue()->String? { stringValue }
}

/// Filled by its layer, so a large group costs no drawing buffer.
final class GroupBox:NSView {
    init() { super.init(frame:.zero);wantsLayer=true }
    required init?(coder:NSCoder) { nil }
    override var wantsUpdateLayer:Bool { true }
    override func updateLayer() { layer?.backgroundColor=Theme.group.cgColor;layer?.cornerRadius=12;layer?.cornerCurve = .continuous }
}

/// Connection state as a colored dot plus its summary.
final class StatusLabel:NSView {
    enum Tone { case live, ready, busy, warning, offline }
    let label:NSTextField
    private let dot=NSView()
    var tone:Tone = .offline { didSet { updateDot() } }
    init(label:NSTextField,lines:Int=1) {
        self.label=label;super.init(frame:.zero)
        dot.wantsLayer=true;dot.layer?.cornerRadius=3.5
        label.font = .systemFont(ofSize:11)
        label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines=lines
        label.lineBreakMode=lines==1 ? .byTruncatingTail : .byWordWrapping
        label.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        for v in [dot,label] { v.translatesAutoresizingMaskIntoConstraints=false;addSubview(v) }
        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant:7),
            dot.heightAnchor.constraint(equalToConstant:7),
            dot.leadingAnchor.constraint(equalTo:leadingAnchor),
            dot.centerYAnchor.constraint(equalTo:label.topAnchor,constant:7),
            label.leadingAnchor.constraint(equalTo:dot.trailingAnchor,constant:6),
            label.trailingAnchor.constraint(equalTo:trailingAnchor),
            label.topAnchor.constraint(equalTo:topAnchor),
            label.bottomAnchor.constraint(equalTo:bottomAnchor)
        ])
        updateDot()
    }
    required init?(coder:NSCoder) { nil }
    var color:NSColor {
        switch tone {
        case .live:return .systemGreen
        case .ready:return .controlAccentColor
        case .busy:return .systemYellow
        case .warning:return .systemOrange
        case .offline:return .tertiaryLabelColor
        }
    }
    private func updateDot() { effectiveAppearance.performAsCurrentDrawingAppearance { dot.layer?.backgroundColor=color.cgColor } }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance();updateDot() }
}

/// Large rotary volume control. Drag vertically, scroll, or use arrow keys; ⌥ gives 0.1 dB steps.
/// The ring is a row of detents that light up to the current level. Everything that moves is a Core Animation
/// layer: turning the knob only changes a stroke end and a rotation, so no frame has to be drawn again.
final class VolumeDial:NSControl {
    var minValue = -114.5 { didSet { if minValue != oldValue { update() } } }
    var maxValue = 0.0 { didSet { if maxValue != oldValue { update() } } }
    var value = -114.5 { didSet { if value != oldValue { update(animated:!editing) } } }
    var hasValue=false { didSet { if hasValue != oldValue { update() } } }
    var muted=false { didSet { if muted != oldValue { update(animated:true) } } }
    var mutedText="Muted" { didSet { if mutedText != oldValue { update() } } }
    private(set) var tracking=false
    private var editing=false
    private var dragOrigin:NSPoint = .zero, dragStart=0.0, scrolled=0.0
    private static let detents=90, radius:CGFloat=140, notch:CGFloat=14, knob:CGFloat=106
    private let art=NSView(), ring=CAShapeLayer(), lit=CAShapeLayer(), shade=CALayer(), contact=CALayer(), face=CAGradientLayer(), hand=CALayer(), dot=CALayer()
    private let number=NSTextField(labelWithString:"—"), unit=NSTextField(labelWithString:"dB"),
        low=NSTextField(labelWithString:""), high=NSTextField(labelWithString:"")
    override var doubleValue:Double { get { value } set { value=newValue } }
    override var isEnabled:Bool { didSet { if !isEnabled { tracking=false };if isEnabled != oldValue { update() } } }
    override var intrinsicContentSize:NSSize { NSSize(width:300,height:264) }
    override var acceptsFirstResponder:Bool { isEnabled }
    private var center:NSPoint { NSPoint(x:bounds.midX,y:bounds.maxY-Self.radius-2) }
    private var knobRect:NSRect { NSRect(x:center.x-Self.knob,y:center.y-Self.knob,width:Self.knob*2,height:Self.knob*2) }
    override var focusRingMaskBounds:NSRect { knobRect }
    override func drawFocusRingMask() { NSBezierPath(ovalIn:knobRect).fill() }
    private var position:Double { maxValue>minValue ? min(1,max(0,(value-minValue)/(maxValue-minValue))) : 0 }
    private func angle(_ p:Double)->CGFloat { CGFloat(225-270*p)*CGFloat.pi/180 }

    init() {
        super.init(frame:NSRect(x:0,y:0,width:300,height:264))
        art.wantsLayer=true;addSubview(art)
        for l in [ring,lit,shade,contact,face,hand] as [CALayer] { art.layer?.addSublayer(l) }
        hand.addSublayer(dot)
        for l in [ring,lit] { l.fillColor=nil;l.lineWidth=Self.notch }
        number.font=Theme.rounded(50,.medium);unit.font = .systemFont(ofSize:13,weight:.medium)
        for l in [low,high] { l.font=Theme.rounded(11);l.textColor = .secondaryLabelColor }
        for l in [number,unit,low,high] { l.alignment = .center;addSubview(l) }
    }
    required init?(coder:NSCoder) { nil }
    // The labels are part of the knob: a press on the number turns it too.
    override func hitTest(_ point:NSPoint)->NSView? { super.hitTest(point) == nil ? nil : self }
    override func layout() {
        super.layout();art.frame=bounds
        CATransaction.begin();CATransaction.setDisableActions(true)
        // One dash is one detent. The arc starts half a detent early so the first and last are whole.
        let r=Self.radius-Self.notch/2, width:CGFloat=2.5, sweep=1.5*CGFloat.pi*r, pitch=sweep/CGFloat(Self.detents), path=CGMutablePath()
        path.addArc(center:center,radius:r,startAngle:angle(0)+width/2/r,endAngle:angle(1)-width/2/r,clockwise:true)
        for l in [ring,lit] { l.frame=art.bounds;l.path=path;l.lineDashPattern=[NSNumber(value:Double(width)),NSNumber(value:Double(pitch-width))] }
        let round=CGPath(ellipseIn:CGRect(origin:.zero,size:knobRect.size),transform:nil)
        for l in [shade,contact,face] { l.frame=knobRect;l.cornerRadius=Self.knob }
        for (l,y,blur,opacity) in [(shade,-10,18,0.16),(contact,-1,2,0.14)] as [(CALayer,CGFloat,CGFloat,Float)] {
            l.shadowPath=round
            l.shadowOffset=CGSize(width:0,height:y)
            l.shadowRadius=blur
            l.shadowOpacity=opacity
        }
        face.startPoint=CGPoint(x:0.5,y:1);face.endPoint=CGPoint(x:0.5,y:0);face.borderWidth=0.5
        hand.bounds=CGRect(origin:.zero,size:knobRect.size);hand.position=center
        // Out at the rim, clear of the digits: beside them it would read as a decimal point.
        dot.frame=CGRect(x:knobRect.width-15,y:Self.knob-4,width:8,height:8);dot.cornerRadius=4
        CATransaction.commit()
        update()
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance();update() }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for l in [ring,lit] { l.contentsScale=window?.backingScaleFactor ?? 2 }
    }
    /// `animated` smooths the steps in which the DAC reports its own knob; input from this Mac tracks exactly.
    func update(animated:Bool=false) {
        let live=isEnabled && hasValue, p=position
        CATransaction.begin()
        if animated && !tracking && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            CATransaction.setAnimationDuration(0.16)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name:.easeOut))
        }
        else { CATransaction.setDisableActions(true) }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let color:NSColor=muted ? .systemRed : live ? .controlAccentColor : .tertiaryLabelColor
            ring.strokeColor=Theme.tick.cgColor;lit.strokeColor=color.cgColor;dot.backgroundColor=color.cgColor
            face.colors=[Theme.knobTop.cgColor,Theme.knobBottom.cgColor];face.borderColor=Theme.knobEdge.cgColor
        }
        let steps=Double(Self.detents), last=(p*steps).rounded(), dash=2.5/Double(1.5*CGFloat.pi*(Self.radius-Self.notch/2))*steps
        // The stroke ends in the gap after the last lit detent, so none is ever lit by half.
        lit.strokeEnd=hasValue ? CGFloat(min(1,(last+(1+dash)/2)/(steps+dash))) : 0
        hand.isHidden = !hasValue;hand.transform=CATransform3DMakeRotation(angle(p),0,0,1)
        CATransaction.commit()
        number.stringValue=hasValue ? Theme.formatDB(value) : "—";number.textColor=live ? .labelColor : .secondaryLabelColor
        unit.stringValue=muted ? mutedText : "dB";unit.textColor=muted ? .systemRed : .secondaryLabelColor
        low.stringValue=Theme.formatDB(minValue);high.stringValue=Theme.formatDB(maxValue)
        let c=center, tall=number.fittingSize.height, reach=(Self.radius-Self.notch/2)*cos(CGFloat.pi/4)
        number.frame=NSRect(x:c.x-Self.knob,y:c.y-tall/2+4,width:Self.knob*2,height:tall)
        unit.frame=NSRect(x:c.x-Self.knob,y:number.frame.minY-12,width:Self.knob*2,height:17)
        for (l,x) in [(low,c.x-reach),(high,c.x+reach)] { l.frame=NSRect(x:x-32,y:c.y-reach-26,width:64,height:14) }
    }
    private func commit(_ next:Double) {
        let clamped=min(maxValue,max(minValue,next))
        guard abs(clamped-value)>0.0001 else { return }
        editing=true;value=clamped;editing=false;sendAction(action,to:target)
    }
    private func step(_ event:NSEvent?)->Double { event?.modifierFlags.contains(.option) == true ? 0.1 : 0.5 }
    // The window moves by its background; a drag here edits instead of moving the window.
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event:NSEvent) {
        guard isEnabled, hasValue else { return }
        window?.makeFirstResponder(self);tracking=true;dragOrigin=convert(event.locationInWindow,from:nil);dragStart=value
    }
    override func mouseDragged(with event:NSEvent) {
        guard tracking else { return }
        let p=convert(event.locationInWindow,from:nil), delta=Double((p.y-dragOrigin.y)+(p.x-dragOrigin.x)*0.5)
        let span=maxValue-minValue, s=step(event), raw=dragStart+delta/320*span*(s<0.5 ? 0.2 : 1)
        commit((raw/s).rounded()*s)
    }
    override func mouseUp(with event:NSEvent) { tracking=false }
    override func scrollWheel(with event:NSEvent) {
        // Only fingers turn the knob: after a flick the trackpad keeps scrolling by itself, here into louder.
        guard isEnabled, hasValue, event.momentumPhase.isEmpty else { return }
        if event.phase == .began { scrolled=0 }
        // A notch of a wheel is at least one step. A slow swipe is less than one per event, so the rest is carried over.
        let precise=event.hasPreciseScrollingDeltas, turn=scrolled+Double(precise ? event.scrollingDeltaY/12 : event.scrollingDeltaY)
        let steps=turn.rounded(precise ? .towardZero : .awayFromZero), s=step(event)
        scrolled=precise ? turn-steps : 0
        if steps != 0 { commit(((value+steps*s)/s).rounded()*s) }
    }
    override func keyDown(with event:NSEvent) {
        guard isEnabled, hasValue else { return super.keyDown(with:event) }
        switch event.specialKey {
        case .upArrow?, .rightArrow?: commit(value+step(event))
        case .downArrow?, .leftArrow?: commit(value-step(event))
        default: super.keyDown(with:event)
        }
    }
    override func isAccessibilityElement()->Bool { true }
    override func accessibilityChildren()->[Any]? { nil }
    override func accessibilityRole()->NSAccessibility.Role? { .slider }
    override func accessibilityValue()->Any? { hasValue ? "\(Theme.formatDB(value)) dB\(muted ? ", \(mutedText)" : "")" : "—" }
    override func accessibilityPerformIncrement()->Bool { guard isEnabled, hasValue else { return false };commit(value+0.5);return true }
    override func accessibilityPerformDecrement()->Bool { guard isEnabled, hasValue else { return false };commit(value-0.5);return true }
}
