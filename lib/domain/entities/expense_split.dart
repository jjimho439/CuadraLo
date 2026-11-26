import 'package:flutter/foundation.dart';

const _unset = Object();

/// Estado de pago de una deuda individual dentro de un gasto compartido.
enum SplitStatus {
  pending('pending'),
  paid('paid');

  const SplitStatus(this.value);

  final String value;

  static SplitStatus fromValue(String value) {
    return SplitStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Valor de SplitStatus no válido',
      ),
    );
  }
}

/// Método con el que un contacto liquidó su deuda.
enum PaymentMethod {
  bizum('bizum'),
  cash('cash'),
  transfer('transfer'),
  other('other');

  const PaymentMethod(this.value);

  final String value;

  static PaymentMethod fromValue(String value) {
    return PaymentMethod.values.firstWhere(
      (method) => method.value == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Valor de PaymentMethod no válido',
      ),
    );
  }
}

/// Representa la deuda individual de un [Contact] respecto a un [Expense].
@immutable
class ExpenseSplit {
  const ExpenseSplit({
    required this.id,
    required this.expenseId,
    required this.contactId,
    required this.amountOwed,
    this.status = SplitStatus.pending,
    this.settledAt,
    this.paymentMethod,
  });

  /// Identificador único (UUID v4).
  final String id;

  /// Identificador del gasto padre (`expenses.id`).
  final String expenseId;

  /// Identificador del contacto deudor (`contacts.id`).
  final String contactId;

  /// Cantidad adeudada por el contacto en este gasto.
  final double amountOwed;

  /// Estado actual de la deuda (`pending` o `paid`).
  final SplitStatus status;

  /// Fecha y hora en que el contacto saldó la deuda.
  final DateTime? settledAt;

  /// Método de pago utilizado para saldar la deuda.
  final PaymentMethod? paymentMethod;

  bool get isPaid => status == SplitStatus.paid;

  bool get isPending => status == SplitStatus.pending;

  ExpenseSplit copyWith({
    String? id,
    String? expenseId,
    String? contactId,
    double? amountOwed,
    SplitStatus? status,
    Object? settledAt = _unset,
    Object? paymentMethod = _unset,
  }) {
    return ExpenseSplit(
      id: id ?? this.id,
      expenseId: expenseId ?? this.expenseId,
      contactId: contactId ?? this.contactId,
      amountOwed: amountOwed ?? this.amountOwed,
      status: status ?? this.status,
      settledAt: identical(settledAt, _unset)
          ? this.settledAt
          : settledAt as DateTime?,
      paymentMethod: identical(paymentMethod, _unset)
          ? this.paymentMethod
          : paymentMethod as PaymentMethod?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ExpenseSplit &&
        other.id == id &&
        other.expenseId == expenseId &&
        other.contactId == contactId &&
        other.amountOwed == amountOwed &&
        other.status == status &&
        other.settledAt == settledAt &&
        other.paymentMethod == paymentMethod;
  }

  @override
  int get hashCode => Object.hash(
        id,
        expenseId,
        contactId,
        amountOwed,
        status,
        settledAt,
        paymentMethod,
      );

  @override
  String toString() {
    return 'ExpenseSplit(id: $id, expenseId: $expenseId, '
        'contactId: $contactId, amountOwed: $amountOwed, '
        'status: ${status.value}, settledAt: ${settledAt?.toIso8601String()}, '
        'paymentMethod: ${paymentMethod?.value})';
  }
}
