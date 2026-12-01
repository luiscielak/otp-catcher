import Foundation

enum KeywordLexicon {
    /// Phrases that strongly indicate a one-time code. Longer phrases first.
    static let strongPhrases: [String] = [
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
        "code is",
        "passcode is",
        "otp is",
        "otp:",
        "2-step verification",
        "two-factor",
        "two factor",
        "2fa code",
        "2fa",
        "mfa code",
    ]

    static let mediumPhrases: [String] = [
        "passcode",
        "one-time",
        "one time",
        "verify",
        "verification",
        "authenticate",
        "otp",
        "login",
        "sign-in",
        "sign in",
        "code:",
        "code is",
        "use this code",
        "enter this code",
        "enter the code",
        "enter code",
    ]

    /// Nearby wording that usually means the number is *not* an OTP.
    static let negativePhrases: [String] = [
        "promo code",
        "promotional code",
        "coupon code",
        "discount code",
        "voucher code",
        "gift code",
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
        "checkout",
        "use code save",
        "at checkout",
        "dress code",
        "code of conduct",
        "html code",
        "icd code",
        "airport code",
    ]

    static func containsNegativeContext(_ folded: String) -> Bool {
        negativePhrases.contains { folded.contains($0) }
    }

    static func strongHit(_ folded: String) -> Bool {
        strongPhrases.contains { folded.contains($0) }
    }

    static func mediumHit(_ folded: String) -> Bool {
        mediumPhrases.contains { folded.contains($0) }
    }

    /// Distance in characters from `index` to the nearest strong/medium phrase in `folded`.
    static func distanceToPhrase(_ folded: String, utf16Offset: Int) -> Int? {
        var best: Int?
        for phrase in strongPhrases + mediumPhrases {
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
