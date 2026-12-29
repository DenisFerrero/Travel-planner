import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/ids.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../home/home_place.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'add_stop_sheet.dart';
import 'diary_widgets.dart';
import 'boarding_pass_sheet.dart';
import 'budget_view.dart';
import 'documents_view.dart';
import 'journey_comforts.dart';
import 'journey_widgets.dart';
import 'journey_wizard.dart';
import 'plan_dialogs.dart';
import 'ticket_times_fields.dart';

/// Editor di uno spostamento: dati generali e tratte (aggiungi prima o dopo, riordina, cambia tipo). Senza
/// [journeyId] crea uno spostamento nuovo nel giorno [date] (il primo del viaggio se manca).
Future<void> showJourneyEditor(BuildContext context, String tripId, {String? journeyId, DateTime? date}) =>
    showAdaptiveSheet<void>(context, maxWidth: 640, builder: (_) => JourneyEditor(tripId: tripId, journeyId: journeyId, date: date));

class JourneyEditor extends ConsumerStatefulWidget {
  const JourneyEditor({super.key, required this.tripId, this.journeyId, this.date});

  final String tripId;
  final String? journeyId;
  final DateTime? date;

  @override
  ConsumerState<JourneyEditor> createState() => _JourneyEditorState();
}

class _JourneyEditorState extends ConsumerState<JourneyEditor> {
  /// Id dello spostamento: quello esistente o quello scelto per il nuovo, che il server userà. Creato il ritorno,
  /// l'editor passa a quello.
  late String _id = widget.journeyId ?? newId();
  late final bool _creating = widget.journeyId == null;
  final _title = TextEditingController();
  final _notes = TextEditingController();
  final _meetingNote = TextEditingController();
  String? _meetingTime;
  DateTime? _date;

  /// Per titolo, ritrovo e note, copiati nei campi all'apertura: aggiungere o cambiare una tratta non la porta avanti.
  late EditBase _details;
  var _loaded = false;
  var _busy = false;
  String? _error;


  @override
  void dispose() {
    for (final c in [_title, _notes, _meetingNote]) {
      c.dispose();
    }
    super.dispose();
  }

  void _load(Trip trip, Journey? journey) {
    if (_loaded) return;
    _loaded = true;
    _details = EditBase(ref, trip.id, version: trip.version);
    _title.text = journey?.title ?? '';
    _notes.text = journey?.notes ?? '';
    _meetingNote.text = journey?.meetingNote ?? '';
    _meetingTime = journey?.meetingTime;
    _date = journey?.date ?? widget.date ?? trip.startDate;
  }

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  TripController get _controller => ref.read(tripControllerProvider(widget.tripId).notifier);

  Future<String?> _run(Future<Trip> Function(TripsRepository r) action) => _attempt(() => _controller.mutate(action));

  Future<String?> _attempt(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await action();
    if (!mounted) return error;
    setState(() {
      _busy = false;
      _error = error;
    });
    return error;
  }

  /// Aggiunge una tratta in [position] (null = in fondo); per uno spostamento nuovo lo crea con la prima tratta.
  Future<void> _addLeg(Trip trip, Journey? journey, int? position) async {
    final legs = journey?.legs ?? const <JourneyLeg>[];
    final index = position ?? legs.length;
    await showLegDialog(
      context,
      trip: trip,
      journey: journey,
      date: _date ?? trip.startDate,
      previous: index > 0 ? legs[index - 1] : null,
      next: index < legs.length ? legs[index] : null,
      onSave: (draft) => journey == null
          ? _controller.mutate((r) => r.createJourney(trip.id, id: _id, title: _text(_title), date: _date, legs: [draft]))
          : _controller.mutate((r) => r.addJourneyLeg(trip.id, journey.id, draft, position: position)),
    );
  }

  Future<void> _editLeg(Trip trip, Journey journey, JourneyLeg leg) async {
    final index = journey.legs.indexOf(leg);
    final base = EditBase(ref, trip.id, version: trip.version);
    await showLegDialog(
      context,
      trip: trip,
      journey: journey,
      leg: leg,
      date: _date ?? trip.startDate,
      previous: index > 0 ? journey.legs[index - 1] : null,
      next: index + 1 < journey.legs.length ? journey.legs[index + 1] : null,
      onSave: (draft) => base.mutate((r, baseVersion) => r.updateJourneyLeg(trip.id, journey.id, leg.id, draft, baseVersion: baseVersion)),
    );
  }

  /// Crea lo spostamento con le tratte proposte dalla procedura (o da un modello rapido).
  Future<void> _wizard(Trip trip, {JourneyTemplate? template}) async {
    await showJourneyWizard(
      context,
      trip: trip,
      date: _date ?? trip.startDate,
      template: template,
      onCreate: (legs) => _controller.mutate((r) => r.createJourney(trip.id, id: _id, title: _text(_title), date: _date ?? trip.startDate, legs: legs)),
    );
  }

  /// Tratta letta da una carta d'imbarco: salvata, l'editor passa allo spostamento in cui è finita.
  Future<void> _importPass(Trip trip) async {
    final file = await ref.read(documentsPlatformProvider).pickPass();
    if (file == null || !mounted) return;
    final error = await showBoardingPassSheet(context, trip, file, onSaved: (journeyId) {
      if (mounted) {
        setState(() {
          _id = journeyId;
          _loaded = false;
        });
      }
    });
    if (error != null && mounted) showMessage(context, error);
  }

  /// "Crea il ritorno": bozza rovesciata nel giorno scelto, che si apre qui da completare.
  Future<void> _reverse(Trip trip, Journey journey) async {
    final choice = await showReturnDayDialog(context, trip, journey);
    if (choice == null || !mounted) return;
    final id = newId();
    final error = await _run((r) => r.reverseJourney(trip.id, journey.id, id: id, date: choice.day, times: choice.times, number: choice.number));
    if (error != null || !mounted) return;
    setState(() {
      _id = id;
      _loaded = false;
    });
    showMessage(context, choice.times == null ? l10n.journeyReverseCreated : l10n.journeyReverseCreatedTimed);
  }

  /// Spesa nuova dalla tratta: descrizione, categoria, giornata e chi la fa già scritti; l'importo a mano.
  Future<void> _addExpense(Trip trip, Journey journey, JourneyLeg leg, JourneyTexts texts) async {
    final date = leg.departure?.date ?? journey.date;
    final day = trip.days.where((d) => daysBetween(d.date, date) == 0).firstOrNull;
    await showExpenseDialog(
      context,
      trip,
      prefill: ExpensePrefill(
        description: leg.family == JourneyLegFamily.stop ? '${leg.kind.label} · ${texts.route(leg)}' : '${leg.title} · ${texts.route(leg)}',
        dayId: day?.id,
        splitBetween: leg.passengerIds,
        journeyLegId: leg.id,
      ),
    );
  }

  /// Ritardo annunciato: il server sposta il resto dello spostamento e avvisa chi fa la tratta.
  Future<void> _setDelay(Trip trip, Journey journey, JourneyLeg leg) async {
    final minutes = await showLegDelayDialog(context, leg);
    if (minutes == null || minutes == leg.delayMinutes || !mounted) return;
    final error = await _run((r) => r.setJourneyLegDelay(trip.id, journey.id, leg.id, minutes));
    if (error == null && mounted) showMessage(context, l10n.legDelaySaved);
  }

  Future<void> _saveDetails(Journey journey) async {
    await _attempt(() => _details.mutate((r, baseVersion) => r.updateJourney(widget.tripId, journey.id,
        title: _text(_title), notes: _text(_notes), date: journey.anchored ? null : _date, meetingNote: _text(_meetingNote), meetingTime: _meetingTime,
        baseVersion: baseVersion)));
  }

  Future<void> _deleteJourney(Journey journey, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.journeyDelete),
        content: Text(l10n.journeyDeleteConfirm(title)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorFill),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await _run((r) => r.deleteJourney(widget.tripId, journey.id));
    if (error == null && mounted) {
      Navigator.of(context).pop();
      showMessage(context, l10n.transferRemoved(title));
    }
  }

  List<DateTime> _days(Trip trip) => [for (var d = addDays(trip.startDate, -1); !d.isAfter(trip.endDate); d = addDays(d, 1)) d];

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId)).value;
    if (trip == null) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    final journey = trip.journey(_id);
    _load(trip, journey);
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final me = currentUserId(ref);
    final texts = JourneyTexts(trip, me);
    final hasPersonal = journey?.legs.any((l) => !l.isCommon) ?? false;
    final title = journey == null ? l10n.transferNew : texts.title(journey);

    final days = _days(trip);
    final date = _date ?? trip.startDate;
    final body = ListView(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 8, compact ? 16 : 24, 24),
      children: [
        TextField(key: const Key('journey-title'), controller: _title, enabled: !_busy, decoration: InputDecoration(labelText: l10n.journeyTitleField)),
        const SizedBox(height: 12),
        if (journey == null || !journey.anchored) ...[
          DropdownButtonFormField<DateTime>(
            key: ValueKey('journey-date-${isoDate(date)}'),
            initialValue: days.contains(date) ? date : days.first,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.journeyDateField, helperText: l10n.journeyDateHint, helperMaxLines: 3),
            items: [for (final d in days) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
            onChanged: _busy ? null : (d) => setState(() => _date = d),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(child: Text(l10n.journeyLegsTitle, style: textTheme.titleMedium)),
            if (journey != null && journey.legs.isNotEmpty)
              Text(journey.leaveBy == null || journey.ready == null ? '' : '${journey.leaveBy!.time} – ${JourneyTexts.clockOn(journey.ready!, journey.leaveBy!.date)}',
                  style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          ],
        ),
        const SizedBox(height: 4),
        if (journey == null) ...[
          const SizedBox(height: 4),
          _QuickStart(
            enabled: !_busy,
            onTemplate: (template) => _wizard(trip, template: template),
            onWizard: () => _wizard(trip),
            onPass: () => _importPass(trip),
          ),
          const SizedBox(height: 12),
          Text(l10n.journeyLegsOneByOne, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
        ] else if (journey.legs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l10n.journeyLegsNone, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          )
        else
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (oldIndex, newIndex) {
              if (oldIndex == newIndex || _busy) return;
              _run((r) => r.moveJourneyLeg(trip.id, journey.id, journey.legs[oldIndex].id, newIndex));
            },
            children: [
              for (final (i, leg) in journey.legs.indexed)
                _LegCard(
                  key: ValueKey('leg-card-${leg.id}'),
                  index: i,
                  leg: leg,
                  texts: texts,
                  day: date,
                  meeting: leg.id == journey.meetingLegId,
                  enabled: !_busy,
                  onTap: () => _editLeg(trip, journey, leg),
                  expenses: trip.expensesOfLeg(leg.id),
                  onAction: (action) => switch (action) {
                    _LegAction.before => _addLeg(trip, journey, i),
                    _LegAction.after => _addLeg(trip, journey, i + 1),
                    _LegAction.edit => _editLeg(trip, journey, leg),
                    _LegAction.expense => _addExpense(trip, journey, leg, texts),
                    _LegAction.delay => _setDelay(trip, journey, leg),
                    _LegAction.delete => _run((r) => r.deleteJourneyLeg(trip.id, journey.id, leg.id)),
                  },
                ),
            ],
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('journey-add-leg'),
              onPressed: _busy ? null : () => _addLeg(trip, journey, null),
              icon: const Icon(Icons.add),
              label: Text(journey == null ? l10n.journeyAddFirstLeg : l10n.journeyAddLeg),
            ),
            if (journey != null && journey.legs.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('journey-reverse'),
                onPressed: _busy ? null : () => _reverse(trip, journey),
                icon: const Icon(Icons.u_turn_left),
                label: Text(l10n.journeyReverse),
              ),
          ],
        ),
        if (journey != null) ...[
          const SizedBox(height: 20),
          if (hasPersonal) ...[
            Text(l10n.journeyMeetingTitle, style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(l10n.journeyMeetingHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 8),
            TimeField(
              key: const Key('journey-meeting-time'),
              label: l10n.journeyMeetingTime,
              value: _meetingTime,
              helper: _meetingTime == null && journey.meetingAt != null ? l10n.journeyMeetingAuto(journey.meetingAt!.time) : null,
              onPick: () async {
                final picked = await pickTime(context, _meetingTime ?? journey.meetingAt?.time, l10n.journeyMeetingTime);
                if (picked != null) setState(() => _meetingTime = formatTime(picked));
              },
              onClear: () => setState(() => _meetingTime = null),
            ),
            const SizedBox(height: 16),
            TextField(controller: _meetingNote, enabled: !_busy, decoration: InputDecoration(labelText: l10n.journeyMeetingNote)),
            const SizedBox(height: 12),
          ],
          TextField(controller: _notes, enabled: !_busy, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: l10n.transferNotes)),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
        ],
      ],
    );

    final actions = Padding(
      padding: EdgeInsets.fromLTRB(16, 8, compact ? 16 : 24, 16),
      child: Row(
        children: [
          if (journey != null)
            TextButton(
              key: const Key('journey-delete'),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              onPressed: _busy ? null : () => _deleteJourney(journey, title),
              child: Text(l10n.journeyDelete),
            ),
          const Spacer(),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
          if (journey != null) ...[
            const SizedBox(width: 8),
            FilledButton(key: const Key('journey-save'), onPressed: _busy ? null : () => _saveDetails(journey), child: Text(l10n.commonSave)),
          ],
        ],
      ),
    );

    final heading = Text(_creating && journey == null ? l10n.transferNew : l10n.transferEdit);
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: heading, leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: Column(children: [Expanded(child: body), SafeArea(top: false, child: actions)]),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
          child: Row(
            children: [
              Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: heading)),
              IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: body),
        actions,
      ],
    );
  }
}

enum _LegAction { edit, before, after, expense, delay, delete }

/// Per uno spostamento nuovo: i modelli rapidi e la procedura in tre domande.
class _QuickStart extends StatelessWidget {
  const _QuickStart({required this.enabled, required this.onTemplate, required this.onWizard, required this.onPass});

  final bool enabled;
  final ValueChanged<JourneyTemplate> onTemplate;
  final VoidCallback onWizard;
  final VoidCallback onPass;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.journeyQuickStart, style: textTheme.titleSmall),
          Text(l10n.journeyQuickStartHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final t in JourneyTemplate.values)
                ActionChip(
                  key: ValueKey('journey-template-${t.name}'),
                  avatar: Icon(t.icon, size: 18),
                  label: Text(t.label),
                  onPressed: enabled ? () => onTemplate(t) : null,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('journey-wizard-open'),
                onPressed: enabled ? onWizard : null,
                icon: const Icon(Icons.quiz_outlined),
                label: Text(l10n.journeyWizardOpen),
              ),
              OutlinedButton.icon(
                key: const Key('journey-pass-open'),
                onPressed: enabled ? onPass : null,
                icon: const Icon(Icons.airplane_ticket_outlined),
                label: Text(l10n.passImport),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Una tratta nell'editor: mezzo, orari, da dove a dove, chi la fa, avvisi; trascinabile.
class _LegCard extends StatelessWidget {
  const _LegCard({
    super.key,
    required this.index,
    required this.leg,
    required this.texts,
    required this.day,
    required this.meeting,
    required this.enabled,
    required this.onTap,
    required this.onAction,
    this.expenses = const [],
  });

  final int index;
  final JourneyLeg leg;

  /// Spese segnate da questa tratta.
  final List<Expense> expenses;
  final JourneyTexts texts;
  final DateTime day;

  /// Prima tratta comune dopo quelle personali: lì è il ritrovo.
  final bool meeting;
  final bool enabled;
  final VoidCallback onTap;
  final ValueChanged<_LegAction> onAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 0, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ReorderableDragStartListener(
                  index: index,
                  enabled: enabled,
                  child: Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 4), child: Icon(Icons.drag_indicator, color: AppColors.muted)),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (meeting)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: InfoChip(icon: Icons.groups_outlined, label: l10n.journeyMeetingHere, color: AppColors.water),
                        ),
                      JourneyStepRow(leg: leg, texts: texts, day: day),
                      if (leg.routeEstimated) Text(l10n.legEstimated, style: textTheme.labelSmall?.copyWith(color: AppColors.muted)),
                      for (final e in expenses)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: InfoChip(icon: Icons.receipt_long_outlined, label: l10n.legExpenseValue(Fmt.money(e.amountCents, e.currency))),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<_LegAction>(
                  key: ValueKey('leg-menu-${leg.id}'),
                  enabled: enabled,
                  tooltip: l10n.journeyLegMenu,
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: _LegAction.edit, child: Text(l10n.journeyLegEdit)),
                    PopupMenuItem(value: _LegAction.before, child: Text(l10n.journeyAddBefore)),
                    PopupMenuItem(value: _LegAction.after, child: Text(l10n.journeyAddAfter)),
                    if (leg.kind.canBeExpense) PopupMenuItem(value: _LegAction.expense, child: Text(l10n.legAddExpense)),
                    if (leg.isTicketed && !leg.needsTimes) PopupMenuItem(value: _LegAction.delay, child: Text(l10n.legDelayAction)),
                    PopupMenuItem(value: _LegAction.delete, child: Text(l10n.journeyLegDelete, style: TextStyle(color: AppColors.error))),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aggiunge o modifica una tratta. I luoghi predefiniti: l'arrivo della tratta prima, la partenza di quella dopo, gli
/// alloggi della notte prima e della sera, la propria Casa per il primo spostamento del viaggio. [onSave] salva e
/// restituisce l'errore da mostrare (null = salvata).
Future<JourneyLegDraft?> showLegDialog(
  BuildContext context, {
  required Trip trip,
  required DateTime date,
  required Future<String?> Function(JourneyLegDraft draft) onSave,
  Journey? journey,
  JourneyLeg? leg,
  JourneyLeg? previous,
  JourneyLeg? next,
}) =>
    showDialog<JourneyLegDraft>(
      context: context,
      builder: (_) => _LegDialog(trip: trip, date: date, onSave: onSave, journey: journey, leg: leg, previous: previous, next: next),
    );

class _LegDialog extends ConsumerStatefulWidget {
  const _LegDialog({required this.trip, required this.date, required this.onSave, this.journey, this.leg, this.previous, this.next});

  final Trip trip;
  final DateTime date;
  final Future<String?> Function(JourneyLegDraft draft) onSave;
  final Journey? journey;
  final JourneyLeg? leg;
  final JourneyLeg? previous;
  final JourneyLeg? next;

  @override
  ConsumerState<_LegDialog> createState() => _LegDialogState();
}

class _LegDialogState extends ConsumerState<_LegDialog> {
  late JourneyLegKind _kind = widget.leg?.kind ?? (widget.previous == null && widget.next == null ? JourneyLegKind.flight : JourneyLegKind.taxi);
  late JourneyPoint? _from = widget.leg?.from ?? widget.previous?.to;
  late JourneyPoint? _to = widget.leg?.to ?? widget.next?.from;
  late DateTime _departureDate = widget.leg?.departureDate ?? widget.date;
  late String? _departureTime = widget.leg?.departureTime;
  late DateTime _arrivalDate = widget.leg?.arrivalDate ?? widget.date;
  late String? _arrivalTime = widget.leg?.arrivalTime;
  late bool _fixedDeparture = widget.leg?.family == JourneyLegFamily.free && widget.leg?.departureTime != null;
  late final _carrier = TextEditingController(text: widget.leg?.carrier);
  late final _number = TextEditingController(text: widget.leg?.number);
  late final _booking = TextEditingController(text: widget.leg?.bookingCode);
  late final _seats = TextEditingController(text: widget.leg?.seats);
  late final _terminal = TextEditingController(text: widget.leg?.terminal);
  late final _notes = TextEditingController(text: widget.leg?.notes);
  late final _duration = TextEditingController(text: widget.leg?.durationMinutes?.toString());
  late final _advance = TextEditingController(text: widget.leg?.advanceMinutes?.toString());
  late final _exit = TextEditingController(text: widget.leg?.exitMinutes?.toString());
  late final _connection = TextEditingController(text: widget.leg?.minConnectionMinutes?.toString());
  late final _delay = TextEditingController(text: (widget.leg?.delayMinutes ?? 0) == 0 ? '' : '${widget.leg!.delayMinutes}');
  late final _shuttleMinutes = TextEditingController(text: widget.leg?.shuttleMinutes?.toString());
  late final _rate = TextEditingController(text: widget.leg?.rate);
  late final _openingHours = TextEditingController(text: widget.leg?.openingHours);
  late final _parkingLevel = TextEditingController(text: widget.leg?.parkingLevel);
  late final _parkingSpot = TextEditingController(text: widget.leg?.parkingSpot);
  late final _parkingTicket = TextEditingController(text: widget.leg?.parkingTicket);
  late final _parkingNote = TextEditingController(text: widget.leg?.parkingNote);
  late final _baggageAllowance = TextEditingController(text: widget.leg?.baggageAllowance);
  late final _checkInHours = TextEditingController(text: widget.leg?.checkInHours?.toString());
  late final _checkInUrl = TextEditingController(text: widget.leg?.checkInUrl);

  /// Sosta dell'andata a cui rimanda riprendere l'auto o riconsegnare il noleggio. Di base quella già scelta o, se nel
  /// viaggio ce n'è una sola, quella.
  late String? _paired = widget.leg?.pairedLegId;
  var _pairedChosen = false;
  late bool _checkedBaggage = widget.leg?.checkedBaggage ?? false;
  late bool _shuttle = widget.leg?.shuttle ?? false;
  late String? _driver = widget.leg?.driverId;
  late final Set<String> _passengers = {...?widget.leg?.passengerIds};
  late bool _advanced = (widget.leg?.advanceMinutes ?? widget.leg?.exitMinutes ?? widget.leg?.minConnectionMinutes) != null || (widget.leg?.delayMinutes ?? 0) != 0;
  var _defaultsApplied = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_carrier, _number, _booking, _seats, _terminal, _notes, _duration, _advance, _exit, _connection, _delay, _shuttleMinutes, _rate, _openingHours,
      _parkingLevel, _parkingSpot, _parkingTicket, _parkingNote, _baggageAllowance, _checkInHours, _checkInUrl]) {
      c.dispose();
    }
    super.dispose();
  }

  JourneyLegFamily get _family => _kind.family;

  /// Chi abita nella Casa di un altro da cui passa la tratta: partenza, arrivo e mezzo li cambia solo quella persona
  /// (dalle durate se ne ricaverebbe la posizione). Null se si può cambiare tutto.
  String? get _homeOwner {
    final me = currentUserId(ref);
    for (final point in [?widget.leg?.from, ?widget.leg?.to]) {
      if (point.homeUserId case final owner? when owner != me) {
        if (widget.trip.memberName(owner) case final name?) return name;
      }
    }
    return null;
  }

  /// Soste dell'andata tra cui scegliere per il tipo attuale (vuoto se non è una sosta di ritorno).
  List<(Journey, JourneyLeg)> get _pairable {
    final kind = _kind.pairedKind;
    return kind == null ? const [] : [for (final x in widget.trip.legsOfKind(kind)) if (x.$2.id != widget.leg?.id) x];
  }

  /// Sosta dell'andata scelta, o quella proposta se è l'unica (finché non si sceglie a mano).
  String? get _pairedLeg {
    final options = _pairable;
    if (options.any((x) => x.$2.id == _paired)) return _paired;
    return !_pairedChosen && widget.leg?.pairedLegId == null && options.length == 1 ? options.single.$2.id : null;
  }

  /// Luoghi suggeriti: arrivo della tratta prima, alloggi della notte prima e della sera, la propria Casa.
  List<(String, JourneyPoint)> _suggestions(String? me, HomePlace? home) {
    final trip = widget.trip;
    final list = <(String, JourneyPoint)>[];
    if (home != null && me != null) list.add((l10n.journeyHomeMine, JourneyPoint(name: home.name, homeUserId: me)));
    for (final night in [addDays(widget.date, -1), widget.date]) {
      final lodging = trip.lodgingForNight(night);
      if (lodging != null && !list.any((s) => s.$2.name == lodging.name)) {
        list.add((lodging.name, JourneyPoint(name: lodging.name, latitude: lodging.latitude, longitude: lodging.longitude, address: lodging.address)));
      }
    }
    for (final leg in [widget.previous, widget.next]) {
      for (final p in [?leg?.to, ?leg?.from]) {
        if (!p.isHome && !list.any((s) => s.$2.name == p.name)) list.add((p.name, p));
      }
    }
    return list;
  }

  /// La prima volta: la Casa per il primo spostamento del viaggio, altrimenti gli alloggi.
  void _applyDefaults(String? me, HomePlace? home) {
    if (_defaultsApplied || widget.leg != null) return;
    _defaultsApplied = true;
    final trip = widget.trip;
    final firstJourney = trip.journeys.isEmpty || trip.journeys.first.id == widget.journey?.id;
    if (_from == null) {
      if (firstJourney && home != null && me != null && widget.previous == null) {
        _from = JourneyPoint(name: home.name, homeUserId: me);
        _passengers.add(me);
        _kind = JourneyLegKind.car;
      } else if (trip.lodgingForNight(addDays(widget.date, -1)) case final l?) {
        _from = JourneyPoint(name: l.name, latitude: l.latitude, longitude: l.longitude, address: l.address);
      }
    }
    if (_to == null && widget.next == null && widget.previous != null) {
      if (trip.lodgingForNight(widget.date) case final l?) {
        _to = JourneyPoint(name: l.name, latitude: l.latitude, longitude: l.longitude, address: l.address);
      }
    }
  }

  Future<void> _pickPlace(bool from) async {
    final other = from ? _to : _from;
    final stop = widget.trip.days.expand((d) => d.stops).firstOrNull;
    final near = other?.latitude != null ? (other!.latitude!, other.longitude!) : stop == null ? null : (stop.latitude, stop.longitude);
    final place = await showPlacePicker(
      context,
      title: from ? l10n.transferWhereFrom : l10n.transferWhereTo,
      subtitle: _family == JourneyLegFamily.ticketed ? l10n.transferPickPlaceHint : null,
      near: near,
    );
    if (place == null || !mounted) return;
    final point = JourneyPoint(name: place.name, latitude: place.latitude, longitude: place.longitude, address: place.address);
    setState(() {
      if (from) {
        _from = point;
      } else {
        _to = point;
      }
      _error = null;
    });
  }

  static bool _same(JourneyPoint a, JourneyPoint? b) =>
      b != null && (a.isHome ? a.homeUserId == b.homeUserId : !b.isHome && a.name == b.name && a.latitude == b.latitude && a.longitude == b.longitude);

  int? _int(TextEditingController c) => int.tryParse(c.text.trim());

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    final stop = _family == JourneyLegFamily.stop;
    if (_from == null || (!stop && _to == null)) {
      setState(() => _error = stop ? l10n.legPlaceRequired : l10n.transferPlacesRequired);
      return;
    }
    if (_family == JourneyLegFamily.ticketed && (_departureTime == null || _arrivalTime == null)) {
      setState(() => _error = l10n.legTimesRequired);
      return;
    }
    final ticketed = _family == JourneyLegFamily.ticketed;
    final free = _family == JourneyLegFamily.free;
    final fixed = ticketed || (free && _fixedDeparture && _departureTime != null);
    final parked = _kind == JourneyLegKind.parkingDrop;
    final draft = JourneyLegDraft(
      kind: _kind,
      from: _from!,
      to: stop ? _from! : _to!,
      passengerIds: [for (final m in widget.trip.members) if (_passengers.contains(m.userId)) m.userId],
      driverId: _kind == JourneyLegKind.car ? _driver : null,
      departureDate: fixed ? _departureDate : null,
      departureTime: fixed ? _departureTime : null,
      arrivalDate: ticketed ? _arrivalDate : null,
      arrivalTime: ticketed ? _arrivalTime : null,
      carrier: _text(_carrier),
      number: ticketed ? _text(_number) : null,
      bookingCode: _text(_booking),
      seats: ticketed ? _text(_seats) : null,
      terminal: ticketed ? _text(_terminal) : null,
      notes: _text(_notes),
      advanceMinutes: ticketed ? _int(_advance) : null,
      exitMinutes: ticketed ? _int(_exit) : null,
      minConnectionMinutes: ticketed ? _int(_connection) : null,
      checkedBaggage: ticketed && _checkedBaggage,
      delayMinutes: ticketed ? _int(_delay) ?? 0 : 0,
      durationMinutes: ticketed ? null : _int(_duration),
      shuttle: _kind.isParking && _shuttle,
      shuttleMinutes: _kind.isParking && _shuttle ? _int(_shuttleMinutes) : null,
      rate: _kind.hasDesk ? _text(_rate) : null,
      openingHours: _kind.hasDesk ? _text(_openingHours) : null,
      parkingLevel: parked ? _text(_parkingLevel) : null,
      parkingSpot: parked ? _text(_parkingSpot) : null,
      parkingTicket: parked ? _text(_parkingTicket) : null,
      parkingNote: parked ? _text(_parkingNote) : null,
      pairedLegId: _kind.pairedKind == null ? null : _pairedLeg,
      baggageAllowance: ticketed ? _text(_baggageAllowance) : null,
      checkInHours: ticketed ? _int(_checkInHours) : null,
      checkInUrl: ticketed ? _text(_checkInUrl) : null,
    );
    setState(() => _busy = true);
    final error = await widget.onSave(draft);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(draft);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Widget _placeButton(bool from, String? me, HomePlace? home) {
    final textTheme = Theme.of(context).textTheme;
    final point = from ? _from : _to;
    final texts = JourneyTexts(widget.trip, me);
    final suggestions = _suggestions(me, home);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          key: Key(from ? 'leg-from' : 'leg-to'),
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
          onPressed: _busy || _homeOwner != null ? null : () => _pickPlace(from),
          child: Row(
            children: [
              Icon(point?.isHome == true ? Icons.home_outlined : from ? Icons.trip_origin : Icons.place_outlined, color: AppColors.water),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_family == JourneyLegFamily.stop ? l10n.legStopPlace : from ? l10n.transferFrom : l10n.transferTo,
                        style: textTheme.labelMedium?.copyWith(color: AppColors.muted)),
                    Text(point == null ? l10n.transferPickPlace : texts.place(point), style: textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (point?.address != null) Text(point!.address!, style: textTheme.bodySmall?.copyWith(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Icon(Icons.search, color: AppColors.muted),
            ],
          ),
        ),
        if (suggestions.isNotEmpty && _homeOwner == null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final (label, p) in suggestions)
                  if (!(p.isHome && _family == JourneyLegFamily.ticketed) && !_same(p, point))
                    ActionChip(
                      key: ValueKey('leg-${from ? 'from' : 'to'}-suggest-$label'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(p.isHome ? Icons.home_outlined : Icons.place_outlined, size: 16),
                      label: Text(label),
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                if (from) {
                                  _from = p;
                                } else {
                                  _to = p;
                                }
                                if (p.isHome && me != null) _passengers.add(me);
                              }),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _numberField(TextEditingController c, String label, {String? key, String? helper, String? suffix}) => TextField(
        key: key == null ? null : Key(key),
        controller: c,
        enabled: !_busy,
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))],
        decoration: InputDecoration(labelText: label, helperText: helper, helperMaxLines: 2, suffixText: suffix ?? l10n.minutesShort),
      );

  Widget _dateField(String key, String label, DateTime value, ValueChanged<DateTime> onChanged, {DateTime? departure}) {
    final options = ticketDays(widget.trip, value, departure: departure);
    return DropdownButtonFormField<DateTime>(
      key: Key(key),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final d in options) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
      onChanged: _busy ? null : (d) => setState(() => onChanged(d!)),
    );
  }

  Widget _timeField(String key, String label, String? value, ValueChanged<String> onChanged) => TimeField(
        key: Key(key),
        label: label,
        value: value,
        onPick: () async {
          final picked = await pickTime(context, value ?? '09:00', label);
          if (picked != null) setState(() => onChanged(formatTime(picked)));
        },
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final me = currentUserId(ref);
    final home = ref.watch(homePlaceProvider).value;
    _applyDefaults(me, home);
    final narrow = MediaQuery.sizeOf(context).width < 480;
    Widget pair(Widget a, Widget b, {int flexA = 1, int flexB = 1}) => narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 12), b])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: flexA, child: a), const SizedBox(width: 12), Expanded(flex: flexB, child: b)]);
    final defaults = widget.trip.journeyDefaults;
    final members = widget.trip.members;

    return AlertDialog(
      title: Text(widget.leg == null ? l10n.journeyLegNew : l10n.journeyLegEdit),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<JourneyLegFamily>(
                key: const Key('leg-family'),
                showSelectedIcon: false,
                // Sul telefono senza icone: le tre etichette stanno in una riga.
                segments: [
                  ButtonSegment(value: JourneyLegFamily.ticketed, label: Text(l10n.legFamilyTicketed), icon: narrow ? null : const Icon(Icons.confirmation_number_outlined)),
                  ButtonSegment(value: JourneyLegFamily.free, label: Text(l10n.legFamilyFree), icon: narrow ? null : const Icon(Icons.route_outlined)),
                  ButtonSegment(value: JourneyLegFamily.stop, label: Text(l10n.legFamilyStop), icon: narrow ? null : const Icon(Icons.pause_circle_outline)),
                ],
                selected: {_family},
                onSelectionChanged: _busy || _homeOwner != null ? null : (s) => setState(() => _kind = JourneyLegKind.values.firstWhere((k) => k.family == s.first)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final k in JourneyLegKind.values)
                    if (k.family == _family)
                      ChoiceChip(
                        key: ValueKey('leg-kind-${k.apiName}'),
                        avatar: Icon(k.icon, size: 18),
                        label: Text(k.label),
                        selected: _kind == k,
                        showCheckmark: false,
                        onSelected: _busy || _homeOwner != null ? null : (_) => setState(() => _kind = k),
                      ),
                ],
              ),
              const SizedBox(height: 12),
              if (_homeOwner case final owner?) ...[
                InfoChip(key: const Key('leg-home-locked'), icon: Icons.home_outlined, label: l10n.legHomeLocked(owner), color: AppColors.muted, wrap: true),
                const SizedBox(height: 12),
              ],
              _placeButton(true, me, home),
              if (_family != JourneyLegFamily.stop) ...[const SizedBox(height: 8), _placeButton(false, me, home)],
              const SizedBox(height: 12),
              if (_family == JourneyLegFamily.ticketed) ...[
                if (widget.leg?.needsTimes == true) ...[
                  InfoChip(icon: Icons.edit_calendar_outlined, label: l10n.legNeedsTimesHint, color: AppColors.attention, wrap: true),
                  const SizedBox(height: 12),
                ],
                pair(
                  _dateField('leg-departure-date', l10n.transferDepartureDay, _departureDate, (d) {
                    _arrivalDate = addDays(d, daysBetween(_departureDate, _arrivalDate));
                    _departureDate = d;
                  }),
                  _timeField('leg-departure-time', l10n.transferDepartureTime, _departureTime, (t) => _departureTime = t),
                  flexA: 3,
                  flexB: 2,
                ),
                const SizedBox(height: 12),
                pair(
                  _dateField('leg-arrival-date-${isoDate(_departureDate)}', l10n.transferArrivalDay, _arrivalDate, (d) => _arrivalDate = d, departure: _departureDate),
                  _timeField('leg-arrival-time', l10n.transferArrivalTime, _arrivalTime, (t) => _arrivalTime = t),
                  flexA: 3,
                  flexB: 2,
                ),
                const SizedBox(height: 6),
                Text(l10n.transferLocalTimes, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                const SizedBox(height: 12),
                pair(
                  TextField(controller: _carrier, enabled: !_busy, decoration: InputDecoration(labelText: l10n.transferCarrier)),
                  TextField(key: const Key('leg-number'), controller: _number, enabled: !_busy, decoration: InputDecoration(labelText: l10n.transferNumber)),
                ),
                const SizedBox(height: 12),
                pair(
                  TextField(
                    key: const Key('leg-booking'),
                    controller: _booking,
                    enabled: !_busy,
                    decoration: InputDecoration(labelText: l10n.transferBookingCode),
                    textCapitalization: TextCapitalization.characters,
                  ),
                  TextField(controller: _seats, enabled: !_busy, decoration: InputDecoration(labelText: l10n.transferSeats)),
                ),
                const SizedBox(height: 12),
                TextField(controller: _terminal, enabled: !_busy, decoration: InputDecoration(labelText: l10n.legTerminal)),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('leg-baggage'),
                  controller: _baggageAllowance,
                  enabled: !_busy,
                  decoration: InputDecoration(labelText: l10n.legBaggageAllowance, hintText: l10n.legBaggageAllowanceHint),
                ),
                const SizedBox(height: 12),
                pair(
                  _numberField(_checkInHours, l10n.legCheckInHours, key: 'leg-checkin-hours', helper: l10n.legCheckInHoursHint, suffix: l10n.hoursShort),
                  TextField(
                    key: const Key('leg-checkin-url'),
                    controller: _checkInUrl,
                    enabled: !_busy,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(labelText: l10n.legCheckInUrl, hintText: 'https://'),
                  ),
                  flexA: 2,
                  flexB: 3,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.legCheckedBaggage),
                  value: _checkedBaggage,
                  onChanged: _busy ? null : (v) => setState(() => _checkedBaggage = v),
                ),
                ExpansionTile(
                  key: const Key('leg-margins'),
                  tilePadding: EdgeInsets.zero,
                  initiallyExpanded: _advanced,
                  onExpansionChanged: (v) => _advanced = v,
                  title: Text(l10n.legMargins),
                  subtitle: Text(
                    widget.leg == null ? l10n.legMarginsHintNew : l10n.legMarginsHint(widget.leg!.advance, widget.leg!.exit),
                    style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                  children: [
                    pair(_numberField(_advance, l10n.legAdvance, key: 'leg-advance'), _numberField(_exit, l10n.legExit)),
                    const SizedBox(height: 12),
                    pair(_numberField(_connection, l10n.legMinConnection), _numberField(_delay, l10n.legDelay, key: 'leg-delay', helper: l10n.legDelayHint)),
                    const SizedBox(height: 8),
                  ],
                ),
              ],
              if (_family == JourneyLegFamily.free) ...[
                _numberField(_duration, l10n.legDurationManual, key: 'leg-duration', helper: l10n.legDurationManualHint),
                SwitchListTile(
                  key: const Key('leg-fixed-departure'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.legFixedDeparture),
                  subtitle: Text(l10n.legFixedDepartureHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  value: _fixedDeparture,
                  onChanged: _busy ? null : (v) => setState(() => _fixedDeparture = v),
                ),
                if (_fixedDeparture)
                  pair(
                    _dateField('leg-fixed-date', l10n.transferDepartureDay, _departureDate, (d) => _departureDate = d),
                    _timeField('leg-fixed-time', l10n.transferDepartureTime, _departureTime, (t) => _departureTime = t),
                    flexA: 3,
                    flexB: 2,
                  ),
                if (_kind == JourneyLegKind.car && members.length > 1) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: const Key('leg-driver'),
                    initialValue: members.any((m) => m.userId == _driver) ? _driver : null,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.legDriver),
                    items: [
                      DropdownMenuItem(value: null, child: Text(l10n.legDriverNone)),
                      for (final m in members) DropdownMenuItem(value: m.userId, child: Text(m.displayName)),
                    ],
                    onChanged: _busy ? null : (v) => setState(() => _driver = v),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(controller: _booking, enabled: !_busy, decoration: InputDecoration(labelText: l10n.transferBookingCode)),
              ],
              if (_family == JourneyLegFamily.stop) ...[
                _numberField(_duration, l10n.legDurationStop, key: 'leg-duration', helper: l10n.legDurationStopHint),
                if (_kind.isParking) ...[
                  SwitchListTile(
                    key: const Key('leg-shuttle'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.legShuttle),
                    value: _shuttle,
                    onChanged: _busy ? null : (v) => setState(() => _shuttle = v),
                  ),
                  if (_shuttle) _numberField(_shuttleMinutes, l10n.legShuttleMinutes, helper: l10n.legShuttleMinutesHint(defaults.shuttle)),
                ],
                const SizedBox(height: 8),
                pair(
                  TextField(controller: _carrier, enabled: !_busy, decoration: InputDecoration(labelText: l10n.legOperator)),
                  TextField(controller: _booking, enabled: !_busy, decoration: InputDecoration(labelText: l10n.transferBookingCode)),
                ),
                if (_kind.hasDesk) ...[
                  const SizedBox(height: 12),
                  pair(
                    TextField(
                      key: const Key('leg-rate'),
                      controller: _rate,
                      enabled: !_busy,
                      decoration: InputDecoration(labelText: l10n.legRate, helperText: l10n.legRateHint, helperMaxLines: 2),
                    ),
                    TextField(
                      key: const Key('leg-opening-hours'),
                      controller: _openingHours,
                      enabled: !_busy,
                      decoration: InputDecoration(labelText: l10n.legOpeningHours, helperText: l10n.legOpeningHoursHint, helperMaxLines: 2),
                    ),
                  ),
                ],
                if (_kind == JourneyLegKind.parkingDrop) ...[
                  const SizedBox(height: 16),
                  Text(l10n.parkedCarTitle, style: textTheme.titleSmall),
                  Text(l10n.parkedCarHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  const SizedBox(height: 8),
                  pair(
                    TextField(key: const Key('leg-parking-level'), controller: _parkingLevel, enabled: !_busy, decoration: InputDecoration(labelText: l10n.parkedLevelField)),
                    TextField(key: const Key('leg-parking-spot'), controller: _parkingSpot, enabled: !_busy, decoration: InputDecoration(labelText: l10n.parkedSpotField)),
                  ),
                  const SizedBox(height: 12),
                  TextField(key: const Key('leg-parking-ticket'), controller: _parkingTicket, enabled: !_busy, decoration: InputDecoration(labelText: l10n.parkedTicketField)),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('leg-parking-note'),
                    controller: _parkingNote,
                    enabled: !_busy,
                    maxLines: 2,
                    minLines: 1,
                    decoration: InputDecoration(labelText: l10n.parkedNoteField, hintText: l10n.parkedNoteHint),
                  ),
                  const SizedBox(height: 4),
                  if (widget.leg == null)
                    Text(l10n.parkedCarPhotoLater, style: textTheme.bodySmall?.copyWith(color: AppColors.muted))
                  else
                    ParkedCarPhotos(trip: widget.trip, legId: widget.leg!.id),
                ],
                if (_kind.pairedKind != null) ...[
                  const SizedBox(height: 16),
                  if (_pairable.isEmpty)
                    Text(_kind == JourneyLegKind.parkingPickup ? l10n.legPairedNoneParking : l10n.legPairedNoneRental,
                        style: textTheme.bodySmall?.copyWith(color: AppColors.muted))
                  else ...[
                    DropdownButtonFormField<String?>(
                      key: ValueKey('leg-paired-${_kind.apiName}'),
                      initialValue: _pairedLeg,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: _kind == JourneyLegKind.parkingPickup ? l10n.legPairedParking : l10n.legPairedRental),
                      items: [
                        DropdownMenuItem(value: null, child: Text(l10n.legPairedNone)),
                        for (final (j, l) in _pairable)
                          DropdownMenuItem(
                            value: l.id,
                            child: Text('${JourneyTexts(widget.trip, me).place(l.from)} · ${JourneyTexts(widget.trip, me).title(j)}', overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) => setState(() {
                                _paired = v;
                                _pairedChosen = true;
                              }),
                    ),
                    if (widget.trip.journeyLeg(_pairedLeg)?.$2 case final drop?) ...[
                      const SizedBox(height: 8),
                      ParkedCarPanel(trip: widget.trip, drop: drop),
                    ],
                  ],
                ],
              ],
              if (members.length > 1) ...[
                const SizedBox(height: 16),
                Text(l10n.transferPassengers, style: textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final m in members)
                      FilterChip(
                        key: ValueKey('leg-passenger-${m.userId}'),
                        label: Text(m.displayName),
                        selected: _passengers.contains(m.userId),
                        onSelected: _busy ? null : (on) => setState(() => on ? _passengers.add(m.userId) : _passengers.remove(m.userId)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(l10n.legPassengersHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              ],
              const SizedBox(height: 16),
              TextField(controller: _notes, enabled: !_busy, decoration: InputDecoration(labelText: l10n.transferNotes), maxLines: 2, minLines: 1),
              if (_error != null) ...[
                const SizedBox(height: 12),
                VisibleError(_error!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('leg-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
