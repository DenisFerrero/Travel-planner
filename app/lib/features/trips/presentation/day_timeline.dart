import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'add_stop_sheet.dart';
import 'leg_widgets.dart';
import 'optimize_sheet.dart';
import 'plan_dialogs.dart';

/// Percorso della giornata: tappe in ordine con orari, collegate da una linea tratteggiata come su una mappa.
class DayTimeline extends ConsumerWidget {
  const DayTimeline({super.key, required this.trip, required this.day, required this.dayIndex});

  final Trip trip;
  final TripDay day;
  final int dayIndex;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<String?> Function(TripController c) action) async {
    final error = await action(ref.read(tripControllerProvider(trip.id).notifier));
    if (error != null && context.mounted) showMessage(context, error);
  }

  Future<void> _onStopAction(BuildContext context, WidgetRef ref, TripStop stop, _StopAction action) async {
    final controller = ref.read(tripControllerProvider(trip.id).notifier);
    switch (action) {
      case _StopAction.edit:
        await showEditStopDialog(context, trip.id, stop);
      case _StopAction.move:
        final target = await showMoveStopDialog(context, trip, day);
        if (target != null && context.mounted) {
          await _run(context, ref, (c) => c.mutate((r) => r.moveStop(trip.id, stop.id, dayId: target.id)));
          if (context.mounted) showMessage(context, '“${stop.name}” spostata a ${Fmt.longDate(target.date)}.');
        }
      case _StopAction.remove:
        final error = await controller.mutate((r) => r.deleteStop(trip.id, stop.id));
        if (context.mounted) showMessage(context, error ?? '“${stop.name}” rimossa dalla giornata.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final canEdit = trip.role.canEdit;
    final horizontal = compact ? 16.0 : 32.0;

    final header = _DayHeader(
      day: day,
      dayIndex: dayIndex,
      canEdit: canEdit,
      compact: compact,
      onEdit: () => showDayDialog(context, trip.id, day),
      onOptimize: () => showOptimizeSheet(context, tripId: trip.id, dayId: day.id),
    );
    final addButton = canEdit
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => showAddStopSheet(context, trip.id, day),
                icon: const Icon(Icons.add_location_alt_outlined, size: 20),
                label: const Text('Aggiungi tappa'),
              ),
            ),
          )
        : const SizedBox.shrink();

    if (day.stops.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: EdgeInsets.fromLTRB(horizontal, compact ? 12 : 28, horizontal, 32),
            children: [
              header,
              const SizedBox(height: 20),
              EmptyState(
                icon: Icons.flag_outlined,
                title: 'Giornata libera',
                message: canEdit
                    ? 'Aggiungi le tappe dai tuoi luoghi salvati o cercandole su OpenStreetMap: gli orari si calcolano da soli.'
                    : 'Non ci sono ancora tappe in questa giornata.',
                action: canEdit
                    ? FilledButton.icon(
                        onPressed: () => showAddStopSheet(context, trip.id, day),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: const Text('Aggiungi tappa'),
                      )
                    : null,
              ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ReorderableListView.builder(
          // Sotto i 1200 px il pulsante Mappa galleggia in basso: spazio per non coprire l'ultima tappa.
          padding: EdgeInsets.fromLTRB(horizontal, compact ? 12 : 28, horizontal, MediaQuery.sizeOf(context).width < 1200 ? 96 : 40),
          buildDefaultDragHandles: false,
          header: Padding(padding: const EdgeInsets.only(bottom: 16), child: header),
          footer: addButton,
          itemCount: day.stops.length,
          onReorderItem: (oldIndex, newIndex) => _run(context, ref, (c) => c.reorderStop(day, oldIndex, newIndex)),
          itemBuilder: (context, index) {
            final stop = day.stops[index];
            return _StopRow(
              key: ValueKey(stop.id),
              stop: stop,
              index: index,
              isFirst: index == 0,
              isLast: index == day.stops.length - 1,
              canEdit: canEdit,
              compact: compact,
              onTap: canEdit ? () => showEditStopDialog(context, trip.id, stop) : null,
              onLegTap: () => showLegSheet(context, tripId: trip.id, stopId: stop.id),
              onAction: (action) => _onStopAction(context, ref, stop, action),
            );
          },
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.dayIndex, required this.canEdit, required this.compact, required this.onEdit, required this.onOptimize});

  final TripDay day;
  final int dayIndex;
  final bool canEdit;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onOptimize;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final end = day.stops.isEmpty ? null : day.stops.last.departureMinute;
    final late = day.stops.where((s) => s.lateMinutes > 0).length;
    final closed = day.stops.where((s) => s.opening?.isProblem ?? false).length;
    final legs = [for (final s in day.stops) ?s.leg];
    final travel = legs.fold(0, (sum, l) => sum + l.durationMinutes);
    final estimated = legs.where((l) => l.isEstimate).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Giorno ${dayIndex + 1}, ${Fmt.longDate(day.date)}', style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
                  const SizedBox(height: 2),
                  Text(
                    day.title ?? (canEdit ? 'Giornata senza titolo' : Fmt.longDate(day.date)),
                    style: (compact ? textTheme.headlineSmall : textTheme.headlineMedium)?.copyWith(color: day.title == null ? AppColors.muted : null),
                  ),
                ],
              ),
            ),
            if (canEdit) IconButton(tooltip: 'Modifica giornata', onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            InfoChip(icon: Icons.schedule, label: 'Partenza ${day.startTime}'),
            InfoChip(icon: day.defaultMode.icon, label: 'Di base ${day.defaultMode.phrase}'),
            if (end != null) InfoChip(icon: Icons.sports_score, label: 'Fine prevista ${Fmt.clock(end)}${end >= 1440 ? ' (giorno dopo)' : ''}'),
            if (day.stops.isNotEmpty) InfoChip(icon: Icons.place_outlined, label: day.stops.length == 1 ? '1 tappa' : '${day.stops.length} tappe'),
            if (legs.isNotEmpty) InfoChip(icon: Icons.route_outlined, label: '${Fmt.duration(travel)} in movimento${estimated == 0 ? '' : estimated == legs.length ? ' (stimati)' : ' (in parte stimati)'}'),
            if (late > 0)
              InfoChip(icon: Icons.warning_amber_rounded, label: late == 1 ? '1 orario non rispettato' : '$late orari non rispettati', color: AppColors.error),
            if (closed > 0)
              InfoChip(icon: Icons.door_front_door_outlined, label: closed == 1 ? '1 tappa fuori orario di apertura' : '$closed tappe fuori orario di apertura', color: AppColors.error),
          ],
        ),
        if (day.notes != null) ...[const SizedBox(height: 12), Text(day.notes!, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted))],
        if (canEdit && day.stops.length >= 3) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(onPressed: onOptimize, icon: const Icon(Icons.swap_vert, size: 20), label: const Text('Ottimizza l’ordine')),
        ],
      ],
    );
  }
}

enum _StopAction { edit, move, remove }

class _StopRow extends StatelessWidget {
  const _StopRow({
    super.key,
    required this.stop,
    required this.index,
    required this.isFirst,
    required this.isLast,
    required this.canEdit,
    required this.compact,
    required this.onTap,
    required this.onLegTap,
    required this.onAction,
  });

  final TripStop stop;
  final int index;
  final bool isFirst;
  final bool isLast;
  final bool canEdit;
  final bool compact;
  final VoidCallback? onTap;
  final VoidCallback onLegTap;
  final ValueChanged<_StopAction> onAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final late = stop.lateMinutes > 0;
    final timeWidth = compact ? 48.0 : 60.0;
    final lineWidth = compact ? 40.0 : 52.0;

    final row = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: timeWidth,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Fmt.clock(stop.arrivalMinute),
                        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: late ? AppColors.error : null),
                      ),
                      Text(Fmt.clock(stop.departureMinute), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: lineWidth,
                child: CustomPaint(
                  painter: _RouteLinePainter(isFirst: isFirst, isLast: isLast),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.ink,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.trail, width: 3),
                        ),
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 0, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(stop.name, style: textTheme.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          InfoChip(icon: stop.category.icon, label: stop.category.label),
                          InfoChip(icon: Icons.hourglass_empty, label: Fmt.duration(stop.durationMinutes)),
                          if (stop.fixedTime != null) InfoChip(icon: Icons.push_pin_outlined, label: 'Alle ${stop.fixedTime}', color: AppColors.water),
                        ],
                      ),
                      if (stop.opening case final opening? when opening.isProblem) ...[
                        const SizedBox(height: 6),
                        InfoChip(icon: Icons.door_front_door_outlined, label: openingWarning(opening), color: AppColors.error, wrap: true),
                      ],
                      if (late) ...[
                        const SizedBox(height: 6),
                        InfoChip(
                          icon: Icons.warning_amber_rounded,
                          label: 'Arrivo ${Fmt.duration(stop.lateMinutes)} dopo l’orario fissato',
                          color: AppColors.error,
                          wrap: true,
                        ),
                      ] else if (stop.waitMinutes > 0) ...[
                        const SizedBox(height: 6),
                        InfoChip(icon: Icons.free_breakfast_outlined, label: '${Fmt.duration(stop.waitMinutes)} liberi prima di questa tappa', wrap: true),
                      ],
                      if (stop.notes != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          stop.notes!,
                          style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (canEdit) ...[
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: PopupMenuButton<_StopAction>(
                      tooltip: 'Azioni sulla tappa',
                      icon: const Icon(Icons.more_vert, color: AppColors.muted),
                      onSelected: onAction,
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: _StopAction.edit, child: Text('Modifica')),
                        PopupMenuItem(value: _StopAction.move, child: Text('Sposta in un’altra giornata')),
                        PopupMenuItem(value: _StopAction.remove, child: Text('Rimuovi dalla giornata')),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(4, 14, 4, 0),
                      child: Tooltip(
                        message: 'Trascina per riordinare',
                        child: Icon(Icons.drag_indicator, color: AppColors.muted),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final leg = stop.leg;
    if (leg == null) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LegRow(leg: leg, timeWidth: timeWidth, lineWidth: lineWidth, onTap: onLegTap),
        row,
      ],
    );
  }
}

/// Tratto di percorso tratteggiato che collega il segnaposto di una tappa a quelli vicini.
class _RouteLinePainter extends CustomPainter {
  const _RouteLinePainter({required this.isFirst, required this.isLast});

  final bool isFirst;
  final bool isLast;

  static const _markerCenter = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.water
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    final top = isFirst ? _markerCenter : 0.0;
    final bottom = isLast ? _markerCenter : size.height;
    for (var y = top; y < bottom; y += 10) {
      canvas.drawLine(Offset(x, y), Offset(x, (y + 5).clamp(top, bottom)), paint);
    }
  }

  @override
  bool shouldRepaint(_RouteLinePainter old) => old.isFirst != isFirst || old.isLast != isLast;
}

/// Avviso sugli orari di apertura, es. "Apre alle 14:00 (oggi 14:00–19:00)".
String openingWarning(OpeningInfo opening) {
  final hours = opening.hours == null ? '' : ' (orari del giorno: ${opening.hours})';
  return switch (opening.status) {
    'closed' => 'Chiuso in questo giorno',
    'beforeOpening' => 'Si arriva prima dell’apertura: apre alle ${Fmt.clock(opening.opensAt!)}$hours',
    'closesDuringVisit' => 'Chiude alle ${Fmt.clock(opening.closesAt!)}, prima della fine della visita',
    _ => 'Si arriva dopo la chiusura$hours',
  };
}
