import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../application/budget.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'budget_view.dart';

/// Colore di una barra del budget: neutro finché va bene, attenzione oltre il 90%, errore oltre il budget.
Color _statusColor(BudgetStatus status) => switch (status) {
      BudgetStatus.ok => AppColors.water,
      BudgetStatus.warning => AppColors.attention,
      BudgetStatus.over => AppColors.error,
    };

/// Budget previsto confrontato con lo speso; senza budget, il pulsante per fissarlo (a chi può modificare).
class BudgetPlanCard extends StatelessWidget {
  const BudgetPlanCard({super.key, required this.trip, required this.summary, this.today});

  final Trip trip;
  final BudgetSummary summary;

  /// Oggi, per la stima a viaggio in corso (nei test una data fissa).
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final plan = BudgetPlan.of(trip, summary, today ?? DateTime.now());
    if (plan == null) {
      if (!trip.role.canEdit) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('set-budget'),
          onPressed: () => showBudgetDialog(context, trip),
          icon: const Icon(Icons.savings_outlined),
          label: Text(l10n.budgetPlanSet),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final budget = trip.budget!;
    final currency = trip.currency;
    String money(int cents) => Fmt.money(cents, currency);
    final over = plan.remainingCents < 0;
    return Container(
      key: const Key('budget-plan'),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
      decoration: BoxDecoration(border: Border.all(color: AppColors.contour), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.budgetPlanTitle, style: textTheme.titleSmall),
                    Text(
                      budget.perPerson
                          ? l10n.budgetPlanPerPersonNote(money(budget.totalCents ?? plan.plannedCents ~/ plan.people), plan.people)
                          : l10n.budgetPlanGroupNote,
                      style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              if (trip.role.canEdit)
                IconButton(
                  key: const Key('edit-budget'),
                  tooltip: l10n.budgetPlanEdit,
                  onPressed: () => showBudgetDialog(context, trip),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Bar(ratio: plan.ratio, color: _statusColor(plan.status), height: 10),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      l10n.budgetPlanSpentOf(money(plan.spentCents), money(plan.plannedCents)),
                      key: const Key('budget-plan-spent'),
                      style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      over ? l10n.budgetPlanOver(money(-plan.remainingCents)) : l10n.budgetPlanLeft(money(plan.remainingCents)),
                      style: textTheme.bodyMedium?.copyWith(color: over ? AppColors.error : AppColors.muted, fontWeight: over ? FontWeight.w600 : null),
                    ),
                  ],
                ),
                if (plan.forecastCents case final forecast?) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.trending_up, size: 18, color: forecast > plan.plannedCents ? AppColors.attention : AppColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.budgetPlanForecast(money(forecast)),
                          key: const Key('budget-plan-forecast'),
                          style: textTheme.bodySmall?.copyWith(color: forecast > plan.plannedCents ? AppColors.attention : AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                ],
                if (plan.categories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final c in plan.categories)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(c.category.icon, size: 16, color: c.category.color),
                              const SizedBox(width: 8),
                              Expanded(child: Text(c.category.label, style: textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                              const SizedBox(width: 8),
                              Text(
                                '${money(c.spentCents)} / ${money(c.plannedCents)}',
                                style: textTheme.bodySmall?.copyWith(color: c.status == BudgetStatus.over ? AppColors.error : AppColors.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.only(left: 24),
                            child: _Bar(ratio: c.plannedCents <= 0 ? 0 : c.spentCents / c.plannedCents, color: _statusColor(c.status), height: 6),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Barra speso/previsto su una traccia chiara; piena se si è sforato.
class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.color, required this.height});

  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: Stack(
          children: [
            Container(height: height, color: AppColors.contour.withValues(alpha: 0.45)),
            FractionallySizedBox(
              widthFactor: ratio.clamp(0, 1).toDouble(),
              child: Container(height: height, color: color),
            ),
          ],
        ),
      );
}

Future<void> showBudgetDialog(BuildContext context, Trip trip) => showDialog<void>(context: context, builder: (_) => _BudgetDialog(trip: trip));

class _BudgetDialog extends ConsumerStatefulWidget {
  const _BudgetDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends ConsumerState<_BudgetDialog> {
  Trip get trip => widget.trip;
  late final EditBase _base;
  late var _perPerson = trip.budget?.perPerson ?? false;
  late final _total = TextEditingController(text: _field(trip.budget?.totalCents));
  late final Map<ExpenseCategory, TextEditingController> _categories = {
    for (final c in ExpenseCategory.spending) c: TextEditingController(text: _field(trip.budget?.categoryCents(c))),
  };
  late var _showCategories = trip.budget?.categories.isNotEmpty ?? false;

  @override
  void initState() {
    super.initState();
    _base = EditBase(ref, trip.id, version: trip.version);
  }

  var _busy = false;
  String? _error;

  static String _field(int? cents) => cents == null ? '' : formatCentsInput(cents);

  int get _people => trip.members.isEmpty ? 1 : trip.members.length;

  @override
  void dispose() {
    _total.dispose();
    for (final c in _categories.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Importo di un campo: null se vuoto, -1 se non è un importo valido.
  static int? _cents(TextEditingController field) {
    final text = field.text.trim();
    if (text.isEmpty) return null;
    final cents = parseCents(text);
    return cents == null || cents <= 0 ? -1 : cents;
  }

  Future<void> _save({bool remove = false}) async {
    TripBudget? budget;
    if (!remove) {
      final total = _cents(_total);
      final categories = [
        for (final MapEntry(key: category, value: field) in _categories.entries)
          if (_cents(field) case final cents?) CategoryBudget(category, cents),
      ];
      if (total == -1 || categories.any((c) => c.cents == -1)) {
        setState(() => _error = l10n.budgetPlanErrAmount);
        return;
      }
      if (total == null && categories.isEmpty) {
        setState(() => _error = l10n.budgetPlanErrEmpty);
        return;
      }
      budget = TripBudget(totalCents: total, perPerson: _perPerson, categories: categories);
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await _base.mutate((r, baseVersion) => r.setBudget(trip.id, budget, baseVersion: baseVersion));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  /// Sotto il totale: l'equivalente per il gruppo o a persona.
  String? get _equivalent {
    final cents = _cents(_total);
    if (cents == null || cents < 0 || _people < 2) return null;
    return _perPerson
        ? l10n.budgetPlanGroupEquivalent(Fmt.money(cents * _people, trip.currency), _people)
        : l10n.budgetPlanPersonEquivalent(Fmt.money(cents ~/ _people, trip.currency));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final currency = trip.currency;
    return AlertDialog(
      title: Text(l10n.budgetPlanTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.budgetPlanHelp, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                key: const Key('budget-per-person'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(l10n.budgetPlanForGroup, maxLines: 1, softWrap: false)),
                  ButtonSegment(value: true, label: Text(l10n.budgetPlanForPerson, maxLines: 1, softWrap: false)),
                ],
                selected: {_perPerson},
                onSelectionChanged: (s) => setState(() => _perPerson = s.single),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('budget-plan-total'),
                controller: _total,
                // Al primo budget si scrive subito il totale; modificando si guarda prima cosa c'è.
                autofocus: trip.budget == null,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.budgetPlanTotal, suffixText: currency, helperText: _equivalent),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('budget-show-categories'),
                  onPressed: () => setState(() => _showCategories = !_showCategories),
                  icon: Icon(_showCategories ? Icons.expand_less : Icons.expand_more),
                  label: Text(l10n.budgetPlanByCategory),
                ),
              ),
              if (_showCategories) ...[
                Text(l10n.budgetPlanByCategoryHelp, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                for (final MapEntry(key: category, value: field) in _categories.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(category.icon, size: 18, color: category.color),
                        const SizedBox(width: 10),
                        Expanded(child: Text(category.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        SizedBox(
                          width: 140,
                          child: TextField(
                            key: Key('budget-category-${category.apiName}'),
                            controller: field,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            textAlign: TextAlign.end,
                            decoration: InputDecoration(isDense: true, suffixText: currency),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error, style: textTheme.bodySmall?.copyWith(color: AppColors.error)),
                ),
              // Nel contenuto e non tra le azioni: su mobile tre pulsanti in fondo andrebbero uno sotto l'altro.
              if (trip.budget != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('remove-budget'),
                      onPressed: _busy ? null : () => _save(remove: true),
                      style: TextButton.styleFrom(foregroundColor: AppColors.error),
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l10n.budgetPlanRemove),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('save-budget'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
