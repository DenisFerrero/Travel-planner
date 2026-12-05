import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Duplica il viaggio come modello e apre la copia.
Future<void> showCopyTripDialog(BuildContext context, Trip trip) async {
  final copy = await showDialog<Trip>(context: context, builder: (_) => _CopyTripDialog(trip: trip));
  if (copy != null && context.mounted) {
    showMessage(context, l10n.copyTripDone(copy.name));
    context.go('/trips/${copy.id}');
  }
}

/// Copia le tappe di [day] in una giornata di questo o di un altro viaggio che si può modificare.
Future<void> showCopyDayDialog(BuildContext context, Trip trip, TripDay day) =>
    showDialog<void>(context: context, builder: (_) => _CopyDayDialog(trip: trip, day: day));

class _CopyTripDialog extends ConsumerStatefulWidget {
  const _CopyTripDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_CopyTripDialog> createState() => _CopyTripDialogState();
}

class _CopyTripDialogState extends ConsumerState<_CopyTripDialog> {
  late final _name = TextEditingController(text: l10n.copyTripDefaultName(widget.trip.name));
  DateTime? _start;
  var _busy = false;
  String? _nameError;
  String? _startError;

  int get _days => daysBetween(widget.trip.startDate, widget.trip.endDate);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      initialDate: _start ?? widget.trip.startDate,
      helpText: l10n.copyTripStart,
    );
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    setState(() {
      _nameError = name.isEmpty ? l10n.tripFormNameRequired : null;
      _startError = _start == null ? l10n.copyTripStartRequired : null;
    });
    if (_nameError != null || _startError != null) return;

    setState(() => _busy = true);
    try {
      final copy = await ref.read(tripsRepositoryProvider).copyTrip(widget.trip.id, name: name, startDate: _start!);
      ref.invalidate(tripsProvider);
      if (mounted) Navigator.of(context).pop(copy);
    } on ApiException catch (e) {
      setState(() {
        _nameError = e.fieldErrors['name']?.first;
        _startError = e.fieldErrors['startdate']?.first ?? (_nameError == null ? e.message : null);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final start = _start;
    return AlertDialog(
      title: Text(l10n.copyTripTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.copyTripIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 16),
              TextField(
                key: const Key('copy-trip-name'),
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l10n.fieldName, errorText: _nameError),
              ),
              const SizedBox(height: 16),
              InkWell(
                key: const Key('copy-trip-start'),
                onTap: _busy ? null : _pickStart,
                borderRadius: BorderRadius.circular(6),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.copyTripStart,
                    errorText: _startError,
                    errorMaxLines: 3,
                    suffixIcon: const Icon(Icons.event_outlined),
                  ),
                  isEmpty: start == null,
                  child: start == null ? null : Text(Fmt.dateRange(start, addDays(start, _days)), style: textTheme.bodyLarge),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('copy-trip-submit'), onPressed: _busy ? null : _submit, child: Text(l10n.copyTripSubmit)),
      ],
    );
  }
}

class _CopyDayDialog extends ConsumerStatefulWidget {
  const _CopyDayDialog({required this.trip, required this.day});

  final Trip trip;
  final TripDay day;

  @override
  ConsumerState<_CopyDayDialog> createState() => _CopyDayDialogState();
}

class _CopyDayDialogState extends ConsumerState<_CopyDayDialog> {
  late String? _tripId = widget.trip.role.canEdit ? widget.trip.id : null;
  String? _dayId;
  var _busy = false;
  String? _error;

  /// Giornate del viaggio scelto: quello aperto è già in memoria, gli altri si caricano.
  Future<Trip>? _target;

  @override
  void initState() {
    super.initState();
    _select(_tripId);
  }

  void _select(String? tripId) {
    _tripId = tripId;
    _error = null;
    if (tripId == null) {
      _target = null;
      _dayId = null;
    } else if (tripId == widget.trip.id) {
      _target = Future.value(widget.trip);
      // Di solito si ripete la giornata in quella dopo.
      final index = widget.trip.days.indexWhere((d) => d.id == widget.day.id);
      _dayId = widget.trip.days[index + 1 < widget.trip.days.length ? index + 1 : index].id;
    } else {
      _dayId = null;
      _target = ref.read(tripsRepositoryProvider).get(tripId).then((t) {
        if (mounted && _tripId == tripId && _dayId == null && t.days.isNotEmpty) setState(() => _dayId = t.days.first.id);
        return t;
      });
    }
  }

  Future<void> _submit() async {
    final tripId = _tripId, dayId = _dayId;
    if (tripId == null || dayId == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final source = widget.trip;
    try {
      if (tripId == source.id) {
        final error = await ref.read(tripControllerProvider(source.id).notifier).mutate((r) => r.copyDay(source.id, widget.day.id, tripId, dayId));
        if (error != null) throw ApiException(error);
      } else {
        await ref.read(tripsRepositoryProvider).copyDay(source.id, widget.day.id, tripId, dayId);
        ref.invalidate(tripControllerProvider(tripId));
        ref.invalidate(tripsProvider);
      }
      if (!mounted) return;
      final target = await _target;
      final index = target!.days.indexWhere((d) => d.id == dayId);
      if (!mounted) return;
      Navigator.of(context).pop();
      showMessage(context, tripId == source.id ? l10n.copyDayDone(index + 1) : l10n.copyDayDoneOther(index + 1, target.name));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trips = ref.watch(tripsProvider);
    final editable = [
      for (final t in trips.value ?? const <TripSummary>[])
        if (t.role.canEdit) t,
    ];
    // Il viaggio aperto c'è anche prima che arrivi l'elenco.
    if (widget.trip.role.canEdit && !editable.any((t) => t.id == widget.trip.id)) {
      editable.insert(0, TripSummary(id: widget.trip.id, name: widget.trip.name, startDate: widget.trip.startDate, endDate: widget.trip.endDate,
          role: widget.trip.role, memberCount: widget.trip.members.length, stopCount: 0));
    }
    final stops = widget.day.stops.length;
    return AlertDialog(
      title: Text(l10n.copyDayTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.copyDayIntro(stops), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 16),
              if (trips.isLoading && editable.isEmpty)
                const LinearProgressIndicator()
              else if (editable.isEmpty)
                Text(l10n.copyDayNoTrips, style: textTheme.bodyMedium)
              else ...[
                DropdownButtonFormField<String>(
                  key: const Key('copy-day-trip'),
                  initialValue: _tripId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.copyDayTrip),
                  items: [for (final t in editable) DropdownMenuItem(value: t.id, child: Text(t.name, overflow: TextOverflow.ellipsis))],
                  onChanged: _busy ? null : (id) => setState(() => _select(id)),
                ),
                const SizedBox(height: 16),
                FutureBuilder<Trip>(
                  key: ValueKey(_tripId),
                  future: _target,
                  builder: (context, snapshot) {
                    final target = snapshot.data;
                    if (_target == null) return const SizedBox.shrink();
                    if (snapshot.hasError) return Text(l10n.copyDayLoadFailed, style: textTheme.bodyMedium?.copyWith(color: AppColors.error));
                    if (target == null) return const LinearProgressIndicator();
                    return DropdownButtonFormField<String>(
                      key: const Key('copy-day-day'),
                      initialValue: _dayId,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: l10n.copyDayDay),
                      items: [
                        for (final (i, d) in target.days.indexed)
                          DropdownMenuItem(
                            value: d.id,
                            child: Text(
                              [l10n.dayNumber(i + 1), Fmt.shortDate(d.date), if (d.title != null) d.title!].join(', '),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _busy ? null : (id) => setState(() => _dayId = id),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(l10n.copyDayAppendHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('copy-day-submit'),
          onPressed: _busy || _dayId == null ? null : _submit,
          child: Text(l10n.copyDaySubmit),
        ),
      ],
    );
  }
}
