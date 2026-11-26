import 'package:material_ui/material_ui.dart';

import '../controllers/dashboard_controller.dart';
import '../utils/formatters.dart';
import 'empty_state_view.dart';

/// Pestaña "Personas" del dashboard: agrupa cuánto debe cada contacto en total,
/// permite desplegar sus gastos pendientes y liquidar todo o gasto a gasto.
class PeopleTabView extends StatelessWidget {
  const PeopleTabView({
    super.key,
    required this.peopleDebts,
    required this.onRefresh,
    required this.onSettleAll,
    required this.onSettleSplit,
  });

  final List<PersonDebtSummary> peopleDebts;
  final Future<void> Function() onRefresh;
  final void Function(PersonDebtSummary person) onSettleAll;
  final void Function(
    PersonDebtSummary person,
    PersonExpenseSplitItem item,
  ) onSettleSplit;

  @override
  Widget build(BuildContext context) {
    if (peopleDebts.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 48),
            EmptyStateView(
              icon: Icons.people_outline,
              title: 'Sin deudas pendientes',
              subtitle:
                  'Aquí verás cuánto te debe cada persona cuando registres gastos compartidos.',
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
        itemCount: peopleDebts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final person = peopleDebts[index];
          return _PersonDebtCard(
            person: person,
            onSettleAll: () => onSettleAll(person),
            onSettleSplit: (item) => onSettleSplit(person, item),
          );
        },
      ),
    );
  }
}

class _PersonDebtCard extends StatelessWidget {
  const _PersonDebtCard({
    required this.person,
    required this.onSettleAll,
    required this.onSettleSplit,
  });

  final PersonDebtSummary person;
  final VoidCallback onSettleAll;
  final void Function(PersonExpenseSplitItem item) onSettleSplit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pendingCount = person.pendingSplits.length;

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: CircleAvatar(
          backgroundColor: colorScheme.primaryContainer,
          foregroundColor: colorScheme.onPrimaryContainer,
          child: Text(SpanishFormatters.initials(person.contact.displayName)),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                person.contact.displayName,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (person.contact.isManual)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Invitado',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(
          '$pendingCount ${pendingCount == 1 ? 'gasto pendiente' : 'gastos pendientes'}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Text(
          SpanishFormatters.formatCurrency(person.totalPending),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.primary,
          ),
        ),
        children: [
          const Divider(height: 1),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: onSettleAll,
              icon: const Icon(Icons.done_all),
              label: Text(
                'Liquidar todo (${SpanishFormatters.formatCurrency(person.totalPending)})',
              ),
            ),
          ),
          const SizedBox(height: 8),
          ...person.pendingSplits.map((item) {
            return ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                item.expense.merchant,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${SpanishFormatters.formatDate(item.expense.paidAt)} · '
                '${SpanishFormatters.expenseSourceLabel(item.expense.source)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    SpanishFormatters.formatCurrency(item.split.amountOwed),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => onSettleSplit(item),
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
        ],
      ),
    );
  }
}
