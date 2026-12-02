import Foundation
import Carbon.HIToolbox

enum FillPrefs {
    private static let d = UserDefaults.standard

    static var pillEnabled: Bool {
        get { d.object(forKey: "pillEnabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "pillEnabled") }
    }

    static var hotkeyEnabled: Bool {
        get { d.object(forKey: "hotkeyEnabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "hotkeyEnabled") }
    }

    static var hideFromCapture: Bool {
        get { d.object(forKey: "hideFromCapture") as? Bool ?? true }
        set { d.set(newValue, forKey: "hideFromCapture") }
    }

    static var hotKeyCode: UInt32 {
        get {
            guard d.object(forKey: "hotKeyCode") != nil else { return UInt32(kVK_ANSI_V) }
            return UInt32(d.integer(forKey: "hotKeyCode"))
        }
        set { d.set(Int(newValue), forKey: "hotKeyCode") }
    }

    static var hotKeyModifiers: UInt32 {
        get {
            guard d.object(forKey: "hotKeyModifiers") != nil else { return UInt32(controlKey | optionKey) }
            return UInt32(d.integer(forKey: "hotKeyModifiers"))
        }
        set { d.set(Int(newValue), forKey: "hotKeyModifiers") }
    }
}
