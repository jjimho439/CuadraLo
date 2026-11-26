import 'package:cuadralo/data/data.dart';
import 'package:cuadralo/domain/domain.dart';
import 'package:cuadralo/presentation/presentation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late DatabaseHelper dbHelper;
  late ContactRepository contactRepository;
  late ExpenseRepository expenseRepository;
  late DashboardController controller;

  setUp(() async {
    dbHelper = DatabaseHelper(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    contactRepository = SqliteContactRepository(dbHelper);
    expenseRepository = SqliteExpenseRepository(dbHelper);
    controller = DashboardController(
      contactRepository: contactRepository,
      expenseRepository: expenseRepository,
    );
  });

  tearDown(() async {
    controller.dispose();
    await dbHelper.close();
  });

  test('creates shared expenses, deduplicates contacts and computes summaries',
      () async {
    final anaDevice = SelectedDebtor.fromDevice(
      deviceContactId: 'dev-ana',
      displayName: 'Ana López',
      phoneNumber: '600 111 222',
    );
    final carlosManual = SelectedDebtor.manual(
      selectionKey: 'manual:1',
      displayName: 'Carlos Invitado',
    );

    await controller.createSharedExpense(
      merchant: 'Restaurante',
      totalAmount: 60.0,
      source: ExpenseSource.manual,
      paidAt: DateTime.utc(2026, 11, 25, 21, 0),
      allocations: [
        DebtorAllocation(debtor: anaDevice, amountOwed: 20.0),
        DebtorAllocation(debtor: carlosManual, amountOwed: 20.0),
      ],
    );

    // Second expense with the same device contact must not create a duplicate.
    await controller.createSharedExpense(
      merchant: 'Mercadona',
      totalAmount: 30.0,
      source: ExpenseSource.applePay,
      paidAt: DateTime.utc(2026, 11, 26, 12, 0),
      allocations: [
        DebtorAllocation(debtor: anaDevice, amountOwed: 15.0),
      ],
    );

    final allContacts = await contactRepository.getAllContacts();
    expect(allContacts, hasLength(2));
    expect(
      allContacts.firstWhere((c) => c.deviceContactId == 'dev-ana').phoneNumber,
      '+34600111222',
    );

    expect(controller.summary.totalPending, closeTo(55.0, 0.001));
    expect(controller.summary.pendingDebtorsCount, 2);
    expect(controller.summary.activeExpensesCount, 2);

    // Ana owes 35 € (2 splits) and appears first in peopleDebts & frequentContacts.
    expect(controller.peopleDebts.first.contact.displayName, 'Ana López');
    expect(controller.peopleDebts.first.totalPending, closeTo(35.0, 0.001));
    expect(controller.frequentContacts.first.displayName, 'Ana López');

    // Expenses are ordered chronologically (newest first).
    expect(controller.expenses.map((e) => e.expense.merchant), [
      'Mercadona',
      'Restaurante',
    ]);
  });

  test('settles individual split, settles all for contact and reverts',
      () async {
    final ana = SelectedDebtor.manual(
      selectionKey: 'manual:1',
      displayName: 'Ana',
    );
    final luis = SelectedDebtor.manual(
      selectionKey: 'manual:2',
      displayName: 'Luis',
    );
    final marta = SelectedDebtor.manual(
      selectionKey: 'manual:3',
      displayName: 'Marta',
    );

    await controller.createSharedExpense(
      merchant: 'Cena grupo',
      totalAmount: 80.0,
      source: ExpenseSource.manual,
      paidAt: DateTime.utc(2026, 11, 26, 22, 0),
      allocations: [
        DebtorAllocation(debtor: ana, amountOwed: 20.0),
        DebtorAllocation(debtor: luis, amountOwed: 20.0),
        DebtorAllocation(debtor: marta, amountOwed: 20.0),
      ],
    );

    final expenseItem = controller.expenses.first;
    final anaSplit = expenseItem.splits
        .firstWhere((item) => item.contact.displayName == 'Ana')
        .split;
    final luisSplit = expenseItem.splits
        .firstWhere((item) => item.contact.displayName == 'Luis')
        .split;

    await controller.settleSplit(
      splitId: anaSplit.id,
      paymentMethod: PaymentMethod.bizum,
      settledAt: DateTime.utc(2026, 11, 27, 10, 0),
    );
    await controller.settleSplit(
      splitId: luisSplit.id,
      paymentMethod: PaymentMethod.cash,
      settledAt: DateTime.utc(2026, 11, 27, 11, 0),
    );

    expect(controller.expenses.first.paidCount, 2);
    expect(controller.expenses.first.totalSplitsCount, 3);
    expect(controller.expenses.first.expense.status, ExpenseStatus.partial);
    expect(controller.summary.totalPending, closeTo(20.0, 0.001));

    final martaContactId = controller.peopleDebts.single.contact.id;
    await controller.settleAllForContact(
      contactId: martaContactId,
      paymentMethod: PaymentMethod.transfer,
      settledAt: DateTime.utc(2026, 11, 27, 12, 0),
    );

    expect(controller.summary.totalPending, closeTo(0.0, 0.001));
    expect(controller.peopleDebts, isEmpty);
    expect(controller.expenses.first.expense.status, ExpenseStatus.settled);

    await controller.revertSplitSettlement(anaSplit.id);
    expect(controller.summary.totalPending, closeTo(20.0, 0.001));
    expect(controller.expenses.first.expense.status, ExpenseStatus.partial);
  });
}
