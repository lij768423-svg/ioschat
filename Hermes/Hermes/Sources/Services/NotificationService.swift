import Foundation
import UserNotifications

@MainActor
final class NotificationService {
    static let shared = NotificationService()
    private(set) var isAppActive = true

    func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func updateAppActive(_ active: Bool) { isAppActive = active }

    func notifyReply(_ text: String, failed: Bool = false) async {
        guard !isAppActive else { return }
        let content = UNMutableNotificationContent()
        content.title = failed ? "Hermes 回复失败" : "Hermes 已回复"
        content.body = text.isEmpty ? (failed ? "请返回应用查看错误。" : "回复已完成。") : String(text.prefix(160))
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
