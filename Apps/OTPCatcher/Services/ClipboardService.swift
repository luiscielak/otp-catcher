import AppKit
import Foundation
import OTPCatcherCore

@MainActor
final class ClipboardService {
    private var clearTask: Task<Void, Never>?
    private var pendingValue: String?

    var autoClear: Bool = true

    func copy(_ value: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
        pendingValue = value
        scheduleClear(of: value)
    }

    func clearIfStillHolding(_ value: String) {
        let pasteboard = NSPasteboard.general
        if pasteboard.string(forType: .string) == value {
            pasteboard.clearContents()
        }
        if pendingValue == value {
            pendingValue = nil
        }
    }

    private func scheduleClear(of value: String) {
        clearTask?.cancel()
        guard autoClear else { return }
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(AppConstants.clipboardClearAfter))
            guard !Task.isCancelled else { return }
            self?.clearIfStillHolding(value)
        }
    }
}
