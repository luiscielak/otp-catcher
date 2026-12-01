import Foundation

enum TextNormalizer {
    /// Strip HTML, decode entities, collapse whitespace, drop zero-width junk.
    static func normalize(_ raw: String) -> String {
        var text = raw
        text = stripTags(text)
        text = decodeEntities(text)
        text = text
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{2007}", with: " ")
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{200C}", with: "")
            .replacingOccurrences(of: "\u{200D}", with: "")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        // Collapse runs of spaces/tabs but keep newlines (sentence-ish boundaries).
        let collapsed = text.replacingOccurrences(
            of: "[\\t ]+",
            with: " ",
            options: .regularExpression
        )
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func fold(_ text: String) -> String {
        text.lowercased().folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func stripTags(_ html: String) -> String {
        guard html.contains("<") else { return html }
        var result = html
        // Drop script/style blocks entirely.
        result = result.replacingOccurrences(
            of: "(?is)<(script|style)[^>]*>.*?</\\1>",
            with: " ",
            options: .regularExpression
        )
        result = result.replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?i)</p>", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?i)</div>", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?i)</tr>", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return result
    }

    private static func decodeEntities(_ text: String) -> String {
        var result = text
        let named: [String: String] = [
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&apos;": "'",
            "&#39;": "'",
            "&nbsp;": " ",
        ]
        for (entity, replacement) in named {
            result = result.replacingOccurrences(of: entity, with: replacement, options: .caseInsensitive)
        }
        // Numeric entities: &#123; and &#x1F;
        if let regex = try? NSRegularExpression(pattern: "&#(x?[0-9a-fA-F]+);") {
            let ns = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: ns.length)).reversed()
            var mutable = result
            for match in matches {
                guard let full = Range(match.range, in: mutable),
                      match.numberOfRanges > 1,
                      let inner = Range(match.range(at: 1), in: mutable)
                else { continue }
                let token = String(mutable[inner])
                let scalar: UInt32?
                if token.lowercased().hasPrefix("x") {
                    scalar = UInt32(token.dropFirst(), radix: 16)
                } else {
                    scalar = UInt32(token)
                }
                if let scalar, let unicode = Unicode.Scalar(scalar) {
                    mutable.replaceSubrange(full, with: String(unicode))
                }
            }
            result = mutable
        }
        return result
    }
}
