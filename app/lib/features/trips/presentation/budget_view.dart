import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/application/auth_controller.dart';
import '../application/budget.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'documents_view.dart';

/// Spese del viaggio: totale, ripartizione per categoria, saldi tra i partecipanti ed elenco.
class BudgetView extends StatelessWidget {
  const BudgetView({super.key, required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final summary = BudgetSummary.of(trip);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < Breakpoints.medium;
    final add = trip.role.canEdit
        ? FilledButton.icon(
            key: const Key('add-expense'),
            onPressed: () => showExpenseDialog(context, trip),
            icon: const Icon(Icons.add),
            label: const Text('Aggiungi spesa'),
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
          EmptyState(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Nessuna spesa registrata',
            message: trip.role.canEdit
                ? 'Segna alloggi, biglietti e pasti man mano: vedrai quanto costa il viaggio e chi deve dare quanto a chi.'
                : 'Quando i partecipanti segneranno le spese, qui troverai il totale e i conti da pareggiare.',
            action: add,
          ),
        ],
      );
    }

    final overview = [
      if (trip.expensesUrl != null || trip.role.canEdit) ...[ExternalExpensesLink(trip: trip), const SizedBox(height: 20)],
      _Total(trip: trip, summary: summary, action: compact ? null : add),
      const SizedBox(height: 24),
      _Categories(trip: trip, summary: summary),
      const SizedBox(height: 28),
      _Balances(trip: trip, summary: summary),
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
        ListView(padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 16, compact ? 16 : 24, 96), children: [...overview, const SizedBox(height: 28), list]),
        if (compact && add != null)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              key: const Key('add-expense'),
              heroTag: null,
              onPressed: () => showExpenseDialog(context, trip),
              icon: const Icon(Icons.add),
              label: const Text('Spesa'),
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
    if (!opened && context.mounted) showMessage(context, 'Non è stato possibile aprire il link.');
  }

  Future<void> _unlink(BuildContext context, WidgetRef ref) async {
    final error = await ref.read(tripControllerProvider(trip.id).notifier).mutate((r) => r.setExpensesLink(trip.id, null));
    if (context.mounted) showMessage(context, error ?? 'Link scollegato dal viaggio.');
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
          label: const Text('Collega il tricount del gruppo'),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final name = expensesServiceName(url);
    final open = FilledButton.tonalIcon(
      key: const Key('open-expenses'),
      onPressed: () => _open(context, ref, url),
      icon: const Icon(Icons.open_in_new, size: 18),
      label: Text('Apri in $name'),
    );
    final menu = trip.role.canEdit
        ? PopupMenuButton<String>(
            tooltip: 'Gestisci il link',
            icon: const Icon(Icons.more_vert),
            onSelected: (value) => value == 'edit' ? showExpensesLinkDialog(context, trip) : _unlink(context, ref),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Cambia link')),
              PopupMenuItem(value: 'unlink', child: Text('Scollega')),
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
              Text('Il gruppo divide le spese su $name', style: textTheme.titleSmall),
              Text('Qui puoi segnarle per vederle insieme al programma.', style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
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
      setState(() => _error = 'Incolla il link completo, che inizia con https://');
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
      title: const Text('Collega il tricount del gruppo'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'In Tricount apri il tricount del viaggio, scegli di invitare qualcuno e copia il link. '
              'Tutti i partecipanti lo troveranno qui, nella scheda Spese.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('expenses-url'),
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: 'Link del tricount', hintText: 'https://tricount.com/…', errorText: _error),
              onSubmitted: (_) => _busy ? null : _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Annulla')),
        FilledButton(key: const Key('save-expenses-url'), onPressed: _busy ? null : _save, child: const Text('Collega')),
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
    final count = trip.expenses.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Spesa totale', style: textTheme.titleSmall?.copyWith(color: AppColors.muted)),
              Text(
                Fmt.money(summary.totalCents, trip.currency),
                key: const Key('budget-total'),
                style: textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
              Text(
                [count == 1 ? '1 spesa' : '$count spese', if (people > 1) '${Fmt.money(summary.totalCents ~/ people, trip.currency)} a testa'].join(', '),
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
        Text('Per categoria', style: textTheme.titleMedium),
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

/// Saldo di ciascuno e pagamenti che pareggiano i conti.
class _Balances extends StatelessWidget {
  const _Balances({required this.trip, required this.summary});

  final Trip trip;
  final BudgetSummary summary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Conti tra i partecipanti', style: textTheme.titleMedium),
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
                        b.person.isMember ? b.person.displayName : '${b.person.displayName} (non partecipa più)',
                        style: textTheme.bodyLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Ha pagato ${Fmt.money(b.paidCents, trip.currency)}, quota ${Fmt.money(b.shareCents, trip.currency)}',
                        style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  b.balanceCents == 0 ? 'in pari' : '${b.balanceCents > 0 ? '+' : ''}${Fmt.money(b.balanceCents, trip.currency)}',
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
              Text(summary.settlements.isEmpty ? 'I conti sono in pari' : 'Per pareggiare', style: textTheme.titleSmall),
              if (summary.settlements.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Nessuno deve niente agli altri.', style: textTheme.bodyMedium),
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
                              const TextSpan(text: ' dà a '),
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
    final groups = <(String, List<Expense>)>[
      for (final (i, day) in trip.days.indexed)
        if (trip.expenses.any((e) => e.dayId == day.id))
          (
            'Giorno ${i + 1}, ${Fmt.shortDate(day.date)}',
            [
              for (final e in trip.expenses)
                if (e.dayId == day.id) e,
            ],
          ),
      if (trip.expenses.any((e) => e.dayId == null || trip.days.every((d) => d.id != e.dayId)))
        (
          'Tutto il viaggio',
          [
            for (final e in trip.expenses)
              if (e.dayId == null || trip.days.every((d) => d.id != e.dayId)) e,
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Spese', style: textTheme.titleMedium),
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
  return names.length < 2 ? names.join() : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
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
        ? 'divisa tra tutti'
        : expense.splitBetween.length == 1
        ? 'solo per ${expense.splitBetween.single.firstName}'
        : 'divisa tra ${_names(expense.splitBetween)}';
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
                    ['Pagata da ${expense.paidBy.firstName}${expense.paidBy.isMember ? '' : ' (ex)'}', split].join(', '),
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
                      child: InfoChip(icon: Icons.attach_file, label: files == 1 ? '1 documento' : '$files documenti'),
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

Future<void> showExpenseDialog(BuildContext context, Trip trip, {Expense? expense}) => showAdaptiveSheet<void>(
  context,
  builder: (_) => _ExpenseDialog(trip: trip, expense: expense),
);

/// Valute proposte; si aggiungono quella del viaggio e quella della spesa se mancano.
const _currencies = ['EUR', 'USD', 'GBP', 'CHF', 'JPY', 'CZK', 'PLN', 'HUF', 'SEK', 'NOK', 'DKK', 'TRY', 'CAD', 'AUD'];

/// "12,50", "12.50", "1.234,5" → centesimi; null se non è un importo valido con al massimo due decimali.
int? parseCents(String text) {
  var t = text.replaceAll(RegExp(r'[\s€]'), '');
  if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
  return (double.parse(t) * 100).round();
}

double? _parseRate(String text) {
  final t = text.trim().replaceAll(',', '.');
  final value = double.tryParse(t);
  return value == null || value <= 0 ? null : value;
}

String _formatCents(int cents) => '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

class _ExpenseDialog extends ConsumerStatefulWidget {
  const _ExpenseDialog({required this.trip, this.expense});

  final Trip trip;
  final Expense? expense;

  @override
  ConsumerState<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<_ExpenseDialog> {
  int? _baseVersion;
  late final _description = TextEditingController(text: widget.expense?.description);
  late final _amount = TextEditingController(text: widget.expense == null ? null : _formatCents(widget.expense!.amountCents));
  late final _rate = TextEditingController(
    text: widget.expense == null || widget.expense!.currency == widget.trip.currency ? null : widget.expense!.exchangeRate.toString().replaceAll('.', ','),
  );
  late final _notes = TextEditingController(text: widget.expense?.notes);
  late var _category = widget.expense?.category ?? ExpenseCategory.food;
  late var _currency = widget.expense?.currency ?? widget.trip.currency;
  String? _paidBy;
  late final Set<String> _split = {...?widget.expense?.splitBetween.map((p) => p.userId)};
  late String? _dayId = widget.expense?.dayId;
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
  }

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    _rate.dispose();
    _notes.dispose();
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
          if (_description.text.trim().isEmpty) 'description': 'Scrivi a cosa si riferisce.',
          if (cents == null || cents <= 0) 'amount': 'Importo non valido, es. 12,50.',
          if (foreign && rate == null) 'rate': 'Indica il cambio.',
          if (_paidBy == null) 'paidBy': 'Chi ha pagato?',
          if (_split.isEmpty) 'split': 'Scegli almeno una persona.',
        });
      _error = null;
    });
    if (_fieldErrors.isNotEmpty) return;

    setState(() => _busy = true);
    final tripId = widget.trip.id;
    final draft = ExpenseDraft(
      description: _description.text.trim(),
      category: _category,
      amountCents: cents!,
      currency: _currency,
      exchangeRate: rate,
      paidByUserId: _paidBy!,
      splitBetween: _split.toList(),
      dayId: _dayId,
      stopId: _stopId,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
    );
    final error = await ref
        .read(tripControllerProvider(tripId).notifier)
        .mutate((r) => widget.expense == null ? r.createExpense(tripId, draft) : r.updateExpense(tripId, widget.expense!.id, draft, baseVersion: _baseVersion));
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
      showMessage(context, '“${widget.expense!.description}” eliminata dalle spese.');
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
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
        title: Text(widget.expense == null ? 'Nuova spesa' : 'Modifica spesa'),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          if (widget.expense != null) IconButton(tooltip: 'Elimina spesa', onPressed: _busy ? null : _delete, icon: const Icon(Icons.delete_outline)),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(key: const Key('save-expense'), onPressed: _busy ? null : _save, child: const Text('Salva')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          TextField(
            key: const Key('expense-description'),
            controller: _description,
            autofocus: widget.expense == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Descrizione', hintText: 'Es. Cena a Trastevere', errorText: _fieldErrors['description']),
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
                  decoration: InputDecoration(labelText: 'Importo', errorText: _fieldErrors['amount']),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  key: const Key('expense-currency'),
                  isExpanded: true,
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Valuta'),
                  items: [for (final c in currencies) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (c) => setState(() => _currency = c!),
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
                labelText: 'Cambio: 1 $_currency in ${trip.currency}',
                errorText: _fieldErrors['rate'],
                helperText: preview == null ? 'Il valore del cambio il giorno della spesa' : 'Pari a $preview',
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text('Categoria', style: textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in ExpenseCategory.values)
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
            decoration: InputDecoration(labelText: 'Pagata da', errorText: _fieldErrors['paidBy']),
            items: [for (final p in _people) DropdownMenuItem(value: p.userId, child: Text(p.displayName))],
            onChanged: (id) => setState(() => _paidBy = id),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Text('Divisa tra', style: textTheme.titleSmall)),
              TextButton(
                onPressed: () => setState(
                  () => _split
                    ..clear()
                    ..addAll(trip.members.map((m) => m.userId)),
                ),
                child: const Text('Tutti'),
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
          if (_fieldErrors['split'] case final e?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(e, style: textTheme.bodySmall?.copyWith(color: AppColors.error)),
            ),
          if (parseCents(_amount.text) case final cents? when cents > 0 && _split.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _split.length == 1 ? 'Tutto a carico di una persona' : 'Circa ${Fmt.money((cents / _split.length).round(), _currency)} a testa',
                style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String?>(
            key: const Key('expense-day'),
            isExpanded: true,
            initialValue: _dayId,
            decoration: const InputDecoration(labelText: 'Giornata (facoltativa)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Tutto il viaggio')),
              for (final (i, d) in trip.days.indexed) DropdownMenuItem(value: d.id, child: Text('Giorno ${i + 1}, ${Fmt.shortDate(d.date)}')),
            ],
            onChanged: (id) => setState(() {
              _dayId = id;
              if (trip.days.where((d) => d.id == id).firstOrNull?.stops.every((s) => s.id != _stopId) ?? true) _stopId = null;
            }),
          ),
          if (day != null && day.stops.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: ValueKey('expense-stop-${day.id}'),
              isExpanded: true,
              initialValue: _stopId,
              decoration: const InputDecoration(labelText: 'Tappa (facoltativa)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Nessuna tappa in particolare')),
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
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          if (_error != null) ...[const SizedBox(height: 16), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
        ],
      ),
    );
  }
}
