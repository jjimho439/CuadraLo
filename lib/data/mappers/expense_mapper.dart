import '../../domain/entities/expense.dart';
import '../datasources/local/database_helper.dart';

/// Convierte entidades [Expense] entre el dominio y filas de SQLite.
abstract final class ExpenseMapper {
  static Expense fromMap(Map<String, Object?> map) {
    return Expense(
      id: map[ExpensesColumns.id]! as String,
      merchant: map[ExpensesColumns.merchant]! as String,
      totalAmount: (map[ExpensesColumns.totalAmount]! as num).toDouble(),
      source: ExpenseSource.fromValue(map[ExpensesColumns.source]! as String),
      paidAt: DateTime.parse(map[ExpensesColumns.paidAt]! as String),
      status: ExpenseStatus.fromValue(map[ExpensesColumns.status]! as String),
    );
  }

  static Map<String, Object?> toMap(Expense expense) {
    return <String, Object?>{
      ExpensesColumns.id: expense.id,
      ExpensesColumns.merchant: expense.merchant,
      ExpensesColumns.totalAmount: expense.totalAmount,
      ExpensesColumns.source: expense.source.value,
      ExpensesColumns.paidAt: expense.paidAt.toIso8601String(),
      ExpensesColumns.status: expense.status.value,
    };
  }
}
