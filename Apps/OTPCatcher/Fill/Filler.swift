// Adapted from OpenOTP (https://github.com/jeninh/openotp), MIT License © 2026 jeninh.
// See THIRD_PARTY_NOTICES.

import AppKit
import ApplicationServices

@MainActor
final class Filler {

    @discardableResult
    func fill(_ code: String) -> Bool {
        guard Accessibility.isTrusted else {
            Accessibility.presentOnboarding()
            return false
        }
        pasteWhenModifiersClear(code)
        return true
    }

    private func pasteWhenModifiersClear(_ code: String, attempt: Int = 0) {
        let held = NSEvent.modifierFlags.intersection([.command, .control, .option])
        if held.isEmpty || attempt >= 40 {
            paste(code)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
                self?.pasteWhenModifiersClear(code, attempt: attempt + 1)
            }
        }
    }

    private func paste(_ code: String) {
        let pb = NSPasteboard.general
        let saved = pb.string(forType: .string)
        pb.clearContents()
        pb.setString(code, forType: .string)

        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if NSPasteboard.general.string(forType: .string) == code {
                NSPasteboard.general.clearContents()
                if let saved { NSPasteboard.general.setString(saved, forType: .string) }
            }
        }
    }
}
