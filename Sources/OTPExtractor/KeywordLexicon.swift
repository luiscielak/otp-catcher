import Foundation

enum KeywordLexicon {
    /// Phrases that strongly indicate a one-time login/verification code.
    static let strongOTPPhrases: [String] = [
        "verification code",
        "confirmation code",
        "authentication code",
        "security code",
        "one-time password",
        "one-time passcode",
        "one-time pin",
        "one-time code",
        "one time password",
        "one time passcode",
        "one time pin",
        "one time code",
        "sign-in code",
        "sign in code",
        "signin code",
        "login code",
        "access code",
        "auth code",
        "is your verification code",
        "is your security code",
        "is your login code",
        "is your confirmation code",
        "is your code",
        "your code is",
        "your code:",
        "passcode is",
        "otp is",
        "otp:",
        "2-step verification",
        "two-factor",
        "two factor",
        "2fa code",
        "2fa",
        "mfa code",
        "enter this code",
        "enter the code",
        "enter the following code",
        "enter code",
        "use this code",
        "don't share this code",
        "do not share this code",
        "never share",
    ]

    /// Weaker OTP wording. Not enough on its own for a long email.
    static let mediumOTPPhrases: [String] = [
        "passcode",
        "one-time",
        "one time",
        "otp",
        "code is",
        "code:",
        "expires in",
        "authenticator",
    ]

    static let promoPhrases: [String] = [
        "promo code",
        "promotional code",
        "coupon code",
        "coupon",
        "discount code",
        "voucher code",
        "gift code",
        "gift card",
        "gift",
        "use code",
        "use promo",
        "% off",
        "percent off",
        "%off",
        "off your",
        "at checkout",
        "check-out",
        "apply code",
        "redeem code",
        "save with code",
        "limited-time offer",
        "limited time offer",
        "special offer",
        "sale ends",
        "free shipping",
    ]

    static let negativePhrases: [String] = [
        "zip code",
        "postal code",
        "area code",
        "country code",
        "error code",
        "status code",
        "source code",
        "bar code",
        "barcode",
        "qr code",
        "hex code",
        "color code",
        "tax code",
        "sort code",
        "swift code",
        "routing number",
        "order #",
        "order number",
        "order no",
        "invoice",
        "tracking number",
        "tracking #",
        "confirmation number",
        "reference number",
        "ending in",
        "card ending",
        "unsubscribe",
        "receipt",
        "shipped",
        "out for delivery",
        "points",
        "reward",
        "charged",
        "payment of",
        "total:",
        "subtotal",
        "dress code",
        "code of conduct",
        "html code",
        "icd code",
        "airport code",
        "newsletter",
        "view in browser",
        "manage preferences",
    ]

    static func strongOTPHit(_ folded: String) -> Bool {
        strongOTPPhrases.contains { folded.contains($0) }
    }

    static func mediumOTPHit(_ folded: String) -> Bool {
        mediumOTPPhrases.contains { folded.contains($0) }
    }

    static func promoHit(_ folded: String) -> Bool {
        promoPhrases.contains { folded.contains($0) }
    }

    static func containsNegativeContext(_ folded: String) -> Bool {
        negativePhrases.contains { folded.contains($0) }
    }

    /// True when the message is selling something rather than logging the user in.
    static func isPromotional(_ folded: String) -> Bool {
        promoHit(folded)
    }

    static func distanceToOTPPhrase(_ folded: String, utf16Offset: Int) -> Int? {
        distance(to: strongOTPPhrases + mediumOTPPhrases, in: folded, utf16Offset: utf16Offset)
    }

    static func distanceToPromoPhrase(_ folded: String, utf16Offset: Int) -> Int? {
        distance(to: promoPhrases, in: folded, utf16Offset: utf16Offset)
    }

    static func distanceToPhrase(_ folded: String, utf16Offset: Int) -> Int? {
        distanceToOTPPhrase(folded, utf16Offset: utf16Offset)
    }

    private static func distance(to phrases: [String], in folded: String, utf16Offset: Int) -> Int? {
        var best: Int?
        for phrase in phrases {
            var searchStart = folded.startIndex
            while let range = folded.range(of: phrase, range: searchStart..<folded.endIndex) {
                let start = folded.utf16.distance(from: folded.startIndex, to: range.lowerBound)
                let end = folded.utf16.distance(from: folded.startIndex, to: range.upperBound)
                let dist: Int
                if utf16Offset < start {
                    dist = start - utf16Offset
                } else if utf16Offset > end {
                    dist = utf16Offset - end
                } else {
                    dist = 0
                }
                best = min(best ?? dist, dist)
                searchStart = range.upperBound
            }
        }
        return best
    }
}
