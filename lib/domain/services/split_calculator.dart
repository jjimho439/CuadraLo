import 'package:flutter/foundation.dart';

/// Modos de reparto soportados al dividir un gasto compartido.
enum SplitMode {
  equal,
  exact,
}

/// Resultado de validar los importes asignados a los deudores de un gasto.
@immutable
class SplitValidationResult {
  const SplitValidationResult({
    required this.isValid,
    required this.assignedTotal,
    required this.remainingAmount,
    this.errorMessage,
  });

  final bool isValid;
  final double assignedTotal;
  final double remainingAmount;
  final String? errorMessage;
}

/// Motor puro de cálculo y validación de divisiones de gastos compartidos.
///
/// Opera en céntimos enteros para evitar errores de precisión de punto flotante.
abstract final class SplitCalculator {
  /// Convierte un importe en euros a céntimos redondeados.
  static int toCents(double amount) => (amount * 100).round();

  /// Convierte céntimos enteros a euros con dos decimales.
  static double fromCents(int cents) => cents / 100.0;

  /// Calcula la cuota que debe cada uno de los [debtorCount] deudores en modo
  /// a partes iguales.
  ///
  /// Cuando [includePayer] es `true`, divide entre `debtorCount + 1` personas
  /// y devuelve únicamente las [debtorCount] cuotas de los deudores (el usuario
  /// pagador nunca genera fila de deuda consigo mismo).
  ///
  /// Cuando [includePayer] es `false`, reparte el 100 % del [totalAmount]
  /// entre los [debtorCount] deudores ajustando los céntimos sobrantes para que
  /// la suma coincida exactamente con [totalAmount].
  static List<double> calculateEqualShares({
    required double totalAmount,
    required int debtorCount,
    bool includePayer = true,
  }) {
    if (debtorCount <= 0 || !totalAmount.isFinite || totalAmount <= 0) {
      return const [];
    }

    final totalCents = toCents(totalAmount);
    if (totalCents <= 0) {
      return const [];
    }

    if (includePayer) {
      final participants = debtorCount + 1;
      var shareCents = (totalCents / participants).round();
      if (shareCents * debtorCount > totalCents) {
        shareCents = totalCents ~/ participants;
      }
      final share = fromCents(shareCents);
      return List<double>.filled(debtorCount, share);
    }

    final baseCents = totalCents ~/ debtorCount;
    final remainder = totalCents % debtorCount;
    return List<double>.generate(
      debtorCount,
      (index) => fromCents(baseCents + (index < remainder ? 1 : 0)),
    );
  }

  /// Valida una lista de importes exactos asignados a los deudores.
  static SplitValidationResult validateExactAmounts({
    required double totalAmount,
    required List<double?> debtorAmounts,
  }) {
    if (!totalAmount.isFinite || totalAmount <= 0) {
      return const SplitValidationResult(
        isValid: false,
        assignedTotal: 0,
        remainingAmount: 0,
        errorMessage: 'Introduce un importe total mayor que 0 €.',
      );
    }

    if (debtorAmounts.isEmpty) {
      return SplitValidationResult(
        isValid: false,
        assignedTotal: 0,
        remainingAmount: totalAmount,
        errorMessage: 'Selecciona al menos una persona para repartir el gasto.',
      );
    }

    final totalCents = toCents(totalAmount);
    var assignedCents = 0;
    var hasInvalidDebtor = false;

    for (final amount in debtorAmounts) {
      if (amount == null || !amount.isFinite || toCents(amount) <= 0) {
        hasInvalidDebtor = true;
      } else {
        assignedCents += toCents(amount);
      }
    }

    final assignedTotal = fromCents(assignedCents);
    final remainingCents = totalCents - assignedCents;
    final remainingAmount = fromCents(remainingCents);

    if (assignedCents > totalCents) {
      return SplitValidationResult(
        isValid: false,
        assignedTotal: assignedTotal,
        remainingAmount: remainingAmount,
        errorMessage:
            'La suma de importes (${_formatSpanish(assignedTotal)} €) '
            'supera el total (${_formatSpanish(totalAmount)} €).',
      );
    }

    if (hasInvalidDebtor) {
      return SplitValidationResult(
        isValid: false,
        assignedTotal: assignedTotal,
        remainingAmount: remainingAmount,
        errorMessage:
            'Todos los deudores deben tener un importe mayor que 0 €.',
      );
    }

    return SplitValidationResult(
      isValid: true,
      assignedTotal: assignedTotal,
      remainingAmount: remainingAmount,
    );
  }

  static String _formatSpanish(double value) =>
      value.toStringAsFixed(2).replaceAll('.', ',');
}
