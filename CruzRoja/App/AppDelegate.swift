import SwiftUI
import UserNotifications

// UIKit hooks SwiftUI doesn't have: launch, the push token and tapping a push
@MainActor
@Observable
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    // Set when a fall push is tapped, RootView then opens Familia
    var opensFamily = false

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        AppContainer.live.fallRelay.start()
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        AppContainer.live.fallRelay.registerPushToken(deviceToken)
    }

    // Shows the push even while the app is open
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        opensFamily = true
    }
}
