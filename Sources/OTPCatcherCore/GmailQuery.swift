import Foundation

public enum GmailQuery {
    /// Recent mail that might be an OTP or a coupon.
    ///
    /// Gmail's `newer_than:` suffix `m` means **months**, not minutes. We use `1h`
    /// and filter to the last ~15 minutes on first launch in the poller.
    public static func recentCodes(lookbackHours: Int = AppConstants.gmailLookbackHours) -> String {
        let hours = max(1, lookbackHours)
        let parts = [
            "newer_than:\(hours)h",
            "-category:social",
            "-category:forums",
            "((verification OR OTP OR passcode OR \"one-time\" OR \"security code\" OR \"login code\" OR \"sign-in code\" OR 2fa OR \"your code\" OR \"enter this code\")",
            "OR (coupon OR promo OR \"promo code\" OR \"discount code\" OR \"use code\" OR \"gift code\"))",
        ]
        return parts.joined(separator: " ")
    }
}
