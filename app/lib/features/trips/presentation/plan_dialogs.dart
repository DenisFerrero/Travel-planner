import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'add_stop_sheet.dart';

String formatTime(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

TimeOfDay? _parseTime(String? value) {
  final parts = value?.split(':');
  if (parts == null || parts.length != 2) return null;
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

Future<TimeOfDay?> pickTime(BuildContext context, String? current, String help) => showTimePicker(
      context: context,
      initialTime: _parseTime(current) ?? const TimeOfDay(hour: 9, minute: 0),
      helpText: help,
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );

/// Campo orario che apre il selettore; [onClear] mostra la croce per toglierlo.
class TimeField extends StatelessWidget {
  const TimeField({super.key, required this.label, required this.value, required this.onPick, this.onClear, this.helper});

  final String label;
  final String? value;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(6),
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 2,
          suffixIcon: value != null && onClear != null
              ? IconButton(tooltip: l10n.planClearTime, onPressed: onClear, icon: const Icon(Icons.close))
              : const Icon(Icons.schedule),
        ),
        child: value == null ? null : Text(value!, style: Theme.of(context).textTheme.bodyLarge),
      ),
    );
  }
}

/// Scheletro comune: titolo, contenuto, errore del server e pulsanti.
class _FormDialog extends StatelessWidget {
  const _FormDialog({required this.title, required this.children, required this.busy, required this.onSave, this.error});

  final String title;
  final List<Widget> children;
  final bool busy;
  final VoidCallback onSave;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...children,
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: busy ? null : onSave, child: Text(l10n.commonSave)),
      ],
    );
  }
}

Future<void> showDayDialog(BuildContext context, String tripId, TripDay day) =>
    showDialog<void>(context: context, builder: (_) => _DayDialog(tripId: tripId, day: day));

class _DayDialog extends ConsumerStatefulWidget {
  const _DayDialog({required this.tripId, required this.day});

  final String tripId;
  final TripDay day;

  @override
  ConsumerState<_DayDialog> createState() => _DayDialogState();
}

class _DayDialogState extends ConsumerState<_DayDialog> {
  /// Versione del viaggio all'apertura: se nel frattempo un altro cambia la giornata, il server lo segnala.
  int? _baseVersion;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
  }
  late final _title = TextEditingController(text: widget.day.title);
  late final _notes = TextEditingController(text: widget.day.notes);
  late String _startTime = widget.day.startTime;
  late TravelMode _mode = widget.day.defaultMode;

  /// Nuove impostazioni di partenza e arrivo (null = invariate).
  AnchorSetting? _start;
  AnchorSetting? _end;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.tripId).notifier).mutate((r) => r.updateDay(
          widget.tripId,
          widget.day.id,
          title: _title.text.trim(),
          notes: _notes.text.trim(),
          startTime: _startTime,
          defaultMode: _mode,
          start: _start,
          end: _end,
          baseVersion: _baseVersion,
        ));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: Fmt.longDate(widget.day.date).replaceRange(0, 1, Fmt.longDate(widget.day.date)[0].toUpperCase()),
      busy: _busy,
      error: _error,
      onSave: _save,
      children: [
        TextField(
          controller: _title,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: l10n.dayTitleField, hintText: l10n.dayTitleHint),
        ),
        const SizedBox(height: 16),
        TimeField(
          label: l10n.dayStartTime,
          value: _startTime,
          helper: l10n.dayStartTimeHelp,
          onPick: () async {
            final picked = await pickTime(context, _startTime, l10n.dayStartTime);
            if (picked != null) setState(() => _startTime = formatTime(picked));
          },
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<TravelMode>(
          initialValue: _mode,
          isExpanded: true,
          decoration: InputDecoration(labelText: l10n.dayModeField, helperText: l10n.dayModeHelp, helperMaxLines: 2),
          items: [
            for (final m in TravelMode.values)
              DropdownMenuItem(value: m, child: Row(children: [Icon(m.icon, size: 20), const SizedBox(width: 10), Text(m.label)])),
          ],
          onChanged: (m) => setState(() => _mode = m ?? _mode),
        ),
        const SizedBox(height: 16),
        _AnchorField(
          key: const Key('day-start'),
          label: l10n.dayStartFrom,
          setting: _start ?? widget.day.startSetting,
          suggested: widget.day.startSetting.kind == AnchorKind.auto ? widget.day.start?.name : null,
          lodgings: ref.watch(tripControllerProvider(widget.tripId)).value?.lodgings ?? const [],
          onChanged: (s) => setState(() => _start = s),
        ),
        const SizedBox(height: 16),
        _AnchorField(
          key: const Key('day-end'),
          label: l10n.dayEndAt,
          setting: _end ?? widget.day.endSetting,
          suggested: widget.day.endSetting.kind == AnchorKind.auto ? widget.day.end?.name : null,
          lodgings: ref.watch(tripControllerProvider(widget.tripId)).value?.lodgings ?? const [],
          onChanged: (s) => setState(() => _end = s),
        ),
        const SizedBox(height: 16),
        TextField(controller: _notes, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: l10n.fieldNotes)),
      ],
    );
  }
}

/// Partenza o arrivo della giornata: consigliato dai pernottamenti, un alloggio, un punto qualsiasi o nessuno.
class _AnchorField extends StatelessWidget {
  const _AnchorField({super.key, required this.label, required this.setting, required this.suggested, required this.lodgings, required this.onChanged});

  final String label;
  final AnchorSetting setting;

  /// Nome del punto consigliato attuale, se l'impostazione è automatica.
  final String? suggested;
  final List<Lodging> lodgings;
  final ValueChanged<AnchorSetting> onChanged;

  String get _value => switch (setting.kind) {
        AnchorKind.lodging when lodgings.any((l) => l.id == setting.lodgingId) => 'lodging:${setting.lodgingId}',
        AnchorKind.none => 'none',
        AnchorKind.custom => 'custom',
        _ => 'auto',
      };

  Future<void> _select(BuildContext context, String? value) async {
    switch (value) {
      case 'auto':
        onChanged(AnchorSetting.auto);
      case 'none':
        onChanged(const AnchorSetting(AnchorKind.none));
      case 'custom':
        final place = await showPlacePicker(context, title: label, subtitle: l10n.anchorCustomHint);
        if (place != null) onChanged(AnchorSetting(AnchorKind.custom, placeId: place.id, name: place.name, latitude: place.latitude, longitude: place.longitude));
      case final String v when v.startsWith('lodging:'):
        onChanged(AnchorSetting(AnchorKind.lodging, lodgingId: v.substring(8)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$_value-${setting.name}'),
      initialValue: _value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        helperText: lodgings.isEmpty ? l10n.anchorNoLodgings : null,
        helperMaxLines: 2,
      ),
      items: [
        DropdownMenuItem(value: 'auto', child: _Option(icon: Icons.auto_awesome_outlined, text: suggested == null ? l10n.anchorAutoNone : l10n.anchorAuto(suggested!))),
        for (final l in lodgings) DropdownMenuItem(value: 'lodging:${l.id}', child: _Option(icon: Icons.hotel_outlined, text: l.name)),
        DropdownMenuItem(
          value: 'custom',
          child: _Option(icon: Icons.flag_outlined, text: setting.kind == AnchorKind.custom && setting.name != null ? setting.name! : l10n.anchorOther),
        ),
        DropdownMenuItem(value: 'none', child: _Option(icon: Icons.block, text: l10n.anchorNone)),
      ],
      onChanged: (v) => _select(context, v),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 20, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      );
}

Future<void> showEditStopDialog(BuildContext context, String tripId, TripStop stop) =>
    showDialog<void>(context: context, builder: (_) => _StopDialog(tripId: tripId, stop: stop));

class _StopDialog extends ConsumerStatefulWidget {
  const _StopDialog({required this.tripId, required this.stop});

  final String tripId;
  final TripStop stop;

  @override
  ConsumerState<_StopDialog> createState() => _StopDialogState();
}

class _StopDialogState extends ConsumerState<_StopDialog> {
  int? _baseVersion;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
  }
  static const _durations = [15, 30, 45, 60, 90, 120, 180, 240, 360, 480];

  late final _name = TextEditingController(text: widget.stop.name);
  late final _notes = TextEditingController(text: widget.stop.notes);
  late final _openingHours = TextEditingController(text: widget.stop.openingHours);
  late int _duration = widget.stop.durationMinutes;
  late String? _fixedTime = widget.stop.fixedTime;
  late bool _outdoor = widget.stop.outdoor;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _openingHours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = l10n.stopNameRequired);
      return;
    }
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.tripId).notifier).mutate((r) => r.updateStop(
          widget.tripId,
          widget.stop.id,
          name: _name.text.trim(),
          durationMinutes: _duration,
          fixedTime: _fixedTime,
          notes: _notes.text.trim(),
          openingHours: _openingHours.text.trim(),
          outdoor: _outdoor,
          baseVersion: _baseVersion,
        ));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final durations = {..._durations, _duration}.toList()..sort();
    return _FormDialog(
      title: l10n.stopEditTitle,
      busy: _busy,
      error: _error,
      onSave: _save,
      children: [
        TextField(controller: _name, decoration: InputDecoration(labelText: l10n.fieldName)),
        if (widget.stop.address != null) ...[
          const SizedBox(height: 6),
          Text(widget.stop.address!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
        ],
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: _duration,
          decoration: InputDecoration(labelText: l10n.stopDuration),
          items: [for (final d in durations) DropdownMenuItem(value: d, child: Text(Fmt.duration(d)))],
          onChanged: (value) => setState(() => _duration = value ?? _duration),
        ),
        const SizedBox(height: 16),
        TimeField(
          key: const Key('fixed-time-field'),
          label: l10n.stopFixedTime,
          value: _fixedTime,
          helper: l10n.stopFixedTimeHelp,
          onPick: () async {
            final picked = await pickTime(context, _fixedTime, l10n.stopArrivalTime);
            if (picked != null) setState(() => _fixedTime = formatTime(picked));
          },
          onClear: () => setState(() => _fixedTime = null),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('opening-hours-field'),
          controller: _openingHours,
          decoration: InputDecoration(
            labelText: l10n.stopOpeningHours,
            hintText: 'Tu-Su 09:00-19:00',
            helperText: l10n.stopOpeningHoursHelp,
            helperMaxLines: 4,
          ),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          key: const Key('stop-outdoor'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.park_outlined),
          title: Text(l10n.stopOutdoor),
          subtitle: Text(l10n.stopOutdoorHint),
          value: _outdoor,
          onChanged: (value) => setState(() => _outdoor = value),
        ),
        const SizedBox(height: 8),
        TextField(controller: _notes, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: l10n.fieldNotes, hintText: l10n.stopNotesHint)),
      ],
    );
  }
}

/// Chiede la giornata di destinazione; restituisce null se si annulla.
Future<TripDay?> showMoveStopDialog(BuildContext context, Trip trip, TripDay current) => showDialog<TripDay>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l10n.moveTo),
        children: [
          for (final (i, day) in trip.days.indexed)
            if (day.id != current.id)
              SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(day),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Row(
                  children: [
                    SizedBox(width: 32, child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted))),
                    Expanded(child: Text(Fmt.longDate(day.date) + (day.title == null ? '' : ', ${day.title}'))),
                    Text(l10n.dayStopsLower(day.stops.length), style: TextStyle(color: AppColors.muted)),
                  ],
                ),
              ),
        ],
      ),
    );
