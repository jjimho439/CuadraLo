import AppIntents
import Foundation

/// Errores localizados expuestos a Apple Atajos si faltan datos válidos en la transacción.
enum RecordDetectedExpenseError: Error, CustomLocalizedStringResourceConvertible {
  case invalidAmount

  var localizedStringResource: LocalizedStringResource {
    switch self {
    case .invalidAmount:
      return "No se pudo interpretar el importe del pago. Introduce un valor positivo (por ejemplo, 14,50 €)."
    }
  }
}

/// AppIntent conectado a la automatización personal de Cartera / Transacción en Apple Atajos.
///
/// Se ejecuta en segundo plano (`openAppWhenRun = false`), guarda el pago de forma temporal
/// y dispara una notificación local interactiva para que el usuario decida si compartirlo.
struct RecordDetectedExpenseIntent: AppIntent {
  static var title: LocalizedStringResource = "Registrar gasto detectado"

  static var description = IntentDescription(
    "Guarda temporalmente un pago realizado con Apple Pay y muestra una notificación interactiva para dividirlo en CuadraLo."
  )

  static var openAppWhenRun: Bool = false

  @Parameter(
    title: "Importe",
    description: "Importe de la transacción de Apple Pay (por ejemplo, 14,50 € o 14.50)."
  )
  var amount: String

  @Parameter(
    title: "Comercio",
    description: "Nombre del comercio o establecimiento donde se realizó el pago."
  )
  var merchant: String

  static var parameterSummary: some ParameterSummary {
    Summary("Registrar gasto de \(\.$amount) en \(\.$merchant)")
  }

  func perform() async throws -> some IntentResult {
    guard let parsed = DetectedAmountParser.parse(amount) else {
      throw RecordDetectedExpenseError.invalidAmount
    }

    let trimmedMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
    let safeMerchant = trimmedMerchant.isEmpty ? "Comercio desconocido" : trimmedMerchant

    let pendingExpense = PendingDetectedExpense(
      merchant: safeMerchant,
      amount: parsed.amount,
      currencyCode: parsed.currencyCode,
      source: "apple_pay"
    )

    let persistedExpense = PendingExpenseStore.shared.save(pendingExpense)
    try await DetectedExpenseNotificationManager.shared.scheduleNotification(for: persistedExpense)

    return .result()
  }
}

/// Expone los atajos principales de CuadraLo para facilitar su descubrimiento en Apple Atajos.
struct CuadraLoShortcutsProvider: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: RecordDetectedExpenseIntent(),
      phrases: [
        "Registrar gasto en \(.applicationName)",
        "Registrar pago en \(.applicationName)",
      ],
      shortTitle: "Registrar gasto",
      systemImageName: "eurosign.circle"
    )
  }
}
