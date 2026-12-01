import Foundation

public enum GmailQuery {
    /// Restricts the poll to recent mail that is likely to contain a code.
    public static func recentCodes(lookbackMinutes: Int = AppConstants.gmailLookbackMinutes) -> String {
        let minutes = max(1, lookbackMinutes)
        return "newer_than:\(minutes)m (code OR verification OR OTP OR passcode OR \"one-time\" OR verify OR \"security code\" OR login OR authenticate OR 2fa)"
    }
}
