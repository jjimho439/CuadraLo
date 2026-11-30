import 'package:material_ui/material_ui.dart';

import '../../domain/entities/expense.dart';
import '../controllers/dashboard_controller.dart';
import '../utils/formatters.dart';
import 'empty_state_view.dart';

/// Pestaña "Gastos" del dashboard: historial cronológico con estado, barra de
/// progreso de cobro y detalle desplegable por deudor.
class ExpensesTabView extends StatelessWidget {
  const ExpensesTabView({
    super.key,
    required this.expenses,
    required this.onRefresh,
    required this.onSettleSplit,
    required this.onRevertSplit,
    required this.onDeleteExpense,
  });

  final List<ExpenseWithSplits> expenses;
  final Future<void> Function() onRefresh;
  final void Function(ExpenseWithSplits expense, SplitWithContact split)
      onSettleSplit;
  final void Function(ExpenseWithSplits expense, SplitWithContact split)
      onRevertSplit;
  final void Function(ExpenseWithSplits expense) onDeleteExpense;

  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 48),
            EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'Todavía no hay gastos',
              subtitle:
                  'Los pagos que decidas compartir aparecerán ordenados cronológicamente aquí.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: expenses.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = expenses[index];
          return _ExpenseCard(
            item: item,
            onSettleSplit: (split) => onSettleSplit(item, split),
            onRevertSplit: (split) => onRevertSplit(item, split),
            onDeleteExpense: () => onDeleteExpense(item),
          );
        },
      ),
    );
  }
}

class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({
    required this.item,
    required this.onSettleSplit,
    required this.onRevertSplit,
    required this.onDeleteExpense,
  });

  final ExpenseWithSplits item;
  final void Function(SplitWithContact split) onSettleSplit;
  final void Function(SplitWithContact split) onRevertSplit;
  final VoidCallback onDeleteExpense;

  Color _statusBackground(ColorScheme colorScheme) {
    switch (item.expense.status) {
      case ExpenseStatus.pending:
        return colorScheme.errorContainer;
      case ExpenseStatus.partial:
        return colorScheme.tertiaryContainer;
      case ExpenseStatus.settled:
        return colorScheme.primaryContainer;
    }
  }

  Color _statusForeground(ColorScheme colorScheme) {
    switch (item.expense.status) {
      case ExpenseStatus.pending:
        return colorScheme.onErrorContainer;
      case ExpenseStatus.partial:
        return colorScheme.onTertiaryContainer;
      case ExpenseStatus.settled:
        return colorScheme.onPrimaryContainer;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progressText = SpanishFormatters.paymentProgressLabel(
      paidCount: item.paidCount,
      totalCount: item.totalSplitsCount,
    );

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        title: Row(
          children: [
            Expanded(
              child: Text(
                item.expense.merchant,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              SpanishFormatters.formatCurrency(item.expense.totalAmount),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _statusBackground(colorScheme),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      SpanishFormatters.expenseStatusLabel(item.expense.status),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: _statusForeground(colorScheme),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${SpanishFormatters.formatDate(item.expense.paidAt)} · '
                      '${SpanishFormatters.expenseSourceLabel(item.expense.source)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: item.progress,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    progressText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (item.pendingAmount > 0.004)
                    Text(
                      'Pendiente: ${SpanishFormatters.formatCurrency(item.pendingAmount)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        children: [
          const Divider(height: 1),
          const SizedBox(height: 6),
          ...item.splits.map((splitItem) {
            final split = splitItem.split;
            final isPaid = split.isPaid;
            final methodText = split.paymentMethod != null
                ? SpanishFormatters.paymentMethodLabel(split.paymentMethod!)
                : null;
            final dateText = split.settledAt != null
                ? SpanishFormatters.formatDate(split.settledAt!)
                : null;

            return ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: isPaid
                    ? colorScheme.primaryContainer
                    : colorScheme.surfaceContainerHighest,
                child: Icon(
                  isPaid ? Icons.check : Icons.schedule,
                  size: 16,
                  color: isPaid
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
                ),
              ),
              title: Text(splitItem.contact.displayName),
              subtitle: Text(
                isPaid
                    ? 'Pagado${methodText != null ? ' · $methodText' : ''}'
                        '${dateText != null ? ' · $dateText' : ''}'
                    : 'Pendiente de cobro',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    SpanishFormatters.formatCurrency(split.amountOwed),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: isPaid ? TextDecoration.lineThrough : null,
                      color: isPaid ? colorScheme.onSurfaceVariant : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isPaid)
                    TextButton(
                      onPressed: () => onRevertSplit(splitItem),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Deshacer'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => onSettleSplit(splitItem),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text('Cobrar'),
                    ),
                ],
              ),
            );
          }),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onDeleteExpense,
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: colorScheme.error,
              ),
              label: Text(
                'Eliminar gasto',
                style: TextStyle(color: colorScheme.error),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
