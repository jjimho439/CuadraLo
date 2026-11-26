import 'package:cuadralo/data/services/native_payment_capture_service.dart';
import 'package:cuadralo/domain/domain.dart';
import 'package:cuadralo/presentation/presentation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryContactRepository implements ContactRepository {
  @override
  Future<Contact> createContact(Contact contact) async => contact;

  @override
  Future<void> deleteContact(String id) async {}

  @override
  Future<List<Contact>> getAllContacts() async => const [];

  @override
  Future<Contact?> getContactByDeviceId(String deviceContactId) async => null;

  @override
  Future<Contact?> getContactById(String id) async => null;

  @override
  Future<Contact?> getContactByPhoneNumber(String phoneNumber) async => null;

  @override
  Future<List<Contact>> searchContacts(String query) async => const [];

  @override
  Future<Contact> updateContact(Contact contact) async => contact;
}

class _InMemoryExpenseRepository implements ExpenseRepository {
  @override
  Future<Expense> createExpenseWithSplits(
    Expense expense,
    List<ExpenseSplit> splits,
  ) async =>
      expense;

  @override
  Future<void> deleteExpense(String id) async {}

  @override
  Future<List<Expense>> getAllExpenses() async => const [];

  @override
  Future<Expense?> getExpenseById(String id) async => null;

  @override
  Future<ExpenseSplit?> getSplitById(String splitId) async => null;

  @override
  Future<List<ExpenseSplit>> getSplitsByContactId(
    String contactId, {
    SplitStatus? status,
  }) async =>
      const [];

  @override
  Future<List<ExpenseSplit>> getSplitsByExpenseId(String expenseId) async =>
      const [];

  @override
  Future<Map<String, double>> getTotalPendingByContact() async => const {};

  @override
  Future<ExpenseSplit> revertSplitSettlement(String splitId) =>
      throw UnimplementedError();

  @override
  Future<void> settleAllPendingSplitsForContact({
    required String contactId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  }) async {}

  @override
  Future<ExpenseSplit> settleSplit({
    required String splitId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  }) =>
      throw UnimplementedError();

  @override
  Future<Expense> updateExpense(Expense expense) async => expense;
}

void main() {
  testWidgets('CuadraLoApp renders Spanish dashboard tabs',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: _InMemoryContactRepository(),
        expenseRepository: _InMemoryExpenseRepository(),
      ),
    );

    expect(find.text('CuadraLo'), findsOneWidget);
    expect(find.text('Personas'), findsOneWidget);
    expect(find.text('Gastos'), findsOneWidget);
    expect(find.text('Sin deudas pendientes'), findsOneWidget);

    await tester.tap(find.text('Gastos'));
    await tester.pumpAndSettle();

    expect(find.text('Todavía no hay gastos'), findsOneWidget);
  });

  testWidgets(
      'HomeScreen opens provisional detected expense sheet and clears on discard',
      (WidgetTester tester) async {
    const channel = MethodChannel(NativePaymentCaptureService.channelName);
    final clearedIds = <String>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method ==
          NativePaymentCaptureService.consumeInitialDetectedExpenseMethod) {
        return <String, dynamic>{
          'id': 'draft-cold-1',
          'merchant': 'Mercadona',
          'amount': 31.75,
          'currencyCode': 'EUR',
          'source': 'apple_pay',
          'detectedAt': '2026-11-26T18:00:00.000Z',
        };
      }
      if (call.method ==
          NativePaymentCaptureService.clearPendingExpenseMethod) {
        final args = call.arguments as Map<dynamic, dynamic>;
        clearedIds.add(args['id'] as String);
      }
      return null;
    });

    final captureService = NativePaymentCaptureService(channel: channel);
    addTearDown(() async {
      await captureService.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: _InMemoryContactRepository(),
        expenseRepository: _InMemoryExpenseRepository(),
        paymentCaptureService: captureService,
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Pago detectado'), findsOneWidget);
    expect(find.text('Mercadona'), findsOneWidget);
    expect(find.text('31,75 €'), findsOneWidget);
    expect(find.text('Apple Pay'), findsOneWidget);

    await tester.tap(find.text('Descartar gasto'));
    await tester.pumpAndSettle();

    expect(find.text('Pago detectado'), findsNothing);
    expect(clearedIds, ['draft-cold-1']);
  });
}
