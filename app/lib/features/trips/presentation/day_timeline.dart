import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/presentation/nearby_sheet.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import '../data/weather_models.dart';
import 'add_stop_sheet.dart';
import 'copy_dialogs.dart';
import 'diary_widgets.dart';
import 'leg_widgets.dart';
import 'lodgings_sheet.dart';
import 'optimize_sheet.dart';
import 'plan_dialogs.dart';
import 'rain_sheet.dart';
import 'today_view.dart';
import 'transfers_sheet.dart';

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
          if (context.mounted) showMessage(context, l10n.stopMoved(stop.name, Fmt.longDate(target.date)));
        }
      case _StopAction.remove:
        final error = await controller.mutate((r) => r.deleteStop(trip.id, stop.id));
        if (context.mounted) showMessage(context, error ?? l10n.stopRemoved(stop.name));
      case _StopAction.navigate:
        await navigateTo(context, ref, stop);
      case _StopAction.memories:
        await showStopMemoriesSheet(context, trip.id, stop.id);
      case _StopAction.nearby:
        // Intorno alla tappa quando la si lascia; ciò che si sceglie va subito dopo.
        await showNearbySheet(
          context,
          reference: NearbyReference(name: stop.name, latitude: stop.latitude, longitude: stop.longitude, date: day.date, minute: stop.departureMinute),
          target: trip.role.canEdit
              ? NearbyStopTarget(tripId: trip.id, dayId: day.id, position: day.stops.indexOf(stop) + 1, afterName: stop.name)
              : null,
          timeZone: trip.zoneOf(day),
        );
    }
  }

  /// Intorno alla partenza (o all'arrivo) della giornata, di solito il pernottamento: ciò che si sceglie diventa la
  /// prima tappa (o l'ultima).
  Future<void> _nearbyAnchor(BuildContext context, DayAnchor anchor, {required bool isStart}) => showNearbySheet(
        context,
        reference: NearbyReference(name: anchor.name, latitude: anchor.latitude, longitude: anchor.longitude, date: day.date, minute: anchor.minute),
        target: trip.role.canEdit
            ? NearbyStopTarget(tripId: trip.id, dayId: day.id, position: isStart ? 0 : day.stops.length, afterName: isStart ? anchor.name : day.stops.lastOrNull?.name)
            : null,
        timeZone: trip.zoneOf(day),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final canEdit = trip.role.canEdit;
    final horizontal = compact ? 16.0 : 32.0;

    final forecast = ref.watch(tripWeatherProvider(trip.id)).value;
    final weather = forecast?.forDay(day.id);
    final header = _DayHeader(
      day: day,
      weather: weather,
      weatherSource: forecast?.source,
      dayIndex: dayIndex,
      canEdit: canEdit,
      compact: compact,
      onEdit: () => showDayDialog(context, trip.id, day),
      onCopy: day.stops.isEmpty ? null : () => showCopyDayDialog(context, trip, day),
      onSwap: canEdit && trip.days.length > 1 ? () => showSwapDayDialog(context, trip, day) : null,
      onRain: () => showRainSheet(context, tripId: trip.id, dayId: day.id),
      onOptimize: () => showOptimizeSheet(context, tripId: trip.id, dayId: day.id),
      onClearDelay: canEdit ? () => _run(context, ref, (c) => c.mutate((r) => r.clearDelay(trip.id, day.id))) : null,
      // Su desktop i pernottamenti stanno nella colonna delle giornate.
      onAddLodging: compact && canEdit && trip.lodgings.isEmpty ? () => showLodgingDialog(context, trip) : null,
    );
    final timeWidth = compact ? 48.0 : 60.0;
    final lineWidth = compact ? 40.0 : 52.0;
    final onAnchorTap = canEdit ? () => showDayDialog(context, trip.id, day) : null;
    final start = day.start;
    final end = day.end;
    // Spostamenti: chi arriva oggi sta in cima, chi parte in fondo, dopo l'arrivo della giornata.
    Widget? transferRows(bool arrival) {
      final rows = [
        for (final t in day.transfers)
          if (t.arrival == arrival && trip.transfer(t.transferId) != null)
            _TransferRow(
              transfer: trip.transfer(t.transferId)!,
              dayTransfer: t,
              // Solo lo spostamento a cui finisce la giornata dice entro quando essere lì.
              beThereBy: !arrival && end?.transferId == t.transferId ? day.latestEndMinute : null,
              lateMinutes: !arrival && end?.transferId == t.transferId ? day.lateForTransfer : 0,
              timeWidth: timeWidth,
              lineWidth: lineWidth,
              onTap: canEdit ? () => showTransferDialog(context, trip, transfer: trip.transfer(t.transferId)) : null,
            ),
      ];
      return rows.isEmpty ? null : Column(mainAxisSize: MainAxisSize.min, children: rows);
    }

    final arrivals = transferRows(true);
    final departures = transferRows(false);
    final anchorStart = start == null
        ? null
        : _AnchorRow(
            anchor: start,
            transfer: trip.transfer(start.transferId),
            isStart: true,
            connected: day.stops.isNotEmpty || end != null,
            timeWidth: timeWidth,
            lineWidth: lineWidth,
            onTap: onAnchorTap,
            onNearby: () => _nearbyAnchor(context, start, isStart: true),
          );
    final startRow = arrivals == null && anchorStart == null
        ? null
        : Column(mainAxisSize: MainAxisSize.min, children: [?arrivals, ?anchorStart]);
    final endRows = end == null && departures == null
        ? null
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (end?.leg case final leg?) LegRow(leg: leg, timeWidth: timeWidth, lineWidth: lineWidth),
              if (end != null)
                _AnchorRow(
                  anchor: end,
                  transfer: trip.transfer(end.transferId),
                  isStart: false,
                  connected: day.stops.isNotEmpty || start != null,
                  timeWidth: timeWidth,
                  lineWidth: lineWidth,
                  onTap: onAnchorTap,
                  onNearby: () => _nearbyAnchor(context, end, isStart: false),
                ),
              ?departures,
            ],
          );
    final diary = DayDiary(trip: trip, day: day);
    final addButton = canEdit
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => showAddStopSheet(context, trip.id, day),
                icon: const Icon(Icons.add_location_alt_outlined, size: 20),
                label: Text(l10n.addStopTitle),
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
              ?startRow,
              ?endRows,
              if (startRow != null || endRows != null) const SizedBox(height: 20),
              EmptyState(
                icon: Icons.flag_outlined,
                title: l10n.dayFreeTitle,
                message: canEdit
                    ? l10n.dayFreeBodyEdit
                    : l10n.dayFreeBody,
                action: canEdit
                    ? FilledButton.icon(
                        onPressed: () => showAddStopSheet(context, trip.id, day),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: Text(l10n.addStopTitle),
                      )
                    : null,
              ),
              diary,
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
          header: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, if (startRow != null) ...[const SizedBox(height: 16), startRow]]),
          ),
          footer: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [?endRows, addButton, diary]),
          itemCount: day.stops.length,
          onReorderItem: (oldIndex, newIndex) => _run(context, ref, (c) => c.reorderStop(day, oldIndex, newIndex)),
          itemBuilder: (context, index) {
            final stop = day.stops[index];
            return _StopRow(
              key: ValueKey(stop.id),
              stop: stop,
              memories: stopMemoriesChips(trip, stop),
              rain: stop.outdoor ? weather?.rainFor(stop.id) : null,
              index: index,
              // Con partenza e arrivo la linea del percorso continua oltre la prima e l'ultima tappa.
              isFirst: index == 0 && start == null,
              isLast: index == day.stops.length - 1 && end == null,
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
  const _DayHeader({
    required this.day,
    required this.dayIndex,
    required this.canEdit,
    required this.compact,
    required this.onEdit,
    required this.onOptimize,
    this.onClearDelay,
    this.onCopy,
    this.onSwap,
    this.onRain,
    this.onAddLodging,
    this.weather,
    this.weatherSource,
  });

  final TripDay day;

  /// Previsione della giornata, se è nei prossimi giorni.
  final DayWeather? weather;
  final String? weatherSource;
  final int dayIndex;
  final bool canEdit;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onOptimize;

  /// "Siamo in orario": toglie il ritardo del gruppo (solo chi può modificare).
  final VoidCallback? onClearDelay;

  /// Copia le tappe in un'altra giornata (anche di un altro viaggio); assente se la giornata è vuota.
  final VoidCallback? onCopy;

  /// Scambia il programma con un'altra giornata (solo chi può modificare, con almeno due giornate).
  final VoidCallback? onSwap;

  /// Dettaglio della pioggia sulle tappe all'aperto e giornate vicine senza pioggia.
  final VoidCallback? onRain;

  /// Invito a indicare dove si dorme, finché il viaggio non ha pernottamenti.
  final VoidCallback? onAddLodging;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final end = day.end?.minute ?? (day.stops.isEmpty ? null : day.stops.last.departureMinute);
    final late = day.stops.where((s) => s.lateMinutes > 0).length;
    final closed = day.stops.where((s) => s.opening?.isProblem ?? false).length;
    final legs = day.legs;
    final travel = legs.fold(0, (sum, l) => sum + l.durationMinutes);
    final estimated = legs.where((l) => l.isEstimate).length;
    final weather = this.weather;
    final rainy = weather?.rainyStops(day) ?? const <TripStop>[];
    final rainFrom = weather?.rainFromMinute(day);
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
                  Text(l10n.dayHeading(dayIndex + 1, Fmt.longDate(day.date)), style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
                  const SizedBox(height: 2),
                  Text(
                    day.title ?? (canEdit ? l10n.dayUntitled : Fmt.longDate(day.date)),
                    style: (compact ? textTheme.headlineSmall : textTheme.headlineMedium)?.copyWith(color: day.title == null ? AppColors.muted : null),
                  ),
                ],
              ),
            ),
            if (onSwap != null) IconButton(key: const Key('day-swap'), tooltip: l10n.daySwap, onPressed: onSwap, icon: const Icon(Icons.swap_horiz)),
            if (onCopy != null) IconButton(tooltip: l10n.dayCopy, onPressed: onCopy, icon: const Icon(Icons.content_copy_outlined)),
            if (canEdit) IconButton(tooltip: l10n.dayEdit, onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            if (weather != null)
              Tooltip(
                message: l10n.weatherAt(weather.place),
                child: InfoChip(key: const Key('day-weather'), icon: weather.kind.icon, label: weather.summary, color: AppColors.water),
              ),
            if (day.delay case final delay?)
              Tooltip(
                message: l10n.delayHint(day.stops[day.delayIndex!].name),
                child: InfoChip(key: const Key('day-delay'), icon: Icons.more_time, label: delayLabel(delay.minutes), color: AppColors.attention),
              ),
            if (day.startMinute > day.startMinuteChosen)
              InfoChip(key: const Key('day-starts-after-arrival'), icon: Icons.schedule, label: l10n.dayStartsAfterArrival(Fmt.clock(day.startMinute)), color: AppColors.water)
            else
              InfoChip(icon: Icons.schedule, label: l10n.dayStartsAt(day.startTime)),
            InfoChip(icon: day.defaultMode.icon, label: l10n.dayDefaultMode(day.defaultMode.phrase)),
            if (end != null)
              InfoChip(icon: Icons.sports_score, label: '${day.end == null ? l10n.dayExpectedEnd(Fmt.clock(end)) : l10n.dayExpectedArrival(Fmt.clock(end))}${end >= 1440 ? l10n.nextDaySuffix(end ~/ 1440) : ''}'),
            if (day.stops.isNotEmpty) InfoChip(icon: Icons.place_outlined, label: l10n.tripsStops(day.stops.length)),
            if (legs.isNotEmpty) InfoChip(icon: Icons.route_outlined, label: '${l10n.dayTravelTime(Fmt.duration(travel))}${estimated == 0 ? '' : estimated == legs.length ? l10n.dayEstimatedSuffix : l10n.dayPartlyEstimatedSuffix}'),
            if (late > 0)
              InfoChip(icon: Icons.warning_amber_rounded, label: l10n.dayLate(late), color: AppColors.error),
            if (day.lateForTransfer > 0)
              InfoChip(
                key: const Key('day-late-for-transfer'),
                icon: Icons.warning_amber_rounded,
                label: l10n.transferLate(Fmt.duration(day.lateForTransfer)),
                color: AppColors.error,
                wrap: true,
              ),
            if (closed > 0)
              InfoChip(icon: Icons.door_front_door_outlined, label: l10n.dayClosed(closed), color: AppColors.error),
            if (rainy.isNotEmpty)
              InkWell(
                key: const Key('day-weather-warning'),
                onTap: onRain,
                borderRadius: BorderRadius.circular(4),
                child: InfoChip(
                  icon: Icons.umbrella_outlined,
                  // Con la previsione oraria si sa da che ora; senza, si avvisa per tutta la giornata.
                  label: rainFrom != null ? l10n.weatherRainFrom(rainy.length, Fmt.clock(rainFrom)) : l10n.weatherOutdoor(rainy.length),
                  color: AppColors.attention,
                  wrap: true,
                ),
              ),
          ],
        ),
        if (rainy.isNotEmpty && onRain != null)
          TextButton.icon(
            key: const Key('day-rain-options'),
            onPressed: onRain,
            icon: const Icon(Icons.wb_sunny_outlined, size: 18),
            label: Text(l10n.rainSheetDryDays),
          ),
        if (weather != null && weatherSource != null) ...[
          const SizedBox(height: 4),
          Text(l10n.weatherSource(weatherSource!), style: textTheme.labelSmall?.copyWith(color: AppColors.muted)),
        ],
        if (day.notes != null) ...[const SizedBox(height: 12), Text(day.notes!, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted))],
        if (day.delay != null && onClearDelay != null) ...[
          const SizedBox(height: 6),
          TextButton.icon(onPressed: onClearDelay, icon: const Icon(Icons.restore, size: 18), label: Text(l10n.todayOnTime)),
        ],
        if (canEdit && day.stops.length >= 3 || onAddLodging != null) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (canEdit && day.stops.length >= 3)
                OutlinedButton.icon(onPressed: onOptimize, icon: const Icon(Icons.swap_vert, size: 20), label: Text(l10n.dayOptimize)),
              if (onAddLodging != null)
                TextButton.icon(onPressed: onAddLodging, icon: const Icon(Icons.hotel_outlined, size: 20), label: Text(l10n.tripLodgingsSet)),
            ],
          ),
        ],
      ],
    );
  }
}

/// Partenza o arrivo della giornata (alloggio, punto scelto o luogo di uno spostamento), sulla stessa linea delle tappe.
class _AnchorRow extends StatelessWidget {
  const _AnchorRow({
    required this.anchor,
    required this.isStart,
    required this.connected,
    required this.timeWidth,
    required this.lineWidth,
    this.transfer,
    this.onTap,
    this.onNearby,
  });

  final DayAnchor anchor;

  /// Lo spostamento di cui è il luogo d'arrivo o di partenza.
  final Transfer? transfer;
  final bool isStart;

  /// Se la linea del percorso continua verso le tappe (o verso l'altro punto).
  final bool connected;
  final double timeWidth;
  final double lineWidth;
  final VoidCallback? onTap;
  final VoidCallback? onNearby;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final transfer = this.transfer;
    final origin = transfer != null
        ? l10n.anchorTransfer
        : anchor.suggested
            ? l10n.anchorSuggested
            : anchor.isLodging
                ? l10n.anchorLodging
                : l10n.anchorPoint;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey(isStart ? 'day-start-row' : 'day-end-row'),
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
                  child: Text(Fmt.clock(anchor.minute), textAlign: TextAlign.end, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
              SizedBox(
                width: lineWidth,
                child: CustomPaint(
                  painter: _RouteLinePainter(isFirst: isStart || !connected, isLast: !isStart || !connected),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: transfer != null ? TransferMarker(kind: transfer.kind) : LodgingMarker(custom: !anchor.isLodging),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(4, 10, 0, isStart ? 18 : 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(isStart ? l10n.anchorStart : l10n.anchorEnd, style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
                      Text(anchor.name, style: textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      InfoChip(icon: transfer != null ? transfer.kind.icon : anchor.suggested ? Icons.auto_awesome_outlined : Icons.edit_location_alt_outlined, label: origin),
                    ],
                  ),
                ),
              ),
              if (onNearby != null)
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: IconButton(
                      key: ValueKey(isStart ? 'day-start-nearby' : 'day-end-nearby'),
                      tooltip: l10n.nearbyTitle,
                      onPressed: onNearby,
                      icon: Icon(Icons.travel_explore, color: AppColors.muted),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Spostamento in partenza o in arrivo: un blocco a orario fisso nel programma, con gli orari locali dei due luoghi.
class _TransferRow extends StatelessWidget {
  const _TransferRow({
    required this.transfer,
    required this.dayTransfer,
    required this.timeWidth,
    required this.lineWidth,
    this.beThereBy,
    this.lateMinutes = 0,
    this.onTap,
  });

  final Transfer transfer;
  final DayTransfer dayTransfer;
  final double timeWidth;
  final double lineWidth;

  /// Minuto entro cui essere alla partenza, per lo spostamento con cui finisce la giornata.
  final int? beThereBy;
  final int lateMinutes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final arrival = dayTransfer.arrival;
    final details = transferDetails(transfer);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('transfer-row-${transfer.id}'),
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
                  child: Text(
                    Fmt.clock(arrival ? dayTransfer.arrivalMinute : dayTransfer.departureMinute),
                    textAlign: TextAlign.end,
                    style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SizedBox(
                width: lineWidth,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(padding: const EdgeInsets.only(top: 10), child: TransferMarker(kind: transfer.kind, size: 32)),
                ),
              ),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(4, 6, 0, 8),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    borderRadius: BorderRadius.circular(8),
                    border: Border(left: BorderSide(color: lateMinutes > 0 ? AppColors.error : AppColors.trail, width: 3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${arrival ? l10n.transferArrivalLabel : l10n.transferDepartureLabel} · ${transfer.title}',
                        style: textTheme.labelLarge?.copyWith(color: AppColors.water),
                      ),
                      Text(l10n.transferRoute(transfer.from.name, transfer.to.name), style: textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          InfoChip(icon: Icons.schedule, label: transferWhen(transfer)),
                          InfoChip(icon: Icons.timelapse, label: l10n.transferDuration(Fmt.duration(transfer.durationMinutes))),
                          if (transfer.crossesTimeZones) InfoChip(icon: Icons.public, label: l10n.transferLocalTime, color: AppColors.water),
                          if (beThereBy case final by?) InfoChip(icon: Icons.login, label: l10n.transferBeThereBy(Fmt.clock(by)), color: AppColors.water),
                        ],
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(details, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                      ],
                      if (lateMinutes > 0) ...[
                        const SizedBox(height: 4),
                        InfoChip(icon: Icons.warning_amber_rounded, label: l10n.transferLate(Fmt.duration(lateMinutes)), color: AppColors.error, wrap: true),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _StopAction { navigate, nearby, memories, edit, move, remove }

class _StopRow extends StatelessWidget {
  const _StopRow({
    super.key,
    required this.stop,
    required this.memories,
    required this.index,
    required this.isFirst,
    required this.isLast,
    required this.canEdit,
    required this.compact,
    required this.onTap,
    required this.onLegTap,
    required this.onAction,
    this.rain,
  });

  final TripStop stop;

  /// Pioggia prevista nelle ore della visita (solo tappe all'aperto).
  final StopRain? rain;

  /// "Ci siamo stati" e media dei voti.
  final List<Widget> memories;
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
                          color: AppColors.inkFill,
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
                          if (stop.fixedTime != null) InfoChip(icon: Icons.push_pin_outlined, label: l10n.stopAt(stop.fixedTime!), color: AppColors.water),
                          ...memories,
                        ],
                      ),
                      if (rain case final rain?) ...[
                        const SizedBox(height: 6),
                        InfoChip(
                          key: Key('stop-rain-${stop.id}'),
                          icon: Icons.umbrella_outlined,
                          label: l10n.stopRain(rain.probability, Fmt.clock(rain.fromMinute)),
                          color: AppColors.attention,
                          wrap: true,
                        ),
                      ],
                      if (stop.opening case final opening? when opening.isProblem) ...[
                        const SizedBox(height: 6),
                        InfoChip(icon: Icons.door_front_door_outlined, label: openingWarning(opening), color: AppColors.error, wrap: true),
                      ],
                      if (late) ...[
                        const SizedBox(height: 6),
                        InfoChip(
                          icon: Icons.warning_amber_rounded,
                          label: l10n.stopLate(Fmt.duration(stop.lateMinutes)),
                          color: AppColors.error,
                          wrap: true,
                        ),
                      ] else if (stop.waitMinutes > 0) ...[
                        const SizedBox(height: 6),
                        InfoChip(icon: Icons.free_breakfast_outlined, label: l10n.stopWait(Fmt.duration(stop.waitMinutes)), wrap: true),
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
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: PopupMenuButton<_StopAction>(
                    tooltip: l10n.stopActions,
                    icon: Icon(Icons.more_vert, color: AppColors.muted),
                    onSelected: onAction,
                    itemBuilder: (_) => [
                      PopupMenuItem(value: _StopAction.navigate, child: Text(l10n.todayNavigate)),
                      PopupMenuItem(value: _StopAction.nearby, child: Text(l10n.nearbyTitle)),
                      PopupMenuItem(value: _StopAction.memories, child: Text(l10n.stopReviews)),
                      if (canEdit) ...[
                        PopupMenuItem(value: _StopAction.edit, child: Text(l10n.stopEdit)),
                        PopupMenuItem(value: _StopAction.move, child: Text(l10n.stopMove)),
                        PopupMenuItem(value: _StopAction.remove, child: Text(l10n.stopRemove)),
                      ],
                    ],
                  ),
                ),
              ),
              if (canEdit) ...[
                Align(
                  alignment: Alignment.topCenter,
                  child: ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                      child: Tooltip(
                        message: l10n.dragToReorder,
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
  final hours = opening.hours == null ? '' : l10n.openingHoursSuffix(opening.hours!);
  return switch (opening.status) {
    'closed' => l10n.openingClosed,
    'beforeOpening' => '${l10n.openingBefore(Fmt.clock(opening.opensAt!))}$hours',
    'closesDuringVisit' => l10n.openingClosesDuring(Fmt.clock(opening.closesAt!)),
    _ => '${l10n.openingAfter}$hours',
  };
}
