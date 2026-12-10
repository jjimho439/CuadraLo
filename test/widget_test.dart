import 'package:cuadralo/data/data.dart';
import 'package:cuadralo/domain/domain.dart';
import 'package:cuadralo/presentation/presentation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryContactRepository implements ContactRepository {
  final Map<String, Contact> _contacts = <String, Contact>{};
  int _counter = 0;

  @override
  Future<Contact> createContact(Contact contact) async {
    final id = contact.id.isEmpty ? 'contact-${++_counter}' : contact.id;
    final persisted = contact.copyWith(id: id);
    _contacts[id] = persisted;
    return persisted;
  }

  @override
  Future<void> deleteContact(String id) async {
    _contacts.remove(id);
  }

  @override
  Future<List<Contact>> getAllContacts() async {
    final list = _contacts.values.toList()
      ..sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
    return list;
  }

  @override
  Future<Contact?> getContactByDeviceId(String deviceContactId) async {
    for (final contact in _contacts.values) {
      if (contact.deviceContactId == deviceContactId) return contact;
    }
    return null;
  }

  @override
  Future<Contact?> getContactById(String id) async => _contacts[id];

  @override
  Future<Contact?> getContactByPhoneNumber(String phoneNumber) async {
    for (final contact in _contacts.values) {
      if (contact.phoneNumber == phoneNumber) return contact;
    }
    return null;
  }

  @override
  Future<List<Contact>> searchContacts(String query) async {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return getAllContacts();
    return (await getAllContacts()).where((contact) {
      return contact.displayName.toLowerCase().contains(trimmed) ||
          (contact.phoneNumber?.toLowerCase().contains(trimmed) ?? false);
    }).toList();
  }

  @override
  Future<Contact> updateContact(Contact contact) async {
    _contacts[contact.id] = contact;
    return contact;
  }
}

class _InMemoryExpenseRepository implements ExpenseRepository {
  final Map<String, Expense> _expenses = <String, Expense>{};
  final Map<String, ExpenseSplit> _splits = <String, ExpenseSplit>{};
  int _expenseCounter = 0;
  int _splitCounter = 0;

  @override
  Future<Expense> createExpenseWithSplits(
    Expense expense,
    List<ExpenseSplit> splits,
  ) async {
    final expenseId =
        expense.id.isEmpty ? 'expense-${++_expenseCounter}' : expense.id;
    final normalizedSplits = splits.map((split) {
      final splitId =
          split.id.isEmpty ? 'split-${++_splitCounter}' : split.id;
      return split.copyWith(id: splitId, expenseId: expenseId);
    }).toList();

    final status = normalizedSplits.isEmpty
        ? expense.status
        : _deriveStatus(normalizedSplits);
    final persisted = expense.copyWith(id: expenseId, status: status);
    _expenses[expenseId] = persisted;
    for (final split in normalizedSplits) {
      _splits[split.id] = split;
    }
    return persisted;
  }

  @override
  Future<void> deleteExpense(String id) async {
    _expenses.remove(id);
    _splits.removeWhere((_, split) => split.expenseId == id);
  }

  @override
  Future<List<Expense>> getAllExpenses() async {
    final list = _expenses.values.toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return list;
  }

  @override
  Future<Expense?> getExpenseById(String id) async => _expenses[id];

  @override
  Future<ExpenseSplit?> getSplitById(String splitId) async => _splits[splitId];

  @override
  Future<List<ExpenseSplit>> getSplitsByContactId(
    String contactId, {
    SplitStatus? status,
  }) async {
    return _splits.values.where((split) {
      if (split.contactId != contactId) return false;
      if (status != null && split.status != status) return false;
      return true;
    }).toList();
  }

  @override
  Future<List<ExpenseSplit>> getSplitsByExpenseId(String expenseId) async {
    return _splits.values
        .where((split) => split.expenseId == expenseId)
        .toList();
  }

  @override
  Future<Map<String, double>> getTotalPendingByContact() async {
    final totals = <String, double>{};
    for (final split in _splits.values) {
      if (split.isPending) {
        totals[split.contactId] =
            (totals[split.contactId] ?? 0.0) + split.amountOwed;
      }
    }
    return totals;
  }

  @override
  Future<ExpenseSplit> revertSplitSettlement(String splitId) async {
    final current = _splits[splitId]!;
    final updated = current.copyWith(
      status: SplitStatus.pending,
      settledAt: null,
      paymentMethod: null,
    );
    _splits[splitId] = updated;
    _recalculateExpense(updated.expenseId);
    return updated;
  }

  @override
  Future<void> settleAllPendingSplitsForContact({
    required String contactId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  }) async {
    final effectiveDate = settledAt ?? DateTime.now();
    final affectedExpenses = <String>{};
    for (final entry in _splits.entries.toList()) {
      final split = entry.value;
      if (split.contactId == contactId && split.isPending) {
        _splits[entry.key] = split.copyWith(
          status: SplitStatus.paid,
          paymentMethod: paymentMethod,
          settledAt: effectiveDate,
        );
        affectedExpenses.add(split.expenseId);
      }
    }
    for (final expenseId in affectedExpenses) {
      _recalculateExpense(expenseId);
    }
  }

  @override
  Future<ExpenseSplit> settleSplit({
    required String splitId,
    required PaymentMethod paymentMethod,
    DateTime? settledAt,
  }) async {
    final current = _splits[splitId]!;
    final updated = current.copyWith(
      status: SplitStatus.paid,
      paymentMethod: paymentMethod,
      settledAt: settledAt ?? DateTime.now(),
    );
    _splits[splitId] = updated;
    _recalculateExpense(updated.expenseId);
    return updated;
  }

  @override
  Future<Expense> updateExpense(Expense expense) async {
    _expenses[expense.id] = expense;
    return expense;
  }

  void _recalculateExpense(String expenseId) {
    final expense = _expenses[expenseId];
    if (expense == null) return;
    final splits =
        _splits.values.where((split) => split.expenseId == expenseId).toList();
    if (splits.isEmpty) return;
    _expenses[expenseId] = expense.copyWith(status: _deriveStatus(splits));
  }

  ExpenseStatus _deriveStatus(List<ExpenseSplit> splits) {
    final paidCount = splits.where((split) => split.isPaid).length;
    if (paidCount == 0) return ExpenseStatus.pending;
    if (paidCount == splits.length) return ExpenseStatus.settled;
    return ExpenseStatus.partial;
  }
}

class _FakeDeviceContactsGateway implements DeviceContactsGateway {
  _FakeDeviceContactsGateway({
    this.initialPermission = DeviceContactsPermission.unsupported,
    this.requestedPermission = DeviceContactsPermission.granted,
    this.contacts = const [],
  });

  DeviceContactsPermission initialPermission;
  final DeviceContactsPermission requestedPermission;
  final List<DeviceContactCandidate> contacts;
  int requestCalls = 0;

  @override
  Future<DeviceContactsPermission> checkPermission() async => initialPermission;

  @override
  Future<List<DeviceContactCandidate>> fetchContacts() async => contacts;

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<DeviceContactsPermission> requestPermission() async {
    requestCalls++;
    initialPermission = requestedPermission;
    return requestedPermission;
  }
}

void main() {
  late ContactRepository contactRepository;
  late ExpenseRepository expenseRepository;

  setUp(() {
    contactRepository = _InMemoryContactRepository();
    expenseRepository = _InMemoryExpenseRepository();
  });

  testWidgets('CuadraLoApp renders Spanish dashboard summary, tabs and FAB',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        deviceContactsGateway: _FakeDeviceContactsGateway(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CuadraLo'), findsOneWidget);
    expect(find.text('Total pendiente de cobro'), findsOneWidget);
    expect(find.text('0,00 €'), findsOneWidget);
    expect(find.text('Personas'), findsOneWidget);
    expect(find.text('Gastos'), findsOneWidget);
    expect(find.text('Nuevo gasto'), findsOneWidget);
    expect(find.text('Sin deudas pendientes'), findsOneWidget);

    await tester.tap(find.text('Gastos'));
    await tester.pumpAndSettle();

    expect(find.text('Todavía no hay gastos'), findsOneWidget);
  });

  testWidgets(
      'HomeScreen opens SplitExpenseSheet for detected draft and clears on discard',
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
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        paymentCaptureService: captureService,
        deviceContactsGateway: _FakeDeviceContactsGateway(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pago detectado'), findsOneWidget);
    expect(find.text('Mercadona'), findsOneWidget);
    expect(find.text('31,75'), findsOneWidget);
    expect(find.text('Apple Pay'), findsOneWidget);

    await tester.tap(find.text('Descartar gasto'));
    await tester.pumpAndSettle();

    expect(find.text('Pago detectado'), findsNothing);
    expect(clearedIds, ['draft-cold-1']);
    expect(await expenseRepository.getAllExpenses(), isEmpty);
  });

  testWidgets(
      'creates manual shared expense, splits equally with payer and settles debt',
      (WidgetTester tester) async {
    final contactsGateway = _FakeDeviceContactsGateway(
      initialPermission: DeviceContactsPermission.denied,
      requestedPermission: DeviceContactsPermission.granted,
      contacts: const [
        DeviceContactCandidate(
          deviceContactId: 'dev-1',
          displayName: 'Ana López',
          phoneNumber: '+34600111222',
        ),
      ],
    );

    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        deviceContactsGateway: contactsGateway,
      ),
    );
    await tester.pumpAndSettle();

    // Abrir modal manual desde el FAB.
    await tester.tap(find.text('Nuevo gasto'));
    await tester.pumpAndSettle();

    expect(find.text('Nuevo gasto compartido'), findsOneWidget);
    expect(find.text('Manual'), findsOneWidget);

    // Rellenar comercio e importe.
    await tester.enterText(
      find.widgetWithText(TextField, 'Comercio o concepto'),
      'Pizzería Roma',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Importe total'),
      '30,00',
    );
    await tester.pumpAndSettle();

    // Conceder permiso de contactos en runtime y seleccionar a Ana López.
    await tester.tap(find.text('Permitir'));
    await tester.pumpAndSettle();
    expect(contactsGateway.requestCalls, 1);
    expect(find.text('Ana López'), findsOneWidget);

    await tester.tap(find.text('Ana López'));
    await tester.pumpAndSettle();

    // Añadir además un invitado manual por nombre.
    await tester.tap(find.text('+ Añadir por nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Carlos Invitado',
    );
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();

    // Con 30,00 € y 2 deudores + pagador (N+1 = 3), cada deudor debe 10,00 €.
    await tester.tap(find.text('Guardar gasto compartido'));
    await tester.pumpAndSettle();

    // Verificar persistencia y visualización en dashboard.
    final expenses = await expenseRepository.getAllExpenses();
    expect(expenses, hasLength(1));
    expect(expenses.first.source, ExpenseSource.manual);
    expect(expenses.first.merchant, 'Pizzería Roma');

    final splits =
        await expenseRepository.getSplitsByExpenseId(expenses.first.id);
    expect(splits, hasLength(2));
    expect(splits.every((s) => (s.amountOwed - 10.0).abs() < 0.01), isTrue);

    expect(find.text('20,00 €'), findsOneWidget);
    expect(find.text('Ana López'), findsOneWidget);
    expect(find.text('Carlos Invitado'), findsOneWidget);

    // Liquidar la deuda de Ana desde la pestaña Personas.
    await tester.tap(find.text('Ana López'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cobrar'));
    await tester.pumpAndSettle();

    expect(find.text('Método de cobro'), findsOneWidget);
    await tester.tap(find.text('Efectivo'));
    await tester.tap(find.text('Confirmar cobro'));
    await tester.pumpAndSettle();

    // Total pendiente debe bajar a 10,00 €.
    expect(find.text('10,00 €'), findsWidgets);

    // Cambiar a la pestaña Gastos y verificar progreso "1 de 2 han pagado".
    await tester.tap(find.text('Gastos'));
    await tester.pumpAndSettle();

    expect(find.text('Pizzería Roma'), findsOneWidget);
    expect(find.text('1 de 2 han pagado'), findsOneWidget);
    expect(find.text('Parcial'), findsOneWidget);
  });

  testWidgets('validates exact split mode does not exceed total amount',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        deviceContactsGateway: _FakeDeviceContactsGateway(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nuevo gasto'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Comercio o concepto'),
      'Cine',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Importe total'),
      '20,00',
    );

    await tester.tap(find.text('+ Añadir por nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre'),
      'Lucía',
    );
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();

    final sheetListView = find.descendant(
      of: find.byType(SplitExpenseSheet),
      matching: find.byType(ListView),
    );
    final sheetScrollable = find
        .descendant(
          of: sheetListView,
          matching: find.byType(Scrollable),
        )
        .first;

    final exactButton = find.text('Importes exactos');
    await tester.scrollUntilVisible(
      exactButton,
      200,
      scrollable: sheetScrollable,
    );
    await tester.tap(exactButton);
    await tester.pumpAndSettle();

    final exactField = find.byType(TextField).last;
    await tester.scrollUntilVisible(
      exactField,
      200,
      scrollable: sheetScrollable,
    );
    await tester.enterText(exactField, '25,00');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar gasto compartido'));
    await tester.pumpAndSettle();

    expect(find.textContaining('supera el total'), findsWidgets);
    expect(await expenseRepository.getAllExpenses(), isEmpty);
  });

  testWidgets(
      'syncs exact split amounts in real time when total or includePayer changes and preserves manual edits',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        deviceContactsGateway: _FakeDeviceContactsGateway(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nuevo gasto'));
    await tester.pumpAndSettle();

    final amountField = find.widgetWithText(TextField, 'Importe total');
    await tester.enterText(
      find.widgetWithText(TextField, 'Comercio o concepto'),
      'Cena',
    );
    await tester.enterText(amountField, '30,00');

    // Añadir 2 invitados manuales -> con pagador incluido (N+1 = 3), cuota = 10,00 €.
    for (final name in ['Ana', 'Luis']) {
      await tester.tap(find.text('+ Añadir por nombre'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Nombre'), name);
      await tester.tap(find.text('Añadir'));
      await tester.pumpAndSettle();
    }

    final sheetListView = find.descendant(
      of: find.byType(SplitExpenseSheet),
      matching: find.byType(ListView),
    );
    final sheetScrollable = find
        .descendant(
          of: sheetListView,
          matching: find.byType(Scrollable),
        )
        .first;

    // Cambiar a la pestaña "Importes exactos" y comprobar valores iniciales (10,00).
    final exactButton = find.text('Importes exactos');
    await tester.scrollUntilVisible(
      exactButton,
      200,
      scrollable: sheetScrollable,
    );
    await tester.tap(exactButton);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Total asignado a deudores'),
      200,
      scrollable: sheetScrollable,
    );
    await tester.pumpAndSettle();

    List<TextField> exactInputs() {
      return tester
          .widgetList<TextField>(find.byType(TextField))
          .where(
            (field) =>
                field.decoration?.labelText == null &&
                field.decoration?.hintText == '0,00',
          )
          .toList();
    }

    expect(exactInputs().map((f) => f.controller?.text), ['10,00', '10,00']);

    // Subir arriba y cambiar el Importe total a 60,00 € -> debe actualizarse a 20,00 €.
    await tester.scrollUntilVisible(
      amountField,
      -250,
      scrollable: sheetScrollable,
    );
    await tester.enterText(amountField, '60,00');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Total asignado a deudores'),
      250,
      scrollable: sheetScrollable,
    );
    await tester.pumpAndSettle();
    expect(exactInputs().map((f) => f.controller?.text), ['20,00', '20,00']);

    // Volver a "A partes iguales", desactivar "Incluirme a mí" -> 30,00 € cada uno.
    await tester.tap(find.text('A partes iguales'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Incluirme a mí en el reparto'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Importes exactos'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Total asignado a deudores'),
      200,
      scrollable: sheetScrollable,
    );
    await tester.pumpAndSettle();
    expect(exactInputs().map((f) => f.controller?.text), ['30,00', '30,00']);

    // Editar manualmente el primer deudor a 35,00 € y luego bajar el total a 50,00 €:
    // debe respetar las ediciones manuales (35,00 y 30,00) y mostrar exceso en vivo.
    final firstExactField = find
        .byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == null &&
              widget.decoration?.hintText == '0,00',
        )
        .first;
    await tester.enterText(firstExactField, '35,00');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      amountField,
      -250,
      scrollable: sheetScrollable,
    );
    await tester.enterText(amountField, '50,00');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Total asignado a deudores'),
      250,
      scrollable: sheetScrollable,
    );
    await tester.pumpAndSettle();

    expect(exactInputs().map((f) => f.controller?.text), ['35,00', '30,00']);
    expect(find.text('65,00 €'), findsOneWidget);
    expect(find.textContaining('supera el total'), findsWidgets);
  });

  test('SpanishFormatters.formatRelativeTime formats Spanish elapsed labels',
      () {
    final now = DateTime(2026, 11, 30, 18, 0);
    expect(
      SpanishFormatters.formatRelativeTime(
        now.subtract(const Duration(seconds: 20)),
        now: now,
      ),
      'Hace un momento',
    );
    expect(
      SpanishFormatters.formatRelativeTime(
        now.subtract(const Duration(minutes: 12)),
        now: now,
      ),
      'Hace 12 min',
    );
    expect(
      SpanishFormatters.formatRelativeTime(
        now.subtract(const Duration(hours: 3)),
        now: now,
      ),
      'Hace 3 h',
    );
    expect(
      SpanishFormatters.formatRelativeTime(
        now.subtract(const Duration(hours: 26)),
        now: now,
      ),
      'Hace 1 día',
    );
    expect(
      SpanishFormatters.formatRelativeTime(
        now.subtract(const Duration(hours: 48)),
        now: now,
      ),
      'Hace 2 días',
    );
  });

  testWidgets(
      'HomeScreen shows detected inbox badge, opens prefilled split sheet and removes draft on save',
      (WidgetTester tester) async {
    const channel = MethodChannel(NativePaymentCaptureService.channelName);
    final now = DateTime.now();
    final pendingPayloads = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'inbox-1',
        'merchant': 'Mercadona',
        'amount': 30.0,
        'currencyCode': 'EUR',
        'source': 'apple_pay',
        'detectedAt': now.subtract(const Duration(minutes: 10)).toIso8601String(),
      },
      <String, dynamic>{
        'id': 'inbox-2',
        'merchant': 'Cafetería Sol',
        'amount': 6.5,
        'currencyCode': 'EUR',
        'source': 'apple_pay',
        'detectedAt': now.subtract(const Duration(hours: 2)).toIso8601String(),
      },
    ];
    final clearedIds = <String>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case NativePaymentCaptureService.getPendingExpensesMethod:
          return List<Map<String, dynamic>>.from(pendingPayloads);
        case NativePaymentCaptureService.clearPendingExpenseMethod:
          final args = call.arguments as Map<dynamic, dynamic>;
          final id = args['id'] as String;
          clearedIds.add(id);
          pendingPayloads.removeWhere((item) => item['id'] == id);
          return null;
        case NativePaymentCaptureService.clearAllPendingExpensesMethod:
          pendingPayloads.clear();
          return null;
        default:
          return null;
      }
    });

    final captureService = NativePaymentCaptureService(channel: channel);
    addTearDown(() async {
      await captureService.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        paymentCaptureService: captureService,
        deviceContactsGateway: _FakeDeviceContactsGateway(),
      ),
    );
    await tester.pumpAndSettle();

    final inboxButton = find.byTooltip('Pagos detectados');
    expect(inboxButton, findsOneWidget);
    expect(
      find.descendant(of: inboxButton, matching: find.text('2')),
      findsOneWidget,
    );

    // Abrir la Bandeja de Pagos Detectados.
    await tester.tap(inboxButton);
    await tester.pumpAndSettle();

    expect(find.text('Pagos detectados'), findsOneWidget);
    expect(find.text('Mercadona'), findsOneWidget);
    expect(find.text('30,00 €'), findsOneWidget);
    expect(find.text('Cafetería Sol'), findsOneWidget);
    expect(find.text('6,50 €'), findsOneWidget);
    expect(find.textContaining('Hace 10 min'), findsOneWidget);
    expect(find.textContaining('Hace 2 h'), findsOneWidget);
    expect(find.text('Limpiar todo'), findsOneWidget);

    // Dividir el primer borrador (Mercadona) -> abre SplitExpenseSheet precargado.
    await tester.tap(find.text('Dividir').first);
    await tester.pumpAndSettle();

    expect(find.text('Pago detectado'), findsOneWidget);
    expect(find.text('Mercadona'), findsOneWidget);
    expect(find.text('30,00'), findsOneWidget);

    await tester.tap(find.text('+ Añadir por nombre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Marta');
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar gasto compartido'));
    await tester.pumpAndSettle();

    expect(clearedIds, ['inbox-1']);
    final savedExpenses = await expenseRepository.getAllExpenses();
    expect(savedExpenses, hasLength(1));
    expect(savedExpenses.first.merchant, 'Mercadona');
    expect(savedExpenses.first.source, ExpenseSource.applePay);

    // El badge del botón de bandeja debe actualizarse de 2 a 1.
    expect(
      find.descendant(of: inboxButton, matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets(
      'DetectedExpensesInboxSheet supports discarding individual items and Limpiar todo',
      (WidgetTester tester) async {
    const channel = MethodChannel(NativePaymentCaptureService.channelName);
    final now = DateTime.now();
    final pendingPayloads = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'inbox-a',
        'merchant': 'Gasolinera Repsol',
        'amount': 45.0,
        'currencyCode': 'EUR',
        'source': 'apple_pay',
        'detectedAt': now.subtract(const Duration(minutes: 5)).toIso8601String(),
      },
      <String, dynamic>{
        'id': 'inbox-b',
        'merchant': 'Farmacia Central',
        'amount': 12.4,
        'currencyCode': 'EUR',
        'source': 'apple_pay',
        'detectedAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
      },
      <String, dynamic>{
        'id': 'inbox-c',
        'merchant': 'Cine Yelmo',
        'amount': 18.0,
        'currencyCode': 'EUR',
        'source': 'android_notification',
        'detectedAt': now.subtract(const Duration(hours: 5)).toIso8601String(),
      },
    ];
    final clearedIds = <String>[];
    var clearAllCalls = 0;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case NativePaymentCaptureService.getPendingExpensesMethod:
          return List<Map<String, dynamic>>.from(pendingPayloads);
        case NativePaymentCaptureService.clearPendingExpenseMethod:
          final args = call.arguments as Map<dynamic, dynamic>;
          final id = args['id'] as String;
          clearedIds.add(id);
          pendingPayloads.removeWhere((item) => item['id'] == id);
          return null;
        case NativePaymentCaptureService.clearAllPendingExpensesMethod:
          clearAllCalls++;
          pendingPayloads.clear();
          return null;
        default:
          return null;
      }
    });

    final captureService = NativePaymentCaptureService(channel: channel);
    addTearDown(() async {
      await captureService.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await tester.pumpWidget(
      CuadraLoApp(
        contactRepository: contactRepository,
        expenseRepository: expenseRepository,
        paymentCaptureService: captureService,
        deviceContactsGateway: _FakeDeviceContactsGateway(),
      ),
    );
    await tester.pumpAndSettle();

    final inboxButton = find.byTooltip('Pagos detectados');
    expect(
      find.descendant(of: inboxButton, matching: find.text('3')),
      findsOneWidget,
    );

    await tester.tap(inboxButton);
    await tester.pumpAndSettle();

    // Descartar individualmente el primer borrador.
    await tester.tap(find.text('Descartar').first);
    await tester.pumpAndSettle();

    expect(clearedIds, ['inbox-a']);
    expect(find.text('Gasolinera Repsol'), findsNothing);
    expect(find.text('Farmacia Central'), findsOneWidget);
    expect(find.text('Cine Yelmo'), findsOneWidget);

    // Vaciar el resto pulsando Limpiar todo.
    await tester.tap(find.text('Limpiar todo'));
    await tester.pumpAndSettle();

    expect(clearAllCalls, 1);
    expect(find.text('Sin pagos pendientes'), findsOneWidget);
    expect(find.text('Limpiar todo'), findsNothing);

    // Cerrar la hoja modal y verificar que el badge ya no muestra contador.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    final badge = tester.widget<Badge>(
      find.descendant(of: inboxButton, matching: find.byType(Badge)),
    );
    expect(badge.isLabelVisible, isFalse);
  });

  testWidgets(
      'SplitExpenseSheet adapts without overflow when keyboard opens during name search and keeps search field and filtered contacts visible',
      (WidgetTester tester) async {
    const devicePixelRatio = 2.0;
    const logicalWidth = 414.0;
    const logicalHeight = 896.0;
    const keyboardHeight = 346.0;

    tester.view.devicePixelRatio = devicePixelRatio;
    tester.view.physicalSize = const Size(
      logicalWidth * devicePixelRatio,
      logicalHeight * devicePixelRatio,
    );
    tester.view.viewPadding = const FakeViewPadding(
      top: 48.0 * devicePixelRatio,
      bottom: 34.0 * devicePixelRatio,
    );
    tester.view.padding = const FakeViewPadding(
      top: 48.0 * devicePixelRatio,
      bottom: 34.0 * devicePixelRatio,
    );
    tester.view.viewInsets = FakeViewPadding.zero;

    addTearDown(() {
      tester.view.resetViewInsets();
      tester.view.resetPadding();
      tester.view.resetViewPadding();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = DashboardController(
      contactRepository: contactRepository,
      expenseRepository: expenseRepository,
    );
    addTearDown(controller.dispose);

    // Precargar un gasto previo para poblar "Frecuentes y recientes" encima del buscador.
    await controller.createSharedExpense(
      merchant: 'Café previo',
      totalAmount: 10.0,
      source: ExpenseSource.manual,
      paidAt: DateTime(2026, 11, 25, 10, 0),
      allocations: const [
        DebtorAllocation(
          debtor: SelectedDebtor(
            selectionKey: 'dev:dev-1',
            deviceContactId: 'dev-1',
            displayName: 'Ana López',
            phoneNumber: '+34600111222',
            isManual: false,
          ),
          amountOwed: 5.0,
        ),
      ],
    );

    final contactsGateway = _FakeDeviceContactsGateway(
      initialPermission: DeviceContactsPermission.granted,
      contacts: const [
        DeviceContactCandidate(
          deviceContactId: 'dev-1',
          displayName: 'Ana López',
          phoneNumber: '+34600111222',
        ),
        DeviceContactCandidate(
          deviceContactId: 'dev-2',
          displayName: 'Carlos Pérez',
          phoneNumber: '+34600222333',
        ),
        DeviceContactCandidate(
          deviceContactId: 'dev-3',
          displayName: 'Marcos Ruiz',
          phoneNumber: '+34600333444',
        ),
        DeviceContactCandidate(
          deviceContactId: 'dev-4',
          displayName: 'María García',
          phoneNumber: '+34600444555',
        ),
        DeviceContactCandidate(
          deviceContactId: 'dev-5',
          displayName: 'Sofía Martín',
          phoneNumber: '+34600555666',
        ),
      ],
    );

    final detectedDraft = DetectedExpenseDraft(
      id: 'draft-iphone11-1',
      merchant: 'Mercadona',
      amount: 31.75,
      source: ExpenseSource.applePay,
      detectedAt: DateTime(2026, 11, 26, 18, 0),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () {
                  SplitExpenseSheet.show(
                    context,
                    controller: controller,
                    deviceContactsGateway: contactsGateway,
                    draft: detectedDraft,
                  );
                },
                child: const Text('Abrir reparto'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abrir reparto'));
    await tester.pumpAndSettle();

    final searchField = find.widgetWithText(TextField, 'Buscar contactos');
    expect(searchField, findsOneWidget);

    // Enfocar el buscador y simular apertura de teclado (viewInsets.bottom).
    await tester.tap(searchField);
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(
      bottom: keyboardHeight * devicePixelRatio,
    );
    tester.view.padding = const FakeViewPadding(
      top: 48.0 * devicePixelRatio,
      bottom: 0.0,
    );
    await tester.pumpAndSettle();

    // Escribir una búsqueda por nombre con el teclado abierto.
    await tester.enterText(searchField, 'Mar');
    await tester.pumpAndSettle();

    expect(find.widgetWithText(CheckboxListTile, 'Ana López'), findsNothing);
    expect(find.widgetWithText(CheckboxListTile, 'Carlos Pérez'), findsNothing);
    expect(find.widgetWithText(CheckboxListTile, 'Marcos Ruiz'), findsOneWidget);
    expect(find.widgetWithText(CheckboxListTile, 'María García'), findsOneWidget);

    final sheetListView = find
        .descendant(
          of: find.byType(SplitExpenseSheet),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is ListView && widget.scrollDirection == Axis.vertical,
          ),
        )
        .first;
    final viewportRect = tester.getRect(sheetListView);
    final searchRect = tester.getRect(searchField);
    final marcosRect = tester.getRect(
      find.widgetWithText(CheckboxListTile, 'Marcos Ruiz'),
    );
    final mariaRect = tester.getRect(
      find.widgetWithText(CheckboxListTile, 'María García'),
    );
    const keyboardTop = logicalHeight - keyboardHeight;

    // Tanto el campo de búsqueda como los resultados filtrados deben quedar
    // completamente visibles dentro del viewport del ListView y por encima del teclado.
    expect(viewportRect.height, greaterThan(150));
    expect(searchRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(searchRect.bottom, lessThanOrEqualTo(viewportRect.bottom));
    expect(searchRect.bottom, lessThanOrEqualTo(keyboardTop));

    expect(marcosRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(marcosRect.bottom, lessThanOrEqualTo(viewportRect.bottom));
    expect(marcosRect.bottom, lessThanOrEqualTo(keyboardTop));

    expect(mariaRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(mariaRect.bottom, lessThanOrEqualTo(viewportRect.bottom));
    expect(mariaRect.bottom, lessThanOrEqualTo(keyboardTop));

    // Seleccionar un contacto filtrado sin cerrar el teclado.
    await tester.tap(find.widgetWithText(CheckboxListTile, 'María García'));
    await tester.pumpAndSettle();

    final mariaTile = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, 'María García'),
    );
    expect(mariaTile.value, isTrue);

    // Cambiar la búsqueda manteniendo el teclado abierto.
    await tester.enterText(searchField, 'Sof');
    await tester.pumpAndSettle();

    final sofiaTileFinder = find.widgetWithText(CheckboxListTile, 'Sofía Martín');
    expect(sofiaTileFinder, findsOneWidget);
    final sofiaRect = tester.getRect(sofiaTileFinder);
    expect(sofiaRect.top, greaterThanOrEqualTo(viewportRect.top));
    expect(sofiaRect.bottom, lessThanOrEqualTo(viewportRect.bottom));
    expect(sofiaRect.bottom, lessThanOrEqualTo(keyboardTop));
  });

  testWidgets(
      'HomeScreen on iOS shows Shortcuts guide access, opens 3-step ShortcutsSetupSheet and handles shortcuts:// safely',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      var openCalls = 0;
      var shouldSucceed = true;
      var shouldThrow = false;

      await tester.pumpWidget(
        CuadraLoApp(
          contactRepository: contactRepository,
          expenseRepository: expenseRepository,
          deviceContactsGateway: _FakeDeviceContactsGateway(),
          onOpenShortcuts: () async {
            openCalls++;
            if (shouldThrow) {
              throw PlatformException(code: 'UNAVAILABLE');
            }
            return shouldSucceed;
          },
        ),
      );
      await tester.pumpAndSettle();

      // En iOS aparecen tanto el acceso en cabecera como la tarjeta recordatorio.
      final headerButton = find.byTooltip('Configurar Atajos de Apple');
      expect(headerButton, findsOneWidget);
      expect(find.text('Activa la captura con Apple Pay'), findsOneWidget);
      expect(find.text('Ver guía'), findsOneWidget);

      // Abrir la guía desde la tarjeta recordatorio y verificar los 3 pasos.
      await tester.tap(find.text('Ver guía'));
      await tester.pumpAndSettle();

      expect(find.byType(ShortcutsSetupSheet), findsOneWidget);
      expect(find.text('Configurar Atajos de Apple'), findsOneWidget);
      expect(
        find.textContaining('Automatización > + > Transacción'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Ejecutar inmediatamente'),
        findsWidgets,
      );
      expect(
        find.textContaining('Registrar gasto detectado'),
        findsWidgets,
      );
      expect(find.text('Importe'), findsOneWidget);
      expect(find.text('Comercio'), findsOneWidget);

      // Caso 1: apertura correcta de shortcuts:// sin aviso de error.
      await tester.tap(find.text('Abrir Atajos'));
      await tester.pumpAndSettle();
      expect(openCalls, 1);
      expect(find.textContaining('No se pudo abrir la app Atajos'), findsNothing);

      // Caso 2: apertura fallida (retorna false) -> muestra aviso en español.
      shouldSucceed = false;
      await tester.tap(find.text('Abrir Atajos'));
      await tester.pumpAndSettle();
      expect(openCalls, 2);
      expect(
        find.textContaining('No se pudo abrir la app Atajos'),
        findsOneWidget,
      );

      // Caso 3: excepción al lanzar -> controlada sin propagar fallo.
      shouldThrow = true;
      await tester.tap(find.text('Abrir Atajos'));
      await tester.pumpAndSettle();
      expect(openCalls, 3);
      expect(
        find.textContaining('No se pudo abrir la app Atajos'),
        findsOneWidget,
      );

      // Cerrar la guía y descartar la tarjeta recordatorio.
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsSetupSheet), findsNothing);

      await tester.tap(find.byTooltip('Ocultar recordatorio'));
      await tester.pumpAndSettle();
      expect(find.text('Activa la captura con Apple Pay'), findsNothing);

      // El botón de cabecera sigue permitiendo reabrir la guía en cualquier momento.
      await tester.tap(headerButton);
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsSetupSheet), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'HomeScreen on Android hides Apple Shortcuts guide access and ShortcutsSetupSheet.show does not open',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(
        CuadraLoApp(
          contactRepository: contactRepository,
          expenseRepository: expenseRepository,
          deviceContactsGateway: _FakeDeviceContactsGateway(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Configurar Atajos de Apple'), findsNothing);
      expect(find.text('Activa la captura con Apple Pay'), findsNothing);
      expect(find.text('Ver guía'), findsNothing);
      expect(find.byType(ShortcutsSetupSheet), findsNothing);

      // Incluso si se invoca ShortcutsSetupSheet.show en Android, no debe abrirse.
      final homeContext = tester.element(find.byType(HomeScreen));
      await ShortcutsSetupSheet.show(homeContext);
      await tester.pumpAndSettle();
      expect(find.byType(ShortcutsSetupSheet), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'HomeScreen on Android shows notification listener access, opens settings safely and updates when permission is granted',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      var isListenerEnabled = false;
      var checkCalls = 0;
      var openSettingsCalls = 0;
      var openShouldSucceed = true;
      var openShouldThrow = false;

      await tester.pumpWidget(
        CuadraLoApp(
          contactRepository: contactRepository,
          expenseRepository: expenseRepository,
          deviceContactsGateway: _FakeDeviceContactsGateway(),
          onCheckNotificationListenerEnabled: () async {
            checkCalls++;
            return isListenerEnabled;
          },
          onOpenNotificationListenerSettings: () async {
            openSettingsCalls++;
            if (openShouldThrow) {
              throw PlatformException(code: 'UNAVAILABLE');
            }
            return openShouldSucceed;
          },
        ),
      );
      await tester.pumpAndSettle();

      // En Android con permiso pendiente se muestran el acceso en cabecera y el aviso discreto.
      expect(checkCalls, greaterThanOrEqualTo(1));
      final headerButton = find.byTooltip('Acceso a notificaciones');
      expect(headerButton, findsOneWidget);
      expect(find.text('Activa la detección de pagos'), findsOneWidget);
      expect(find.text('Abrir ajustes'), findsOneWidget);

      // Pulsar Abrir ajustes desde el aviso abre los ajustes del sistema.
      await tester.tap(find.text('Abrir ajustes'));
      await tester.pumpAndSettle();
      expect(openSettingsCalls, 1);

      // Abrir la hoja modal de Acceso a notificaciones desde el botón de cabecera.
      await tester.tap(headerButton);
      await tester.pumpAndSettle();

      expect(find.byType(NotificationListenerSetupSheet), findsOneWidget);
      expect(find.text('Permiso pendiente de activar'), findsOneWidget);

      // Caso de fallo al abrir ajustes dentro de la hoja modal -> aviso en español.
      openShouldSucceed = false;
      final sheetOpenButton = find.descendant(
        of: find.byType(NotificationListenerSetupSheet),
        matching: find.text('Abrir ajustes'),
      );
      await tester.tap(sheetOpenButton);
      await tester.pumpAndSettle();
      expect(openSettingsCalls, 2);
      expect(
        find.textContaining('No se pudieron abrir los ajustes'),
        findsOneWidget,
      );

      // Caso de excepción al abrir ajustes -> controlada sin propagar fallo.
      openShouldThrow = true;
      await tester.tap(sheetOpenButton);
      await tester.pumpAndSettle();
      expect(openSettingsCalls, 3);
      expect(
        find.textContaining('No se pudieron abrir los ajustes'),
        findsOneWidget,
      );

      // Al conceder el permiso y pulsar Comprobar estado, cambia a Permiso concedido
      // y al cerrar se oculta el aviso discreto en HomeScreen.
      isListenerEnabled = true;
      await tester.tap(find.text('Comprobar estado'));
      await tester.pumpAndSettle();
      expect(find.text('Permiso concedido'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NotificationListenerSetupSheet),
          matching: find.byTooltip('Cerrar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NotificationListenerSetupSheet), findsNothing);
      expect(find.text('Activa la detección de pagos'), findsNothing);
      // El botón discreto de cabecera permanece disponible en Android.
      expect(headerButton, findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'HomeScreen on iOS hides Android notification listener access and NotificationListenerSetupSheet.show does not open',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      var checkCalls = 0;

      await tester.pumpWidget(
        CuadraLoApp(
          contactRepository: contactRepository,
          expenseRepository: expenseRepository,
          deviceContactsGateway: _FakeDeviceContactsGateway(),
          onCheckNotificationListenerEnabled: () async {
            checkCalls++;
            return false;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(checkCalls, 0);
      expect(find.byTooltip('Acceso a notificaciones'), findsNothing);
      expect(find.text('Activa la detección de pagos'), findsNothing);
      expect(find.text('Abrir ajustes'), findsNothing);
      expect(find.byType(NotificationListenerSetupSheet), findsNothing);

      // Incluso si se invoca NotificationListenerSetupSheet.show en iOS, no debe abrirse.
      final homeContext = tester.element(find.byType(HomeScreen));
      final result = await NotificationListenerSetupSheet.show(
        homeContext,
        initialEnabled: false,
      );
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(find.byType(NotificationListenerSetupSheet), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
      'HomeScreen on desktop hides both iOS Shortcuts and Android notification listener prompts',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await tester.pumpWidget(
        CuadraLoApp(
          contactRepository: contactRepository,
          expenseRepository: expenseRepository,
          deviceContactsGateway: _FakeDeviceContactsGateway(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Configurar Atajos de Apple'), findsNothing);
      expect(find.text('Activa la captura con Apple Pay'), findsNothing);
      expect(find.byTooltip('Acceso a notificaciones'), findsNothing);
      expect(find.text('Activa la detección de pagos'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
