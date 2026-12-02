import Foundation

public enum CodeSource: String, Codable, Sendable, Equatable {
    case gmail
    case messages

    public var menuLabel: String {
        switch self {
        case .gmail: return "Gmail"
        case .messages: return "Messages"
        }
    }
}

public struct CapturedCode: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let value: String
    public let sender: String
    public let source: CodeSource
    public let capturedAt: Date

    public init(
        id: UUID = UUID(),
        value: String,
        sender: String,
        source: CodeSource,
        capturedAt: Date = Date()
    ) {
        self.id = id
        self.value = value
        self.sender = sender
        self.source = source
        self.capturedAt = capturedAt
    }

    public func age(from now: Date = Date()) -> TimeInterval {
        now.timeIntervalSince(capturedAt)
    }

    public func isStale(from now: Date = Date(), threshold: TimeInterval = AppConstants.staleAfter) -> Bool {
        age(from: now) >= threshold
    }

    public func ageLabel(from now: Date = Date()) -> String {
        let seconds = Int(age(from: now))
        if seconds < 10 { return "just now" }
        if seconds < 60 { return "\(seconds)s" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        return "\(hours)h"
    }
}

public enum AppConstants {
    public static let menuLimit = 5
    public static let memoryLimit = 20
    public static let staleAfter: TimeInterval = 15 * 60
    public static let clipboardClearAfter: TimeInterval = 2 * 60
    public static let pollInterval: TimeInterval = 12
    /// Gmail's `newer_than:Nm` treats `m` as months. Use hours in the query.
    public static let gmailLookbackHours = 1
    public static let firstPassMaxAge: TimeInterval = 15 * 60
    public static let duplicateWindow: TimeInterval = 3 * 60
    public static let couponRetention: TimeInterval = 30 * 24 * 60 * 60
    public static let couponLimit = 20
    /// Login codes live only in memory and drop after this TTL.
    public static let codeRetention: TimeInterval = 12 * 60 * 60
    public static let bundleID = "com.luiscielak.otpcatcher"
    public static let keychainService = "com.luiscielak.otpcatcher"
}
