import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/ids.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/data/place_models.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'add_stop_sheet.dart';

/// Proposte da votare: prima quelle aperte, poi quelle decise.
class ProposalsView extends ConsumerWidget {
  const ProposalsView({super.key, required this.trip, required this.me});

  final Trip trip;

  /// Utente collegato: vota per sé e gestisce le proposte che ha creato.
  final String? me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final open = [for (final p in trip.proposals.reversed) if (p.isOpen) p];
    final closed = [for (final p in trip.proposals.reversed) if (!p.isOpen) p];
    final add = FilledButton.icon(
      key: const Key('add-proposal'),
      onPressed: me == null ? null : () => showProposalDialog(context, trip, me: me!),
      icon: const Icon(Icons.add),
      label: Text(l10n.proposalsNew),
    );

    if (trip.proposals.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        children: [EmptyState(icon: Icons.how_to_vote_outlined, title: l10n.proposalsEmptyTitle, message: l10n.proposalsEmptyBody, action: add)],
      );
    }

    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 12),
          child: Text(text, style: textTheme.titleMedium?.copyWith(color: AppColors.muted)),
        );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 16 : 24, compact ? 16 : 24, 32),
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Text(l10n.proposalsIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                ),
                add,
              ],
            ),
            if (open.isNotEmpty) ...[
              heading(l10n.proposalsOpen),
              for (final p in open) Padding(padding: const EdgeInsets.only(bottom: 16), child: ProposalCard(trip: trip, proposal: p, me: me)),
            ],
            if (closed.isNotEmpty) ...[
              heading(l10n.proposalsClosed),
              for (final p in closed) Padding(padding: const EdgeInsets.only(bottom: 16), child: ProposalCard(trip: trip, proposal: p, me: me)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Una proposta: domanda, opzioni con i voti e le azioni possibili.
class ProposalCard extends ConsumerStatefulWidget {
  const ProposalCard({super.key, required this.trip, required this.proposal, required this.me});

  final Trip trip;
  final Proposal proposal;
  final String? me;

  @override
  ConsumerState<ProposalCard> createState() => _ProposalCardState();
}

class _ProposalCardState extends ConsumerState<ProposalCard> {
  var _busy = false;

  Trip get trip => widget.trip;
  Proposal get proposal => widget.proposal;

  /// Chi l'ha creata o chi può modificare il viaggio la modifica, la chiude e la elimina.
  bool get _canManage => trip.role.canEdit || proposal.createdBy.userId == widget.me;

  Future<void> _run(Future<Trip> Function(TripsRepository r) action, {String? done}) async {
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(trip.id).notifier).mutate((r) => action(r));
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      showMessage(context, error);
    } else if (done != null) {
      showMessage(context, done);
    }
  }

  Future<void> _vote(ProposalOption option) async {
    final me = widget.me;
    if (me == null || !proposal.isOpen) return;
    final mine = proposal.votesOf(me);
    final chosen = proposal.multipleChoice
        ? (mine.contains(option.id) ? [for (final id in mine) if (id != option.id) id] : [...mine, option.id])
        : (mine.contains(option.id) ? <String>[] : [option.id]);
    await _run((r) => r.voteProposal(trip.id, proposal.id, me, chosen));
  }

  Future<void> _close() async {
    final option = await showDialog<ProposalOption>(context: context, builder: (_) => _CloseDialog(proposal: proposal));
    if (option != null) await _run((r) => r.closeProposal(trip.id, proposal.id, option.id));
  }

  Future<void> _addStop() async {
    var dayId = proposal.dayId;
    if (dayId == null) {
      final day = await showDialog<TripDay>(context: context, builder: (_) => _DayPickerDialog(trip: trip));
      if (day == null) return;
      dayId = day.id;
    }
    final day = trip.days.firstWhere((d) => d.id == dayId);
    await _run((r) => r.addProposalStop(trip.id, proposal.id, dayId: dayId),
        done: l10n.proposalStopAdded(proposal.winnerOption?.text ?? '', Fmt.shortDate(day.date)));
  }

  Future<void> _onMenu(String action) async {
    switch (action) {
      case 'edit':
        await showProposalDialog(context, trip, me: widget.me!, proposal: proposal);
      case 'reopen':
        await _run((r) => r.reopenProposal(trip.id, proposal.id));
      case 'delete':
        await _run((r) => r.deleteProposal(trip.id, proposal.id), done: l10n.proposalDeleted(proposal.question));
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final day = trip.days.where((d) => d.id == proposal.dayId).firstOrNull;
    final expired = proposal.expiredOn(DateTime.now());
    final most = proposal.options.fold(0, (m, o) => o.votes.length > m ? o.votes.length : m);
    final winner = proposal.winnerOption;
    final canVote = proposal.isOpen && widget.me != null && !_busy;

    final meta = <Widget>[
      InfoChip(icon: Icons.person_outline, label: l10n.proposalBy(proposal.createdBy.firstName)),
      if (day != null) InfoChip(icon: Icons.event_outlined, label: Fmt.shortDate(day.date)),
      if (proposal.isOpen && proposal.deadline != null)
        expired
            ? InfoChip(icon: Icons.schedule, label: l10n.proposalExpired, color: AppColors.attention)
            : InfoChip(icon: Icons.schedule, label: l10n.proposalDeadline(Fmt.shortDate(proposal.deadline!))),
      if (proposal.multipleChoice && proposal.isOpen) InfoChip(icon: Icons.done_all, label: l10n.proposalMultiple),
      if (!proposal.isOpen)
        InfoChip(
          icon: Icons.verified_outlined,
          label: proposal.closedBy == null ? l10n.proposalDecided : l10n.proposalDecidedBy(proposal.closedBy!.firstName),
          color: AppColors.water,
        ),
    ];

    return Card(
      key: Key('proposal-${proposal.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(proposal.question, style: textTheme.titleMedium),
                  ),
                ),
                if (_canManage && widget.me != null)
                  PopupMenuButton<String>(
                    key: Key('proposal-menu-${proposal.id}'),
                    tooltip: l10n.proposalMoreActions,
                    enabled: !_busy,
                    onSelected: _onMenu,
                    itemBuilder: (_) => [
                      if (proposal.isOpen) PopupMenuItem(value: 'edit', child: Text(l10n.proposalEdit)),
                      if (!proposal.isOpen) PopupMenuItem(value: 'reopen', child: Text(l10n.proposalReopen)),
                      PopupMenuItem(value: 'delete', child: Text(l10n.proposalDelete)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(padding: const EdgeInsets.only(right: 8), child: Wrap(spacing: 16, runSpacing: 4, children: meta)),
            const SizedBox(height: 8),
            for (final option in proposal.options)
              _OptionRow(
                proposal: proposal,
                option: option,
                me: widget.me,
                most: most,
                winner: winner?.id == option.id,
                onVote: canVote ? () => _vote(option) : null,
                onRemove: proposal.isOpen && proposal.options.length > 2 && !_busy && (option.createdBy.userId == widget.me || _canManage)
                    ? () => _run((r) => r.deleteProposalOption(trip.id, proposal.id, option.id))
                    : null,
              ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l10n.proposalVoters(proposal.voters, trip.members.length), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  if (proposal.isOpen && widget.me != null)
                    TextButton.icon(
                      key: Key('add-option-${proposal.id}'),
                      onPressed: _busy || proposal.options.length >= 20 ? null : () => _showAddOption(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(l10n.proposalAddOption),
                    ),
                  if (proposal.isOpen && _canManage)
                    OutlinedButton.icon(
                      key: Key('close-proposal-${proposal.id}'),
                      onPressed: _busy ? null : _close,
                      icon: const Icon(Icons.how_to_vote_outlined, size: 18),
                      label: Text(l10n.proposalClose),
                    ),
                  if (!proposal.isOpen && winner != null && winner.isPlace && proposal.stopId == null && trip.role.canEdit)
                    FilledButton.icon(
                      key: Key('proposal-stop-${proposal.id}'),
                      onPressed: _busy ? null : _addStop,
                      icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                      label: Text(l10n.proposalAddStop),
                    ),
                  if (proposal.stopId != null) InfoChip(icon: Icons.event_available_outlined, label: l10n.proposalStopInPlan, color: AppColors.water),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddOption(BuildContext context) async {
    final option = await showDialog<ProposalOptionDraft>(context: context, builder: (_) => _OptionDialog(trip: trip, me: widget.me!));
    if (option != null) await _run((r) => r.addProposalOption(trip.id, proposal.id, option));
  }
}

/// Opzione con la barra dei voti: si vota toccandola.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.proposal,
    required this.option,
    required this.me,
    required this.most,
    required this.winner,
    required this.onVote,
    required this.onRemove,
  });

  final Proposal proposal;
  final ProposalOption option;
  final String? me;
  final int most;
  final bool winner;
  final VoidCallback? onVote;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mine = option.votedBy(me);
    final count = option.votes.length;
    final color = winner ? AppColors.water : mine ? AppColors.trail : AppColors.contour;
    final details = [
      if (option.isPlace && option.address != null) option.address!,
      if (option.note != null) option.note!,
      if (option.votes.isNotEmpty) option.votes.map((p) => p.firstName).join(', '),
    ];

    final Widget marker = !proposal.isOpen
        ? Icon(winner ? Icons.check_circle : Icons.radio_button_unchecked, color: winner ? AppColors.water : AppColors.contour)
        : proposal.multipleChoice
            ? Icon(mine ? Icons.check_box : Icons.check_box_outline_blank, color: mine ? AppColors.ink : AppColors.muted)
            : Icon(mine ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: mine ? AppColors.ink : AppColors.muted);

    return InkWell(
      key: Key('vote-${option.id}'),
      onTap: onVote,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: marker),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (option.isPlace) ...[
                        Icon(option.category?.icon ?? Icons.place_outlined, size: 16, color: AppColors.muted),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          option.text,
                          style: textTheme.bodyLarge?.copyWith(fontWeight: winner || mine ? FontWeight.w700 : null),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.proposalVotes(count), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: most == 0 ? 0 : count / most,
                      minHeight: 5,
                      color: color,
                      backgroundColor: AppColors.contour.withValues(alpha: 0.35),
                    ),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(details.join(' · '), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  ],
                ],
              ),
            ),
            SizedBox(
              width: 40,
              child: onRemove == null
                  ? null
                  : IconButton(
                      key: Key('remove-option-${option.id}'),
                      tooltip: l10n.proposalRemoveOption,
                      visualDensity: VisualDensity.compact,
                      onPressed: onRemove,
                      icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scelta dell'opzione con cui chiudere: proposta quella più votata, a parità si sceglie.
class _CloseDialog extends StatefulWidget {
  const _CloseDialog({required this.proposal});

  final Proposal proposal;

  @override
  State<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends State<_CloseDialog> {
  late final _leading = widget.proposal.leading;
  late String? _chosen = _leading.length == 1 ? _leading.single.id : null;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(l10n.proposalCloseTitle),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: RadioGroup<String>(
            groupValue: _chosen,
            onChanged: (value) => setState(() => _chosen = value),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(_leading.length > 1 ? l10n.proposalTie : l10n.proposalCloseHint, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                const SizedBox(height: 8),
                for (final o in widget.proposal.options)
                  RadioListTile<String>(
                    key: Key('close-option-${o.id}'),
                    value: o.id,
                    contentPadding: EdgeInsets.zero,
                    title: Text(o.text),
                    subtitle: Text(l10n.proposalVotes(o.votes.length)),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('close-confirm'),
          onPressed: _chosen == null ? null : () => Navigator.of(context).pop(widget.proposal.options.firstWhere((o) => o.id == _chosen)),
          child: Text(l10n.proposalCloseTitle),
        ),
      ],
    );
  }
}

class _DayPickerDialog extends StatelessWidget {
  const _DayPickerDialog({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) => SimpleDialog(
        title: Text(l10n.proposalPickDay),
        children: [
          for (final (i, d) in trip.days.indexed)
            SimpleDialogOption(
              key: Key('pick-day-${d.id}'),
              onPressed: () => Navigator.of(context).pop(d),
              child: Text(l10n.dayHeading(i + 1, Fmt.shortDate(d.date)) + (d.title == null ? '' : ', ${d.title}')),
            ),
        ],
      );
}

/// Nuova opzione: testo libero oppure un luogo scelto tra i propri o cercato.
class _OptionDialog extends StatefulWidget {
  const _OptionDialog({required this.trip, required this.me});

  final Trip trip;
  final String me;

  @override
  State<_OptionDialog> createState() => _OptionDialogState();
}

class _OptionDialogState extends State<_OptionDialog> {
  final _text = TextEditingController();
  final _note = TextEditingController();
  Place? _place;

  @override
  void dispose() {
    _text.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPlace() async {
    final place = await showPlacePicker(context, title: l10n.proposalPickPlace);
    if (place != null) {
      setState(() {
        _place = place;
        _text.text = place.name;
      });
    }
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    final place = _place != null && _place!.name == text ? _place : null;
    Navigator.of(context).pop(ProposalOptionDraft(
      id: newId(),
      text: text,
      author: widget.me,
      latitude: place?.latitude,
      longitude: place?.longitude,
      address: place?.address,
      category: place?.category,
      note: _note.text,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(l10n.proposalAddOption),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('option-text'),
                controller: _text,
                autofocus: true,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.proposalOptionText,
                  counterText: '',
                  prefixIcon: _place != null && _place!.name == _text.text.trim() ? Icon(_place!.category.icon) : null,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('option-pick-place'),
                  onPressed: _pickPlace,
                  icon: const Icon(Icons.place_outlined),
                  label: Text(l10n.proposalPickPlace),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('option-note'),
                controller: _note,
                maxLength: 500,
                decoration: InputDecoration(labelText: l10n.proposalOptionNote, counterText: ''),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
          FilledButton(key: const Key('option-save'), onPressed: _text.text.trim().isEmpty ? null : _save, child: Text(l10n.proposalAddOption)),
        ],
      );
}

/// Proposta nuova (con le opzioni) o da modificare (domanda, giornata, scadenza, tipo di voto).
Future<void> showProposalDialog(BuildContext context, Trip trip, {required String me, Proposal? proposal, String? dayId}) =>
    showAdaptiveSheet<void>(context, builder: (_) => _ProposalDialog(trip: trip, me: me, proposal: proposal, dayId: dayId));

class _ProposalDialog extends ConsumerStatefulWidget {
  const _ProposalDialog({required this.trip, required this.me, required this.proposal, required this.dayId});

  final Trip trip;
  final String me;
  final Proposal? proposal;
  final String? dayId;

  @override
  ConsumerState<_ProposalDialog> createState() => _ProposalDialogState();
}

/// Opzione in preparazione nel dialogo: un luogo resta tale finché il testo è il suo nome.
class _OptionField {
  _OptionField() : id = newId();

  final String id;
  final text = TextEditingController();
  Place? place;

  bool get isPlace => place != null && place!.name == text.text.trim();
}

class _ProposalDialogState extends ConsumerState<_ProposalDialog> {
  late final _question = TextEditingController(text: widget.proposal?.question ?? '');
  late String? _dayId = widget.proposal?.dayId ?? widget.dayId;
  late DateTime? _deadline = widget.proposal?.deadline;
  late var _multiple = widget.proposal?.multipleChoice ?? false;
  final _options = [_OptionField(), _OptionField()];
  late int? _baseVersion = ref.read(tripControllerProvider(widget.trip.id).notifier).baseVersion;
  var _busy = false;
  String? _error;

  bool get _isNew => widget.proposal == null;

  @override
  void dispose() {
    _question.dispose();
    for (final o in _options) {
      o.text.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPlace(_OptionField field) async {
    final place = await showPlacePicker(context, title: l10n.proposalPickPlace);
    if (place == null || !mounted) return;
    setState(() {
      field
        ..place = place
        ..text.text = place.name;
    });
  }

  Future<void> _pickDeadline() async {
    final trip = widget.trip;
    final first = trip.startDate.subtract(const Duration(days: 365));
    final last = trip.endDate.add(const Duration(days: 60));
    final initial = _deadline ?? DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 3));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial.isAfter(last) ? last : initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _save() async {
    final filled = [for (final o in _options) if (o.text.text.trim().isNotEmpty) o];
    final error = _question.text.trim().isEmpty
        ? l10n.proposalErrQuestion
        : _isNew && filled.length < 2
            ? l10n.proposalErrOptions
            : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final draft = ProposalDraft(
      question: _question.text,
      author: widget.me,
      dayId: _dayId,
      deadline: _deadline,
      multipleChoice: _multiple,
      options: [
        if (_isNew)
          for (final o in filled)
            o.isPlace
                ? ProposalOptionDraft.place(o.id, o.place!, author: widget.me)
                : ProposalOptionDraft(id: o.id, text: o.text.text, author: widget.me),
      ],
    );
    final tripId = widget.trip.id;
    final controller = ref.read(tripControllerProvider(tripId).notifier);
    final failure = await controller.mutate((r) => _isNew
        ? r.createProposal(tripId, draft)
        : r.updateProposal(tripId, widget.proposal!.id, draft, baseVersion: _baseVersion));
    if (!mounted) return;
    _baseVersion = controller.baseVersion;
    if (failure == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = widget.trip;
    return Scaffold(
      backgroundColor: Theme.of(context).dialogTheme.backgroundColor ?? AppColors.surface,
      appBar: AppBar(
        title: Text(_isNew ? l10n.proposalsNew : l10n.proposalEditTitle),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(key: const Key('proposal-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          TextField(
            key: const Key('proposal-question'),
            controller: _question,
            autofocus: _isNew,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.proposalQuestion, hintText: l10n.proposalQuestionHint, counterText: ''),
          ),
          if (_isNew) ...[
            const SizedBox(height: 20),
            Text(l10n.proposalOptions, style: textTheme.labelLarge?.copyWith(color: AppColors.muted)),
            for (final (i, o) in _options.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: Key('proposal-option-$i'),
                        controller: o.text,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: l10n.proposalOptionHint(i + 1),
                          counterText: '',
                          isDense: true,
                          prefixIcon: o.isPlace ? Icon(o.place!.category.icon, size: 20) : null,
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('proposal-option-place-$i'),
                      tooltip: l10n.proposalPickPlace,
                      onPressed: () => _pickPlace(o),
                      icon: const Icon(Icons.place_outlined),
                    ),
                    IconButton(
                      tooltip: l10n.proposalRemoveOption,
                      onPressed: _options.length <= 2
                          ? null
                          : () => setState(() {
                                _options.removeAt(i).text.dispose();
                              }),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('proposal-more-options'),
                onPressed: _options.length >= 20 ? null : () => setState(() => _options.add(_OptionField())),
                icon: const Icon(Icons.add),
                label: Text(l10n.proposalAddOption),
              ),
            ),
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            key: const Key('proposal-day'),
            initialValue: _dayId,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.proposalDay),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.proposalNoDay)),
              for (final (i, d) in trip.days.indexed)
                DropdownMenuItem(value: d.id, child: Text(l10n.dayHeading(i + 1, Fmt.shortDate(d.date)) + (d.title == null ? '' : ', ${d.title}'))),
            ],
            onChanged: (value) => setState(() => _dayId = value),
          ),
          const SizedBox(height: 16),
          Text(l10n.proposalDeadlineLabel, style: textTheme.labelLarge?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 6),
          Row(
            children: [
              OutlinedButton.icon(
                key: const Key('proposal-deadline'),
                onPressed: _pickDeadline,
                icon: const Icon(Icons.event_outlined),
                label: Text(_deadline == null ? l10n.proposalNoDeadline : Fmt.longDate(_deadline!)),
              ),
              if (_deadline != null)
                IconButton(tooltip: l10n.proposalNoDeadline, onPressed: () => setState(() => _deadline = null), icon: const Icon(Icons.close)),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('proposal-multiple'),
            contentPadding: EdgeInsets.zero,
            value: _multiple,
            onChanged: (on) => setState(() => _multiple = on),
            title: Text(l10n.proposalMultipleLabel),
          ),
          if (_error != null) ...[const SizedBox(height: 16), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
        ],
      ),
    );
  }
}

/// Avviso nel programma: proposte aperte per la giornata scelta, con il collegamento per votare.
class ProposalsBanner extends StatelessWidget {
  const ProposalsBanner({super.key, required this.trip, required this.day, required this.onOpen});

  final Trip trip;
  final TripDay day;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final open = trip.proposals.where((p) => p.isOpen && p.dayId == day.id).length;
    if (open == 0) return const SizedBox.shrink();
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 0, compact ? 16 : 24, 8),
      child: Material(
        color: AppColors.trail.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: const Key('proposals-banner'),
          borderRadius: BorderRadius.circular(10),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            child: Row(
              children: [
                const Icon(Icons.how_to_vote_outlined, size: 20, color: AppColors.attention),
                const SizedBox(width: 10),
                Expanded(child: Text(l10n.proposalsBanner(open), style: Theme.of(context).textTheme.bodyMedium)),
                TextButton(onPressed: onOpen, child: Text(l10n.proposalsBannerAction)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
