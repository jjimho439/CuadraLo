import 'package:cuadralo/data/data.dart';
import 'package:cuadralo/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late DatabaseHelper dbHelper;
  late ContactRepository contactRepository;
  late ExpenseRepository expenseRepository;
  late Contact ana;
  late Contact luis;

  setUp(() async {
    dbHelper = DatabaseHelper(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contactRepository = SqliteContactRepository(dbHelper);
    expenseRepository = SqliteExpenseRepository(dbHelper);

    ana = await contactRepository.createContact(
      const Contact(
        id: '',
        displayName: 'Ana López',
        phoneNumber: '+34600111222',
        isManual: false,
      ),
    );
    luis = await contactRepository.createContact(
      const Contact(
        id: '',
        displayName: 'Luis Invitado',
        isManual: true,
      ),
    );
  });

  tearDown(() async {
    await dbHelper.close();
  });

  test('creates expense with splits atomically and updates status on settlement',
      () async {
    final paidAt = DateTime.utc(2026, 11, 26, 14, 0);
    final expense = await expenseRepository.createExpenseWithSplits(
      Expense(
        id: '',
        merchant: 'Restaurante La Plaza',
        totalAmount: 60.0,
        source: ExpenseSource.applePay,
        paidAt: paidAt,
      ),
      [
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: ana.id,
          amountOwed: 20.0,
        ),
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: luis.id,
          amountOwed: 20.0,
        ),
      ],
    );

    expect(expense.id, isNotEmpty);
    expect(expense.status, ExpenseStatus.pending);

    final splits = await expenseRepository.getSplitsByExpenseId(expense.id);
    expect(splits, hasLength(2));
    expect(splits.every((s) => s.expenseId == expense.id), isTrue);

    final anaSplit = splits.firstWhere((s) => s.contactId == ana.id);
    final luisSplit = splits.firstWhere((s) => s.contactId == luis.id);

    final settledAna = await expenseRepository.settleSplit(
      splitId: anaSplit.id,
      paymentMethod: PaymentMethod.bizum,
      settledAt: DateTime.utc(2026, 11, 26, 16, 0),
    );
    expect(settledAna.isPaid, isTrue);
    expect(settledAna.paymentMethod, PaymentMethod.bizum);
    expect(
      (await expenseRepository.getExpenseById(expense.id))?.status,
      ExpenseStatus.partial,
    );

    await expenseRepository.settleSplit(
      splitId: luisSplit.id,
      paymentMethod: PaymentMethod.cash,
      settledAt: DateTime.utc(2026, 11, 26, 17, 0),
    );
    expect(
      (await expenseRepository.getExpenseById(expense.id))?.status,
      ExpenseStatus.settled,
    );

    final revertedLuis =
        await expenseRepository.revertSplitSettlement(luisSplit.id);
    expect(revertedLuis.isPending, isTrue);
    expect(revertedLuis.settledAt, isNull);
    expect(revertedLuis.paymentMethod, isNull);
    expect(
      (await expenseRepository.getExpenseById(expense.id))?.status,
      ExpenseStatus.partial,
    );
  });

  test('aggregates pending totals and settles all pending splits for a contact',
      () async {
    final e1 = await expenseRepository.createExpenseWithSplits(
      Expense(
        id: '',
        merchant: 'Mercadona',
        totalAmount: 30.0,
        source: ExpenseSource.manual,
        paidAt: DateTime.utc(2026, 11, 25, 10, 0),
      ),
      [
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: ana.id,
          amountOwed: 15.0,
        ),
      ],
    );

    final e2 = await expenseRepository.createExpenseWithSplits(
      Expense(
        id: '',
        merchant: 'Cine',
        totalAmount: 24.0,
        source: ExpenseSource.androidNotification,
        paidAt: DateTime.utc(2026, 11, 26, 20, 0),
      ),
      [
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: ana.id,
          amountOwed: 12.0,
        ),
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: luis.id,
          amountOwed: 12.0,
        ),
      ],
    );

    final allExpenses = await expenseRepository.getAllExpenses();
    expect(allExpenses.map((e) => e.id).toList(), [e2.id, e1.id]);

    final pendingTotals = await expenseRepository.getTotalPendingByContact();
    expect(pendingTotals[ana.id], closeTo(27.0, 0.001));
    expect(pendingTotals[luis.id], closeTo(12.0, 0.001));

    await expenseRepository.settleAllPendingSplitsForContact(
      contactId: ana.id,
      paymentMethod: PaymentMethod.transfer,
      settledAt: DateTime.utc(2026, 11, 27, 9, 0),
    );

    final pendingAfter = await expenseRepository.getTotalPendingByContact();
    expect(pendingAfter.containsKey(ana.id), isFalse);
    expect(pendingAfter[luis.id], closeTo(12.0, 0.001));

    expect(
      (await expenseRepository.getExpenseById(e1.id))?.status,
      ExpenseStatus.settled,
    );
    expect(
      (await expenseRepository.getExpenseById(e2.id))?.status,
      ExpenseStatus.partial,
    );
  });

  test('cascades split deletion when deleting an expense', () async {
    final expense = await expenseRepository.createExpenseWithSplits(
      Expense(
        id: '',
        merchant: 'Cafetería',
        totalAmount: 10.0,
        source: ExpenseSource.manual,
        paidAt: DateTime.utc(2026, 11, 26, 9, 0),
      ),
      [
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: ana.id,
          amountOwed: 5.0,
        ),
      ],
    );

    await expenseRepository.deleteExpense(expense.id);

    expect(await expenseRepository.getExpenseById(expense.id), isNull);
    expect(await expenseRepository.getSplitsByExpenseId(expense.id), isEmpty);
  });
}
