import Foundation

/// A promotional / coupon code pulled out of marketing mail.
public struct ExtractedCoupon: Equatable, Sendable, Hashable {
    /// Normalized code to copy, e.g. `GIFT10`.
    public let code: String
    /// Short offer, e.g. `10% off`, when the mail states one.
    public let offer: String?
    /// Parsed expiry, if the mail states a date we can read.
    public let expiresAt: Date?
    /// Original expiry wording, e.g. `expires Jan 15`.
    public let expiryText: String?

    public init(code: String, offer: String? = nil, expiresAt: Date? = nil, expiryText: String? = nil) {
        self.code = code
        self.offer = offer
        self.expiresAt = expiresAt
        self.expiryText = expiryText
    }
}

/// Result of looking at a message for either a login code or a coupon.
public enum ClassifiedMessage: Equatable, Sendable {
    case verification(ExtractedCode)
    case coupon(ExtractedCoupon)
}

public enum MessageClassifier {
    /// OTP wins when the mail is clearly a login/verification message.
    /// Otherwise a promo-context token becomes a coupon. Never both.
    public static func classify(
        from text: String,
        context: CodeExtractor.Context = CodeExtractor.Context()
    ) -> ClassifiedMessage? {
        if let otp = CodeExtractor.extract(from: text, context: context) {
            return .verification(otp)
        }
        if let coupon = CouponExtractor.extract(from: text, context: context) {
            return .coupon(coupon)
        }
        return nil
    }
}
