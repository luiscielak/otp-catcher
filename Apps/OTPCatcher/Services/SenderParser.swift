import Foundation

enum SenderParser {
    static func fromEmailHeader(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "<") {
            let name = trimmed[..<start].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if !name.isEmpty { return shorten(name) }
            if let end = trimmed.firstIndex(of: ">"), start < end {
                let email = trimmed[trimmed.index(after: start)..<end]
                return fromEmailAddress(String(email))
            }
        }
        if trimmed.contains("@") {
            return fromEmailAddress(trimmed)
        }
        return shorten(trimmed.isEmpty ? "Gmail" : trimmed)
    }

    static func fromEmailAddress(_ email: String) -> String {
        let local = email.split(separator: "@").first.map(String.init) ?? email
        let pretty = local
            .replacingOccurrences(of: ".", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "no-reply", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "noreply", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if pretty.isEmpty {
            let domain = email.split(separator: "@").last.map(String.init) ?? "Gmail"
            return shorten(domain.replacingOccurrences(of: ".com", with: ""))
        }
        return shorten(pretty.capitalized)
    }

    static func fromMessagesHandle(_ id: String) -> String {
        let digits = id.filter(\.isNumber)
        if digits.count >= 10 {
            return "SMS ··\(digits.suffix(4))"
        }
        if (5...6).contains(digits.count), digits.count == id.filter({ $0.isNumber || $0 == "+" }).count {
            return "SMS \(digits)"
        }
        if id.contains("@") {
            return fromEmailAddress(id)
        }
        return shorten(id.isEmpty ? "Messages" : id)
    }

    static func inferServiceName(from text: String, fallback: String) -> String {
        let patterns = [
            #"^([A-Za-z][A-Za-z0-9 .&]{1,28}):"#,
            #"(?i)your ([A-Za-z][A-Za-z0-9 .&]{1,28}) (?:verification|login|security|confirmation|sign[- ]?in) code"#,
            #"(?i)(?:use|enter) \d+ to (?:verify|log ?in to) ([A-Za-z][A-Za-z0-9 .&]{1,28})"#,
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               match.numberOfRanges > 1,
               let range = Range(match.range(at: 1), in: text)
            {
                let name = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { return shorten(name) }
            }
        }
        return fallback
    }

    private static func shorten(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 28 { return trimmed }
        return String(trimmed.prefix(27)) + "…"
    }
}
