import '../entities/expense.dart';
import '../entities/expense_split.dart';

/// Contrato desacoplado para la gestión de gastos compartidos y sus divisiones.
///
/// Toda operación que modifique el estado de una división debe mantener
/// sincronizado el [ExpenseStatus] de la cabecera del gasto.
abstract interface class ExpenseRepository {
  /// Devuelve todos los gastos ordenados cronológicamente (más recientes primero).
  Future<List<Expense>> getAllExpenses();

  /// Busca la cabecera de un gasto por su identificador (UUID v4).
  Future<Expense?> getExpenseById(String id);

  /// Crea un gasto junto con sus divisiones de forma atómica.
  Future<Expense> createExpenseWithSplits(
    Expense expense,
    List<ExpenseSplit> splits,
  );

  /// Actualiza los datos editables de un gasto existente.
  Future<Expense> updateExpense(Expense expense);

  /// Elimina un gasto y todas sus divisiones asociadas.
  Future<void> deleteExpense(String id);

  /// Devuelve todas las divisiones asociadas a un gasto concreto.
  Future<List<ExpenseSplit>> getSplitsByExpenseId(String expenseId);

  /// Devuelve las divisiones de un contacto concreto, filtrables por [status].
  Future<List<ExpenseSplit>> getSplitsByContactId(
    String contactId, {
    SplitStatus? status,
  });

  /// Busca una división individual por su identificador (UUID v4).
  Future<ExpenseSplit?> getSplitById(String splitId);

  /// Marca una división como pagada y recalcula el estado del gasto padre.
  Future<ExpenseSplit> settleSplit({
    required String splitId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  });

  /// Revierte una división pagada a pendiente y recalcula el estado del gasto padre.
  Future<ExpenseSplit> revertSplitSettlement(String splitId);

  /// Liquida todas las divisiones pendientes de un contacto de una vez
  /// y recalcula el estado de todos los gastos afectados.
  Future<void> settleAllPendingSplitsForContact({
    required String contactId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  });

  /// Devuelve un mapa `contactId -> importePendienteTotal` agrupado por deudor.
  Future<Map<String, double>> getTotalPendingByContact();
}
