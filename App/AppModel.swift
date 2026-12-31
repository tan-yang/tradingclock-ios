import Foundation
import Observation
import SwiftUI
import TradingClockCore

enum AppTab: Hashable {
    case markets
    case settings
}

/// UserDefaults-backed KeyValueStorage for the core SettingsStore.
final class UserDefaultsStorage: KeyValueStorage {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func data(forKey key: String) -> Data? {
        defaults.data(forKey: key)
    }

    func set(_ data: Data?, forKey key: String) {
        if let data {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

@MainActor
@Observable
final class AppModel {
    private let store: SettingsStore
    private let notifications: NotificationCoordinator

    private(set) var settings: AppSettings
    var notificationAuthorization: NotificationAuthorization = .notDetermined
    var selectedTab: AppTab = .markets
    /// Settings screen section to jump to, used only by screenshot automation.
    var shotScrollTarget: String?

    init() {
        let store = SettingsStore(storage: UserDefaultsStorage())
        self.store = store
        self.notifications = NotificationCoordinator()
        self.settings = store.settings

        // Screenshot automation: in-memory overrides only, nothing is persisted.
        if let shot = ShotConfig.read() {
            settings = shot.applying(to: settings)
            if shot.scene == "settings" {
                selectedTab = .settings
            }
            shotScrollTarget = shot.scroll
        }
    }

    // MARK: - Derived state

    var lang: Lang { I18n.getLang(stored: settings.lang) }

    var theme: AppTheme { AppTheme.resolve(settings.theme) }

    var visibleExchanges: [Exchange] { settings.visibleExchanges(exchanges) }

    func t(_ key: String) -> String { I18n.t(lang, key) }

    // MARK: - Appearance

    func cycleTheme(_ direction: Int) {
        let all = AppTheme.all
        let index = all.firstIndex(of: theme) ?? 0
        let next = all[(index + direction + all.count) % all.count]
        apply { $0.theme = next.id }
    }

    func selectTheme(_ theme: AppTheme) {
        guard theme.id != settings.theme else { return }
        apply { $0.theme = theme.id }
    }

    func setLanguage(_ newLang: Lang) {
        guard settings.lang != newLang.rawValue else { return }
        apply { $0.lang = newLang.rawValue }
        Task { await rescheduleNotifications() }
    }

    // MARK: - Markets

    func setMarketVisible(_ id: String, visible: Bool) {
        apply { $0.setVisible(visible, id: id, allIDs: allIDs) }
        Task { await rescheduleNotifications() }
    }

    func moveExchange(_ id: String, onto targetID: String) {
        guard id != targetID else { return }
        apply { $0.moveVisible(id: id, onto: targetID) }
    }

    func openSettings() {
        selectedTab = .settings
    }

    // MARK: - Notifications

    func setNotifyMinutes(_ minutes: Int) {
        apply { $0.notifyMinutes = minutes }
    }

    func toggleEvent(_ event: MarketEventType) {
        apply {
            if let index = $0.notifyEvents.firstIndex(of: event.rawValue) {
                $0.notifyEvents.remove(at: index)
            } else {
                $0.notifyEvents.append(event.rawValue)
            }
            $0.notifyConfigured = true
        }
        Task { await rescheduleNotifications() }
    }

    func setNotifyEnabled(_ enabled: Bool) async {
        apply {
            $0.notifyEnabled = enabled
            $0.notifyConfigured = true
        }
        if enabled {
            notificationAuthorization = await notifications.requestAuthorization()
            await rescheduleNotifications()
        } else {
            await notifications.clearAll()
        }
    }

    /// First-run prompt button: turning reminders on is the only way it goes away.
    func completeOnboarding() async {
        await setNotifyEnabled(true)
    }

    func handleBecameActive() async {
        guard settings.notifyEnabled else { return }
        notificationAuthorization = await notifications.authorizationStatus()
        await rescheduleNotifications()
    }

    /// Rebuilds the full pending notification queue from the current calendar
    /// (reminders, visible markets, language) and refreshes the app badge.
    func rescheduleNotifications() async {
        guard settings.notifyEnabled else { return }
        let status = await notifications.authorizationStatus()
        notificationAuthorization = status
        guard status.canDeliver else {
            await notifications.clearAll()
            return
        }
        let visible = visibleExchanges
        let plan = NotificationPlanner.plan(visible: visible, settings: settings, lang: lang)
        let badge = NotificationPlanner.activeCount(visible)
        await notifications.replacePending(with: plan, badge: badge)
    }

    // MARK: - Private

    private var allIDs: [String] { exchanges.map(\.id) }

    private func apply(_ mutate: (inout AppSettings) -> Void) {
        settings = store.update(mutate)
    }
}
