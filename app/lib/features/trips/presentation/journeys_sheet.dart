import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../home/travel_documents.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'diary_widgets.dart';
import 'journey_editor.dart';
import 'journey_widgets.dart';

/// Elenco degli spostamenti del viaggio, da cui si aggiungono e modificano; con gli anticipi del viaggio.
Future<void> showJourneysSheet(BuildContext context, String tripId) =>
    showAdaptiveSheet<void>(context, maxWidth: 600, builder: (_) => _JourneysSheet(tripId: tripId));

class _JourneysSheet extends ConsumerWidget {
  const _JourneysSheet({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider(tripId)).value;
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    if (trip == null) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    final canEdit = trip.role.canEdit;
    final me = currentUserId(ref);

    final list = ListView(
      shrinkWrap: !compact,
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 0, compact ? 16 : 24, 16),
      children: [
        Text(l10n.transfersIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
        const SizedBox(height: 12),
        DocumentWarnings(trip: trip),
        if (trip.journeys.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: InfoChip(icon: Icons.flight_outlined, label: l10n.transfersNone, wrap: true),
          ),
        for (final j in trip.journeys)
          JourneyTile(journey: j, trip: trip, me: me, onTap: canEdit ? () => showJourneyEditor(context, trip.id, journeyId: j.id) : null),
      ],
    );

    final actions = Padding(
      padding: EdgeInsets.fromLTRB(16, 8, compact ? 16 : 24, 16),
      child: Wrap(
        alignment: WrapAlignment.end,
        spacing: 12,
        runSpacing: 8,
        children: [
          TextButton.icon(
            key: const Key('journey-defaults'),
            onPressed: () => showJourneyDefaultsDialog(context, trip),
            icon: const Icon(Icons.timer_outlined),
            label: Text(l10n.journeyDefaults),
          ),
          if (canEdit)
            FilledButton.icon(
              key: const Key('journey-add'),
              onPressed: () => showJourneyEditor(context, trip.id),
              icon: const Icon(Icons.add),
              label: Text(l10n.transfersAdd),
            ),
        ],
      ),
    );

    final title = Text(l10n.tripMenuTransfers);
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: Column(children: [Expanded(child: list), SafeArea(top: false, child: actions)]),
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
              Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: title)),
              IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: list),
        actions,
      ],
    );
  }
}

/// Uno spostamento in elenco: titolo, giorno e orari, biglietti, chi parte da casa, avvisi.
class JourneyTile extends StatelessWidget {
  const JourneyTile({super.key, required this.journey, required this.trip, required this.me, this.onTap, this.dense = false});

  final Journey journey;
  final Trip trip;
  final String? me;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final texts = JourneyTexts(trip, me);
    final leave = journey.leaveBy, ready = journey.ready;
    final when = leave == null || ready == null
        ? Fmt.shortDate(journey.date)
        : l10n.transferWhen(Fmt.shortDate(leave.date), leave.time, JourneyTexts.clockOn(ready, leave.date));
    final tickets = texts.tickets(journey, leave?.date ?? journey.date);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey(dense ? 'journey-side-${journey.id}' : 'journey-tile-${journey.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: dense ? 6 : 10, horizontal: dense ? 4 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              JourneyMarker(icon: journeyIcon(journey), size: dense ? 28 : 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(texts.title(journey), style: dense ? textTheme.titleSmall : textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(when, style: muted),
                    if (tickets.isNotEmpty) Text(tickets, style: dense ? muted : textTheme.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (!dense) ...[
                      Text(l10n.journeyLegCount(journey.legs.length), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                      for (final home in texts.homeDepartures(journey)) Text(home, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                      if (journey.hasWarnings) InfoChip(icon: Icons.warning_amber_rounded, label: l10n.journeyHasWarnings, color: AppColors.error),
                    ],
                  ],
                ),
              ),
              if (onTap != null && !dense) Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.chevron_right, color: AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Anticipi degli spostamenti del viaggio: chi può modificare li cambia, gli altri li vedono.
Future<void> showJourneyDefaultsDialog(BuildContext context, Trip trip) =>
    showDialog<void>(context: context, builder: (_) => _JourneyDefaultsDialog(trip: trip));

class _JourneyDefaultsDialog extends ConsumerStatefulWidget {
  const _JourneyDefaultsDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_JourneyDefaultsDialog> createState() => _JourneyDefaultsDialogState();
}

class _JourneyDefaultsDialogState extends ConsumerState<_JourneyDefaultsDialog> {
  late final Map<String, TextEditingController> _fields = {
    for (final e in widget.trip.journeyDefaults.toJson().entries) e.key: TextEditingController(text: '${e.value}'),
  };
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _label(String key) => switch (key) {
        'flightAdvance' => l10n.defaultsFlightAdvance,
        'longHaulAdvance' => l10n.defaultsLongHaulAdvance,
        'trainAdvance' => l10n.defaultsTrainAdvance,
        'ferryAdvance' => l10n.defaultsFerryAdvance,
        'flightExit' => l10n.defaultsFlightExit,
        'baggageExit' => l10n.defaultsBaggageExit,
        'ferryExit' => l10n.defaultsFerryExit,
        'shuttle' => l10n.defaultsShuttle,
        'flightConnection' => l10n.defaultsFlightConnection,
        _ => l10n.defaultsTrainConnection,
      };

  Future<void> _save({bool reset = false}) async {
    int value(String key, int fallback) => int.tryParse(_fields[key]!.text.trim()) ?? fallback;
    const d = JourneyDefaults();
    final defaults = reset
        ? d
        : JourneyDefaults(
            flightAdvance: value('flightAdvance', d.flightAdvance),
            longHaulAdvance: value('longHaulAdvance', d.longHaulAdvance),
            trainAdvance: value('trainAdvance', d.trainAdvance),
            ferryAdvance: value('ferryAdvance', d.ferryAdvance),
            flightExit: value('flightExit', d.flightExit),
            baggageExit: value('baggageExit', d.baggageExit),
            ferryExit: value('ferryExit', d.ferryExit),
            shuttle: value('shuttle', d.shuttle),
            flightConnection: value('flightConnection', d.flightConnection),
            trainConnection: value('trainConnection', d.trainConnection),
          );
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.setJourneyDefaults(widget.trip.id, defaults));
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
    final textTheme = Theme.of(context).textTheme;
    final canEdit = widget.trip.role.canEdit;
    return AlertDialog(
      title: Text(l10n.journeyDefaultsTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.journeyDefaultsIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 12),
              for (final key in JourneyDefaults.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    key: ValueKey('defaults-$key'),
                    controller: _fields[key],
                    enabled: canEdit && !_busy,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(labelText: _label(key), suffixText: l10n.minutesShort, isDense: true),
                  ),
                ),
              if (_error != null) Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
            ],
          ),
        ),
      ),
      actions: [
        if (canEdit) TextButton(onPressed: _busy ? null : () => _save(reset: true), child: Text(l10n.journeyDefaultsReset)),
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(canEdit ? l10n.commonCancel : l10n.commonClose)),
        if (canEdit) FilledButton(key: const Key('defaults-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
