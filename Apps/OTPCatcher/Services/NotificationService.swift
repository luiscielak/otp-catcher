import Foundation
import UserNotifications

enum NotificationService {
    static func notifyCode(sender: String, value: String) {
        let content = UNMutableNotificationContent()
        content.title = "\(sender): \(value), copied"
        content.body = "Verification code copied to the clipboard."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "otp.\(value).\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }
}
