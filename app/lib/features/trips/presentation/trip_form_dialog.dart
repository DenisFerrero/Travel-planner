import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/l10n.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Giornate che le nuove date tolgono al viaggio (come le conta il server: se cambia l'inizio le giornate si spostano
/// insieme) e quello che hanno: si eliminano diario, note, pernottamenti e spostamenti; spese, documenti e proposte
/// restano senza giornata. Le foto collegate non si vedono qui: le conta il server.
class RemovedDays {
  RemovedDays._(this.days, this.trip, int offset, int end)
      : lodgings = trip.lodgings.where((l) => _dayNumber(l.checkIn) + offset > end).length,
        cutLodgings = trip.lodgings.where((l) => _dayNumber(l.checkIn) + offset <= end && _dayNumber(l.checkOut) + offset > end + 1).length,
        transfers = trip.journeys.where((j) => _dayNumber(j.date) + offset > end).length;

  factory RemovedDays.of(Trip trip, DateTime start, DateTime end) {
    final offset = _dayNumber(start) - _dayNumber(trip.startDate);
    return RemovedDays._([for (final d in trip.days) if (_dayNumber(d.date) + offset > _dayNumber(end)) d], trip, offset, _dayNumber(end));
  }

  /// Giorni dall'epoca, senza fuso orario: le differenze non risentono del cambio dell'ora.
  static int _dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

  final Trip trip;
  final List<TripDay> days;
  final int lodgings;

  /// Pernottamenti che restano ma perdono le ultime notti.
  final int cutLodgings;
  final int transfers;

  Set<String> get _ids => {for (final d in days) d.id};

  /// Con le tappe il server rifiuta comunque: vanno spostate o eliminate prima.
  bool get hasStops => days.any((d) => d.stops.isNotEmpty);

  int get diary => trip.diary.where((e) => _ids.contains(e.dayId)).length;
  bool get notes => days.any((d) => d.title != null || d.notes != null);
  int get expenses => trip.expenses.where((e) => _ids.contains(e.dayId)).length;
  int get documents => trip.attachments.where((a) => _ids.contains(a.dayId)).length;
  int get proposals => trip.proposals.where((p) => _ids.contains(p.dayId)).length;

  bool get hasLosses => diary > 0 || notes || lodgings > 0 || cutLodgings > 0 || transfers > 0;
  bool get hasUnlinked => expenses > 0 || documents > 0 || proposals > 0;
  bool get hasContent => hasLosses || hasUnlinked;
}

/// Crea un viaggio (se [trip] è null) o ne modifica nome e date. Restituisce il viaggio salvato.
Future<Trip?> showTripFormDialog(BuildContext context, {Trip? trip}) =>
    showDialog<Trip>(context: context, builder: (_) => TripFormDialog(trip: trip));

class TripFormDialog extends ConsumerStatefulWidget {
  const TripFormDialog({super.key, this.trip});

  final Trip? trip;

  @override
  ConsumerState<TripFormDialog> createState() => _TripFormDialogState();
}

class _TripFormDialogState extends ConsumerState<TripFormDialog> {
  late final _name = TextEditingController(text: widget.trip?.name);
  late DateTimeRange? _dates = widget.trip == null ? null : DateTimeRange(start: widget.trip!.startDate, end: widget.trip!.endDate);
  var _busy = false;
  String? _nameError;
  String? _datesError;

  /// Il viaggio com'era all'apertura; dopo un conflitto segnalato si riparte da quello che c'è adesso.
  late Trip? _trip = widget.trip;

  bool get _isEdit => widget.trip != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _dates,
      helpText: l10n.tripFormDatesHelp,
      saveText: l10n.tripFormConfirm,
    );
    if (picked != null) setState(() => _dates = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    setState(() {
      _nameError = name.isEmpty ? l10n.tripFormNameRequired : null;
      _datesError = _dates == null ? l10n.tripFormDatesRequired : null;
    });
    if (_nameError != null || _datesError != null) return;

    setState(() => _busy = true);
    try {
      final repository = ref.read(tripsRepositoryProvider);
      final Trip saved;
      if (_isEdit) {
        final trip = _trip!;
        final removed = RemovedDays.of(trip, _dates!.start, _dates!.end);
        // Con le tappe risponde il server (vanno spostate prima); altrimenti si dice prima cosa si perde.
        var confirmed = false;
        if (!removed.hasStops && removed.hasContent) {
          if (!await _confirmShorten(removed)) return;
          confirmed = true;
        }
        Future<Trip> update(bool confirm) =>
            repository.update(trip, name: name, startDate: _dates!.start, endDate: _dates!.end, confirmRemovedDays: confirm, baseVersion: trip.version);
        Trip result;
        try {
          result = await update(confirmed);
        } on ApiException catch (e) {
          if (confirmed || !e.fieldErrors.containsKey('confirmremoveddays')) rethrow;
          // Il server vede altro (foto, o modifiche di altri arrivate nel frattempo): si chiede con il suo messaggio.
          if (!await _confirmShorten(removed, message: e.message)) return;
          result = await update(true);
        }
        saved = result;
        ref.invalidate(tripControllerProvider(saved.id));
      } else {
        saved = await repository.create(name: name, startDate: _dates!.start, endDate: _dates!.end);
      }
      ref.invalidate(tripsProvider);
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (_isEdit && e.statusCode == 409) {
        try {
          _trip = await ref.read(tripsRepositoryProvider).get(_trip!.id);
        } on ApiException {
          // Resta la versione di prima: salvando di nuovo il conflitto si ripresenta.
        }
        if (mounted) ref.invalidate(tripControllerProvider(_trip!.id));
      }
      if (!mounted) return;
      setState(() {
        _nameError = e.fieldErrors['name']?.first;
        _datesError = e.fieldErrors['enddate']?.first ?? e.fieldErrors['startdate']?.first ?? (_nameError == null ? e.message : null);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Conferma dell'accorciamento con quello che si perde e quello che resta senza giornata ([message]: dal server).
  Future<bool> _confirmShorten(RemovedDays removed, {String? message}) async {
    final textTheme = Theme.of(context).textTheme;
    Widget bullet(String text) => Padding(padding: const EdgeInsets.only(left: 8, top: 4), child: Text('•  $text'));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('confirm-shorten'),
        title: Text(l10n.tripShortenTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.tripShortenDays(removed.days.map((d) => Fmt.shortDate(d.date)).join(', '))),
              if (message != null) ...[const SizedBox(height: 12), Text(message)],
              if (removed.hasLosses) ...[
                const SizedBox(height: 12),
                Text(l10n.tripShortenLost, style: textTheme.titleSmall),
                if (removed.diary > 0) bullet(l10n.tripShortenDiary(removed.diary)),
                if (removed.notes) bullet(l10n.tripShortenNotes),
                if (removed.lodgings > 0) bullet(l10n.tripShortenLodgings(removed.lodgings)),
                if (removed.cutLodgings > 0) bullet(l10n.tripShortenNights(removed.cutLodgings)),
                if (removed.transfers > 0) bullet(l10n.tripShortenTransfers(removed.transfers)),
              ],
              if (removed.hasUnlinked) ...[
                const SizedBox(height: 12),
                Text(l10n.tripShortenUnlinked, style: textTheme.titleSmall),
                if (removed.expenses > 0) bullet(l10n.tripShortenExpenses(removed.expenses)),
                if (removed.documents > 0) bullet(l10n.tripShortenDocuments(removed.documents)),
                if (removed.proposals > 0) bullet(l10n.tripShortenProposals(removed.proposals)),
              ],
              const SizedBox(height: 12),
              Text(l10n.tripShortenHint, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(key: const Key('confirm-shorten-button'), onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.tripShortenConfirm)),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dayCount = _dates == null ? 0 : daysBetween(_dates!.start, _dates!.end) + 1;
    return AlertDialog(
      title: Text(_isEdit ? l10n.tripFormEditTitle : l10n.tripsNew),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('trip-name-field'),
              controller: _name,
              autofocus: !_isEdit,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.fieldName, hintText: l10n.tripFormNameHint, errorText: _nameError),
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('trip-dates-field'),
              onTap: _busy ? null : _pickDates,
              borderRadius: BorderRadius.circular(6),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.tripFormDates,
                  errorText: _datesError,
                  errorMaxLines: 3,
                  suffixIcon: const Icon(Icons.event_outlined),
                ),
                isEmpty: _dates == null,
                child: _dates == null ? null : Text(Fmt.dateRange(_dates!.start, _dates!.end), style: textTheme.bodyLarge),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _dates == null
                  ? l10n.tripFormDaysHint
                  : _isEdit
                      ? l10n.tripFormEditDays(dayCount)
                      : l10n.tripFormNewDays(dayCount),
              style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_isEdit ? l10n.commonSave : l10n.tripFormCreate)),
      ],
    );
  }
}
