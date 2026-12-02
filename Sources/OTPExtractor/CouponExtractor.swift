import Foundation

/// Pulls promo/coupon codes (GIFT10, SAVE20) out of marketing copy.
///
/// Never returns a pure-letter word or a calendar year. Login OTPs are
/// handled by `CodeExtractor` instead.
public enum CouponExtractor {
    private static let minLength = 4
    private static let maxLength = 12

    public static func extract(
        from text: String,
        context: CodeExtractor.Context = CodeExtractor.Context()
    ) -> ExtractedCoupon? {
        var combined = text
        if let subject = context.subject, !subject.isEmpty {
            combined = subject + "\n" + text
        }
        let normalized = TextNormalizer.normalize(combined)
        guard !normalized.isEmpty else { return nil }

        let folded = TextNormalizer.fold(normalized)
        guard KeywordLexicon.promoHit(folded) else { return nil }
        // A real login email should not be filed as a coupon.
        if KeywordLexicon.strongOTPHit(folded),
           folded.contains("verification code")
            || folded.contains("security code")
            || folded.contains("one-time")
            || folded.contains("one time")
            || folded.contains("otp")
            || folded.contains("passcode")
            || folded.contains("login code")
            || folded.contains("sign-in code")
            || folded.contains("sign in code")
        {
            return nil
        }

        guard let code = bestCode(in: normalized, folded: folded) else { return nil }
        let offer = parseOffer(folded)
        let expiry = parseExpiry(normalized, folded: folded, now: Date())
        return ExtractedCoupon(
            code: code,
            offer: offer,
            expiresAt: expiry.date,
            expiryText: expiry.text
        )
    }

    private static func bestCode(in text: String, folded: String) -> String? {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        let patterns = [
            #"(?:promo(?:tional)? code|coupon(?: code)?|discount code|voucher code|gift code|use code|apply code|redeem code)\s*(?:is|:)?\s*["'“”]?([A-Z0-9]{4,12})\b"#,
            #"\bcode\s*(?:is|:)\s*["'“”]?([A-Z0-9]{4,12})\b"#,
        ]
        var candidates: [(value: String, location: Int)] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: text, range: full) {
                guard match.numberOfRanges > 1 else { continue }
                let range = match.range(at: 1)
                guard range.location != NSNotFound else { continue }
                let raw = ns.substring(with: range)
                let value = raw.filter { $0.isLetter || $0.isNumber }.uppercased()
                guard isPlausibleCoupon(value) else { continue }
                candidates.append((value, range.location))
            }
        }
        guard !candidates.isEmpty else { return nil }

        let ranked = candidates.map { candidate -> (String, Int, Int) in
            let dist = KeywordLexicon.distanceToPromoPhrase(folded, utf16Offset: candidate.location) ?? 10_000
            return (candidate.value, dist, candidate.location)
        }
        .sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
            return lhs.0.count > rhs.0.count
        }
        return ranked.first?.0
    }

    private static func isPlausibleCoupon(_ value: String) -> Bool {
        guard (minLength...maxLength).contains(value.count) else { return false }
        let letters = value.filter(\.isLetter).count
        let digits = value.filter(\.isNumber).count
        guard digits >= 1, letters >= 1 else { return false }
        if isCalendarYear(value) { return false }
        return true
    }

    private static func isCalendarYear(_ value: String) -> Bool {
        guard value.count == 4, let n = Int(value) else { return false }
        return (1990...2035).contains(n)
    }

    private static func parseOffer(_ folded: String) -> String? {
        if let regex = try? NSRegularExpression(pattern: #"(\d{1,2})\s*%\s*off"#),
           let match = regex.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)),
           let range = Range(match.range, in: folded)
        {
            let chunk = String(folded[range]).replacingOccurrences(of: " ", with: "")
            if let digits = chunk.prefix(while: { $0.isNumber }).nilIfEmpty {
                return "\(digits)% off"
            }
        }
        if let regex = try? NSRegularExpression(pattern: #"\$(\d+(?:\.\d{1,2})?)\s*off"#),
           let match = regex.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: folded)
        {
            return "$\(folded[range]) off"
        }
        if folded.contains("free shipping") { return "Free shipping" }
        return nil
    }

    private static func parseExpiry(
        _ original: String,
        folded: String,
        now: Date
    ) -> (date: Date?, text: String?) {
        let patterns = [
            #"expires?\s+(?:on\s+)?([A-Za-z]{3,9}\s+\d{1,2}(?:,\s*\d{4})?)"#,
            #"valid\s+(?:until|thru|through)\s+([A-Za-z]{3,9}\s+\d{1,2}(?:,\s*\d{4})?)"#,
            #"expires?\s+in\s+(\d+)\s+(day|days|hour|hours|week|weeks)"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: original, range: NSRange(original.startIndex..., in: original)),
                  match.numberOfRanges > 1,
                  let full = Range(match.range, in: original),
                  let first = Range(match.range(at: 1), in: original)
            else { continue }
            let wording = String(original[full]).trimmingCharacters(in: .whitespacesAndNewlines)
            let captured = String(original[first])
            if match.numberOfRanges > 2, let unitRange = Range(match.range(at: 2), in: original) {
                let amount = Int(captured) ?? 0
                let unit = String(original[unitRange]).lowercased()
                let seconds: TimeInterval
                if unit.hasPrefix("week") {
                    seconds = TimeInterval(amount * 7 * 24 * 3600)
                } else if unit.hasPrefix("hour") {
                    seconds = TimeInterval(amount * 3600)
                } else {
                    seconds = TimeInterval(amount * 24 * 3600)
                }
                return (now.addingTimeInterval(seconds), wording)
            }
            if let date = parseDate(captured, now: now) {
                return (date, wording)
            }
            return (nil, wording)
        }
        if folded.contains("expires") {
            return (nil, nil)
        }
        return (nil, nil)
    }

    private static func parseDate(_ raw: String, now: Date) -> Date? {
        let formats = ["MMM d, yyyy", "MMMM d, yyyy", "MMM d", "MMMM d"]
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            if var date = formatter.date(from: trimmed) {
                var components = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(secondsFromGMT: 0)!, from: date)
                if format == "MMM d" || format == "MMMM d" {
                    let year = Calendar(identifier: .gregorian).component(.year, from: now)
                    components.year = year
                    if let withYear = Calendar(identifier: .gregorian).date(from: components),
                       withYear < now.addingTimeInterval(-24 * 3600)
                    {
                        components.year = year + 1
                    }
                    date = Calendar(identifier: .gregorian).date(from: components) ?? date
                }
                return date
            }
        }
        return nil
    }
}

private extension Substring {
    var nilIfEmpty: String? {
        isEmpty ? nil : String(self)
    }
}
