/// A verification code pulled out of a message body or subject.
public struct ExtractedCode: Equatable, Sendable, Hashable {
    /// Normalized value to copy (digits/letters only, no spaces or dashes).
    public let value: String
    /// How the value appeared in the original text, if different.
    public let raw: String
    /// Relative confidence in 0...1. Callers can ignore this and treat a
    /// non-nil result as "good enough to copy".
    public let confidence: Double

    public init(value: String, raw: String? = nil, confidence: Double) {
        self.value = value
        self.raw = raw ?? value
        self.confidence = min(1, max(0, confidence))
    }
}
