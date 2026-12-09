import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';
import '../../domain/entities/detected_expense_draft.dart';
import '../../domain/entities/expense.dart';
import '../../domain/services/device_contacts_gateway.dart';
import '../../domain/services/phone_number_normalizer.dart';
import '../../domain/services/split_calculator.dart';
import '../controllers/dashboard_controller.dart';
import '../utils/formatters.dart';

/// Resultado devuelto al cerrar el modal de reparto rápido.
enum SplitExpenseSheetOutcome {
  saved,
  discarded,
  dismissed,
}

/// Pantalla modal completa de reparto rápido para registrar un gasto compartido,
/// tanto a partir de un pago detectado (Apple Pay / Android) como de forma manual.
class SplitExpenseSheet extends StatefulWidget {
  const SplitExpenseSheet({
    super.key,
    required this.controller,
    required this.deviceContactsGateway,
    this.draft,
  });

  final DashboardController controller;
  final DeviceContactsGateway deviceContactsGateway;

  /// Si es distinto de `null`, precarga comercio, importe, fecha y origen del pago.
  final DetectedExpenseDraft? draft;

  static Future<SplitExpenseSheetOutcome?> show(
    BuildContext context, {
    required DashboardController controller,
    required DeviceContactsGateway deviceContactsGateway,
    DetectedExpenseDraft? draft,
  }) {
    return showModalBottomSheet<SplitExpenseSheetOutcome>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.94,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SplitExpenseSheet(
            controller: controller,
            deviceContactsGateway: deviceContactsGateway,
            draft: draft,
          ),
        ),
      ),
    );
  }

  @override
  State<SplitExpenseSheet> createState() => _SplitExpenseSheetState();
}

class _SplitExpenseSheetState extends State<SplitExpenseSheet> {
  late final TextEditingController _merchantController;
  late final TextEditingController _amountController;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _searchFocusNode = FocusNode();
  final GlobalKey _searchSectionKey = GlobalKey();
  double _lastBottomInset = 0;
  bool _ensureSearchScheduled = false;

  final List<SelectedDebtor> _selectedDebtors = <SelectedDebtor>[];
  final Map<String, TextEditingController> _exactControllers =
      <String, TextEditingController>{};
  final Map<String, String> _lastSyncedExactValues = <String, String>{};
  final Set<String> _manuallyEditedExactKeys = <String>{};

  SplitMode _splitMode = SplitMode.equal;
  bool _includePayer = true;
  bool _isSaving = false;
  bool _isProgrammaticExactUpdate = false;
  int _manualGuestCounter = 0;

  DeviceContactsPermission _contactsPermission =
      DeviceContactsPermission.denied;
  bool _isLoadingDeviceContacts = false;
  List<DeviceContactCandidate> _deviceContacts = const [];
  String? _formError;

  bool get _isDetectedDraft => widget.draft != null;

  ExpenseSource get _source => widget.draft?.source ?? ExpenseSource.manual;

  DateTime get _paidAt => widget.draft?.detectedAt ?? DateTime.now();

  double? get _parsedTotalAmount =>
      SpanishFormatters.parseAmount(_amountController.text);

  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    _merchantController = TextEditingController(text: draft?.merchant ?? '');
    _amountController = TextEditingController(
      text: draft != null
          ? SpanishFormatters.formatEditableAmount(draft.amount)
          : '',
    );

    _merchantController.addListener(_onFieldChanged);
    _amountController.addListener(_onTotalAmountChanged);
    _searchController.addListener(_onSearchChanged);
    _searchFocusNode.addListener(_onSearchFocusChanged);

    _initDeviceContacts();
  }

  @override
  void dispose() {
    _merchantController.dispose();
    _amountController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _searchFocusNode.dispose();
    for (final controller in _exactControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onFieldChanged() {
    if (!mounted) return;
    setState(() {
      _formError = null;
    });
  }

  void _onSearchFocusChanged() {
    if (!mounted) return;
    if (_searchFocusNode.hasFocus) {
      _scheduleEnsureSearchVisible(animate: true);
    }
  }

  void _onSearchChanged() {
    if (!mounted) return;
    setState(() {
      _formError = null;
    });
    if (_searchFocusNode.hasFocus) {
      _scheduleEnsureSearchVisible(animate: false);
    }
  }

  void _scheduleEnsureSearchVisible({required bool animate}) {
    if (_ensureSearchScheduled) return;
    _ensureSearchScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureSearchScheduled = false;
      if (!mounted || !_searchFocusNode.hasFocus) return;
      final searchContext = _searchSectionKey.currentContext;
      if (searchContext == null) return;
      Scrollable.ensureVisible(
        searchContext,
        alignment: 0.0,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        duration:
            animate ? const Duration(milliseconds: 180) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onTotalAmountChanged() {
    if (!mounted) return;
    setState(() {
      _formError = null;
      _syncExactAmountsIfAuto();
    });
  }

  void _onExactFieldChanged(String selectionKey) {
    if (_isProgrammaticExactUpdate || !mounted) return;
    final currentText = _exactControllers[selectionKey]?.text.trim() ?? '';
    final syncedText = _lastSyncedExactValues[selectionKey] ?? '';

    if (currentText == syncedText) {
      _manuallyEditedExactKeys.remove(selectionKey);
    } else {
      _manuallyEditedExactKeys.add(selectionKey);
    }

    final allEmpty = _selectedDebtors.every(
      (debtor) => (_exactControllers[debtor.selectionKey]?.text.trim() ?? '').isEmpty,
    );
    if (allEmpty) {
      _manuallyEditedExactKeys.clear();
    }

    setState(() {
      _formError = null;
    });
  }

  Future<void> _initDeviceContacts() async {
    setState(() => _isLoadingDeviceContacts = true);
    final status = await widget.deviceContactsGateway.checkPermission();
    if (!mounted) return;

    if (status.canRead) {
      final contacts = await widget.deviceContactsGateway.fetchContacts();
      if (!mounted) return;
      setState(() {
        _contactsPermission = status;
        _deviceContacts = contacts;
        _isLoadingDeviceContacts = false;
      });
    } else {
      setState(() {
        _contactsPermission = status;
        _isLoadingDeviceContacts = false;
      });
    }
  }

  Future<void> _requestDeviceContactsPermission() async {
    setState(() => _isLoadingDeviceContacts = true);
    final status = await widget.deviceContactsGateway.requestPermission();
    if (!mounted) return;

    if (status.canRead) {
      final contacts = await widget.deviceContactsGateway.fetchContacts();
      if (!mounted) return;
      setState(() {
        _contactsPermission = status;
        _deviceContacts = contacts;
        _isLoadingDeviceContacts = false;
      });
    } else {
      setState(() {
        _contactsPermission = status;
        _isLoadingDeviceContacts = false;
      });
    }
  }

  bool _isSelected(SelectedDebtor candidate) {
    return _selectedDebtors.any((item) => _matchesDebtor(item, candidate));
  }

  bool _matchesDebtor(SelectedDebtor a, SelectedDebtor b) {
    if (a.selectionKey == b.selectionKey) return true;
    if (a.existingContactId != null &&
        b.existingContactId != null &&
        a.existingContactId == b.existingContactId) {
      return true;
    }
    if (a.deviceContactId != null &&
        b.deviceContactId != null &&
        a.deviceContactId == b.deviceContactId) {
      return true;
    }
    if (a.phoneNumber != null &&
        b.phoneNumber != null &&
        a.phoneNumber!.isNotEmpty &&
        a.phoneNumber == b.phoneNumber) {
      return true;
    }
    return false;
  }

  void _toggleDebtor(SelectedDebtor candidate) {
    setState(() {
      _formError = null;
      final existingIndex = _selectedDebtors.indexWhere(
        (item) => _matchesDebtor(item, candidate),
      );
      if (existingIndex >= 0) {
        final removed = _selectedDebtors.removeAt(existingIndex);
        _disposeExactState(removed.selectionKey);
      } else {
        _selectedDebtors.add(candidate);
        _ensureExactController(candidate.selectionKey);
      }
      _syncExactAmountsIfAuto();
    });
  }

  void _removeDebtor(SelectedDebtor debtor) {
    setState(() {
      _formError = null;
      _selectedDebtors.removeWhere(
        (item) => item.selectionKey == debtor.selectionKey,
      );
      _disposeExactState(debtor.selectionKey);
      _syncExactAmountsIfAuto();
    });
  }

  void _disposeExactState(String selectionKey) {
    _exactControllers.remove(selectionKey)?.dispose();
    _lastSyncedExactValues.remove(selectionKey);
    _manuallyEditedExactKeys.remove(selectionKey);
  }

  TextEditingController _ensureExactController(
    String selectionKey, {
    double? initialAmount,
  }) {
    return _exactControllers.putIfAbsent(selectionKey, () {
      final initialText = initialAmount != null && initialAmount > 0
          ? SpanishFormatters.formatEditableAmount(initialAmount)
          : '';
      _lastSyncedExactValues.putIfAbsent(selectionKey, () => initialText);
      final controller = TextEditingController(text: initialText);
      controller.addListener(() => _onExactFieldChanged(selectionKey));
      return controller;
    });
  }

  void _onSplitModeChanged(SplitMode mode) {
    if (_splitMode == mode) return;
    setState(() {
      _splitMode = mode;
      _formError = null;
      if (mode == SplitMode.exact) {
        _syncExactAmountsIfAuto();
      }
    });
  }

  void _syncExactAmountsIfAuto() {
    if (_manuallyEditedExactKeys.isNotEmpty) return;

    final shares = _currentEqualShares();
    _isProgrammaticExactUpdate = true;
    try {
      if (_selectedDebtors.isEmpty || shares.length != _selectedDebtors.length) {
        for (final debtor in _selectedDebtors) {
          final controller = _ensureExactController(debtor.selectionKey);
          _lastSyncedExactValues[debtor.selectionKey] = '';
          if (controller.text.isNotEmpty) {
            controller.text = '';
          }
        }
        return;
      }

      for (var i = 0; i < _selectedDebtors.length; i++) {
        final key = _selectedDebtors[i].selectionKey;
        final formatted = SpanishFormatters.formatEditableAmount(shares[i]);
        final controller = _ensureExactController(key);
        _lastSyncedExactValues[key] = formatted;
        if (controller.text != formatted) {
          controller.text = formatted;
        }
      }
    } finally {
      _isProgrammaticExactUpdate = false;
    }
  }

  Future<void> _showAddManualGuestDialog() async {
    final created = await showDialog<SelectedDebtor>(
      context: context,
      builder: (_) => _AddManualGuestDialog(
        nextSelectionKey: () => 'manual:${++_manualGuestCounter}',
      ),
    );

    if (created != null && mounted) {
      setState(() {
        _formError = null;
        _selectedDebtors.add(created);
        _ensureExactController(created.selectionKey);
        _syncExactAmountsIfAuto();
      });
    }
  }

  List<SelectedDebtor> _buildSearchCandidates() {
    final query = _searchController.text.trim().toLowerCase();
    final savedContacts = widget.controller.savedContacts;

    final candidates = <SelectedDebtor>[];
    final seenDeviceIds = <String>{};
    final seenPhones = <String>{};

    for (final contact in savedContacts) {
      if (contact.deviceContactId != null &&
          contact.deviceContactId!.isNotEmpty) {
        seenDeviceIds.add(contact.deviceContactId!);
      }
      if (contact.phoneNumber != null && contact.phoneNumber!.isNotEmpty) {
        seenPhones.add(contact.phoneNumber!);
      }
      candidates.add(SelectedDebtor.fromContact(contact));
    }

    for (final deviceContact in _deviceContacts) {
      if (seenDeviceIds.contains(deviceContact.deviceContactId)) continue;
      if (deviceContact.phoneNumber != null &&
          seenPhones.contains(deviceContact.phoneNumber)) {
        continue;
      }
      candidates.add(
        SelectedDebtor.fromDevice(
          deviceContactId: deviceContact.deviceContactId,
          displayName: deviceContact.displayName,
          phoneNumber: deviceContact.phoneNumber,
        ),
      );
    }

    final filtered = query.isEmpty
        ? candidates
        : candidates.where((candidate) {
            final nameMatches =
                candidate.displayName.toLowerCase().contains(query);
            final phoneMatches = candidate.phoneNumber
                    ?.toLowerCase()
                    .contains(query) ??
                false;
            return nameMatches || phoneMatches;
          }).toList();

    filtered.sort(
      (a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
    return filtered;
  }

  List<double> _currentEqualShares() {
    final total = _parsedTotalAmount;
    if (total == null || total <= 0 || _selectedDebtors.isEmpty) {
      return const [];
    }
    return SplitCalculator.calculateEqualShares(
      totalAmount: total,
      debtorCount: _selectedDebtors.length,
      includePayer: _includePayer,
    );
  }

  SplitValidationResult _currentExactValidation() {
    final total = _parsedTotalAmount ?? 0;
    final amounts = _selectedDebtors.map((debtor) {
      final text = _exactControllers[debtor.selectionKey]?.text ?? '';
      return SpanishFormatters.parseAmount(text);
    }).toList();

    return SplitCalculator.validateExactAmounts(
      totalAmount: total,
      debtorAmounts: amounts,
    );
  }

  Future<void> _saveExpense() async {
    final merchant = _merchantController.text.trim();
    final total = _parsedTotalAmount;

    if (merchant.isEmpty) {
      setState(() {
        _formError = 'Introduce el comercio o concepto del gasto.';
      });
      return;
    }

    if (total == null || total <= 0) {
      setState(() {
        _formError = 'Introduce un importe total válido mayor que 0 €.';
      });
      return;
    }

    if (_selectedDebtors.isEmpty) {
      setState(() {
        _formError = 'Selecciona al menos una persona para repartir el gasto.';
      });
      return;
    }

    final allocations = <DebtorAllocation>[];

    if (_splitMode == SplitMode.equal) {
      final shares = _currentEqualShares();
      if (shares.length != _selectedDebtors.length ||
          shares.any((share) => share <= 0)) {
        setState(() {
          _formError =
              'El importe total es demasiado pequeño para dividirlo entre tantas personas.';
        });
        return;
      }
      for (var i = 0; i < _selectedDebtors.length; i++) {
        allocations.add(
          DebtorAllocation(
            debtor: _selectedDebtors[i],
            amountOwed: shares[i],
          ),
        );
      }
    } else {
      final validation = _currentExactValidation();
      if (!validation.isValid) {
        setState(() {
          _formError = validation.errorMessage;
        });
        return;
      }
      for (final debtor in _selectedDebtors) {
        final rawText = _exactControllers[debtor.selectionKey]?.text ?? '';
        final amount = SpanishFormatters.parseAmount(rawText)!;
        allocations.add(
          DebtorAllocation(
            debtor: debtor,
            amountOwed: SplitCalculator.fromCents(SplitCalculator.toCents(amount)),
          ),
        );
      }
    }

    setState(() {
      _isSaving = true;
      _formError = null;
    });

    try {
      await widget.controller.createSharedExpense(
        merchant: merchant,
        totalAmount: SplitCalculator.fromCents(SplitCalculator.toCents(total)),
        source: _source,
        paidAt: _paidAt,
        allocations: allocations,
      );

      if (mounted) {
        Navigator.of(context).pop(SplitExpenseSheetOutcome.saved);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _formError = 'No se ha podido guardar el gasto. Inténtalo de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final frequentContacts = widget.controller.frequentContacts;
    final searchCandidates = _buildSearchCandidates();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isKeyboardOpen = bottomInset > 0;

    if (bottomInset > _lastBottomInset && _searchFocusNode.hasFocus) {
      _scheduleEnsureSearchVisible(animate: false);
    }
    _lastBottomInset = bottomInset;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      resizeToAvoidBottomInset: true,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compactChrome = isKeyboardOpen || constraints.maxHeight < 480;
          final pinFooter = constraints.maxHeight >= 240;

          return Column(
            children: [
              _buildHeader(theme, colorScheme, compact: compactChrome),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: _scrollController,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    compactChrome ? 12 : 16,
                    20,
                    24,
                  ),
                  children: [
                    _buildExpenseDetailsSection(theme),
                    const SizedBox(height: 24),
                    _buildDebtorsSection(
                      theme,
                      colorScheme,
                      frequentContacts: frequentContacts,
                      searchCandidates: searchCandidates,
                    ),
                    const SizedBox(height: 24),
                    _buildSplitModeSection(theme, colorScheme),
                    if (_formError != null) ...[
                      const SizedBox(height: 16),
                      _buildFormErrorBanner(theme, colorScheme),
                    ],
                    if (!pinFooter) ...[
                      const SizedBox(height: 20),
                      _buildFooterActions(colorScheme),
                    ],
                  ],
                ),
              ),
              if (pinFooter) ...[
                const Divider(height: 1),
                _buildFooter(
                  colorScheme,
                  isKeyboardOpen: isKeyboardOpen,
                  compact: compactChrome,
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildFormErrorBanner(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            color: colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _formError!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    ColorScheme colorScheme, {
    required bool compact,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        compact ? 6 : 14,
        12,
        compact ? 6 : 12,
      ),
      child: Row(
        children: [
          Icon(
            _isDetectedDraft
                ? Icons.payments_outlined
                : Icons.receipt_long_outlined,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _isDetectedDraft ? 'Pago detectado' : 'Nuevo gasto compartido',
                  style: compact
                      ? theme.textTheme.titleMedium
                      : theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!compact)
                  Text(
                    SpanishFormatters.formatDateTime(_paidAt),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Chip(
            label: Text(SpanishFormatters.expenseSourceLabel(_source)),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close),
            onPressed: () =>
                Navigator.of(context).pop(SplitExpenseSheetOutcome.dismissed),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseDetailsSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Datos del gasto', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _merchantController,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Comercio o concepto',
            hintText: 'Ej. Mercadona, Cena, Cine...',
            prefixIcon: const Icon(Icons.storefront_outlined),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Importe total',
            hintText: '0,00',
            prefixIcon: const Icon(Icons.euro_outlined),
            suffixText: '€',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDebtorsSection(
    ThemeData theme,
    ColorScheme colorScheme, {
    required List<Contact> frequentContacts,
    required List<SelectedDebtor> searchCandidates,
  }) {
    final visibleCandidates = searchCandidates.take(15).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '¿Con quién lo compartes?',
                style: theme.textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: _showAddManualGuestDialog,
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: const Text('+ Añadir por nombre'),
            ),
          ],
        ),
        if (_selectedDebtors.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedDebtors.map((debtor) {
              return InputChip(
                avatar: CircleAvatar(
                  child: Text(
                    SpanishFormatters.initials(debtor.displayName),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
                label: Text(debtor.displayName),
                onDeleted: () => _removeDebtor(debtor),
              );
            }).toList(),
          ),
        ],
        if (frequentContacts.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Frecuentes y recientes',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: frequentContacts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final contact = frequentContacts[index];
                final candidate = SelectedDebtor.fromContact(contact);
                final selected = _isSelected(candidate);
                return InkWell(
                  onTap: () => _toggleDebtor(candidate),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 78,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? colorScheme.primaryContainer
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.5,
                            ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? colorScheme.primary
                            : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: selected
                              ? colorScheme.primary
                              : colorScheme.secondaryContainer,
                          foregroundColor: selected
                              ? colorScheme.onPrimary
                              : colorScheme.onSecondaryContainer,
                          child: selected
                              ? const Icon(Icons.check, size: 18)
                              : Text(
                                  SpanishFormatters.initials(
                                    contact.displayName,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          contact.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 14),
        _buildContactsPermissionBanner(theme, colorScheme),
        KeyedSubtree(
          key: _searchSectionKey,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              textInputAction: TextInputAction.search,
              scrollPadding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
              decoration: InputDecoration(
                labelText: 'Buscar contactos',
                hintText: 'Nombre o teléfono',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpiar búsqueda',
                        icon: const Icon(Icons.clear),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ),
        if (_isLoadingDeviceContacts) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        if (visibleCandidates.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: List.generate(visibleCandidates.length, (index) {
                final candidate = visibleCandidates[index];
                final selected = _isSelected(candidate);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CheckboxListTile(
                      value: selected,
                      onChanged: (_) => _toggleDebtor(candidate),
                      controlAffinity: ListTileControlAffinity.trailing,
                      dense: true,
                      secondary: CircleAvatar(
                        radius: 16,
                        child: Text(
                          SpanishFormatters.initials(candidate.displayName),
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      title: Text(candidate.displayName),
                      subtitle: Text(
                        candidate.phoneNumber ??
                            (candidate.isManual
                                ? 'Invitado manual'
                                : 'Sin teléfono'),
                      ),
                    ),
                    if (index < visibleCandidates.length - 1)
                      const Divider(height: 1),
                  ],
                );
              }),
            ),
          ),
        ] else if (_searchController.text.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'No se han encontrado contactos para "${_searchController.text.trim()}". '
            'Puedes añadirlo con "+ Añadir por nombre".',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildContactsPermissionBanner(
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    if (_contactsPermission.canRead) {
      return const SizedBox.shrink();
    }

    if (_contactsPermission == DeviceContactsPermission.unsupported) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              Icons.info_outline,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Agenda del dispositivo no disponible en este equipo. '
                'Usa contactos guardados o "+ Añadir por nombre".',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isPermanent =
        _contactsPermission == DeviceContactsPermission.permanentlyDenied;

    return Card(
      elevation: 0,
      color: colorScheme.secondaryContainer.withValues(alpha: 0.55),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              Icons.contacts_outlined,
              color: colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isPermanent
                    ? 'Permiso de contactos denegado. Ábrelo en Ajustes o añade personas por nombre.'
                    : 'Accede a tu agenda para seleccionar contactos reales al instante.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: isPermanent
                  ? widget.deviceContactsGateway.openAppSettings
                  : _requestDeviceContactsPermission,
              child: Text(isPermanent ? 'Ajustes' : 'Permitir'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitModeSection(ThemeData theme, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Modo de reparto', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<SplitMode>(
            segments: const [
              ButtonSegment<SplitMode>(
                value: SplitMode.equal,
                label: Text('A partes iguales'),
                icon: Icon(Icons.balance_outlined),
              ),
              ButtonSegment<SplitMode>(
                value: SplitMode.exact,
                label: Text('Importes exactos'),
                icon: Icon(Icons.tune_outlined),
              ),
            ],
            selected: <SplitMode>{_splitMode},
            onSelectionChanged: (selection) =>
                _onSplitModeChanged(selection.first),
          ),
        ),
        const SizedBox(height: 12),
        if (_splitMode == SplitMode.equal)
          _buildEqualSplitContent(theme, colorScheme)
        else
          _buildExactSplitContent(theme, colorScheme),
      ],
    );
  }

  Widget _buildEqualSplitContent(ThemeData theme, ColorScheme colorScheme) {
    final shares = _currentEqualShares();
    final debtorCount = _selectedDebtors.length;
    final totalParticipants = _includePayer ? debtorCount + 1 : debtorCount;
    final total = _parsedTotalAmount;
    final totalOwedByDebtors = shares.fold<double>(0.0, (a, b) => a + b);
    final payerPart = (total != null && total > 0)
        ? (total - totalOwedByDebtors).clamp(0.0, total)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _includePayer,
          onChanged: (value) => setState(() {
            _includePayer = value;
            _formError = null;
            _syncExactAmountsIfAuto();
          }),
          title: const Text('Incluirme a mí en el reparto'),
          subtitle: Text(
            debtorCount == 0
                ? 'Tu parte se descontará del total sin generar deuda contigo.'
                : _includePayer
                    ? 'Se divide entre $totalParticipants personas (tú + $debtorCount). Solo se crean deudas para los demás.'
                    : 'El total se reparte únicamente entre $debtorCount persona${debtorCount == 1 ? '' : 's'}.',
          ),
        ),
        if (_selectedDebtors.isNotEmpty && shares.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_includePayer) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Tu parte (ya pagada)',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        SpanishFormatters.formatCurrency(payerPart),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                ],
                ...List.generate(_selectedDebtors.length, (index) {
                  final debtor = _selectedDebtors[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            debtor.displayName,
                            style: theme.textTheme.bodyMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          SpanishFormatters.formatCurrency(shares[index]),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExactSplitContent(ThemeData theme, ColorScheme colorScheme) {
    if (_selectedDebtors.isEmpty) {
      return Text(
        'Selecciona al menos una persona arriba para indicar cuánto debe cada una.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }

    final validation = _currentExactValidation();
    final exceedsTotal = validation.remainingAmount < -0.001;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ..._selectedDebtors.map((debtor) {
          final controller = _ensureExactController(debtor.selectionKey);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        debtor.displayName,
                        style: theme.textTheme.bodyLarge,
                      ),
                      if (debtor.isManual)
                        Text(
                          'Invitado manual',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 124,
                  child: TextField(
                    controller: controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.end,
                    decoration: InputDecoration(
                      hintText: '0,00',
                      suffixText: '€',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: exceedsTotal
                ? colorScheme.errorContainer
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Total asignado a deudores',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    SpanishFormatters.formatCurrency(validation.assignedTotal),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: exceedsTotal
                          ? colorScheme.onErrorContainer
                          : colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      exceedsTotal
                          ? 'Exceso sobre el total'
                          : 'Tu parte / resto',
                      style: theme.textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    SpanishFormatters.formatCurrency(
                      validation.remainingAmount.abs(),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: exceedsTotal
                          ? colorScheme.onErrorContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (exceedsTotal && validation.errorMessage != null) ...[
                const SizedBox(height: 6),
                Text(
                  validation.errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(
    ColorScheme colorScheme, {
    required bool isKeyboardOpen,
    required bool compact,
  }) {
    return SafeArea(
      top: false,
      bottom: !isKeyboardOpen,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          compact ? 8 : 12,
          20,
          compact ? 8 : 16,
        ),
        child: _buildFooterActions(colorScheme),
      ),
    );
  }

  Widget _buildFooterActions(ColorScheme colorScheme) {
    return Row(
      children: [
        if (_isDetectedDraft) ...[
          OutlinedButton(
            onPressed: _isSaving
                ? null
                : () => Navigator.of(context)
                    .pop(SplitExpenseSheetOutcome.discarded),
            child: const Text('Descartar gasto'),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: FilledButton.icon(
            onPressed: _isSaving ? null : _saveExpense,
            icon: _isSaving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.onPrimary,
                    ),
                  )
                : const Icon(Icons.check),
            label: Text(
              _isSaving ? 'Guardando...' : 'Guardar gasto compartido',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

class _AddManualGuestDialog extends StatefulWidget {
  const _AddManualGuestDialog({
    required this.nextSelectionKey,
  });

  final String Function() nextSelectionKey;

  @override
  State<_AddManualGuestDialog> createState() => _AddManualGuestDialogState();
}

class _AddManualGuestDialogState extends State<_AddManualGuestDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Introduce un nombre.');
      return;
    }

    Navigator.of(context).pop(
      SelectedDebtor.manual(
        selectionKey: widget.nextSelectionKey(),
        displayName: trimmed,
        phoneNumber: PhoneNumberNormalizer.normalize(_phoneController.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Añadir persona por nombre'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej. Carlos',
                errorText: _errorText,
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Teléfono (opcional)',
                hintText: '+34 600 000 000',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Añadir'),
        ),
      ],
    );
  }
}
