import 'package:flutter/foundation.dart';

/// Origen desde el que se detectó o registró un gasto.
enum ExpenseSource {
  applePay('apple_pay'),
  androidNotification('android_notification'),
  manual('manual');

  const ExpenseSource(this.value);

  final String value;

  static ExpenseSource fromValue(String value) {
    return ExpenseSource.values.firstWhere(
      (source) => source.value == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Valor de ExpenseSource no válido',
      ),
    );
  }
}

/// Estado agregado de cobro de un gasto compartido.
enum ExpenseStatus {
  pending('pending'),
  partial('partial'),
  settled('settled');

  const ExpenseStatus(this.value);

  final String value;

  static ExpenseStatus fromValue(String value) {
    return ExpenseStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Valor de ExpenseStatus no válido',
      ),
    );
  }
}

/// Cabecera de un pago compartido realizado por el usuario.
@immutable
class Expense {
  const Expense({
    required this.id,
    required this.merchant,
    required this.totalAmount,
    required this.source,
    required this.paidAt,
    this.status = ExpenseStatus.pending,
  });

  /// Identificador único (UUID v4).
  final String id;

  /// Comercio o concepto del pago (ej. "Mercadona", "Restaurante").
  final String merchant;

  /// Importe total abonado.
  final double totalAmount;

  /// Fuente de captura del gasto.
  final ExpenseSource source;

  /// Fecha y hora en la que se realizó el pago.
  final DateTime paidAt;

  /// Estado global de liquidación de sus divisiones.
  final ExpenseStatus status;

  Expense copyWith({
    String? id,
    String? merchant,
    double? totalAmount,
    ExpenseSource? source,
    DateTime? paidAt,
    ExpenseStatus? status,
  }) {
    return Expense(
      id: id ?? this.id,
      merchant: merchant ?? this.merchant,
      totalAmount: totalAmount ?? this.totalAmount,
      source: source ?? this.source,
      paidAt: paidAt ?? this.paidAt,
      status: status ?? this.status,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Expense &&
        other.id == id &&
        other.merchant == merchant &&
        other.totalAmount == totalAmount &&
        other.source == source &&
        other.paidAt == paidAt &&
        other.status == status;
  }

  @override
  int get hashCode => Object.hash(
        id,
        merchant,
        totalAmount,
        source,
        paidAt,
        status,
      );

  @override
  String toString() {
    return 'Expense(id: $id, merchant: $merchant, totalAmount: $totalAmount, '
        'source: ${source.value}, paidAt: ${paidAt.toIso8601String()}, '
        'status: ${status.value})';
  }
}
