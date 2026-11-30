import 'package:cuadralo/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Contact', () {
    test('supports value equality and copyWith including nullable clearing', () {
      const contact = Contact(
        id: 'c-1',
        deviceContactId: 'dev-1',
        displayName: 'Lucía García',
        phoneNumber: '+34600112233',
        isManual: false,
      );

      final updated = contact.copyWith(
        displayName: 'Lucía',
        deviceContactId: null,
        phoneNumber: null,
        isManual: true,
      );

      expect(updated.id, 'c-1');
      expect(updated.displayName, 'Lucía');
      expect(updated.deviceContactId, isNull);
      expect(updated.phoneNumber, isNull);
      expect(updated.isManual, isTrue);
      expect(updated, isNot(equals(contact)));
      expect(
        contact.copyWith(),
        equals(contact),
      );
      expect(contact.copyWith().hashCode, contact.hashCode);
    });
  });

  group('Expense', () {
    test('parses ExpenseSource and ExpenseStatus values', () {
      expect(ExpenseSource.fromValue('apple_pay'), ExpenseSource.applePay);
      expect(
        ExpenseSource.fromValue('android_notification'),
        ExpenseSource.androidNotification,
      );
      expect(ExpenseSource.fromValue('manual'), ExpenseSource.manual);
      expect(
        () => ExpenseSource.fromValue('unknown'),
        throwsArgumentError,
      );

      expect(ExpenseStatus.fromValue('pending'), ExpenseStatus.pending);
      expect(ExpenseStatus.fromValue('partial'), ExpenseStatus.partial);
      expect(ExpenseStatus.fromValue('settled'), ExpenseStatus.settled);
      expect(
        () => ExpenseStatus.fromValue('unknown'),
        throwsArgumentError,
      );
    });

    test('supports copyWith and equality', () {
      final paidAt = DateTime.utc(2026, 11, 26, 15, 30);
      final expense = Expense(
        id: 'e-1',
        merchant: 'Mercadona',
        totalAmount: 42.50,
        source: ExpenseSource.applePay,
        paidAt: paidAt,
      );

      expect(expense.status, ExpenseStatus.pending);
      expect(expense.copyWith(), equals(expense));
      expect(expense.copyWith(status: ExpenseStatus.settled).status,
          ExpenseStatus.settled);
    });
  });

  group('ExpenseSplit', () {
    test('parses SplitStatus and PaymentMethod values', () {
      expect(SplitStatus.fromValue('pending'), SplitStatus.pending);
      expect(SplitStatus.fromValue('paid'), SplitStatus.paid);
      expect(() => SplitStatus.fromValue('other'), throwsArgumentError);

      expect(PaymentMethod.fromValue('bizum'), PaymentMethod.bizum);
      expect(PaymentMethod.fromValue('cash'), PaymentMethod.cash);
      expect(PaymentMethod.fromValue('transfer'), PaymentMethod.transfer);
      expect(PaymentMethod.fromValue('other'), PaymentMethod.other);
      expect(() => PaymentMethod.fromValue('card'), throwsArgumentError);
    });

    test('supports clearing settledAt and paymentMethod in copyWith', () {
      final settledAt = DateTime.utc(2026, 11, 26, 18, 0);
      final paidSplit = ExpenseSplit(
        id: 's-1',
        expenseId: 'e-1',
        contactId: 'c-1',
        amountOwed: 14.17,
        status: SplitStatus.paid,
        settledAt: settledAt,
        paymentMethod: PaymentMethod.bizum,
      );

      expect(paidSplit.isPaid, isTrue);
      expect(paidSplit.isPending, isFalse);

      final reverted = paidSplit.copyWith(
        status: SplitStatus.pending,
        settledAt: null,
        paymentMethod: null,
      );

      expect(reverted.isPending, isTrue);
      expect(reverted.settledAt, isNull);
      expect(reverted.paymentMethod, isNull);
    });
  });
}
