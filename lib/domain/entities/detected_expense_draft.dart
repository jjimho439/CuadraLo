import 'package:flutter/foundation.dart';

import 'expense.dart';

/// Borrador temporal de un pago detectado desde un sensor nativo (Apple Pay o
/// notificación de Android) antes de confirmarlo y guardarlo en SQLite.
@immutable
class DetectedExpenseDraft {
  const DetectedExpenseDraft({
    required this.id,
    required this.merchant,
    required this.amount,
    required this.source,
    required this.detectedAt,
    this.currencyCode = 'EUR',
  });

  /// Identificador único del borrador temporal en el almacén nativo.
  final String id;

  /// Comercio o establecimiento detectado.
  final String merchant;

  /// Importe total del pago detectado.
  final double amount;

  /// Código de divisa ISO-4217 (por defecto `EUR`).
  final String currencyCode;

  /// Origen de la detección (`apple_pay`, `android_notification`, etc.).
  final ExpenseSource source;

  /// Fecha y hora en que se detectó la transacción.
  final DateTime detectedAt;

  /// Símbolo de divisa legible para la interfaz en español.
  String get currencySymbol {
    switch (currencyCode.toUpperCase()) {
      case 'EUR':
        return '€';
      case 'USD':
        return '\$';
      case 'GBP':
        return '£';
      default:
        return currencyCode.toUpperCase();
    }
  }

  /// Importe formateado al estilo español (p. ej. `14,50 €`).
  String get formattedAmount {
    final numeric = amount.toStringAsFixed(2).replaceAll('.', ',');
    return '$numeric $currencySymbol';
  }

  DetectedExpenseDraft copyWith({
    String? id,
    String? merchant,
    double? amount,
    String? currencyCode,
    ExpenseSource? source,
    DateTime? detectedAt,
  }) {
    return DetectedExpenseDraft(
      id: id ?? this.id,
      merchant: merchant ?? this.merchant,
      amount: amount ?? this.amount,
      currencyCode: currencyCode ?? this.currencyCode,
      source: source ?? this.source,
      detectedAt: detectedAt ?? this.detectedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DetectedExpenseDraft &&
        other.id == id &&
        other.merchant == merchant &&
        other.amount == amount &&
        other.currencyCode == currencyCode &&
        other.source == source &&
        other.detectedAt == detectedAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        merchant,
        amount,
        currencyCode,
        source,
        detectedAt,
      );

  @override
  String toString() {
    return 'DetectedExpenseDraft(id: $id, merchant: $merchant, '
        'amount: $amount, currencyCode: $currencyCode, '
        'source: ${source.value}, detectedAt: ${detectedAt.toIso8601String()})';
  }
}
