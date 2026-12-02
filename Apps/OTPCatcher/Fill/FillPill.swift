// Adapted from OpenOTP (https://github.com/jeninh/openotp), MIT License © 2026 jeninh.
// See THIRD_PARTY_NOTICES.

import AppKit
import OTPCatcherCore

@MainActor
final class FillPill {

    var onFill: ((CapturedCode) -> Void)?
    var onCopy: ((CapturedCode) -> Void)?

    private var panel: NSPanel?
    private var dismissTimer: Timer?
    private var current: CapturedCode?
    private var escMonitor: Any?
    private var globalEscMonitor: Any?

    private let width: CGFloat = 320
    private let height: CGFloat = 56

    func present(_ code: CapturedCode, near anchor: CGRect?) {
        dismiss()
        current = code

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.sharingType = FillPrefs.hideFromCapture ? .none : .readWrite
        panel.contentView = buildContent(code: code)
        position(panel, near: anchor)
        panel.alphaValue = 0.85
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }
        self.panel = panel

        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.dismiss()
                return nil
            }
            return event
        }
        globalEscMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor [weak self] in self?.dismiss() }
            }
        }

        dismissTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.dismiss() }
        }
    }

    func dismiss() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        if let escMonitor {
            NSEvent.removeMonitor(escMonitor)
            self.escMonitor = nil
        }
        if let globalEscMonitor {
            NSEvent.removeMonitor(globalEscMonitor)
            self.globalEscMonitor = nil
        }
        panel?.orderOut(nil)
        panel = nil
        current = nil
    }

    private func spelledOut(_ code: String) -> String {
        code.map(String.init).joined(separator: " ")
    }

    private func buildContent(code: CapturedCode) -> NSView {
        let container = PillContainer(frame: NSRect(x: 0, y: 0, width: width, height: height))
        container.setAccessibilityElement(true)
        container.setAccessibilityRole(.group)
        container.setAccessibilityLabel("OTP Catcher suggested verification code \(spelledOut(code.value)) from \(code.sender)")

        let chip = NSView(frame: NSRect(x: 12, y: (height - 34) / 2, width: 34, height: 34))
        chip.wantsLayer = true
        chip.layer?.cornerRadius = 8
        chip.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        let iv = NSImageView()
        iv.image = NSImage(systemSymbolName: "key.fill", accessibilityDescription: nil)
        iv.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        iv.frame = NSRect(x: 6, y: 6, width: 22, height: 22)
        chip.addSubview(iv)
        container.addSubview(chip)

        let codeLabel = NSTextField(labelWithString: code.value)
        codeLabel.font = .monospacedSystemFont(ofSize: 18, weight: .semibold)
        codeLabel.frame = NSRect(x: 56, y: height / 2 - 2, width: 140, height: 24)
        codeLabel.setAccessibilityLabel("Code \(spelledOut(code.value))")
        container.addSubview(codeLabel)

        let caption = NSTextField(labelWithString: code.sender)
        caption.font = .systemFont(ofSize: 10)
        caption.textColor = .secondaryLabelColor
        caption.frame = NSRect(x: 56, y: height / 2 - 20, width: 150, height: 14)
        container.addSubview(caption)

        let fill = NSButton(title: "Fill", target: self, action: #selector(fillClicked))
        fill.bezelStyle = .rounded
        fill.keyEquivalent = "\r"
        fill.controlSize = .large
        fill.frame = NSRect(x: width - 128, y: (height - 30) / 2, width: 56, height: 30)
        fill.setAccessibilityLabel("Fill code into the focused field")
        container.addSubview(fill)

        let copy = NSButton(title: "Copy", target: self, action: #selector(copyClicked))
        copy.bezelStyle = .rounded
        copy.controlSize = .large
        copy.frame = NSRect(x: width - 70, y: (height - 30) / 2, width: 56, height: 30)
        copy.setAccessibilityLabel("Copy code")
        container.addSubview(copy)

        return container
    }

    private func position(_ panel: NSPanel, near anchor: CGRect?) {
        let size = NSSize(width: width, height: height)
        let origin: NSPoint
        if let a = anchor, a.width > 0, a.height > 0 {
            origin = NSPoint(x: a.minX, y: a.minY - size.height - 8)
        } else if let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main {
            let mouse = NSEvent.mouseLocation
            let vis = screen.visibleFrame
            var x = mouse.x + 12
            var y = mouse.y - size.height - 8
            x = min(max(x, vis.minX + 8), vis.maxX - size.width - 8)
            y = min(max(y, vis.minY + 8), vis.maxY - size.height - 8)
            origin = NSPoint(x: x, y: y)
        } else {
            let vis = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
            origin = NSPoint(x: vis.maxX - size.width - 16, y: vis.maxY - size.height - 16)
        }
        panel.setFrameOrigin(origin)
    }

    @objc private func fillClicked() {
        guard let code = current else { return }
        onFill?(code)
    }

    @objc private func copyClicked() {
        guard let code = current else { return }
        onCopy?(code)
        dismiss()
    }
}

private final class PillContainer: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.masksToBounds = true
        if subviews.first(where: { $0 is NSVisualEffectView }) == nil {
            let effect = NSVisualEffectView(frame: bounds)
            effect.autoresizingMask = [.width, .height]
            effect.material = .hudWindow
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = 14
            effect.layer?.masksToBounds = true
            addSubview(effect, positioned: .below, relativeTo: nil)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        NSColor.separatorColor.withAlphaComponent(0.5).setStroke()
        path.stroke()
    }
}
