import Foundation
import UserNotifications

/// macOS notifications for usage warnings and finished jobs.
final class WorkflowNotifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    var onStopAll: @MainActor () -> Void = {}
    var onKeepGoing: @MainActor () -> Void = {}

    /// nil when run outside an app bundle (tests, `swift run`), where the framework would crash.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    func setUp() {
        guard let center else { return }
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(
            identifier: "usage",
            actions: [UNNotificationAction(identifier: "stopAll", title: "Stop all", options: [.destructive]),
                      UNNotificationAction(identifier: "keepGoing", title: "Keep going")],
            intentIdentifiers: [])])
    }

    /// macOS asks the user the first time only.
    func requestPermission() {
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(title: String, body: String, category: String = "") {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        center?.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        switch response.actionIdentifier {
        case "stopAll": await onStopAll()
        case "keepGoing": await onKeepGoing()
        default: break
        }
    }
}
