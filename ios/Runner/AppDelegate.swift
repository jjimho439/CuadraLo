import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    DetectedExpenseNotificationManager.shared.registerCategories()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    PaymentCaptureBridge.shared.attach(messenger: engineBridge.applicationRegistrar.messenger())
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if notification.request.content.categoryIdentifier
      == DetectedExpenseNotificationManager.categoryIdentifier
    {
      completionHandler([.banner, .sound, .list])
      return
    }

    super.userNotificationCenter(
      center,
      willPresent: notification,
      withCompletionHandler: completionHandler
    )
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let content = response.notification.request.content
    guard content.categoryIdentifier == DetectedExpenseNotificationManager.categoryIdentifier else {
      super.userNotificationCenter(
        center,
        didReceive: response,
        withCompletionHandler: completionHandler
      )
      return
    }

    let userInfo = content.userInfo
    let expenseId =
      userInfo[DetectedExpenseNotificationManager.pendingExpenseIdUserInfoKey] as? String
    let deepLinkString =
      userInfo[DetectedExpenseNotificationManager.deepLinkUserInfoKey] as? String

    switch response.actionIdentifier {
    case DetectedExpenseNotificationManager.ignoreActionIdentifier,
      UNNotificationDismissActionIdentifier:
      if let expenseId {
        PendingExpenseStore.shared.remove(id: expenseId)
      }

    case DetectedExpenseNotificationManager.splitActionIdentifier,
      UNNotificationDefaultActionIdentifier:
      if let expenseId, let stored = PendingExpenseStore.shared.expense(withId: expenseId) {
        PaymentCaptureBridge.shared.deliver(expense: stored)
      } else if let deepLinkString, let url = URL(string: deepLinkString) {
        PaymentCaptureBridge.shared.handleIncomingURL(url)
      }

    default:
      break
    }

    completionHandler()
  }
}
