import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/expense.dart';
import '../../domain/entities/expense_split.dart';
import '../../domain/repositories/expense_repository.dart';
import '../datasources/local/database_helper.dart';
import '../mappers/expense_mapper.dart';
import '../mappers/expense_split_mapper.dart';

/// Implementación local sobre SQLite de [ExpenseRepository].
class SqliteExpenseRepository implements ExpenseRepository {
  SqliteExpenseRepository(
    this._databaseHelper, {
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final DatabaseHelper _databaseHelper;
  final Uuid _uuid;

  @override
  Future<List<Expense>> getAllExpenses() async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.expensesTable,
      orderBy: '${ExpensesColumns.paidAt} DESC',
    );
    return rows.map(ExpenseMapper.fromMap).toList();
  }

  @override
  Future<Expense?> getExpenseById(String id) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.expensesTable,
      where: '${ExpensesColumns.id} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ExpenseMapper.fromMap(rows.first);
  }

  @override
  Future<Expense> createExpenseWithSplits(
    Expense expense,
    List<ExpenseSplit> splits,
  ) async {
    final db = await _databaseHelper.database;
    final expenseId = expense.id.isEmpty ? _uuid.v4() : expense.id;
    final normalizedSplits = splits.map((split) {
      return split.copyWith(
        id: split.id.isEmpty ? _uuid.v4() : split.id,
        expenseId: expenseId,
      );
    }).toList();

    final derivedStatus = normalizedSplits.isEmpty
        ? expense.status
        : _deriveExpenseStatus(normalizedSplits);

    final expenseToPersist = expense.copyWith(
      id: expenseId,
      status: derivedStatus,
    );

    await db.transaction((txn) async {
      await txn.insert(
        DatabaseSchema.expensesTable,
        ExpenseMapper.toMap(expenseToPersist),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );

      for (final split in normalizedSplits) {
        await txn.insert(
          DatabaseSchema.expenseSplitsTable,
          ExpenseSplitMapper.toMap(split),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });

    return expenseToPersist;
  }

  @override
  Future<Expense> updateExpense(Expense expense) async {
    final db = await _databaseHelper.database;
    final updatedRows = await db.update(
      DatabaseSchema.expensesTable,
      ExpenseMapper.toMap(expense),
      where: '${ExpensesColumns.id} = ?',
      whereArgs: [expense.id],
    );
    if (updatedRows == 0) {
      throw StateError('No existe ningún gasto con id ${expense.id}');
    }
    return expense;
  }

  @override
  Future<void> deleteExpense(String id) async {
    final db = await _databaseHelper.database;
    await db.delete(
      DatabaseSchema.expensesTable,
      where: '${ExpensesColumns.id} = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<List<ExpenseSplit>> getSplitsByExpenseId(String expenseId) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.expenseSplitsTable,
      where: '${ExpenseSplitsColumns.expenseId} = ?',
      whereArgs: [expenseId],
    );
    return rows.map(ExpenseSplitMapper.fromMap).toList();
  }

  @override
  Future<List<ExpenseSplit>> getSplitsByContactId(
    String contactId, {
    SplitStatus? status,
  }) async {
    final db = await _databaseHelper.database;
    final whereClauses = <String>['${ExpenseSplitsColumns.contactId} = ?'];
    final whereArgs = <Object?>[contactId];

    if (status != null) {
      whereClauses.add('${ExpenseSplitsColumns.status} = ?');
      whereArgs.add(status.value);
    }

    final rows = await db.query(
      DatabaseSchema.expenseSplitsTable,
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
    );
    return rows.map(ExpenseSplitMapper.fromMap).toList();
  }

  @override
  Future<ExpenseSplit?> getSplitById(String splitId) async {
    final db = await _databaseHelper.database;
    final rows = await db.query(
      DatabaseSchema.expenseSplitsTable,
      where: '${ExpenseSplitsColumns.id} = ?',
      whereArgs: [splitId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ExpenseSplitMapper.fromMap(rows.first);
  }

  @override
  Future<ExpenseSplit> settleSplit({
    required String splitId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  }) async {
    final db = await _databaseHelper.database;
    final effectiveSettledAt = settledAt ?? DateTime.now();

    return db.transaction((txn) async {
      final rows = await txn.query(
        DatabaseSchema.expenseSplitsTable,
        where: '${ExpenseSplitsColumns.id} = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('No existe ninguna división con id $splitId');
      }

      final currentSplit = ExpenseSplitMapper.fromMap(rows.first);
      final settledSplit = currentSplit.copyWith(
        status: SplitStatus.paid,
        settledAt: effectiveSettledAt,
        paymentMethod: paymentMethod,
      );

      await txn.update(
        DatabaseSchema.expenseSplitsTable,
        ExpenseSplitMapper.toMap(settledSplit),
        where: '${ExpenseSplitsColumns.id} = ?',
        whereArgs: [splitId],
      );

      await _recalculateExpenseStatus(txn, settledSplit.expenseId);
      return settledSplit;
    });
  }

  @override
  Future<ExpenseSplit> revertSplitSettlement(String splitId) async {
    final db = await _databaseHelper.database;

    return db.transaction((txn) async {
      final rows = await txn.query(
        DatabaseSchema.expenseSplitsTable,
        where: '${ExpenseSplitsColumns.id} = ?',
        whereArgs: [splitId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('No existe ninguna división con id $splitId');
      }

      final currentSplit = ExpenseSplitMapper.fromMap(rows.first);
      final revertedSplit = currentSplit.copyWith(
        status: SplitStatus.pending,
        settledAt: null,
        paymentMethod: null,
      );

      await txn.update(
        DatabaseSchema.expenseSplitsTable,
        ExpenseSplitMapper.toMap(revertedSplit),
        where: '${ExpenseSplitsColumns.id} = ?',
        whereArgs: [splitId],
      );

      await _recalculateExpenseStatus(txn, revertedSplit.expenseId);
      return revertedSplit;
    });
  }

  @override
  Future<void> settleAllPendingSplitsForContact({
    required String contactId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  }) async {
    final db = await _databaseHelper.database;
    final effectiveSettledAt = settledAt ?? DateTime.now();

    await db.transaction((txn) async {
      final pendingRows = await txn.query(
        DatabaseSchema.expenseSplitsTable,
        columns: [ExpenseSplitsColumns.expenseId],
        where: '${ExpenseSplitsColumns.contactId} = ? '
            'AND ${ExpenseSplitsColumns.status} = ?',
        whereArgs: [contactId, SplitStatus.pending.value],
      );

      if (pendingRows.isEmpty) return;

      final affectedExpenseIds = pendingRows
          .map((row) => row[ExpenseSplitsColumns.expenseId]! as String)
          .toSet();

      await txn.update(
        DatabaseSchema.expenseSplitsTable,
        <String, Object?>{
          ExpenseSplitsColumns.status: SplitStatus.paid.value,
          ExpenseSplitsColumns.settledAt: effectiveSettledAt.toIso8601String(),
          ExpenseSplitsColumns.paymentMethod: paymentMethod.value,
        },
        where: '${ExpenseSplitsColumns.contactId} = ? '
            'AND ${ExpenseSplitsColumns.status} = ?',
        whereArgs: [contactId, SplitStatus.pending.value],
      );

      for (final expenseId in affectedExpenseIds) {
        await _recalculateExpenseStatus(txn, expenseId);
      }
    });
  }

  @override
  Future<Map<String, double>> getTotalPendingByContact() async {
    final db = await _databaseHelper.database;
    final rows = await db.rawQuery(
      '''
      SELECT ${ExpenseSplitsColumns.contactId},
             SUM(${ExpenseSplitsColumns.amountOwed}) AS total_pending
      FROM ${DatabaseSchema.expenseSplitsTable}
      WHERE ${ExpenseSplitsColumns.status} = ?
      GROUP BY ${ExpenseSplitsColumns.contactId}
      ''',
      [SplitStatus.pending.value],
    );

    return <String, double>{
      for (final row in rows)
        row[ExpenseSplitsColumns.contactId]! as String:
            (row['total_pending']! as num).toDouble(),
    };
  }

  Future<void> _recalculateExpenseStatus(
    Transaction txn,
    String expenseId,
  ) async {
    final splitRows = await txn.query(
      DatabaseSchema.expenseSplitsTable,
      where: '${ExpenseSplitsColumns.expenseId} = ?',
      whereArgs: [expenseId],
    );

    if (splitRows.isEmpty) return;

    final splits = splitRows.map(ExpenseSplitMapper.fromMap).toList();
    final newStatus = _deriveExpenseStatus(splits);

    await txn.update(
      DatabaseSchema.expensesTable,
      <String, Object?>{ExpensesColumns.status: newStatus.value},
      where: '${ExpensesColumns.id} = ?',
      whereArgs: [expenseId],
    );
  }

  ExpenseStatus _deriveExpenseStatus(List<ExpenseSplit> splits) {
    final paidCount = splits.where((split) => split.isPaid).length;
    if (paidCount == 0) {
      return ExpenseStatus.pending;
    }
    if (paidCount == splits.length) {
      return ExpenseStatus.settled;
    }
    return ExpenseStatus.partial;
  }
}
