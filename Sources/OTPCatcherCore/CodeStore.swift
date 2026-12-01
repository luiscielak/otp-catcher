import Foundation

/// Ring buffer of recently captured codes. Stores no message bodies.
public struct CodeStore: Sendable, Equatable {
    public private(set) var codes: [CapturedCode]

    public init(codes: [CapturedCode] = []) {
        self.codes = Array(codes.prefix(AppConstants.memoryLimit))
    }

    /// Inserts `code` at the front unless the same value arrived recently.
    @discardableResult
    public mutating func insert(_ code: CapturedCode, now: Date = Date()) -> Bool {
        if let existing = codes.first(where: {
            $0.value == code.value && now.timeIntervalSince($0.capturedAt) < AppConstants.duplicateWindow
        }) {
            // Same code via a second channel: keep the newer timestamp, prefer first sender.
            if existing.source != code.source {
                // already recorded; treat as duplicate
            }
            return false
        }
        codes.insert(code, at: 0)
        if codes.count > AppConstants.memoryLimit {
            codes = Array(codes.prefix(AppConstants.memoryLimit))
        }
        return true
    }

    public var menuCodes: [CapturedCode] {
        Array(codes.prefix(AppConstants.menuLimit))
    }
}
