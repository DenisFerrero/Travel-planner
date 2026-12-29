import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/presentation/nearby_sheet.dart';
import '../../home/home_place.dart';
import '../application/trip_controller.dart';
import '../application/trip_today.dart';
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
import 'journey_editor.dart';
import 'journey_widgets.dart';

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
        if (!context.mounted) return;
        // In coda senza rete il server non l'ha ancora eliminata: si annulla da lì (Rinuncia).
        final sent = error == null &&
            ref.read(connectivityProvider) == NetworkStatus.online &&
            !(await ref.read(offlineStoreProvider).pending()).any((c) => c.tripId == trip.id);
        if (!context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        final repository = ref.read(tripsRepositoryProvider);
        showMessage(
          context,
          error ?? l10n.stopRemoved(stop.name),
          action: !sent
              ? null
              : SnackBarAction(
                  label: l10n.commonUndo,
                  onPressed: () async {
                    final failed = await controller.undoDeleteStop(repository, stop.id);
                    if (failed != null) messenger.showSnackBar(SnackBar(content: Text(failed)));
                  },
                ),
        );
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
      zoneShift: zoneShiftMinutes(trip, day, homeZone: ref.watch(homePlaceProvider).value?.timeZone),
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
    final me = currentUserId(ref);

    // Spostamenti: quelli partiti un giorno prima in cima, gli altri tra le tappe (con la tratta per arrivarci).
    Widget journeyBlock(DayJourney block, {Widget? dragHandle}) {
      final journey = trip.journey(block.journeyId)!;
      final approach = block.approachLegJson == null ? null : Leg.fromJson(block.approachLegJson!);
      return Column(
        key: ValueKey('day-journey-${block.journeyId}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (approach != null) LegRow(leg: approach, timeWidth: timeWidth, lineWidth: lineWidth),
          JourneyBlock(
            trip: trip,
            journey: journey,
            dayJourney: block,
            day: day,
            me: me,
            timeWidth: timeWidth,
            lineWidth: lineWidth,
            dragHandle: dragHandle,
            onEdit: canEdit ? () => showJourneyEditor(context, trip.id, journeyId: journey.id) : null,
            onDefaultPosition: canEdit && block.placed
                ? () => _run(context, ref, (c) => c.mutate((r) => r.placeJourney(trip.id, journey.id)))
                : null,
          ),
        ],
      );
    }

    // Lo spostamento che apre la giornata (es. il treno del primo giorno) sta prima della partenza, che è il suo arrivo.
    final opener = day.journeysAt(0).where((b) => b.journeyId == start?.journeyId && trip.journey(b.journeyId) != null).firstOrNull;
    final inbound = [
      for (final b in day.inboundJourneys) if (trip.journey(b.journeyId) != null) journeyBlock(b),
      if (opener != null) journeyBlock(opener),
    ];
    final anchorStart = start == null
        ? null
        : _AnchorRow(
            anchor: start,
            journey: trip.journey(start.journeyId),
            isStart: true,
            connected: day.stops.isNotEmpty || end != null,
            timeWidth: timeWidth,
            lineWidth: lineWidth,
            onTap: onAnchorTap,
            onNearby: () => _nearbyAnchor(context, start, isStart: true),
          );
    final startRow = inbound.isEmpty && anchorStart == null ? null : Column(mainAxisSize: MainAxisSize.min, children: [...inbound, ?anchorStart]);
    final endRows = end == null
        ? null
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (end.leg case final leg?) LegRow(leg: leg, timeWidth: timeWidth, lineWidth: lineWidth),
              _AnchorRow(
                anchor: end,
                isStart: false,
                connected: day.stops.isNotEmpty || start != null,
                timeWidth: timeWidth,
                lineWidth: lineWidth,
                onTap: onAnchorTap,
                onNearby: () => _nearbyAnchor(context, end, isStart: false),
              ),
            ],
          );
    final diary = DayDiary(trip: trip, day: day);
    final addButton = canEdit
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => showAddStopSheet(context, trip.id, day),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 20),
                  label: Text(l10n.addStopTitle),
                ),
                TextButton.icon(
                  key: const Key('day-add-journey'),
                  onPressed: () => showJourneyEditor(context, trip.id, date: day.date),
                  icon: const Icon(Icons.commute, size: 20),
                  label: Text(l10n.transfersAdd),
                ),
              ],
            ),
          )
        : const SizedBox.shrink();

    // Tappe e spostamenti nello stesso elenco, nell'ordine della giornata.
    final items = <Object>[
      for (var i = 0; i <= day.stops.length; i++) ...[
        for (final b in day.journeysAt(i)) if (trip.journey(b.journeyId) != null && b != opener) b,
        if (i < day.stops.length) day.stops[i],
      ],
    ];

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
              for (final b in items.whereType<DayJourney>()) journeyBlock(b),
              ?endRows,
              if (startRow != null || endRows != null || items.isNotEmpty) const SizedBox(height: 20),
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
          itemCount: items.length,
          onReorderItem: (oldIndex, newIndex) => _reorder(context, ref, items, oldIndex, newIndex),
          itemBuilder: (context, index) {
            final item = items[index];
            if (item is DayJourney) {
              return KeyedSubtree(
                key: ValueKey('item-journey-${item.journeyId}'),
                child: journeyBlock(
                  item,
                  dragHandle: canEdit
                      ? ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(Icons.drag_indicator, key: ValueKey('journey-drag-${item.journeyId}'), color: AppColors.muted),
                          ),
                        )
                      : null,
                ),
              );
            }
            final stop = item as TripStop;
            final stopIndex = day.stops.indexOf(stop);
            return _StopRow(
              key: ValueKey(stop.id),
              stop: stop,
              memories: stopMemoriesChips(trip, stop),
              rain: stop.outdoor ? weather?.rainFor(stop.id) : null,
              index: index,
              // Con partenza e arrivo la linea del percorso continua oltre la prima e l'ultima tappa.
              isFirst: stopIndex == 0 && start == null && day.journeysAt(0).where((b) => b != opener).isEmpty,
              isLast: stopIndex == day.stops.length - 1 && end == null && day.journeysAt(day.stops.length).isEmpty,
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

  /// Trascinamento in un elenco con tappe e spostamenti: le tappe cambiano ordine, gli spostamenti si mettono dopo la
  /// tappa che ora li precede (o in cima). Uno spostamento nella posizione predefinita che resta all'inizio o alla fine
  /// non diventa "scelto".
  Future<void> _reorder(BuildContext context, WidgetRef ref, List<Object> items, int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return;
    final order = [...items];
    final moved = order.removeAt(oldIndex);
    order.insert(newIndex, moved);
    final stops = order.whereType<TripStop>().toList();
    if (moved is TripStop) {
      final from = day.stops.indexOf(moved), to = stops.indexOf(moved);
      if (from != to) await _run(context, ref, (c) => c.reorderStop(day, from, to));
    }
    for (final (i, item) in order.indexed) {
      if (item is! DayJourney) continue;
      final before = order.take(i).whereType<TripStop>().toList();
      final after = before.lastOrNull?.id;
      final current = item.position == 0 ? null : day.stops[item.position - 1].id;
      if (after == current) continue;
      final stillDefault = !item.placed &&
          (item.position == 0 && before.isEmpty || item.position == day.stops.length && before.length == stops.length);
      if (stillDefault) continue;
      if (!context.mounted) return;
      await _run(context, ref, (c) => c.mutate((r) => r.placeJourney(trip.id, item.journeyId, dayId: day.id, afterStopId: after)));
    }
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
    this.zoneShift,
  });

  final TripDay day;

  /// Ora cambiata rispetto al giorno prima (o alla Casa), in minuti.
  final int? zoneShift;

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
    final tooFar = legs.where((l) => l.tooFar).length;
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
            if (zoneShift case final shift?) TimeZoneShift(minutes: shift),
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
            if (tooFar > 0)
              InfoChip(key: const Key('day-too-far'), icon: Icons.warning_amber_rounded, label: l10n.dayTooFar(tooFar), color: AppColors.error, wrap: true),
            if (late > 0)
              InfoChip(icon: Icons.warning_amber_rounded, label: l10n.dayLate(late), color: AppColors.error),
            if (day.lateForJourney > 0)
              InfoChip(
                key: const Key('day-late-for-transfer'),
                icon: Icons.warning_amber_rounded,
                label: l10n.transferLate(Fmt.duration(day.lateForJourney)),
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
    this.journey,
    this.onTap,
    this.onNearby,
  });

  final DayAnchor anchor;

  /// Lo spostamento di cui è il luogo d'arrivo.
  final Journey? journey;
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
    final journey = this.journey;
    final origin = journey != null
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
                      child: journey != null ? JourneyMarker(icon: journeyIcon(journey)) : LodgingMarker(custom: !anchor.isLodging),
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
                      InfoChip(icon: journey != null ? journeyIcon(journey) : anchor.suggested ? Icons.auto_awesome_outlined : Icons.edit_location_alt_outlined, label: origin),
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
