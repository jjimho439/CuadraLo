import 'package:flutter/foundation.dart';

import '../../domain/entities/contact.dart';
import '../../domain/entities/expense.dart';
import '../../domain/entities/expense_split.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/repositories/expense_repository.dart';
import '../../domain/services/phone_number_normalizer.dart';

/// Contacto seleccionado en el modal de reparto antes de persistirlo en BD.
@immutable
class SelectedDebtor {
  const SelectedDebtor({
    required this.selectionKey,
    required this.displayName,
    required this.isManual,
    this.existingContactId,
    this.deviceContactId,
    this.phoneNumber,
  });

  factory SelectedDebtor.fromContact(Contact contact) {
    return SelectedDebtor(
      selectionKey: 'local:${contact.id}',
      existingContactId: contact.id,
      deviceContactId: contact.deviceContactId,
      displayName: contact.displayName,
      phoneNumber: contact.phoneNumber,
      isManual: contact.isManual,
    );
  }

  factory SelectedDebtor.fromDevice({
    required String deviceContactId,
    required String displayName,
    String? phoneNumber,
  }) {
    return SelectedDebtor(
      selectionKey: 'device:$deviceContactId',
      deviceContactId: deviceContactId,
      displayName: displayName,
      phoneNumber: phoneNumber,
      isManual: false,
    );
  }

  factory SelectedDebtor.manual({
    required String selectionKey,
    required String displayName,
    String? phoneNumber,
  }) {
    return SelectedDebtor(
      selectionKey: selectionKey,
      displayName: displayName,
      phoneNumber: phoneNumber,
      isManual: true,
    );
  }

  final String selectionKey;
  final String? existingContactId;
  final String? deviceContactId;
  final String displayName;
  final String? phoneNumber;
  final bool isManual;
}

/// Asignación de deuda de un deudor concreto al guardar un gasto compartido.
@immutable
class DebtorAllocation {
  const DebtorAllocation({
    required this.debtor,
    required this.amountOwed,
  });

  final SelectedDebtor debtor;
  final double amountOwed;
}

/// División individual enriquecida con la cabecera de su gasto padre.
@immutable
class PersonExpenseSplitItem {
  const PersonExpenseSplitItem({
    required this.expense,
    required this.split,
  });

  final Expense expense;
  final ExpenseSplit split;
}

/// Resumen agrupado de deuda pendiente de una persona concreta.
@immutable
class PersonDebtSummary {
  const PersonDebtSummary({
    required this.contact,
    required this.totalPending,
    required this.pendingSplits,
  });

  final Contact contact;
  final double totalPending;
  final List<PersonExpenseSplitItem> pendingSplits;
}

/// División individual enriquecida con la entidad del contacto deudor.
@immutable
class SplitWithContact {
  const SplitWithContact({
    required this.split,
    required this.contact,
  });

  final ExpenseSplit split;
  final Contact contact;
}

/// Gasto compartido enriquecido con todas sus divisiones y progreso de cobro.
@immutable
class ExpenseWithSplits {
  const ExpenseWithSplits({
    required this.expense,
    required this.splits,
  });

  final Expense expense;
  final List<SplitWithContact> splits;

  int get paidCount => splits.where((item) => item.split.isPaid).length;

  int get totalSplitsCount => splits.length;

  double get progress =>
      totalSplitsCount == 0 ? 1.0 : paidCount / totalSplitsCount;

  double get pendingAmount => splits
      .where((item) => item.split.isPending)
      .fold(0.0, (sum, item) => sum + item.split.amountOwed);

  double get collectedAmount => splits
      .where((item) => item.split.isPaid)
      .fold(0.0, (sum, item) => sum + item.split.amountOwed);
}

/// Métricas agregadas mostradas en la tarjeta superior del dashboard.
@immutable
class DashboardSummary {
  const DashboardSummary({
    required this.totalPending,
    required this.pendingDebtorsCount,
    required this.activeExpensesCount,
  });

  static const empty = DashboardSummary(
    totalPending: 0,
    pendingDebtorsCount: 0,
    activeExpensesCount: 0,
  );

  final double totalPending;
  final int pendingDebtorsCount;
  final int activeExpensesCount;
}

/// Controlador de estado del Dashboard principal de CuadraLo.
///
/// Depende exclusivamente de las interfaces [ContactRepository] y
/// [ExpenseRepository] para mantener el desacoplamiento respecto a SQLite.
class DashboardController extends ChangeNotifier {
  DashboardController({
    required this.contactRepository,
    required this.expenseRepository,
  });

  final ContactRepository contactRepository;
  final ExpenseRepository expenseRepository;

  bool _isLoading = false;
  String? _errorMessage;
  DashboardSummary _summary = DashboardSummary.empty;
  List<PersonDebtSummary> _peopleDebts = const [];
  List<ExpenseWithSplits> _expenses = const [];
  List<Contact> _savedContacts = const [];
  List<Contact> _frequentContacts = const [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  DashboardSummary get summary => _summary;
  List<PersonDebtSummary> get peopleDebts => _peopleDebts;
  List<ExpenseWithSplits> get expenses => _expenses;
  List<Contact> get savedContacts => _savedContacts;
  List<Contact> get frequentContacts => _frequentContacts;

  /// Carga o refresca todos los datos del dashboard desde los repositorios.
  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        contactRepository.getAllContacts(),
        expenseRepository.getAllExpenses(),
      ]);

      final contacts = results[0] as List<Contact>;
      final expenses = results[1] as List<Expense>;
      final contactById = <String, Contact>{
        for (final contact in contacts) contact.id: contact,
      };

      final splitsPerExpense = await Future.wait(
        expenses.map(
          (expense) => expenseRepository.getSplitsByExpenseId(expense.id),
        ),
      );

      final enrichedExpenses = <ExpenseWithSplits>[];
      final pendingItemsByContact = <String, List<PersonExpenseSplitItem>>{};
      final splitCountByContact = <String, int>{};
      final lastUsedByContact = <String, DateTime>{};

      for (var i = 0; i < expenses.length; i++) {
        final expense = expenses[i];
        final splits = splitsPerExpense[i];
        final enrichedSplits = <SplitWithContact>[];

        for (final split in splits) {
          final contact = contactById[split.contactId] ??
              Contact(
                id: split.contactId,
                displayName: 'Contacto',
                isManual: true,
              );

          enrichedSplits.add(
            SplitWithContact(split: split, contact: contact),
          );

          splitCountByContact[contact.id] =
              (splitCountByContact[contact.id] ?? 0) + 1;
          final previousLastUsed = lastUsedByContact[contact.id];
          if (previousLastUsed == null ||
              expense.paidAt.isAfter(previousLastUsed)) {
            lastUsedByContact[contact.id] = expense.paidAt;
          }

          if (split.isPending) {
            pendingItemsByContact
                .putIfAbsent(contact.id, () => <PersonExpenseSplitItem>[])
                .add(PersonExpenseSplitItem(expense: expense, split: split));
          }
        }

        enrichedSplits.sort(
          (a, b) => a.contact.displayName
              .toLowerCase()
              .compareTo(b.contact.displayName.toLowerCase()),
        );

        enrichedExpenses.add(
          ExpenseWithSplits(expense: expense, splits: enrichedSplits),
        );
      }

      final peopleDebts = <PersonDebtSummary>[];
      var totalPending = 0.0;

      for (final entry in pendingItemsByContact.entries) {
        final contact = contactById[entry.key] ??
            Contact(
              id: entry.key,
              displayName: 'Contacto',
              isManual: true,
            );
        final items = List<PersonExpenseSplitItem>.from(entry.value)
          ..sort((a, b) => b.expense.paidAt.compareTo(a.expense.paidAt));
        final personTotal = items.fold<double>(
          0.0,
          (sum, item) => sum + item.split.amountOwed,
        );
        totalPending += personTotal;

        peopleDebts.add(
          PersonDebtSummary(
            contact: contact,
            totalPending: personTotal,
            pendingSplits: items,
          ),
        );
      }

      peopleDebts.sort((a, b) {
        final amountCompare = b.totalPending.compareTo(a.totalPending);
        if (amountCompare != 0) return amountCompare;
        return a.contact.displayName
            .toLowerCase()
            .compareTo(b.contact.displayName.toLowerCase());
      });

      final frequentContacts = List<Contact>.from(contacts)
        ..sort((a, b) {
          final countA = splitCountByContact[a.id] ?? 0;
          final countB = splitCountByContact[b.id] ?? 0;
          if (countA != countB) return countB.compareTo(countA);

          final lastA = lastUsedByContact[a.id];
          final lastB = lastUsedByContact[b.id];
          if (lastA != null && lastB != null) {
            final dateCompare = lastB.compareTo(lastA);
            if (dateCompare != 0) return dateCompare;
          } else if (lastA != null) {
            return -1;
          } else if (lastB != null) {
            return 1;
          }

          return a.displayName
              .toLowerCase()
              .compareTo(b.displayName.toLowerCase());
        });

      final activeExpensesCount = enrichedExpenses
          .where((item) => item.expense.status != ExpenseStatus.settled)
          .length;

      _savedContacts = contacts;
      _frequentContacts = frequentContacts;
      _expenses = enrichedExpenses;
      _peopleDebts = peopleDebts;
      _summary = DashboardSummary(
        totalPending: totalPending,
        pendingDebtorsCount: peopleDebts.length,
        activeExpensesCount: activeExpensesCount,
      );
    } catch (_) {
      _errorMessage =
          'No se han podido cargar los gastos guardados. Inténtalo de nuevo.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Crea un gasto compartido con sus divisiones, resolviendo o creando cada
  /// contacto en [ContactRepository] para evitar duplicados.
  Future<Expense> createSharedExpense({
    required String merchant,
    required double totalAmount,
    required ExpenseSource source,
    required DateTime paidAt,
    required List<DebtorAllocation> allocations,
  }) async {
    final splits = <ExpenseSplit>[];

    for (final allocation in allocations) {
      final persistedContact = await _resolveOrCreateContact(allocation.debtor);
      splits.add(
        ExpenseSplit(
          id: '',
          expenseId: '',
          contactId: persistedContact.id,
          amountOwed: allocation.amountOwed,
        ),
      );
    }

    final expense = await expenseRepository.createExpenseWithSplits(
      Expense(
        id: '',
        merchant: merchant.trim(),
        totalAmount: totalAmount,
        source: source,
        paidAt: paidAt,
      ),
      splits,
    );

    await load();
    return expense;
  }

  /// Liquida una deuda individual registrando método de pago y fecha.
  Future<void> settleSplit({
    required String splitId,
    required PaymentMethod paymentMethod,
    required DateTime settledAt,
  }) async {
    await expenseRepository.settleSplit(
      splitId: splitId,
      paymentMethod: paymentMethod,
      settledAt: settledAt,
    );
    await load();
  }

  /// Revierte a pendiente una deuda que se marcó como cobrada.
  Future<void> revertSplitSettlement(String splitId) async {
    await expenseRepository.revertSplitSettlement(splitId);
    await load();
  }

  /// Liquida todas las deudas pendientes de un contacto de una sola vez.
  Future<void> settleAllForContact({
    required String contactId,
    required PaymentMethod paymentMethod,
    required DateTime settledAt,
  }) async {
    await expenseRepository.settleAllPendingSplitsForContact(
      contactId: contactId,
      paymentMethod: paymentMethod,
      settledAt: settledAt,
    );
    await load();
  }

  /// Elimina un gasto y todas sus divisiones en cascada.
  Future<void> deleteExpense(String expenseId) async {
    await expenseRepository.deleteExpense(expenseId);
    await load();
  }

  Future<Contact> _resolveOrCreateContact(SelectedDebtor debtor) async {
    if (debtor.existingContactId != null &&
        debtor.existingContactId!.isNotEmpty) {
      final existing =
          await contactRepository.getContactById(debtor.existingContactId!);
      if (existing != null) return existing;
    }

    final normalizedPhone = PhoneNumberNormalizer.normalize(debtor.phoneNumber);

    if (debtor.deviceContactId != null && debtor.deviceContactId!.isNotEmpty) {
      final byDevice = await contactRepository.getContactByDeviceId(
        debtor.deviceContactId!,
      );
      if (byDevice != null) return byDevice;
    }

    if (normalizedPhone != null && normalizedPhone.isNotEmpty) {
      final byPhone = await contactRepository.getContactByPhoneNumber(
        normalizedPhone,
      );
      if (byPhone != null) return byPhone;
    }

    return contactRepository.createContact(
      Contact(
        id: '',
        deviceContactId: debtor.deviceContactId,
        displayName: debtor.displayName.trim(),
        phoneNumber: normalizedPhone,
        isManual: debtor.isManual,
      ),
    );
  }
}
