import SwiftUI
import UserNotifications

@main
struct TradingClockApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Must be set before launch finishes so banners show in the foreground.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await model.handleBecameActive() }
                    }
                }
        }
    }
}
