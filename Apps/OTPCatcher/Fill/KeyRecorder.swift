// Adapted from OpenOTP (https://github.com/jeninh/openotp), MIT License © 2026 jeninh.
// See THIRD_PARTY_NOTICES.

import AppKit
import SwiftUI

struct KeyRecorder: NSViewRepresentable {
    @Binding var keyCode: UInt32
    @Binding var carbonModifiers: UInt32
    var onCapture: (UInt32, UInt32) -> Void

    func makeNSView(context: Context) -> RecorderNSView {
        let view = RecorderNSView()
        view.keyCode = keyCode
        view.carbonModifiers = carbonModifiers
        view.onCapture = { code, mods in
            keyCode = code
            carbonModifiers = mods
            onCapture(code, mods)
        }
        return view
    }

    func updateNSView(_ nsView: RecorderNSView, context: Context) {
        nsView.keyCode = keyCode
        nsView.carbonModifiers = carbonModifiers
        nsView.needsDisplay = true
    }
}

final class RecorderNSView: NSView {
    var keyCode: UInt32 = 0
    var carbonModifiers: UInt32 = 0
    var onCapture: ((UInt32, UInt32) -> Void)?
    private var recording = false

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        recording = true
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        guard recording else {
            super.keyDown(with: event)
            return
        }
        let mods = KeyCombo.carbonModifiers(from: event.modifierFlags)
        guard KeyCombo.hasRequiredModifiers(mods) else {
            NSSound.beep()
            return
        }
        keyCode = UInt32(event.keyCode)
        carbonModifiers = mods
        recording = false
        onCapture?(keyCode, carbonModifiers)
        needsDisplay = true
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        needsDisplay = true
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
        (recording ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.controlBackgroundColor).setFill()
        path.fill()
        (recording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = recording ? 2 : 1
        path.stroke()

        let text = recording ? "Type shortcut…" : KeyCombo.display(keyCode: keyCode, carbonModifiers: carbonModifiers)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: recording ? .regular : .semibold),
            .foregroundColor: recording ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ]
        let s = text as NSString
        let size = s.size(withAttributes: attrs)
        s.draw(
            at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
            withAttributes: attrs
        )
    }
}
