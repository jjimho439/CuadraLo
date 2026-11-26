import '../../domain/entities/expense_split.dart';
import '../datasources/local/database_helper.dart';

/// Convierte entidades [ExpenseSplit] entre el dominio y filas de SQLite.
abstract final class ExpenseSplitMapper {
  static ExpenseSplit fromMap(Map<String, Object?> map) {
    final settledAtRaw = map[ExpenseSplitsColumns.settledAt] as String?;
    final paymentMethodRaw =
        map[ExpenseSplitsColumns.paymentMethod] as String?;

    return ExpenseSplit(
      id: map[ExpenseSplitsColumns.id]! as String,
      expenseId: map[ExpenseSplitsColumns.expenseId]! as String,
      contactId: map[ExpenseSplitsColumns.contactId]! as String,
      amountOwed: (map[ExpenseSplitsColumns.amountOwed]! as num).toDouble(),
      status: SplitStatus.fromValue(
        map[ExpenseSplitsColumns.status]! as String,
      ),
      settledAt: settledAtRaw != null ? DateTime.parse(settledAtRaw) : null,
      paymentMethod: paymentMethodRaw != null
          ? PaymentMethod.fromValue(paymentMethodRaw)
          : null,
    );
  }

  static Map<String, Object?> toMap(ExpenseSplit split) {
    return <String, Object?>{
      ExpenseSplitsColumns.id: split.id,
      ExpenseSplitsColumns.expenseId: split.expenseId,
      ExpenseSplitsColumns.contactId: split.contactId,
      ExpenseSplitsColumns.amountOwed: split.amountOwed,
      ExpenseSplitsColumns.status: split.status.value,
      ExpenseSplitsColumns.settledAt: split.settledAt?.toIso8601String(),
      ExpenseSplitsColumns.paymentMethod: split.paymentMethod?.value,
    };
  }
}
