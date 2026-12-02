import Foundation

public enum SenderParser {
    /// Prefer the From display name, otherwise a cleaned domain (e.g. `Google`).
    public static func fromEmailHeader(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "<") {
            let name = trimmed[..<start].trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            if !name.isEmpty { return shorten(prettyDomainOrName(name)) }
            if let end = trimmed.firstIndex(of: ">"), start < end {
                let email = trimmed[trimmed.index(after: start)..<end]
                return fromEmailAddress(String(email))
            }
        }
        if trimmed.contains("@") {
            return fromEmailAddress(trimmed)
        }
        return shorten(trimmed.isEmpty ? "Gmail" : prettyDomainOrName(trimmed))
    }

    public static func fromEmailAddress(_ email: String) -> String {
        let parts = email.split(separator: "@").map(String.init)
        guard let domain = parts.last, parts.count >= 2 else {
            return shorten(prettyDomainOrName(email))
        }
        return shorten(prettyDomain(domain))
    }

    public static func fromMessagesHandle(_ id: String) -> String {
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

    /// Only for short SMS like `Hevy: 534339`. Do not run this on email bodies.
    public static func brandPrefix(fromShortSMS text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(pattern: #"^([A-Za-z][A-Za-z0-9 .&]{1,24}):"#),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: trimmed)
        else { return nil }
        let name = trimmed[range].trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : shorten(name)
    }

    private static func prettyDomain(_ domain: String) -> String {
        var host = domain.lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let labels = host.split(separator: ".").map(String.init)
        let skip: Set<String> = ["com", "org", "net", "io", "co", "uk", "us", "mail", "email", "googlemail"]
        let useful = labels.filter { !skip.contains($0) }
        let core = useful.first ?? labels.first ?? domain
        return prettyDomainOrName(core)
    }

    private static func prettyDomainOrName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(" ") { return trimmed }
        if trimmed == trimmed.lowercased() || trimmed == trimmed.uppercased() {
            return trimmed.capitalized
        }
        return trimmed
    }

    private static func shorten(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 28 { return trimmed }
        return String(trimmed.prefix(27)) + "…"
    }
}
