import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../application/trip_controller.dart';
import '../data/history_models.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'diary_widgets.dart' show currentUserId;
import 'plan_dialogs.dart';

/// Cronologia del viaggio: chi ha cambiato che cosa e quando, e le tappe eliminate da recuperare.
Future<void> showHistorySheet(BuildContext context, String tripId) => showAdaptiveSheet<void>(context, builder: (_) => HistorySheet(tripId: tripId));

/// "Tappa aggiunta: Colosseo", "3 voci aggiunte alle liste", "Giornate scambiate: sab 10 apr, dom 11 apr".
String historyText(HistoryEntry e) {
  final action = e.action.name;
  if (e.kind == HistoryKind.checklist && e.count > 1) return l10n.historyChecklistMany(e.count, action);
  final label = switch (e.kind) {
    HistoryKind.trip => l10n.historyTrip,
    HistoryKind.member => l10n.historyMember(action),
    HistoryKind.proposal => l10n.historyProposal(action),
    HistoryKind.day => l10n.historyDay(action),
    HistoryKind.stop => l10n.historyStop(action),
    HistoryKind.lodging => l10n.historyLodging(action),
    HistoryKind.journey => l10n.historyJourney(action),
    HistoryKind.journeyDefaults => l10n.historyJourneyDefaults,
    HistoryKind.expense => l10n.historyExpense(action),
    HistoryKind.attachment => l10n.historyAttachment(action),
    HistoryKind.checklist => l10n.historyChecklist(action),
    HistoryKind.budget => l10n.historyBudget(action),
    HistoryKind.other => l10n.historyOther,
  };
  // Chi esce è già l'autore della voce.
  if (e.action == HistoryAction.left) return label;
  final about = [
    for (final d in e.dates) Fmt.shortDate(d),
    if (e.subject case final subject? when subject.isNotEmpty) subject,
  ].join(', ');
  return about.isEmpty ? label : l10n.historyWithSubject(label, about);
}

IconData historyIcon(HistoryEntry e) => switch (e.kind) {
      HistoryKind.trip || HistoryKind.other => Icons.edit_calendar_outlined,
      HistoryKind.member => Icons.group_outlined,
      HistoryKind.proposal => Icons.how_to_vote_outlined,
      HistoryKind.day => e.action == HistoryAction.modified ? Icons.event_outlined : Icons.swap_vert,
      HistoryKind.stop => switch (e.action) {
          HistoryAction.deleted => Icons.wrong_location_outlined,
          HistoryAction.added => Icons.add_location_alt_outlined,
          HistoryAction.restored => Icons.restore,
          _ => Icons.place_outlined,
        },
      HistoryKind.lodging => Icons.hotel_outlined,
      HistoryKind.journey || HistoryKind.journeyDefaults => Icons.commute_outlined,
      HistoryKind.expense => Icons.receipt_long_outlined,
      HistoryKind.attachment => Icons.description_outlined,
      HistoryKind.checklist => Icons.checklist,
      HistoryKind.budget => Icons.savings_outlined,
    };

class HistorySheet extends ConsumerStatefulWidget {
  const HistorySheet({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends ConsumerState<HistorySheet> {
  final _entries = <HistoryEntry>[];
  List<DeletedStop>? _stops;
  int? _before;
  var _deletedOnly = false;
  var _loading = true;
  var _loadingMore = false;
  String? _error;
  String? _restoring;

  /// Vale solo la risposta all'ultima lettura: una modifica arrivata intanto la rifà.
  var _round = 0;

  TripsRepository get _repository => ref.read(tripsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final round = ++_round;
    try {
      final (page, stops) = await (_repository.history(widget.tripId), _repository.deletedStops(widget.tripId)).wait;
      if (!mounted || round != _round) return;
      setState(() {
        _entries
          ..clear()
          ..addAll(page.entries);
        _before = page.before;
        _stops = stops;
        _error = null;
      });
    } on ParallelWaitError catch (e) {
      if (!mounted || round != _round) return;
      final (first, second) = e.errors as (AsyncError?, AsyncError?);
      final error = (first ?? second)!.error;
      if (error is! ApiException) rethrow;
      setState(() => _error = error.message);
    } finally {
      if (mounted && round == _round) setState(() => _loading = _loadingMore = false);
    }
  }

  Future<void> _more() async {
    final round = _round;
    setState(() => _loadingMore = true);
    try {
      final page = await _repository.history(widget.tripId, before: _before);
      if (!mounted || round != _round) return;
      setState(() {
        _entries.addAll(page.entries);
        _before = page.before;
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted && round == _round) setState(() => _loadingMore = false);
    }
  }

  Future<void> _restore(Trip trip, DeletedStop stop) async {
    String? dayId;
    if (stop.dayId == null) {
      final day = await showPickDayDialog(context, trip, title: l10n.historyRestoreWhere);
      if (day == null || !mounted) return;
      dayId = day.id;
    }
    setState(() => _restoring = stop.stopId);
    final error = await ref.read(tripControllerProvider(widget.tripId).notifier).mutate((r) => r.restoreStop(widget.tripId, stop.stopId, dayId: dayId));
    if (!mounted) return;
    setState(() => _restoring = null);
    if (error == null) return showMessage(context, l10n.stopRestored(stop.name));
    await _load();
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    // Ogni modifica al viaggio, propria o di altri, aggiunge una voce.
    ref.listen(tripControllerProvider(widget.tripId).select((t) => t.value?.version), (before, after) {
      if (before != null && after != before) _load();
    });
    final trip = ref.watch(tripControllerProvider(widget.tripId)).value;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final padding = EdgeInsets.fromLTRB(compact ? 16 : 24, 0, compact ? 16 : 24, 24);

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padding.left, 8, padding.right, 8),
          child: SegmentedButton<bool>(
            key: const Key('history-filter'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(l10n.historyAll)),
              ButtonSegment(value: true, label: Text(l10n.historyDeletedStops)),
            ],
            selected: {_deletedOnly},
            onSelectionChanged: (value) => setState(() => _deletedOnly = value.first),
          ),
        ),
        // Con la finestra aperta un messaggio in fondo alla pagina resterebbe sotto il velo.
        if (_error != null && _stops != null)
          Padding(
            padding: EdgeInsets.fromLTRB(padding.left, 0, padding.right, 8),
            child: InfoChip(icon: Icons.error_outline, label: _error!, color: AppColors.error, wrap: true),
          ),
        Expanded(
          child: _loading || trip == null
              ? const Center(child: CircularProgressIndicator())
              : _error != null && _stops == null
                  ? Padding(padding: padding, child: LoadError(message: _error!, onRetry: _load))
                  : _deletedOnly
                      ? _deleted(trip, padding)
                      : _changes(padding),
        ),
      ],
    );

    if (compact) {
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.historyTitle),
          leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        ),
        body: SafeArea(top: false, child: body),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
          child: Row(
            children: [
              Expanded(child: Text(l10n.historyTitle, style: Theme.of(context).textTheme.titleLarge)),
              IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  String _who(String? id, String? name) => id != null && id == currentUserId(ref) ? l10n.historyYou : name ?? l10n.accountDeletedName;

  String _deletedBy(DeletedStop stop, String when) => stop.deletedById != null && stop.deletedById == currentUserId(ref)
      ? l10n.historyDeletedByYou(when)
      : l10n.historyDeletedBy(stop.deletedByName ?? l10n.accountDeletedName, when);

  Widget _changes(EdgeInsets padding) {
    final textTheme = Theme.of(context).textTheme;
    if (_entries.isEmpty) return Padding(padding: padding, child: Text(l10n.historyEmpty, style: textTheme.bodyLarge));
    return ListView.builder(
      key: const Key('history-list'),
      padding: padding,
      itemCount: _entries.length + (_before == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == _entries.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Align(
              alignment: Alignment.topLeft,
              child: _loadingMore
                  ? const CircularProgressIndicator()
                  : OutlinedButton(key: const Key('history-more'), onPressed: _more, child: Text(l10n.notificationsLoadMore)),
            ),
          );
        }
        final entry = _entries[index];
        final day = DateUtils.dateOnly(entry.at);
        final first = index == 0 || DateUtils.dateOnly(_entries[index - 1].at) != day;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (first)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 8 : 20, bottom: 4),
                child: Text(Fmt.longDate(day), style: textTheme.titleSmall?.copyWith(color: AppColors.water)),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(historyIcon(entry), color: AppColors.muted),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(historyText(entry), style: textTheme.bodyLarge),
                        Text(
                          l10n.historyBy(_who(entry.userId, entry.userName), Fmt.clock(entry.at.hour * 60 + entry.at.minute)),
                          style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _deleted(Trip trip, EdgeInsets padding) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.muted);
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final now = ref.watch(notificationsClockProvider)();
    final stops = _stops ?? const [];
    return ListView(
      padding: padding,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(stops.isEmpty ? l10n.historyDeletedEmpty : l10n.historyDeletedIntro, style: textTheme.bodyMedium),
        ),
        if (offline && stops.isNotEmpty && trip.role.canEdit)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InfoChip(icon: Icons.cloud_off_outlined, label: l10n.historyRestoreOffline, color: AppColors.water, wrap: true),
          ),
        for (final stop in stops)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(stop.name, style: textTheme.titleMedium),
                      Text(stop.date == null ? l10n.historyDayGone : Fmt.longDate(stop.date!), style: textTheme.bodyMedium),
                      Text(_deletedBy(stop, Fmt.ago(stop.deletedAt, now)), style: muted),
                      Text(l10n.historyDaysLeft(stop.daysLeft(now)), style: muted),
                    ],
                  ),
                ),
                if (trip.role.canEdit) ...[
                  const SizedBox(width: 12),
                  OutlinedButton(
                    key: Key('restore-${stop.stopId}'),
                    onPressed: offline || _restoring != null ? null : () => _restore(trip, stop),
                    child: Text(l10n.historyRestore),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
