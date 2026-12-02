import Foundation

public struct CapturedCoupon: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let code: String
    public let sender: String
    public let offer: String?
    public let expiresAt: Date?
    public let expiryText: String?
    public let source: CodeSource
    public let capturedAt: Date

    public init(
        id: UUID = UUID(),
        code: String,
        sender: String,
        offer: String? = nil,
        expiresAt: Date? = nil,
        expiryText: String? = nil,
        source: CodeSource,
        capturedAt: Date = Date()
    ) {
        self.id = id
        self.code = code
        self.sender = sender
        self.offer = offer
        self.expiresAt = expiresAt
        self.expiryText = expiryText
        self.source = source
        self.capturedAt = capturedAt
    }

    public func isExpired(from now: Date = Date()) -> Bool {
        if let expiresAt {
            return expiresAt < now
        }
        return now.timeIntervalSince(capturedAt) >= AppConstants.couponRetention
    }

    public func subtitle(from now: Date = Date()) -> String {
        var parts: [String] = []
        if let offer, !offer.isEmpty { parts.append(offer) }
        if let expiryText, !expiryText.isEmpty {
            parts.append(expiryText)
        } else if let expiresAt {
            let days = Calendar.current.dateComponents([.day], from: now, to: expiresAt).day ?? 0
            if days >= 1 {
                parts.append("expires in \(days)d")
            } else if expiresAt > now {
                parts.append("expires today")
            } else {
                parts.append("expired")
            }
        }
        return parts.joined(separator: " · ")
    }
}
