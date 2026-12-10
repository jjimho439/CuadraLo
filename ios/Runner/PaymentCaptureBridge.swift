import Flutter
import Foundation
import UIKit

/// Puente `MethodChannel` y gestor de deep links (`cuadralo://split`) entre iOS y Flutter.
///
/// Garantiza la entrega de gastos detectados tanto en arranque en frío (*cold start*)
/// como con la aplicación ya abierta (*warm start*).
final class PaymentCaptureBridge {
  static let shared = PaymentCaptureBridge()

  static let channelName = "com.cuadralo/payment_capture"

  private var channel: FlutterMethodChannel?
  private var queuedExpense: PendingDetectedExpense?
  private var isFlutterReady = false

  private init() {}

  /// Conecta el canal con el motor de Flutter inicializado.
  func attach(messenger: FlutterBinaryMessenger) {
    let methodChannel = FlutterMethodChannel(
      name: Self.channelName,
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    self.channel = methodChannel
  }

  /// Entrega un gasto detectado a Flutter o lo encola si el motor Dart aún no ha consumido
  /// el evento inicial.
  func deliver(expense: PendingDetectedExpense) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      if self.isFlutterReady, let channel = self.channel {
        channel.invokeMethod("onDetectedExpenseOpened", arguments: expense.toDictionary())
      } else {
        self.queuedExpense = expense
      }
    }
  }

  /// Procesa un deep link con formato:
  /// - `cuadralo://split?id=<uuid>` (resuelve el borrador guardado en `PendingExpenseStore`)
  /// - `cuadralo://split?merchant=<texto>&amount=<importe>` (crea un borrador temporal al vuelo)
  @discardableResult
  func handleIncomingURL(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "cuadralo",
      url.host?.lowercased() == "split"
    else {
      return false
    }

    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    let queryItems = components?.queryItems ?? []

    if let id = queryItems.first(where: { $0.name == "id" })?.value,
      !id.isEmpty,
      let stored = PendingExpenseStore.shared.expense(withId: id)
    {
      deliver(expense: stored)
      return true
    }

    if let rawAmount = queryItems.first(where: { $0.name == "amount" })?.value,
      let parsed = DetectedAmountParser.parse(rawAmount)
    {
      let rawMerchant = queryItems.first(where: { $0.name == "merchant" })?.value ?? ""
      let trimmedMerchant = rawMerchant.trimmingCharacters(in: .whitespacesAndNewlines)
      let safeMerchant = trimmedMerchant.isEmpty ? "Comercio desconocido" : trimmedMerchant
      let customId = queryItems.first(where: { $0.name == "id" })?.value
      let source = queryItems.first(where: { $0.name == "source" })?.value ?? "apple_pay"

      let draft = PendingDetectedExpense(
        id: (customId?.isEmpty == false) ? customId! : UUID().uuidString,
        merchant: safeMerchant,
        amount: parsed.amount,
        currencyCode: parsed.currencyCode,
        source: source
      )
      let persisted = PendingExpenseStore.shared.save(draft)
      deliver(expense: persisted)
      return true
    }

    return false
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "consumeInitialDetectedExpense":
      isFlutterReady = true
      let pending = queuedExpense
      queuedExpense = nil
      result(pending?.toDictionary())

    case "clearPendingExpense":
      if let args = call.arguments as? [String: Any], let id = args["id"] as? String {
        PendingExpenseStore.shared.remove(id: id)
        DetectedExpenseNotificationManager.shared.removeNotification(for: id)
      } else if let id = call.arguments as? String {
        PendingExpenseStore.shared.remove(id: id)
        DetectedExpenseNotificationManager.shared.removeNotification(for: id)
      }
      result(nil)

    case "getPendingExpenses":
      let list = PendingExpenseStore.shared.allExpenses().map { $0.toDictionary() }
      result(list)

    case "clearAllPendingExpenses":
      let ids = PendingExpenseStore.shared.allExpenses().map(\.id)
      PendingExpenseStore.shared.removeAll()
      DetectedExpenseNotificationManager.shared.removeNotifications(for: ids)
      result(nil)

    case "openShortcutsApp":
      guard let url = URL(string: "shortcuts://") else {
        result(false)
        return
      }
      DispatchQueue.main.async {
        let application = UIApplication.shared
        guard application.canOpenURL(url) else {
          result(false)
          return
        }
        application.open(url, options: [:]) { opened in
          result(opened)
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
