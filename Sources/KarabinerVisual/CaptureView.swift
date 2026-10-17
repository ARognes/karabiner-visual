import SwiftUI
import AppKit
import BindingCore

struct CaptureView: NSViewRepresentable {
    var onCapture: (KeyAction) -> Void
    var onCancel: () -> Void
    func makeNSView(context: Context) -> CaptureSurface {
        let view = CaptureSurface(); view.onCapture = onCapture; view.onCancel = onCancel
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }
    func updateNSView(_ nsView: CaptureSurface, context: Context) { nsView.onCapture = onCapture; nsView.onCancel = onCancel }
}
final class CaptureSurface: NSView {
    var onCapture: ((KeyAction) -> Void)?
    var onCancel: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlAccentColor.withAlphaComponent(0.09).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12).fill()
        let text = "Press a key, or click a mouse button here"
        let attributes: [NSAttributedString.Key: Any] = [.font:NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor:NSColor.labelColor]
        let size = text.size(withAttributes: attributes)
        text.draw(at: NSPoint(x: max(8, (bounds.width - size.width)/2), y: (bounds.height-size.height)/2), withAttributes: attributes)
    }
    override func keyDown(with event: NSEvent) {
        if let key = Self.keyCodes[event.keyCode] { onCapture?(KeyAction(key, modifiers: modifiers(event))) }
        else { NSSound.beep() }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self { keyDown(with: event); return true }
        return false
    }
    override func flagsChanged(with event: NSEvent) {
        if event.keyCode == 57 { onCapture?(KeyAction("caps_lock")) }
    }
    override func mouseDown(with event: NSEvent) { recordMouse(event) }
    override func rightMouseDown(with event: NSEvent) { recordMouse(event) }
    override func otherMouseDown(with event: NSEvent) { recordMouse(event) }
    func recordMouse(_ event: NSEvent) {
        if event.buttonNumber < 8 { onCapture?(KeyAction("button\(event.buttonNumber + 1)", modifiers: modifiers(event))) }
    }
    func modifiers(_ event: NSEvent) -> [String] {
        let flags: [(NSEvent.ModifierFlags, String)] = [(.command,"left_command"), (.option,"left_option"), (.control,"left_control"), (.shift,"left_shift")]
        return flags.compactMap { event.modifierFlags.contains($0.0) ? $0.1 : nil }
    }
    // Physical ANSI positions as reported by AppKit, after any system remapping.
    static let keyCodes: [UInt16:String] = [0:"a",1:"s",2:"d",3:"f",4:"h",5:"g",6:"z",7:"x",8:"c",9:"v",11:"b",12:"q",13:"w",14:"e",15:"r",16:"y",17:"t",18:"1",19:"2",20:"3",21:"4",22:"6",23:"5",24:"equal_sign",25:"9",26:"7",27:"hyphen",28:"8",29:"0",30:"close_bracket",31:"o",32:"u",33:"open_bracket",34:"i",35:"p",36:"return_or_enter",37:"l",38:"j",39:"quote",40:"k",41:"semicolon",42:"backslash",43:"comma",44:"slash",45:"n",46:"m",47:"period",48:"tab",49:"spacebar",50:"grave_accent_and_tilde",51:"delete_or_backspace",53:"escape",64:"f17",79:"f18",80:"f19",90:"f20",96:"f5",97:"f6",98:"f7",99:"f3",100:"f8",101:"f9",103:"f11",105:"f13",106:"f16",107:"f14",109:"f10",111:"f12",113:"f15",114:"insert",115:"home",116:"page_up",117:"delete_forward",118:"f4",119:"end",120:"f2",121:"page_down",122:"f1",123:"left_arrow",124:"right_arrow",125:"down_arrow",126:"up_arrow"]
}
