// Adapted from OpenOTP (https://github.com/jeninh/openotp), MIT License © 2026 jeninh.
// See THIRD_PARTY_NOTICES.

import AppKit
import ApplicationServices

enum Accessibility {

    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func promptIfNeeded() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            _ = NSWorkspace.shared.open(url)
        }
    }

    @MainActor
    static func presentOnboarding() {
        let alert = NSAlert()
        alert.messageText = "Allow OTP Catcher to fill codes"
        alert.informativeText = """
        To type codes into other apps, OTP Catcher needs Accessibility access — the same permission Raycast uses.

        Click “Open Settings”, enable OTP Catcher under Accessibility, then try the shortcut again. Copying from the menu never needs this.
        """
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Not Now")
        if alert.runModal() == .alertFirstButtonReturn {
            promptIfNeeded()
            openSettings()
        }
    }
}
