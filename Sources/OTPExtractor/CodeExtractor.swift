import Foundation

/// Pulls 4–8 character verification codes out of email/SMS text.
///
/// Designed to prefer labeled OTPs ("your code is 534339") and reject prices,
/// order numbers, dates, phone numbers, and promo codes.
public enum CodeExtractor {
    public struct Context: Sendable, Equatable {
        public var sender: String?
        public var subject: String?
        /// True for SMS/iMessage bodies, which are often just the code.
        public var isShortMessage: Bool

        public init(sender: String? = nil, subject: String? = nil, isShortMessage: Bool = false) {
            self.sender = sender
            self.subject = subject
            self.isShortMessage = isShortMessage
        }
    }

    private static let minLength = 4
    private static let maxLength = 8
    private static let scoreThreshold = 55.0

    public static func extract(from text: String, context: Context = Context()) -> ExtractedCode? {
        var combined = text
        if let subject = context.subject, !subject.isEmpty {
            combined = subject + "\n" + text
        }
        let normalized = TextNormalizer.normalize(combined)
        guard !normalized.isEmpty else { return nil }

        let folded = TextNormalizer.fold(normalized)
        let short = context.isShortMessage || normalized.count <= 280

        if let smsOnly = extractBareMessage(normalized, short: short) {
            return smsOnly
        }

        let strong = KeywordLexicon.strongHit(folded)
        let medium = KeywordLexicon.mediumHit(folded)
        let negative = KeywordLexicon.containsNegativeContext(folded)

        if !strong && !medium && !short {
            return nil
        }

        // Promo / order mail with no strong OTP phrasing: skip.
        if negative && !strong {
            return nil
        }

        let candidates = findCandidates(in: normalized)
        guard !candidates.isEmpty else { return nil }

        let scored = candidates.compactMap { candidate -> (Candidate, Double)? in
            let score = scoreCandidate(candidate, folded: folded, full: normalized, strong: strong, short: short)
            guard score >= scoreThreshold else { return nil }
            return (candidate, score)
        }
        .sorted { $0.1 > $1.1 }

        guard let best = scored.first else { return nil }
        let confidence = min(1.0, best.1 / 120.0)
        return ExtractedCode(value: best.0.value, raw: best.0.raw, confidence: confidence)
    }

    public static func extract(from text: String) -> ExtractedCode? {
        extract(from: text, context: Context())
    }

    // MARK: - Bare SMS

    private static func extractBareMessage(_ text: String, short: Bool) -> ExtractedCode? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let compact = compactCode(trimmed)
        guard short else { return nil }
        if isPlausibleCode(compact, allowPureLetters: false) {
            // Entire message is the code: "534339" or "534-339".
            if compact.count == trimmed.filter({ !$0.isWhitespace && $0 != "-" }).count
                || compact == compactCode(trimmed)
            {
                let leftover = trimmed.filter { $0.isLetter || $0.isNumber }
                if leftover.count == compact.count, (4...8).contains(compact.count) {
                    let conf = compact.count == 6 ? 0.86 : 0.72
                    return ExtractedCode(value: compact, raw: trimmed, confidence: conf)
                }
            }
        }
        return nil
    }

    // MARK: - Candidates

    fileprivate struct Candidate {
        var value: String
        var raw: String
        var utf16Location: Int
        var kind: Kind

        enum Kind {
            case labeled
            case google
            case groupedDigits
            case numeric
            case alphanumeric
        }
    }

    private static func findCandidates(in text: String) -> [Candidate] {
        var results: [Candidate] = []
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        func add(pattern: String, options: NSRegularExpression.Options = [.caseInsensitive], group: Int = 1, kind: Candidate.Kind) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return }
            for match in regex.matches(in: text, range: full) {
                let capture = match.numberOfRanges > group ? match.range(at: group) : match.range
                guard capture.location != NSNotFound, capture.length > 0 else { continue }
                let raw = ns.substring(with: capture)
                let value = compactCode(raw)
                guard isPlausibleCode(value, allowPureLetters: kind == .labeled) else { continue }
                if looksLikeRejectedShape(raw: raw, value: value, in: text, utf16Location: capture.location) {
                    continue
                }
                results.append(Candidate(value: value, raw: raw, utf16Location: capture.location, kind: kind))
            }
        }

        add(
            pattern: #"(?:verification code|confirmation code|authentication code|security code|login code|sign[- ]?in code|access code|auth code|one[- ]time (?:pass)?(?:word|code|pin)|passcode|otp|pin|code)\s*(?:is|:|-|—)?\s*(?:is\s+)?["'“”]?(?:G-)?([A-Z0-9]{4,8})\b"#,
            kind: .labeled
        )
        add(pattern: #"\bG-(\d{4,8})\b"#, kind: .google)
        add(
            pattern: #"\b(?:use|enter)\s+(?:code\s+)?([A-Z0-9]{4,8})\s+to\s+(?:verify|login|log in|sign[- ]?in|confirm|authenticate)"#,
            kind: .labeled
        )
        add(
            pattern: #"\b([A-Z0-9]{4,8})\s+is your (?:verification |security |login |confirmation |one[- ]time )?code\b"#,
            kind: .labeled
        )
        add(pattern: #"\b(\d{3}[- ]\d{3})\b"#, kind: .groupedDigits)
        add(pattern: #"\b(\d{2}[- ]\d{2}[- ]\d{2})\b"#, kind: .groupedDigits)
        add(pattern: #"\b(\d(?:[ \t]\d){3,7})\b"#, kind: .groupedDigits)
        add(pattern: #"\b(\d{4,8})\b"#, kind: .numeric)
        add(pattern: #"\b(?=[A-Z0-9]*[A-Z])(?=[A-Z0-9]*\d)([A-Z0-9]{4,8})\b"#, kind: .alphanumeric)

        // Deduplicate by value, keeping the strongest kind.
        let kindRank: [Candidate.Kind: Int] = [
            .labeled: 0, .google: 1, .groupedDigits: 2, .alphanumeric: 3, .numeric: 4,
        ]
        var bestByValue: [String: Candidate] = [:]
        for candidate in results {
            if let existing = bestByValue[candidate.value] {
                let existingRank = kindRank[existing.kind] ?? 9
                let newRank = kindRank[candidate.kind] ?? 9
                if newRank < existingRank {
                    bestByValue[candidate.value] = candidate
                }
            } else {
                bestByValue[candidate.value] = candidate
            }
        }
        return Array(bestByValue.values)
    }

    private static func scoreCandidate(
        _ candidate: Candidate,
        folded: String,
        full: String,
        strong: Bool,
        short: Bool
    ) -> Double {
        var score: Double = 0

        switch candidate.kind {
        case .labeled: score += 70
        case .google: score += 68
        case .groupedDigits: score += 42
        case .alphanumeric: score += 38
        case .numeric: score += 28
        }

        switch candidate.value.count {
        case 6: score += 18
        case 5, 7: score += 10
        case 8: score += 6
        case 4: score += short ? 8 : 2
        default: break
        }

        if let distance = KeywordLexicon.distanceToPhrase(folded, utf16Offset: candidate.utf16Location) {
            if distance <= 8 {
                score += 28
            } else if distance <= 40 {
                score += 18
            } else if distance <= 90 {
                score += 8
            } else if distance > 180 {
                score -= 15
            }
        } else if !short {
            score -= 20
        } else if candidate.kind == .numeric || candidate.kind == .alphanumeric {
            let compactFull = full.filter { $0.isLetter || $0.isNumber }.uppercased()
            if compactFull != candidate.value {
                score -= 25
            }
        }

        if strong { score += 8 }
        if short && candidate.value.count == 6 { score += 10 }

        if isYear(candidate.value) {
            score -= (candidate.kind == .labeled ? 8 : 35)
        }
        if isRepeatedDigit(candidate.value) {
            score -= 12
        }
        if candidate.kind == .alphanumeric && looksLikePromo(candidate.value) {
            score -= 40
        }

        // Prefer the candidate that sits after "code is" / "code:" specifically.
        if labeledImmediatelyBefore(full, utf16Location: candidate.utf16Location) {
            score += 16
        }

        return score
    }

    // MARK: - Shape filters

    private static func looksLikeRejectedShape(raw: String, value: String, in text: String, utf16Location: Int) -> Bool {
        if value.count < minLength || value.count > maxLength { return true }

        let ns = text as NSString
        let prefixStart = max(0, utf16Location - 12)
        let prefix = ns.substring(with: NSRange(location: prefixStart, length: utf16Location - prefixStart))
        let afterStart = utf16Location + (raw as NSString).length
        let afterLen = min(12, max(0, ns.length - afterStart))
        let suffix = afterLen > 0 ? ns.substring(with: NSRange(location: afterStart, length: afterLen)) : ""

        // Currency / prices: $12.99, 19.99, USD 50, €12
        if prefix.range(of: #"[$€£¥]\s*$"#, options: .regularExpression) != nil { return true }
        if prefix.range(of: #"(?i)\b(?:usd|eur|gbp|cad|aud)\s*$"#, options: .regularExpression) != nil { return true }
        if raw.contains(".") { return true }
        if suffix.hasPrefix(".") && suffix.dropFirst().first?.isNumber == true { return true }
        if suffix.hasPrefix("%") { return true }
        if prefix.contains(",") && value.count <= 6 { return true } // 1,234 or 12,345

        // Dates: 12/01/2026, 2026-12-01, 01-12-26
        if suffix.range(of: #"^[-/]\d{1,4}"#, options: .regularExpression) != nil { return true }
        if prefix.range(of: #"\d{1,4}[-/]\s*$"#, options: .regularExpression) != nil { return true }

        // Times: 12:30, 9:00
        if suffix.hasPrefix(":") || prefix.hasSuffix(":") { return true }

        // Phone numbers: extra digits on either side, or +country.
        if prefix.range(of: #"\+?\d[\d().\s-]*$"#, options: .regularExpression) != nil,
           prefix.range(of: #"\d{2,}"#, options: .regularExpression) != nil
        {
            return true
        }
        if suffix.range(of: #"^[\d().\s-]*\d"#, options: .regularExpression) != nil,
           value.count >= 4,
           candidateLooksLikePhoneFragment(prefix: prefix, suffix: suffix, value: value)
        {
            return true
        }

        // Order / tracking prefixes glued to the number.
        if prefix.range(of: #"(?i)(?:order|invoice|tracking|ref(erence)?|conf(irmation)?)\s*#?\s*$"#, options: .regularExpression) != nil {
            return true
        }

        return false
    }

    private static func candidateLooksLikePhoneFragment(prefix: String, suffix: String, value: String) -> Bool {
        let nearby = (prefix + value + suffix).filter { $0.isNumber }
        return nearby.count >= 10
    }

    private static func labeledImmediatelyBefore(_ text: String, utf16Location: Int) -> Bool {
        let ns = text as NSString
        let start = max(0, utf16Location - 28)
        let prefix = ns.substring(with: NSRange(location: start, length: utf16Location - start)).lowercased()
        let needles = ["code is ", "code is:", "code:", "otp:", "otp is ", "passcode is ", "passcode:", "g-"]
        return needles.contains { prefix.hasSuffix($0) || prefix.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix($0) }
    }

    private static func isPlausibleCode(_ value: String, allowPureLetters: Bool) -> Bool {
        guard (minLength...maxLength).contains(value.count) else { return false }
        let letters = value.filter(\.isLetter).count
        let digits = value.filter(\.isNumber).count
        if digits == value.count { return true }
        if letters > 0 && digits > 0 { return true }
        if allowPureLetters && letters == value.count && value.count >= 6 { return true }
        return false
    }

    private static func compactCode(_ raw: String) -> String {
        raw.filter { $0.isLetter || $0.isNumber }.uppercased()
    }

    private static func isYear(_ value: String) -> Bool {
        guard value.count == 4, let n = Int(value) else { return false }
        return (1990...2039).contains(n)
    }

    private static func isRepeatedDigit(_ value: String) -> Bool {
        guard let first = value.first, first.isNumber else { return false }
        return value.allSatisfy { $0 == first }
    }

    private static func looksLikePromo(_ value: String) -> Bool {
        let promo = ["SAVE", "SALE", "DEAL", "FREE", "GIFT", "PROMO", "OFF"]
        return promo.contains { value.contains($0) }
    }
}
