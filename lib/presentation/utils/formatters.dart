import 'package:material_ui/material_ui.dart';

import '../../domain/entities/expense.dart';
import '../../domain/entities/expense_split.dart';

/// Utilidades de formato, parseo y etiquetas en español para la UI de CuadraLo.
abstract final class SpanishFormatters {
  /// Formatea un importe en euros al estilo español (p. ej. `14,50 €`).
  static String formatCurrency(double amount, {String symbol = '€'}) {
    final normalized = amount.abs() < 0.005 ? 0.0 : amount;
    final numeric = normalized.toStringAsFixed(2).replaceAll('.', ',');
    return '$numeric $symbol';
  }

  /// Formatea un número para campos editables con coma decimal (p. ej. `14,50`).
  static String formatEditableAmount(double amount) {
    return amount.toStringAsFixed(2).replaceAll('.', ',');
  }

  /// Parsea un importe escrito por el usuario aceptando coma o punto decimal.
  static double? parseAmount(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll('€', '')
        .replaceAll(' ', '')
        .replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  /// Formatea una fecha como `DD/MM/AAAA`.
  static String formatDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year}';
  }

  /// Formatea fecha y hora como `DD/MM/AAAA · HH:MM`.
  static String formatDateTime(DateTime date) {
    final local = date.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${formatDate(local)} · $hour:$minute';
  }

  /// Formatea el tiempo transcurrido en español (p. ej. `Hace 5 min`, `Hace 2 h`, `Hace 1 día`).
  static String formatRelativeTime(DateTime date, {DateTime? now}) {
    final reference = (now ?? DateTime.now()).toLocal();
    final local = date.toLocal();
    final diff = reference.difference(local);

    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Hace un momento';
    }
    if (diff.inMinutes < 60) {
      return 'Hace ${diff.inMinutes} min';
    }
    if (diff.inHours < 24) {
      return 'Hace ${diff.inHours} h';
    }
    final days = diff.inDays;
    return days == 1 ? 'Hace 1 día' : 'Hace $days días';
  }

  /// Devuelve las iniciales (1 o 2 letras) de un nombre para avatares.
  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts[1].substring(0, 1)}'
        .toUpperCase();
  }

  /// Etiqueta legible en español del método de liquidación.
  static String paymentMethodLabel(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.bizum:
        return 'Bizum';
      case PaymentMethod.cash:
        return 'Efectivo';
      case PaymentMethod.transfer:
        return 'Transferencia';
      case PaymentMethod.other:
        return 'Otro';
    }
  }

  /// Icono representativo de cada método de liquidación.
  static IconData paymentMethodIcon(PaymentMethod method) {
    switch (method) {
      case PaymentMethod.bizum:
        return Icons.phone_android_outlined;
      case PaymentMethod.cash:
        return Icons.payments_outlined;
      case PaymentMethod.transfer:
        return Icons.account_balance_outlined;
      case PaymentMethod.other:
        return Icons.more_horiz;
    }
  }

  /// Etiqueta legible en español del origen de captura del gasto.
  static String expenseSourceLabel(ExpenseSource source) {
    switch (source) {
      case ExpenseSource.applePay:
        return 'Apple Pay';
      case ExpenseSource.androidNotification:
        return 'Notificación Android';
      case ExpenseSource.manual:
        return 'Manual';
    }
  }

  /// Etiqueta legible en español del estado global de cobro de un gasto.
  static String expenseStatusLabel(ExpenseStatus status) {
    switch (status) {
      case ExpenseStatus.pending:
        return 'Pendiente';
      case ExpenseStatus.partial:
        return 'Parcial';
      case ExpenseStatus.settled:
        return 'Saldado';
    }
  }

  /// Texto de progreso de cobro para la vista por gastos (p. ej. `2 de 3 han pagado`).
  static String paymentProgressLabel({
    required int paidCount,
    required int totalCount,
  }) {
    if (totalCount == 1) {
      return paidCount == 1 ? '1 de 1 ha pagado' : '0 de 1 ha pagado';
    }
    return '$paidCount de $totalCount han pagado';
  }
}
