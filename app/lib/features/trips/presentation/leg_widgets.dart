import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n.dart';
import 'route_editor.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Colore del mezzo, uguale in timeline e mappa.
Color modeColor(TravelMode mode) => switch (mode) {
      TravelMode.walk => AppColors.water,
      TravelMode.bike => AppColors.adapt(const Color(0xFF4F8A3C)),
      TravelMode.car => AppColors.inkSoft,
      TravelMode.transit => AppColors.adapt(const Color(0xFFC07A00)),
    };

String estimateExplanation(String? reason) => switch (reason) {
      'disabled' => l10n.estimateDisabled,
      'unavailable' => l10n.estimateUnavailable,
      'noRoute' => l10n.estimateNoRoute,
      _ => l10n.estimatePending,
    };

/// Riepilogo dei mezzi pubblici nella lingua dell'app: il server lo scrive in italiano ("Bus 11, poi Tram 13",
/// "A piedi") e lo salva con la tratta, quindi si traduce qui.
String? transitSummary(TravelMode mode, String? summary) {
  if (summary == null || mode != TravelMode.transit) return summary;
  String part(String text) {
    const names = {'A piedi': 'WALK', 'Treno': 'RAIL', 'Funicolare': 'FUNICULAR', 'Traghetto': 'FERRY', 'Funivia': 'CABLE_CAR'};
    for (final MapEntry(key: italian, value: mode) in names.entries) {
      if (text == italian || text.startsWith('$italian ')) {
        final name = switch (mode) {
          'WALK' => l10n.transitWalk,
          'RAIL' => l10n.transitRail,
          'FUNICULAR' => l10n.transitFunicular,
          'FERRY' => l10n.transitFerry,
          _ => l10n.transitCableCar,
        };
        return '$name${text.substring(italian.length)}';
      }
    }
    return text;
  }

  return summary.split(', poi ').map(part).reduce((first, next) => l10n.transitThen(first, next));
}

/// Avviso di una tratta troppo lunga per andarci a piedi o in bici ([Leg.tooFar]).
String legTooFarText(Leg leg) => leg.mode == TravelMode.bike ? l10n.legTooFarBike : l10n.legTooFarWalk;

/// Seconda riga della tratta: strade principali, linee dei mezzi o "stima".
String legDetail(Leg leg) {
  final option = leg.options.isEmpty ? null : leg.options[leg.optionIndex.clamp(0, leg.options.length - 1)];
  final parts = <String>[Fmt.distance(leg.distanceMeters)];
  if (leg.isEstimate) {
    parts.add(l10n.estimate);
  } else if (option?.summary != null) {
    parts.add(transitSummary(leg.mode, option!.summary)!);
  }
  return parts.join(', ');
}

/// Tratta tra due tappe nella timeline: linea del colore del mezzo e riepilogo toccabile.
class LegRow extends StatelessWidget {
  const LegRow({super.key, required this.leg, required this.timeWidth, required this.lineWidth, this.onTap});

  final Leg leg;
  final double timeWidth;
  final double lineWidth;

  /// Nullo = tratta non modificabile (es. il rientro all'alloggio, sempre col mezzo della giornata).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = leg.isEstimate ? AppColors.muted : modeColor(leg.mode);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: timeWidth),
          SizedBox(width: lineWidth, child: CustomPaint(painter: _LegLinePainter(color: color, dotted: leg.isEstimate))),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(side: BorderSide(color: AppColors.contour.withValues(alpha: 0.7)), borderRadius: BorderRadius.circular(6)),
                child: InkWell(
                  key: ValueKey('leg-${leg.mode.apiName}-${leg.durationMinutes}'),
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                    child: Row(
                      children: [
                        Icon(leg.mode.icon, size: 20, color: color),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${Fmt.duration(leg.durationMinutes)} ${leg.mode.phrase}',
                                style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                legDetail(leg),
                                style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (leg.tooFar)
                                InfoChip(key: const Key('leg-too-far'), icon: Icons.warning_amber_rounded, label: legTooFarText(leg), color: AppColors.error, wrap: true),
                            ],
                          ),
                        ),
                        if (leg.isEstimate || leg.indicative)
                          Tooltip(
                            message: leg.isEstimate ? estimateExplanation(leg.estimateReason) : l10n.legIndicativeTimes,
                            child: Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.info_outline, size: 18, color: AppColors.muted)),
                          ),
                        if (onTap != null) Icon(Icons.chevron_right, color: AppColors.muted),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegLinePainter extends CustomPainter {
  const _LegLinePainter({required this.color, required this.dotted});

  final Color color;
  final bool dotted;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = dotted ? 3 : 4
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    if (!dotted) {
      canvas.drawLine(Offset(x, 2), Offset(x, size.height - 2), paint);
      return;
    }
    for (var y = 3.0; y < size.height - 2; y += 8) {
      canvas.drawCircle(Offset(x, y), 1.6, paint);
    }
  }

  @override
  bool shouldRepaint(_LegLinePainter old) => old.color != color || old.dotted != dotted;
}

/// Dettaglio della tratta verso [stopId]: mezzo, alternative e, per i mezzi pubblici, linee e cambi.
Future<void> showLegSheet(BuildContext context, {required String tripId, required String stopId}) =>
    showAdaptiveSheet<void>(context, builder: (_) => _LegSheet(tripId: tripId, stopId: stopId));

class _LegSheet extends ConsumerStatefulWidget {
  const _LegSheet({required this.tripId, required this.stopId});

  final String tripId;
  final String stopId;

  @override
  ConsumerState<_LegSheet> createState() => _LegSheetState();
}

class _LegSheetState extends ConsumerState<_LegSheet> {
  var _busy = false;
  int? _baseVersion;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
  }

  Future<void> _update({TravelMode? mode, int? option, bool resetMode = false}) async {
    setState(() => _busy = true);
    final error = await ref
        .read(tripControllerProvider(widget.tripId).notifier)
        .mutate((r) => r.updateLeg(widget.tripId, widget.stopId, mode: resetMode ? null : mode, option: option, baseVersion: _baseVersion));
    if (!mounted) return;
    _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
    setState(() => _busy = false);
    if (error != null) showMessage(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId)).value;
    final day = trip?.days.where((d) => d.stops.any((s) => s.id == widget.stopId)).firstOrNull;
    final index = day?.stops.indexWhere((s) => s.id == widget.stopId) ?? -1;
    // La prima tappa ha una tratta solo se la giornata parte da un alloggio o da un altro punto.
    final leg = index >= 0 ? day!.stops[index].leg : null;
    if (trip == null || day == null || leg == null) {
      return SizedBox(height: 200, child: Center(child: Text(l10n.routeGone)));
    }

    final (fromName, departure) = index > 0 ? (day.stops[index - 1].name, day.stops[index - 1].departureMinute) : (day.start!.name, day.start!.minute);
    final to = day.stops[index];
    final canEdit = trip.role.canEdit;
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final attribution = leg.source == 'otp' ? ref.watch(routingStatusProvider).value?.transitAttribution : null;

    final content = ListView(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 8 : 0, compact ? 16 : 24, 24),
      shrinkWrap: !compact,
      children: [
        Text(l10n.legDepartArrive(Fmt.clock(departure), Fmt.clock(to.arrivalMinute)), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
        const SizedBox(height: 16),
        if (canEdit) ...[
          SegmentedButton<TravelMode>(
            showSelectedIcon: false,
            segments: [
              for (final m in TravelMode.values)
                // Su mobile non c'è spazio per icona ed etichetta in quattro segmenti.
                ButtonSegment(value: m, icon: compact ? null : Icon(m.icon, size: 18), label: Text(m.label, maxLines: 1, softWrap: false)),
            ],
            selected: {leg.mode},
            onSelectionChanged: _busy ? null : (s) => _update(mode: s.first),
          ),
          if (!leg.isDefaultMode) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _update(resetMode: true),
                icon: const Icon(Icons.undo, size: 18),
                label: Text(l10n.legUseDayMode(day.defaultMode.label.toLowerCase())),
              ),
            ),
          ],
          const SizedBox(height: 12),
        ] else ...[
          InfoChip(icon: leg.mode.icon, label: leg.mode.label, color: modeColor(leg.mode)),
          const SizedBox(height: 12),
        ],
        if (_busy) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        if (leg.tooFar) _Notice(icon: Icons.warning_amber_rounded, text: legTooFarText(leg)),
        if (leg.isEstimate) _Notice(icon: Icons.straighten, text: estimateExplanation(leg.estimateReason)),
        if (leg.indicative)
          _Notice(
            icon: Icons.event_repeat,
            text: l10n.legBeyondCalendar,
          ),
        if (canEdit && leg.mode != TravelMode.transit) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => showRouteEditor(context, tripId: widget.tripId, stopId: widget.stopId),
            icon: const Icon(Icons.alt_route, size: 20),
            label: Text(leg.via.isEmpty ? l10n.legPickStreets : l10n.legEditWaypoints(leg.via.length)),
          ),
        ],
        if (leg.options.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(leg.options.length == 1 ? l10n.legRoute : l10n.legRoutes, style: textTheme.titleMedium),
          const SizedBox(height: 8),
          for (var i = 0; i < leg.options.length; i++)
            _OptionTile(
              option: leg.options[i],
              index: i,
              mode: leg.mode,
              selected: i == leg.optionIndex,
              onTap: canEdit && !_busy && i != leg.optionIndex ? () => _update(mode: leg.isDefaultMode ? null : leg.mode, option: i) : null,
            ),
        ] else
          _Notice(icon: Icons.route_outlined, text: '${Fmt.duration(leg.durationMinutes)} ${leg.mode.phrase}, ${Fmt.distance(leg.distanceMeters)}.'),
        if (leg.steps != null && leg.steps!.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.legHowToGetThere, style: textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final step in leg.steps!) _StepTile(step: step),
        ],
        if (attribution != null) ...[
          const SizedBox(height: 16),
          Text(attribution, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
        ],
      ],
    );

    final title = Text('$fromName – ${to.name}', maxLines: 2, overflow: TextOverflow.ellipsis);
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: content,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 4),
          child: Row(
            children: [
              Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: title)),
              IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: content),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(6)),
      child: InfoChip(icon: icon, label: text, wrap: true, color: AppColors.ink),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.option, required this.index, required this.mode, required this.selected, required this.onTap});

  final RouteOptionInfo option;
  final int index;
  final TravelMode mode;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final facts = <String>[
      Fmt.distance(option.distanceMeters),
      if (option.startMinute != null && option.endMinute != null) '${Fmt.clock(option.startMinute!)}–${Fmt.clock(option.endMinute!)}',
      if (mode == TravelMode.transit && option.transfers > 0) l10n.legTransfers(option.transfers),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.highlight : AppColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? AppColors.ink : AppColors.contour, width: selected ? 1.5 : 1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 20, color: selected ? AppColors.ink : AppColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(transitSummary(mode, option.summary) ?? (index == 0 ? l10n.legRecommended : l10n.legAlternative(index)), style: textTheme.titleSmall),
                      Text(facts.join(', '), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(Fmt.duration(option.durationMinutes), style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.step});

  final TransitStep step;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = step.isWalk ? AppColors.water : modeColor(TravelMode.transit);
    final title = step.isWalk
        ? (step.to != null ? l10n.stepWalkTo(step.to!) : l10n.transitWalk)
        : '${step.modeName} ${step.line}${step.headsign != null ? l10n.stepTowards(step.headsign!) : ''}';
    final detail = step.isWalk
        ? '${Fmt.distance(step.distanceMeters)}, ${Fmt.duration(step.endMinute - step.startMinute)}'
        : l10n.stepBoardAlight(step.from ?? l10n.stepStop, step.to ?? l10n.stepStop);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 44, child: Text(Fmt.clock(step.startMinute), style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
            child: Icon(step.icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleSmall),
                Text(detail, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
