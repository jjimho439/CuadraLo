import Foundation
import UserNotifications

/// Gestiona la categoría interactiva y el envío de notificaciones locales nativas
/// cuando se detecta un pago con Apple Pay en segundo plano.
final class DetectedExpenseNotificationManager {
  static let shared = DetectedExpenseNotificationManager()

  static let categoryIdentifier = "CUADRALO_DETECTED_EXPENSE"
  static let splitActionIdentifier = "CUADRALO_ACTION_SPLIT"
  static let ignoreActionIdentifier = "CUADRALO_ACTION_IGNORE"
  static let pendingExpenseIdUserInfoKey = "cuadralo_pending_expense_id"
  static let deepLinkUserInfoKey = "cuadralo_deep_link"

  private let center: UNUserNotificationCenter

  init(center: UNUserNotificationCenter = .current()) {
    self.center = center
  }

  /// Registra la categoría interactiva de CuadraLo preservando las categorías
  /// existentes de otros plugins (como `flutter_local_notifications`).
  func registerCategories() {
    let category = buildCategory()
    center.getNotificationCategories { [weak self] existingCategories in
      var updatedCategories = existingCategories.filter {
        $0.identifier != Self.categoryIdentifier
      }
      updatedCategories.insert(category)
      self?.center.setNotificationCategories(updatedCategories)
    }
  }

  /// Registra la categoría de forma asíncrona antes de programar una notificación.
  func registerCategoriesAsync() async {
    let category = buildCategory()
    let existingCategories = await center.notificationCategories()
    var updatedCategories = existingCategories.filter {
      $0.identifier != Self.categoryIdentifier
    }
    updatedCategories.insert(category)
    center.setNotificationCategories(updatedCategories)
  }

  /// Construye la solicitud de notificación usando el `id` del borrador como
  /// `identifier` para sobrescribir la notificación previa en caso de reintento.
  func makeNotificationRequest(for expense: PendingDetectedExpense) -> UNNotificationRequest {
    let formattedAmount = Self.formatAmount(
      expense.amount,
      currencyCode: expense.currencyCode
    )
    let deepLink = expense.deepLinkURL?.absoluteString ?? "cuadralo://split?id=\(expense.id)"

    let content = UNMutableNotificationContent()
    content.title = "Gasto detectado"
    content.body =
      "Se ha detectado un gasto de \(formattedAmount) en \(expense.merchant). "
      + "¿Deseas registrarlo como pago compartido?"
    content.sound = .default
    content.categoryIdentifier = Self.categoryIdentifier
    content.userInfo = [
      Self.pendingExpenseIdUserInfoKey: expense.id,
      Self.deepLinkUserInfoKey: deepLink,
    ]

    return UNNotificationRequest(
      identifier: expense.id,
      content: content,
      trigger: nil
    )
  }

  /// Programa una notificación local interactiva inmediata con los datos del pago.
  func scheduleNotification(for expense: PendingDetectedExpense) async throws {
    await registerCategoriesAsync()

    let request = makeNotificationRequest(for: expense)
    try await center.add(request)
  }

  /// Elimina del centro de notificaciones la notificación asociada a un borrador.
  func removeNotification(for expenseId: String) {
    center.removePendingNotificationRequests(withIdentifiers: [expenseId])
    center.removeDeliveredNotifications(withIdentifiers: [expenseId])
  }

  /// Elimina del centro de notificaciones las notificaciones asociadas a varios borradores.
  func removeNotifications(for expenseIds: [String]) {
    guard !expenseIds.isEmpty else { return }
    center.removePendingNotificationRequests(withIdentifiers: expenseIds)
    center.removeDeliveredNotifications(withIdentifiers: expenseIds)
  }

  private func buildCategory() -> UNNotificationCategory {
    let splitAction = UNNotificationAction(
      identifier: Self.splitActionIdentifier,
      title: "Dividir gasto",
      options: [.foreground]
    )
    let ignoreAction = UNNotificationAction(
      identifier: Self.ignoreActionIdentifier,
      title: "Ignorar",
      options: [.destructive]
    )

    return UNNotificationCategory(
      identifier: Self.categoryIdentifier,
      actions: [splitAction, ignoreAction],
      intentIdentifiers: [],
      options: [.customDismissAction]
    )
  }

  static func formatAmount(_ amount: Double, currencyCode: String) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "es_ES")
    formatter.numberStyle = .currency
    formatter.currencyCode = currencyCode
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = 2

    if let formatted = formatter.string(from: NSNumber(value: amount)) {
      return formatted
    }

    let fallback = String(format: "%.2f", amount).replacingOccurrences(of: ".", with: ",")
    let symbol = currencyCode == "EUR" ? "€" : currencyCode
    return "\(fallback) \(symbol)"
  }
}
