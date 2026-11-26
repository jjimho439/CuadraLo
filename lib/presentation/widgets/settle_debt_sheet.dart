import 'package:material_ui/material_ui.dart';

import '../../domain/entities/expense_split.dart';
import '../utils/formatters.dart';

/// Selección devuelta al confirmar una liquidación de deuda.
@immutable
class SettleDebtSelection {
  const SettleDebtSelection({
    required this.paymentMethod,
    required this.settledAt,
  });

  final PaymentMethod paymentMethod;
  final DateTime settledAt;
}

/// Hoja modal para registrar el cobro de una deuda individual o de todas las
/// deudas pendientes de un contacto eligiendo método de pago y fecha.
class SettleDebtSheet extends StatefulWidget {
  const SettleDebtSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amount,
    this.initialDate,
  });

  final String title;
  final String subtitle;
  final double amount;
  final DateTime? initialDate;

  static Future<SettleDebtSelection?> show(
    BuildContext context, {
    required String title,
    required String subtitle,
    required double amount,
    DateTime? initialDate,
  }) {
    return showModalBottomSheet<SettleDebtSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SettleDebtSheet(
        title: title,
        subtitle: subtitle,
        amount: amount,
        initialDate: initialDate,
      ),
    );
  }

  @override
  State<SettleDebtSheet> createState() => _SettleDebtSheetState();
}

class _SettleDebtSheetState extends State<SettleDebtSheet> {
  PaymentMethod _selectedMethod = PaymentMethod.bizum;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate ?? DateTime.now();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      helpText: 'Fecha del cobro',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          8,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              widget.subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Importe a liquidar',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  Text(
                    SpanishFormatters.formatCurrency(widget.amount),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Método de cobro',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PaymentMethod.values.map((method) {
                final isSelected = _selectedMethod == method;
                return ChoiceChip(
                  avatar: Icon(
                    SpanishFormatters.paymentMethodIcon(method),
                    size: 18,
                  ),
                  label: Text(SpanishFormatters.paymentMethodLabel(method)),
                  selected: isSelected,
                  onSelected: (_) {
                    setState(() => _selectedMethod = method);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Text(
              'Fecha de liquidación',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  suffixIcon: const Icon(Icons.edit_calendar_outlined),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                child: Text(
                  SpanishFormatters.formatDate(_selectedDate),
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop(
                        SettleDebtSelection(
                          paymentMethod: _selectedMethod,
                          settledAt: _selectedDate,
                        ),
                      );
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Confirmar cobro'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
