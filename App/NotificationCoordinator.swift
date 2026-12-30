import Foundation
import UserNotifications
import TradingClockCore

enum NotificationAuthorization: Equatable {
    case notDetermined
    case denied
    case authorized
    case provisional
    case ephemeral

    init(_ status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        case .authorized: self = .authorized
        case .provisional: self = .provisional
        case .ephemeral: self = .ephemeral
        @unknown default: self = .notDetermined
        }
    }

    /// Whether local notifications may be scheduled and the badge updated.
    var canDeliver: Bool {
        self == .authorized || self == .provisional || self == .ephemeral
    }
}

/// Foreground presentation: reminders also show as banners while the app is open
/// (the extension showed notifications even with the popup open).
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        completionHandler()
    }
}

/// Thin wrapper around UNUserNotificationCenter. Scheduling is declarative:
/// the planner hands over the full desired set and this replaces the pending
/// queue in one go.
final class NotificationCoordinator {
    private let center = UNUserNotificationCenter.current()

    func authorizationStatus() async -> NotificationAuthorization {
        let settings = await center.notificationSettings()
        return NotificationAuthorization(settings.authorizationStatus)
    }

    /// Prompts once for alert + sound + badge permission and returns the
    /// resulting status.
    func requestAuthorization() async -> NotificationAuthorization {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return await authorizationStatus()
    }

    func replacePending(with plan: [PlannedNotification], badge: Int, now: Date = Date()) async {
        center.removeAllPendingNotificationRequests()
        let future = plan
            .filter { $0.fireDate.timeIntervalSince(now) > 1 }
            .prefix(NotificationPlanner.maxPending)
        for item in future {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.userInfo = [
                "exchange": item.exchangeID,
                "event": item.event.rawValue,
            ]
            let interval = max(1, item.fireDate.timeIntervalSince(now))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
            try? await center.add(request)
        }
        try? await center.setBadgeCount(max(0, badge))
    }

    func clearAll() async {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        try? await center.setBadgeCount(0)
    }
}
