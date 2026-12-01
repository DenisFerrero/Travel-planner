import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/ids.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/application/auth_controller.dart';
import '../application/budget.dart';
import '../application/offline_sync.dart';
import '../application/trip_controller.dart';
import '../data/exchange_rate_models.dart';
import '../data/exchange_rates.dart';
import '../data/trip_models.dart';
import '../receipts/receipt_parser.dart';
import '../receipts/receipt_scanner.dart';
import 'budget_plan_view.dart';
import 'documents_view.dart';

/// Spese del viaggio: totale, ripartizione per categoria, saldi tra i partecipanti ed elenco.
class BudgetView extends ConsumerWidget {
  const BudgetView({super.key, required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = BudgetSummary.of(trip);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < Breakpoints.medium;
    final add = trip.role.canEdit
        ? FilledButton.icon(
            key: const Key('add-expense'),
            onPressed: () => showExpenseDialog(context, trip),
            icon: const Icon(Icons.add),
            label: Text(l10n.expenseAdd),
          )
        : null;
    // Lo scontrino si legge solo nell'app Android.
    final scan = trip.role.canEdit && ref.watch(receiptScannerProvider).supported
        ? FilledButton.tonalIcon(
            key: const Key('scan-receipt'),
            onPressed: () => scanReceipt(context, ref, trip),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(l10n.receiptScan),
          )
        : null;

    if (trip.expenses.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        children: [
          if (trip.expensesUrl != null || trip.role.canEdit) ...[
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: ExternalExpensesLink(trip: trip)),
            const SizedBox(height: 16),
          ],
          // Il budget si decide prima di partire, quando le spese ancora non ci sono.
          if (trip.budget != null || trip.role.canEdit) ...[
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: BudgetPlanCard(trip: trip, summary: summary)),
            const SizedBox(height: 16),
          ],
          EmptyState(
            icon: Icons.account_balance_wallet_outlined,
            title: l10n.expenseEmptyTitle,
            message: trip.role.canEdit
                ? l10n.expenseEmptyBodyEdit
                : l10n.expenseEmptyBody,
            action: scan == null ? add : Wrap(spacing: 8, runSpacing: 8, children: [?add, scan]),
          ),
        ],
      );
    }

    final overview = [
      if (trip.expensesUrl != null || trip.role.canEdit) ...[ExternalExpensesLink(trip: trip), const SizedBox(height: 20)],
      _Total(
        trip: trip,
        summary: summary,
        action: compact || add == null
            ? null
            : scan == null
                ? add
                : Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [add, const SizedBox(height: 8), scan]),
      ),
      if (trip.budget != null || trip.role.canEdit) ...[
        const SizedBox(height: 20),
        BudgetPlanCard(trip: trip, summary: summary),
      ],
      if (summary.byCategory.isNotEmpty) ...[
        const SizedBox(height: 24),
        _Categories(trip: trip, summary: summary),
      ],
      const SizedBox(height: 28),
      _Balances(trip: trip, summary: summary),
      if (summary.reimbursements.isNotEmpty) ...[
        const SizedBox(height: 24),
        _Reimbursements(trip: trip, summary: summary),
      ],
    ];
    final list = _ExpenseList(trip: trip);

    if (width >= Breakpoints.expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 440,
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 32), children: overview),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(padding: const EdgeInsets.fromLTRB(24, 24, 24, 32), children: [list]),
              ),
            ),
          ),
        ],
      );
    }
    return Stack(
      children: [
        ListView(padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 16, compact ? 16 : 24, scan == null ? 96 : 164), children: [...overview, const SizedBox(height: 28), list]),
        if (compact && add != null)
          Positioned(
            right: 16,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (scan != null) ...[
                  FloatingActionButton.extended(
                    key: const Key('scan-receipt'),
                    heroTag: null,
                    backgroundColor: AppColors.surface,
                    foregroundColor: AppColors.ink,
                    onPressed: () => scanReceipt(context, ref, trip),
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: Text(l10n.receiptScanFab),
                  ),
                  const SizedBox(height: 12),
                ],
                FloatingActionButton.extended(
                  key: const Key('add-expense'),
                  heroTag: null,
                  onPressed: () => showExpenseDialog(context, trip),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.expenseFab),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Nome da mostrare per il gestore di spese esterno: "Tricount" o il sito.
String expensesServiceName(String url) {
  final host = Uri.tryParse(url)?.host.replaceFirst(RegExp(r'^www\.'), '') ?? '';
  return host.contains('tricount') ? 'Tricount' : host;
}

/// Gestore di spese esterno del gruppo (es. il tricount condiviso): si apre in un'altra scheda o nell'app.
class ExternalExpensesLink extends ConsumerWidget {
  const ExternalExpensesLink({super.key, required this.trip});

  final Trip trip;

  Future<void> _open(BuildContext context, WidgetRef ref, String url) async {
    final opened = await ref.read(documentsPlatformProvider).open(Uri.parse(url));
    if (!opened && context.mounted) showMessage(context, l10n.linkOpenFailed);
  }

  Future<void> _unlink(BuildContext context, WidgetRef ref) async {
    final error = await ref.read(tripControllerProvider(trip.id).notifier).mutate((r) => r.setExpensesLink(trip.id, null));
    if (context.mounted) showMessage(context, error ?? l10n.linkUnlinked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = trip.expensesUrl;
    if (url == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('link-expenses'),
          onPressed: () => showExpensesLinkDialog(context, trip),
          icon: const Icon(Icons.add_link),
          label: Text(l10n.linkTricount),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final name = expensesServiceName(url);
    final open = FilledButton.tonalIcon(
      key: const Key('open-expenses'),
      onPressed: () => _open(context, ref, url),
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text(l10n.linkOpenIn(name)),
    );
    final menu = trip.role.canEdit
        ? PopupMenuButton<String>(
            tooltip: l10n.linkManage,
            icon: const Icon(Icons.more_vert),
            onSelected: (value) => value == 'edit' ? showExpensesLinkDialog(context, trip) : _unlink(context, ref),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(l10n.linkChange)),
              PopupMenuItem(value: 'unlink', child: Text(l10n.linkUnlink)),
            ],
          )
        : null;
    Widget title(bool compact) => Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: AppColors.water.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
          child: const Icon(Icons.receipt_long_outlined, size: 20, color: AppColors.water),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.linkGroupSplits(name), style: textTheme.titleSmall),
              Text(l10n.linkGroupSplitsHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
            ],
          ),
        ),
        if (compact) ?menu,
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(border: Border.all(color: AppColors.contour), borderRadius: BorderRadius.circular(8)),
      // In spazi stretti (mobile, colonna del riepilogo su desktop) il pulsante va sotto il testo.
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 600
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [title(true), const SizedBox(height: 10), Padding(padding: const EdgeInsets.only(right: 8), child: open)],
              )
            : Row(children: [Expanded(child: title(false)), const SizedBox(width: 12), open, ?menu]),
      ),
    );
  }
}

Future<void> showExpensesLinkDialog(BuildContext context, Trip trip) => showDialog<void>(context: context, builder: (_) => _ExpensesLinkDialog(trip: trip));

class _ExpensesLinkDialog extends ConsumerStatefulWidget {
  const _ExpensesLinkDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_ExpensesLinkDialog> createState() => _ExpensesLinkDialogState();
}

class _ExpensesLinkDialogState extends ConsumerState<_ExpensesLinkDialog> {
  late final _url = TextEditingController(text: widget.trip.expensesUrl);
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final url = _url.text.trim();
    if (!url.startsWith('https://') || Uri.tryParse(url)?.host.isNotEmpty != true) {
      setState(() => _error = l10n.linkInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.setExpensesLink(widget.trip.id, url));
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.linkTricount),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.linkTricountHelp,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('expenses-url'),
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: l10n.linkTricountField, hintText: 'https://tricount.com/…', errorText: _error),
              onSubmitted: (_) => _busy ? null : _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('save-expenses-url'), onPressed: _busy ? null : _save, child: Text(l10n.linkConnect)),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.trip, required this.summary, this.action});

  final Trip trip;
  final BudgetSummary summary;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final people = trip.members.length;
    final count = trip.expenses.where((e) => !e.category.isSettlement).length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.budgetTotal, style: textTheme.titleSmall?.copyWith(color: AppColors.muted)),
              Text(
                Fmt.money(summary.totalCents, trip.currency),
                key: const Key('budget-total'),
                style: textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
              Text(
                [l10n.budgetCount(count), if (people > 1) l10n.budgetPerPerson(Fmt.money(summary.totalCents ~/ people, trip.currency))].join(', '),
                style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
        ),
        ?action,
      ],
    );
  }
}

/// Barre orizzontali per categoria, dalla più costosa.
class _Categories extends StatelessWidget {
  const _Categories({required this.trip, required this.summary});

  final Trip trip;
  final BudgetSummary summary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final max = summary.byCategory.first.$2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.budgetByCategory, style: textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final (category, cents) in summary.byCategory)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Icon(category.icon, size: 18, color: category.color),
                const SizedBox(width: 8),
                SizedBox(
                  width: 128,
                  child: Text(category.label, style: textTheme.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 10,
                        width: (constraints.maxWidth * cents / max).clamp(4, constraints.maxWidth),
                        decoration: BoxDecoration(color: category.color, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 92,
                  child: Text(
                    Fmt.money(cents, trip.currency),
                    textAlign: TextAlign.right,
                    style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Segna come pagati i rimborsi indicati: ciascuno diventa una spesa "rimborso" (anche offline, dalla coda).
Future<void> recordSettlements(BuildContext context, WidgetRef ref, Trip trip, List<Settlement> settlements) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(settlements.length == 1 ? l10n.settleOneTitle : l10n.settleAllTitle),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in settlements)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(l10n.settleLine(s.from.firstName, Fmt.money(s.cents, trip.currency), s.to.firstName)),
              ),
            const SizedBox(height: 8),
            Text(l10n.settleHint, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('confirm-settle'), onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.settleConfirm)),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final controller = ref.read(tripControllerProvider(trip.id).notifier);
  for (final s in settlements) {
    final draft = ExpenseDraft(
      description: l10n.settlementDescription(s.from.firstName, s.to.firstName),
      category: ExpenseCategory.settlement,
      amountCents: s.cents,
      currency: trip.currency,
      paidByUserId: s.from.userId,
      splitBetween: [s.to.userId],
    );
    final error = await controller.mutate((r) => r.createExpense(trip.id, draft, id: newId()));
    if (error != null) {
      if (context.mounted) showMessage(context, error);
      return;
    }
  }
  if (context.mounted) showMessage(context, l10n.settleDone(settlements.length));
}

/// Saldo di ciascuno e pagamenti che pareggiano i conti.
class _Balances extends ConsumerWidget {
  const _Balances({required this.trip, required this.summary});

  final Trip trip;
  final BudgetSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    // Si segna solo tra partecipanti attuali (il server non accetta chi ha lasciato il viaggio).
    bool canRecord(Settlement s) => trip.role.canEdit && s.from.isMember && s.to.isMember;
    final recordable = [for (final s in summary.settlements) if (canRecord(s)) s];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.budgetBalances, style: textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final b in summary.people)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                _Initials(person: b.person),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.person.isMember ? b.person.displayName : l10n.budgetFormerMember(b.person.displayName),
                        style: textTheme.bodyLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          l10n.budgetPaidShare(Fmt.money(b.paidCents, trip.currency), Fmt.money(b.shareCents, trip.currency)),
                          if (b.givenCents > 0) l10n.budgetGave(Fmt.money(b.givenCents, trip.currency)),
                          if (b.receivedCents > 0) l10n.budgetReceived(Fmt.money(b.receivedCents, trip.currency)),
                        // Spazi indivisibili dentro ogni pezzo: si va a capo solo dopo le virgole, mai prima di "€".
                        ].map((part) => part.replaceAll(' ', ' ')).join(', '),
                        style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  b.balanceCents == 0 ? l10n.budgetEven : '${b.balanceCents > 0 ? '+' : ''}${Fmt.money(b.balanceCents, trip.currency)}',
                  style: textTheme.titleSmall?.copyWith(
                    color: b.balanceCents > 0
                        ? AppColors.water
                        : b.balanceCents < 0
                        ? AppColors.error
                        : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: const Color(0xFFFBE3B0), borderRadius: BorderRadius.circular(8)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (summary.closed) ...[const Icon(Icons.verified_outlined, size: 20, color: AppColors.water), const SizedBox(width: 6)],
                  Expanded(
                    child: Text(
                      summary.closed
                          ? l10n.budgetClosed
                          : summary.settlements.isEmpty
                              ? l10n.budgetSettled
                              : l10n.budgetToSettle,
                      style: textTheme.titleSmall,
                    ),
                  ),
                  if (recordable.length > 1)
                    TextButton(
                      key: const Key('settle-all'),
                      onPressed: () => recordSettlements(context, ref, trip, recordable),
                      child: Text(l10n.settleAll),
                    ),
                ],
              ),
              if (summary.settlements.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(summary.closed ? l10n.budgetClosedHint : l10n.budgetNobodyOwes, style: textTheme.bodyMedium),
                ),
              for (final s in summary.settlements)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: s.from.firstName,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: l10n.budgetGivesTo),
                              TextSpan(
                                text: s.to.firstName,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          style: textTheme.bodyLarge,
                        ),
                      ),
                      Text(Fmt.money(s.cents, trip.currency), style: textTheme.titleSmall),
                      if (canRecord(s))
                        IconButton(
                          key: Key('settle-${s.from.userId}-${s.to.userId}'),
                          tooltip: l10n.settleOne,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => recordSettlements(context, ref, trip, [s]),
                          icon: const Icon(Icons.check_circle_outline, color: AppColors.inkSoft),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Rimborsi già segnati: chi ha dato quanto a chi. Si possono annullare.
class _Reimbursements extends ConsumerWidget {
  const _Reimbursements({required this.trip, required this.summary});

  final Trip trip;
  final BudgetSummary summary;

  Future<void> _undo(BuildContext context, WidgetRef ref, Expense e) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.settleUndoTitle),
        content: Text(l10n.settleLine(e.paidBy.firstName, Fmt.money(e.tripAmountCents, trip.currency), e.splitBetween.first.firstName)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(key: const Key('confirm-undo-settle'), onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.settleUndo)),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final error = await ref.read(tripControllerProvider(trip.id).notifier).mutate((r) => r.deleteExpense(trip.id, e.id));
    if (error != null && context.mounted) showMessage(context, error);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.budgetReimbursements, style: textTheme.titleMedium),
        const SizedBox(height: 4),
        for (final e in summary.reimbursements)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.handshake_outlined, size: 20, color: AppColors.water),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.settleLine(e.paidBy.firstName, Fmt.money(e.tripAmountCents, trip.currency), e.splitBetween.isEmpty ? '' : e.splitBetween.first.firstName),
                    style: textTheme.bodyMedium,
                  ),
                ),
                if (trip.role.canEdit)
                  IconButton(
                    key: Key('undo-settle-${e.id}'),
                    tooltip: l10n.settleUndo,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _undo(context, ref, e),
                    icon: const Icon(Icons.undo, size: 20, color: AppColors.muted),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.person});

  final PersonRef person;
  static const radius = 16.0;

  @override
  Widget build(BuildContext context) {
    final parts = person.displayName.trim().split(RegExp(r'\s+'));
    final initials = parts.take(2).map((p) => p.isEmpty ? '' : p[0].toUpperCase()).join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: person.isMember ? AppColors.ink : AppColors.contour,
      child: Text(
        initials,
        style: TextStyle(color: Colors.white, fontSize: radius * 0.75, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Spese raggruppate per giornata; quelle senza giornata in fondo.
class _ExpenseList extends StatelessWidget {
  const _ExpenseList({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final spending = [for (final e in trip.expenses) if (!e.category.isSettlement) e];
    final groups = <(String, List<Expense>)>[
      for (final (i, day) in trip.days.indexed)
        if (spending.any((e) => e.dayId == day.id))
          (
            l10n.docLinkDay(i + 1, Fmt.shortDate(day.date)),
            [
              for (final e in spending)
                if (e.dayId == day.id) e,
            ],
          ),
      if (spending.any((e) => e.dayId == null || trip.days.every((d) => d.id != e.dayId)))
        (
          l10n.docWholeTrip,
          [
            for (final e in spending)
              if (e.dayId == null || trip.days.every((d) => d.id != e.dayId)) e,
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tripSectionBudget, style: textTheme.titleMedium),
        for (final (title, expenses) in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: textTheme.titleSmall?.copyWith(color: AppColors.muted)),
                ),
                Text(
                  Fmt.money(expenses.fold(0, (sum, e) => sum + e.tripAmountCents), trip.currency),
                  style: textTheme.titleSmall?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Divider(),
          for (final e in expenses) _ExpenseTile(trip: trip, expense: e),
        ],
      ],
    );
  }
}

/// "Giulia e Marco", "Giulia, Marco e Anna".
String _names(List<PersonRef> people) {
  final names = people.map((p) => p.firstName).toList();
  return names.length < 2 ? names.join() : l10n.listAnd(names.sublist(0, names.length - 1).join(', '), names.last);
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.trip, required this.expense});

  final Trip trip;
  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final stop = expense.stopId == null ? null : trip.days.expand((d) => d.stops).where((s) => s.id == expense.stopId).firstOrNull;
    final everyone = expense.splitBetween.length == trip.members.length && trip.members.every((m) => expense.splitBetween.any((p) => p.userId == m.userId));
    final split = everyone
        ? l10n.expenseSplitAll
        : expense.splitBetween.length == 1
        ? l10n.expenseSplitOnly(expense.splitBetween.single.firstName)
        : l10n.expenseSplitBetween(_names(expense.splitBetween));
    final how = switch (expense.splitMode) {
      SplitMode.equal => split,
      SplitMode.shares => l10n.expenseSplitByShares(split),
      SplitMode.amounts => l10n.expenseSplitByAmounts(split),
    };
    final foreign = expense.currency != trip.currency;
    final files = trip.attachments.where((a) => a.expenseId == expense.id).length;

    return InkWell(
      onTap: trip.role.canEdit ? () => showExpenseDialog(context, trip, expense: expense) : null,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: expense.category.color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
              child: Icon(expense.category.icon, size: 20, color: expense.category.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(expense.description, style: textTheme.bodyLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    [l10n.expensePaidBy('${expense.paidBy.firstName}${expense.paidBy.isMember ? '' : l10n.formerSuffix}'), how].join(', '),
                    style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                  if (stop != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: InfoChip(icon: Icons.place_outlined, label: stop.name),
                    ),
                  if (files > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: InfoChip(icon: Icons.attach_file, label: l10n.docCount(files)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(Fmt.money(expense.tripAmountCents, trip.currency), style: textTheme.titleSmall),
                if (foreign) Text(Fmt.money(expense.amountCents, expense.currency), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showExpenseDialog(BuildContext context, Trip trip, {Expense? expense, ScannedReceipt? receipt}) => showAdaptiveSheet<void>(
  context,
  builder: (_) => _ExpenseDialog(trip: trip, expense: expense, receipt: receipt),
);

/// Fotografa uno scontrino e apre la nuova spesa già compilata con quello che si è letto.
Future<void> scanReceipt(BuildContext context, WidgetRef ref, Trip trip) async {
  final ScannedReceipt? receipt;
  try {
    receipt = await ref.read(receiptScannerProvider).scan();
  } catch (_) {
    if (context.mounted) showMessage(context, l10n.receiptScanFailed);
    return;
  }
  if (receipt == null || !context.mounted) return;
  await showExpenseDialog(context, trip, receipt: receipt);
}

/// Foto dello scontrino in cima alla nuova spesa: cosa si è letto, se allegarla e la copia del testo letto
/// (da incollare in una segnalazione quando la lettura sbaglia).
class _ReceiptPanel extends StatelessWidget {
  const _ReceiptPanel({required this.receipt, required this.found, required this.attach, required this.onAttach});

  final ScannedReceipt receipt;
  final bool found;
  final bool attach;
  final ValueChanged<bool> onAttach;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final placeholder = Container(width: 56, height: 76, color: AppColors.contour, child: const Icon(Icons.receipt_long_outlined, color: AppColors.ink));
    return Material(
      key: const Key('receipt-panel'),
      color: AppColors.paper,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(receipt.bytes, width: 56, height: 76, fit: BoxFit.cover, errorBuilder: (_, _, _) => placeholder),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.receiptPhoto, style: textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    found ? l10n.receiptFound : l10n.receiptNoTotal,
                    style: textTheme.bodySmall?.copyWith(color: found ? AppColors.muted : AppColors.attention),
                  ),
                  CheckboxListTile(
                    key: const Key('receipt-attach'),
                    value: attach,
                    onChanged: (on) => onAttach(on ?? false),
                    title: Text(l10n.receiptAttach, style: textTheme.bodyMedium),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.receiptCopyText,
              icon: const Icon(Icons.content_copy_outlined, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: jsonEncode(receipt.reading.toJson())));
                showMessage(context, l10n.receiptCopied);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Valute proposte; si aggiungono quella del viaggio e quella della spesa se mancano.
const _currencies = ['EUR', 'USD', 'GBP', 'CHF', 'JPY', 'CZK', 'PLN', 'HUF', 'SEK', 'NOK', 'DKK', 'TRY', 'CAD', 'AUD'];

/// "12,50", "12.50", "1.234,5" → centesimi; null se non è un importo valido con al massimo due decimali.
int? parseCents(String text) {
  var t = text.replaceAll(RegExp(r'[\s€]'), '');
  if (currentLanguage == 'en' && (t.contains('.') || !RegExp(r',\d{1,2}$').hasMatch(t))) {
    // In inglese la virgola separa le migliaia ("1,234.50"); "12,50" resta comunque un decimale.
    t = t.replaceAll(',', '');
  } else if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  }
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
  return (double.parse(t) * 100).round();
}

/// Cambio per il campo, con la virgola dove si usa: "1,06383".
String _formatRate(double rate) => rate.toString().replaceAll('.', currentLanguage != 'en' ? ',' : '.');

double? _parseRate(String text) {
  final t = text.trim().replaceAll(',', '.');
  final value = double.tryParse(t);
  return value == null || value <= 0 ? null : value;
}

/// Quota per il campo: "2", "0,5".
String _formatShare(double share) =>
    (share == share.roundToDouble() ? share.toInt().toString() : share.toString()).replaceAll('.', currentLanguage != 'en' ? ',' : '.');

/// Importo per un campo di testo: "12,50" / "12.50".
String formatCentsInput(int cents) => '${cents ~/ 100}${currentLanguage != 'en' ? ',' : '.'}${(cents % 100).toString().padLeft(2, '0')}';

class _ExpenseDialog extends ConsumerStatefulWidget {
  const _ExpenseDialog({required this.trip, this.expense, this.receipt});

  final Trip trip;
  final Expense? expense;

  /// Scontrino appena fotografato: precompila la nuova spesa e, se l'utente vuole, le si allega la foto.
  final ScannedReceipt? receipt;

  @override
  ConsumerState<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<_ExpenseDialog> {
  int? _baseVersion;
  late final ReceiptDraft? _read = widget.receipt == null ? null : parseReceipt(widget.receipt!.reading);
  var _attach = true;
  late final _description = TextEditingController(text: widget.expense?.description ?? _read?.merchant);
  late final _amount = TextEditingController(
    text: widget.expense != null
        ? formatCentsInput(widget.expense!.amountCents)
        : (_read?.totalCents == null ? null : formatCentsInput(_read!.totalCents!)),
  );
  late final _rate = TextEditingController(
    text: widget.expense == null || widget.expense!.currency == widget.trip.currency ? null : _formatRate(widget.expense!.exchangeRate),
  );

  /// Cambio suggerito (BCE) e il testo con cui ha riempito il campo: finché il campo è vuoto o ha ancora quel
  /// testo, cambiando valuta o giornata il suggerimento si aggiorna; scritto a mano, resta com'è.
  ExchangeRateSuggestion? _suggestion;
  String? _suggestedText;
  var _suggestRequest = 0;

  bool get _rateFromSuggestion => _rate.text.trim().isEmpty || _rate.text == _suggestedText;

  /// Data per il cambio: la giornata scelta, altrimenti quella dello scontrino o della spesa, altrimenti oggi.
  DateTime get _expenseDate =>
      widget.trip.days.where((d) => d.id == _dayId).firstOrNull?.date ?? _read?.date ?? widget.expense?.createdAt ?? DateTime.now();

  Future<void> _suggestRate() async {
    final currency = _currency;
    if (currency == widget.trip.currency || !_rateFromSuggestion) return;
    final request = ++_suggestRequest;
    final suggestion = await ref.read(exchangeRatesProvider).suggest(currency, widget.trip.currency, _expenseDate);
    if (!mounted || request != _suggestRequest || currency != _currency || !_rateFromSuggestion) return;
    setState(() {
      _suggestion = suggestion;
      _suggestedText = suggestion == null ? null : _formatRate(suggestion.rate);
      _rate.text = _suggestedText ?? '';
    });
  }
  late final _notes = TextEditingController(text: widget.expense?.notes);
  late var _category = widget.expense?.category ?? _read?.category ?? ExpenseCategory.food;
  late var _currency = widget.expense?.currency ?? _read?.currency ?? widget.trip.currency;
  String? _paidBy;
  late final Set<String> _split = {...?widget.expense?.splitBetween.map((p) => p.userId)};
  late var _mode = widget.expense?.splitMode ?? SplitMode.equal;

  /// Quota o importo di ogni persona, se la spesa non è in parti uguali.
  late final Map<String, TextEditingController> _weights = {
    if (widget.expense case final e? when e.splitWeights.length == e.splitBetween.length)
      for (final (i, p) in e.splitBetween.indexed)
        p.userId: TextEditingController(text: e.splitMode == SplitMode.amounts ? formatCentsInput((e.splitWeights[i] * 100).round()) : _formatShare(e.splitWeights[i])),
  };

  TextEditingController _weightOf(String userId) => _weights.putIfAbsent(userId, TextEditingController.new);

  /// Persone scelte, nell'ordine dell'elenco: quote e importi vanno nello stesso ordine.
  List<PersonRef> get _chosen => [for (final p in _people) if (_split.contains(p.userId)) p];

  /// Quote lette dai campi (null se una manca o non è maggiore di zero).
  List<double>? get _shares {
    final values = [for (final p in _chosen) double.tryParse(_weightOf(p.userId).text.trim().replaceAll(',', '.'))];
    return values.every((v) => v != null && v > 0) ? [for (final v in values) v!] : null;
  }

  /// Importi letti dai campi, in centesimi (un campo vuoto vale zero; null se uno non è un importo).
  List<int>? get _amounts {
    final values = [for (final p in _chosen) _weightOf(p.userId).text.trim().isEmpty ? 0 : parseCents(_weightOf(p.userId).text)];
    return values.every((v) => v != null && v >= 0) ? [for (final v in values) v!] : null;
  }

  /// Passando a quote o importi si parte da parti uguali, da ritoccare.
  void _setMode(SplitMode mode) {
    final cents = parseCents(_amount.text);
    setState(() {
      _mode = mode;
      for (final (p, part) in BudgetSummary.splitEvenly(cents ?? 0, _chosen)) {
        final field = _weightOf(p.userId);
        if (mode == SplitMode.shares && double.tryParse(field.text.replaceAll(',', '.')) == null) field.text = '1';
        if (mode == SplitMode.amounts) field.text = cents == null ? '' : formatCentsInput(part);
      }
    });
  }
  late String? _dayId = widget.expense?.dayId ?? _dayOf(_read?.date);
  late String? _stopId = widget.expense?.stopId;
  var _busy = false;
  String? _error;
  final _fieldErrors = <String, String>{};

  /// Persone selezionabili: i partecipanti e chi era già nella spesa anche se non partecipa più.
  List<PersonRef> get _people => [
    for (final m in widget.trip.members) PersonRef(userId: m.userId, displayName: m.displayName),
    ...?widget.expense?.splitBetween
        .followedBy([widget.expense!.paidBy])
        .where((p) => !p.isMember)
        .fold<Map<String, PersonRef>>({}, (m, p) => m..[p.userId] = p)
        .values,
  ];

  /// Nota sotto un campo compilato dallo scontrino: da controllare se il valore è stato indovinato.
  InputDecoration _fromReceipt(InputDecoration decoration, Object? value, {required bool sure}) {
    if (_read == null || value == null || decoration.errorText != null) return decoration;
    return decoration.copyWith(
      helperText: sure ? l10n.receiptRead : l10n.receiptCheck,
      helperStyle: TextStyle(color: sure ? AppColors.muted : AppColors.attention),
    );
  }

  /// Giornata del viaggio con la data dello scontrino, se c'è.
  String? _dayOf(DateTime? date) =>
      date == null ? null : widget.trip.days.where((d) => d.date.year == date.year && d.date.month == date.month && d.date.day == date.day).firstOrNull?.id;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.trip.id).notifier).baseVersion;
    // Di solito paga chi la sta segnando.
    final me = switch (ref.read(authControllerProvider)) {
      Authenticated(:final user) => user.id,
      _ => null,
    };
    _paidBy = widget.expense?.paidBy.userId ?? (widget.trip.members.any((m) => m.userId == me) ? me : null);
    if (_split.isEmpty) _split.addAll(widget.trip.members.map((m) => m.userId));
    _suggestRate();
  }

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    _rate.dispose();
    _notes.dispose();
    for (final c in _weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseCents(_amount.text);
    final foreign = _currency != widget.trip.currency;
    final rate = foreign ? _parseRate(_rate.text) : null;
    setState(() {
      _fieldErrors
        ..clear()
        ..addAll({
          if (_description.text.trim().isEmpty) 'description': l10n.expenseErrDescription,
          if (cents == null || cents <= 0) 'amount': l10n.expenseErrAmount,
          if (foreign && rate == null) 'rate': l10n.expenseErrRate,
          if (_paidBy == null) 'paidBy': l10n.expenseErrPaidBy,
          if (_split.isEmpty)
            'split': l10n.expenseErrSplit
          else if (_mode == SplitMode.shares && _shares == null)
            'split': l10n.expenseErrShares
          else if (_mode == SplitMode.amounts && (_amounts == null || cents != null && _amounts!.fold(0, (a, b) => a + b) != cents))
            'split': l10n.expenseErrAmounts,
        });
      _error = null;
    });
    if (_fieldErrors.isNotEmpty) return;

    setState(() => _busy = true);
    final tripId = widget.trip.id;
    final id = newId();
    final draft = ExpenseDraft(
      description: _description.text.trim(),
      category: _category,
      amountCents: cents!,
      currency: _currency,
      exchangeRate: rate,
      paidByUserId: _paidBy!,
      splitBetween: [for (final p in _chosen) p.userId],
      splitMode: _mode,
      splitWeights: switch (_mode) {
        SplitMode.equal => const [],
        SplitMode.shares => _shares!,
        SplitMode.amounts => [for (final c in _amounts!) c / 100],
      },
      dayId: _dayId,
      stopId: _stopId,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
    );
    final error = await ref
        .read(tripControllerProvider(tripId).notifier)
        .mutate((r) => widget.expense == null ? r.createExpense(tripId, draft, id: id) : r.updateExpense(tripId, widget.expense!.id, draft, baseVersion: _baseVersion));
    if (error == null && _attach && widget.receipt != null) {
      // La foto passa dalla coda dei file: parte subito se c'è rete, altrimenti al ritorno della connessione.
      final receipt = widget.receipt!;
      await ref.read(offlineStoreProvider).enqueueUpload(tripId: tripId, fileName: receipt.fileName, bytes: receipt.bytes, links: {'expenseId': id});
      unawaited(ref.read(offlineSyncProvider.notifier).flush());
    }
    if (!mounted) return;
    _baseVersion = ref.read(tripControllerProvider(tripId).notifier).baseVersion;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.deleteExpense(widget.trip.id, widget.expense!.id));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      showMessage(context, l10n.expenseDeleted(widget.expense!.description));
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  /// Un campo per persona (quota o importo) e, sotto, quanto paga ciascuno o quanto manca al totale.
  List<Widget> _weightFields(TextTheme textTheme) {
    final cents = parseCents(_amount.text);
    final shares = _mode == SplitMode.shares ? _shares : null;
    final parts = cents == null || shares == null ? null : {for (final (p, c) in BudgetSummary.splitWeighted(cents, _chosen, shares)) p.userId: c};
    final amounts = _mode == SplitMode.amounts ? _amounts : null;
    final int? left = cents == null || amounts == null ? null : cents - amounts.fold(0, (a, b) => a + b);
    return [
      const SizedBox(height: 8),
      for (final p in _chosen)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(child: Text(p.firstName, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (parts?[p.userId] case final c?)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(Fmt.money(c, _currency), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                ),
              SizedBox(
                width: 128,
                child: TextField(
                  key: Key('expense-weight-${p.userId}'),
                  controller: _weightOf(p.userId),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textAlign: TextAlign.end,
                  decoration: InputDecoration(isDense: true, suffixText: _mode == SplitMode.shares
                        ? l10n.expenseSharesSuffix(double.tryParse(_weightOf(p.userId).text.trim().replaceAll(',', '.')) ?? 0)
                        : _currency,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
        ),
      if (left != null && _chosen.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            left == 0
                ? l10n.expenseAmountsOk
                : left > 0
                ? l10n.expenseAmountsLeft(Fmt.money(left, _currency))
                : l10n.expenseAmountsOver(Fmt.money(-left, _currency)),
            style: textTheme.bodySmall?.copyWith(color: left == 0 ? AppColors.muted : AppColors.attention),
          ),
        ),
    ];
  }

  /// Sotto il cambio: da dove viene il suggerimento (BCE, o l'ultimo noto senza rete) e l'importo convertito.
  String _rateHelp(String? preview) {
    final suggestion = _suggestion;
    if (suggestion == null || _rate.text != _suggestedText) return preview == null ? l10n.expenseRateHelp : l10n.expenseRateEquals(preview);
    final date = '${suggestion.date.day} ${Fmt.monthShort(suggestion.date.month)}';
    final source = suggestion.offline ? l10n.expenseRateEcbOffline(date) : l10n.expenseRateEcb(date);
    return preview == null ? source : l10n.expenseRateEcbEquals(source, preview);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = widget.trip;
    final currencies = {trip.currency, _currency, ..._currencies}.toList();
    final day = trip.days.where((d) => d.id == _dayId).firstOrNull;
    final foreign = _currency != trip.currency;
    final preview = foreign && parseCents(_amount.text) != null && _parseRate(_rate.text) != null
        ? Fmt.money((parseCents(_amount.text)! * _parseRate(_rate.text)!).round(), trip.currency)
        : null;

    return Scaffold(
      backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? AppColors.surface,
      appBar: AppBar(
        title: Text(widget.expense == null ? l10n.expenseNew : l10n.expenseEdit),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          if (widget.expense != null) IconButton(tooltip: l10n.expenseDelete, onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline)),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(key: const Key('save-expense'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (widget.receipt case final receipt?) ...[
            _ReceiptPanel(receipt: receipt, found: _read?.totalCents != null, attach: _attach, onAttach: (on) => setState(() => _attach = on)),
            const SizedBox(height: 16),
          ],
          TextField(
            key: const Key('expense-description'),
            controller: _description,
            autofocus: widget.expense == null && widget.receipt == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: _fromReceipt(
              InputDecoration(labelText: l10n.expenseDescription, hintText: l10n.expenseDescriptionHint, errorText: _fieldErrors['description']),
              _read?.merchant,
              sure: _read?.merchantConfidence != Confidence.low,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('expense-amount'),
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
                  onChanged: (_) => setState(() {}),
                  decoration: _fromReceipt(InputDecoration(labelText: l10n.expenseAmount, errorText: _fieldErrors['amount']), _read?.totalCents, sure: _read?.totalConfidence == Confidence.high),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  key: const Key('expense-currency'),
                  isExpanded: true,
                  initialValue: _currency,
                  decoration: InputDecoration(labelText: l10n.expenseCurrency),
                  items: [for (final c in currencies) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (c) {
                    setState(() {
                      // Il suggerimento della valuta di prima non vale per la nuova.
                      if (_rateFromSuggestion) {
                        _rate.clear();
                        _suggestion = null;
                      }
                      _currency = c!;
                    });
                    _suggestRate();
                  },
                ),
              ),
            ],
          ),
          if (foreign) ...[
            const SizedBox(height: 16),
            TextField(
              key: const Key('expense-rate'),
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.expenseRate(_currency, trip.currency),
                errorText: _fieldErrors['rate'],
                helperText: _rateHelp(preview),
                helperStyle: _suggestion?.offline == true && _rate.text == _suggestedText ? const TextStyle(color: AppColors.attention) : null,
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(l10n.expenseCategory, style: textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in ExpenseCategory.spending)
                ChoiceChip(
                  avatar: Icon(c.icon, size: 18, color: _category == c ? Colors.white : c.color),
                  label: Text(c.label),
                  selected: _category == c,
                  showCheckmark: false,
                  selectedColor: AppColors.ink,
                  labelStyle: TextStyle(color: _category == c ? Colors.white : AppColors.ink),
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            key: const Key('expense-paid-by'),
            isExpanded: true,
            initialValue: _paidBy,
            decoration: InputDecoration(labelText: l10n.expensePaidByField, errorText: _fieldErrors['paidBy']),
            items: [for (final p in _people) DropdownMenuItem(value: p.userId, child: Text(p.displayName))],
            onChanged: (id) => setState(() => _paidBy = id),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Text(l10n.expenseSplitField, style: textTheme.titleSmall)),
              TextButton(
                onPressed: () => setState(
                  () => _split
                    ..clear()
                    ..addAll(trip.members.map((m) => m.userId)),
                ),
                child: Text(l10n.expenseEveryone),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _people)
                FilterChip(
                  label: Text(p.firstName),
                  selected: _split.contains(p.userId),
                  onSelected: (on) => setState(() => on ? _split.add(p.userId) : _split.remove(p.userId)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<SplitMode>(
            key: const Key('expense-split-mode'),
            showSelectedIcon: false,
            segments: [for (final m in SplitMode.values) ButtonSegment(value: m, label: Text(m.label, maxLines: 1, softWrap: false))],
            selected: {_mode},
            onSelectionChanged: (s) => _setMode(s.single),
          ),
          if (_mode != SplitMode.equal) ..._weightFields(textTheme),
          if (_fieldErrors['split'] case final e?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(e, style: textTheme.bodySmall?.copyWith(color: AppColors.error)),
            ),
          if (parseCents(_amount.text) case final cents? when cents > 0 && _split.isNotEmpty && _mode == SplitMode.equal)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _split.length == 1 ? l10n.expenseOnePerson : l10n.expenseAboutEach(Fmt.money((cents / _split.length).round(), _currency)),
                style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String?>(
            key: const Key('expense-day'),
            isExpanded: true,
            initialValue: _dayId,
            decoration: InputDecoration(labelText: l10n.expenseDayOptional),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.docWholeTrip)),
              for (final (i, d) in trip.days.indexed) DropdownMenuItem(value: d.id, child: Text(l10n.docLinkDay(i + 1, Fmt.shortDate(d.date)))),
            ],
            onChanged: (id) {
              setState(() {
                _dayId = id;
                if (trip.days.where((d) => d.id == id).firstOrNull?.stops.every((s) => s.id != _stopId) ?? true) _stopId = null;
              });
              _suggestRate();
            },
          ),
          if (day != null && day.stops.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: ValueKey('expense-stop-${day.id}'),
              isExpanded: true,
              initialValue: _stopId,
              decoration: InputDecoration(labelText: l10n.expenseStopOptional),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.expenseNoStop)),
                for (final s in day.stops)
                  DropdownMenuItem(
                    value: s.id,
                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (id) => setState(() => _stopId = id),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.fieldNotes),
          ),
          if (_error != null) ...[const SizedBox(height: 16), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
        ],
      ),
    );
  }
}
