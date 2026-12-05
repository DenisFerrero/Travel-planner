import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/presentation/nearby_sheet.dart';
import '../application/navigation.dart';
import '../application/trip_controller.dart';
import '../application/trip_today.dart';
import '../data/trip_models.dart';
import 'diary_widgets.dart';
import 'leg_widgets.dart';
import 'transfers_sheet.dart';

/// Apre le indicazioni verso una tappa con l'app di navigazione, avvisando se non ce n'è una.
Future<void> navigateTo(BuildContext context, WidgetRef ref, TripStop stop) async {
  final opened = await ref
      .read(navigationLauncherProvider)
      .navigate(latitude: stop.latitude, longitude: stop.longitude, name: stop.name, mode: stop.leg?.mode)
      .catchError((Object _) => false);
  if (!opened && context.mounted) showMessage(context, l10n.navigateFailed);
}

/// "Siamo in ritardo di …" / "in anticipo di …".
String delayLabel(int minutes) => minutes > 0 ? l10n.delayLate(Fmt.duration(minutes)) : l10n.delayEarly(Fmt.duration(-minutes));

/// Modalità "In viaggio": la giornata di oggi vista da chi è in giro. Dove si è, dove si va e quando partire, con
/// le indicazioni e il ritardo del gruppo a portata di pollice; sotto, il resto della giornata.
class TodayView extends ConsumerStatefulWidget {
  const TodayView({super.key, required this.trip, required this.onOpenPlan});

  final Trip trip;

  /// Apre la giornata nel programma.
  final ValueChanged<TripDay> onOpenPlan;

  @override
  ConsumerState<TodayView> createState() => _TodayViewState();
}

class _TodayViewState extends ConsumerState<TodayView> {
  Timer? _timer;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    // Il conto alla rovescia avanza da solo.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _setDelay(TripDay day, int fromIndex, int minutes) async {
    if (_busy) return;
    setState(() => _busy = true);
    final value = minutes.clamp(-720, 720);
    final stopId = day.stops[fromIndex].id;
    final error = await ref
        .read(tripControllerProvider(widget.trip.id).notifier)
        .mutate((r) => value == 0 ? r.clearDelay(widget.trip.id, day.id) : r.setDelay(widget.trip.id, day.id, fromStopId: stopId, minutes: value));
    if (!mounted) return;
    setState(() => _busy = false);
    showMessage(context, error ?? l10n.todayDelayUpdated);
  }

  /// "Ci siamo stati" sulla tappa in cui si è adesso.
  Future<void> _setVisited(TripStop stop, bool visited) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.setStopVisited(widget.trip.id, stop.id, visited));
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) showMessage(context, error);
  }

  Future<void> _clearDelay(TripDay day) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.clearDelay(widget.trip.id, day.id));
    if (!mounted) return;
    setState(() => _busy = false);
    showMessage(context, error ?? l10n.todayDelayUpdated);
  }

  /// Indicazioni verso il luogo di partenza (stazione, aeroporto, porto).
  Future<void> _navigateToTransfer(Transfer transfer) async {
    final from = transfer.from;
    final opened = await ref
        .read(navigationLauncherProvider)
        .navigate(latitude: from.latitude, longitude: from.longitude, name: from.name)
        .catchError((Object _) => false);
    if (!opened && mounted) showMessage(context, l10n.navigateFailed);
  }

  Future<void> _askDelay(TripDay day, int index) async {
    final minutes = await showDialog<int>(context: context, builder: (_) => const _DelayDialog());
    if (minutes != null && minutes > 0) await _setDelay(day, index, delayAdding(day, index, minutes));
  }

  /// "Qui vicino" adesso: intorno alla tappa in cui si è (o all'ultima lasciata, o alla partenza della giornata), con
  /// la scelta di cercare intorno alla propria posizione. Ciò che si sceglie va subito dopo quella tappa.
  Future<void> _nearby(TripDay day, TodayPlan plan, int minute) {
    final trip = widget.trip;
    final stop = plan.currentStop;
    final start = day.start;
    final reference = stop != null
        ? NearbyReference(name: stop.name, latitude: stop.latitude, longitude: stop.longitude, date: day.date, minute: minute)
        : start != null
            ? NearbyReference(name: start.name, latitude: start.latitude, longitude: start.longitude, date: day.date, minute: minute)
            : null;
    return showNearbySheet(
      context,
      reference: reference,
      target: trip.role.canEdit
          ? NearbyStopTarget(tripId: trip.id, dayId: day.id, position: plan.current == null ? 0 : plan.current! + 1, afterName: stop?.name ?? start?.name)
          : null,
      timeZone: trip.zoneOf(day),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final clock = ref.watch(tripClockProvider)();
    final today = tripLocalNow(trip.timeZone, clock).date;
    final day = trip.days.where((d) => d.date == today).firstOrNull;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final horizontal = compact ? 16.0 : 32.0;
    final textTheme = Theme.of(context).textTheme;
    if (day == null) {
      return EmptyState(icon: Icons.event_available_outlined, title: l10n.todayNotInProgressTitle, message: l10n.todayNotInProgressBody);
    }
    // Il minuto è nell'ora del luogo in cui si è quel giorno (dopo un volo per Lisbona, quella di Lisbona).
    final minute = tripDayMinute(trip, day, clock);
    final plan = todayPlan(day, minute);
    final canEdit = trip.role.canEdit && !_busy;
    final delay = day.delay;

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: EdgeInsets.fromLTRB(horizontal, compact ? 12 : 28, horizontal, 32),
          children: [
            Text(l10n.todayHeading(Fmt.longDate(day.date)), style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
            const SizedBox(height: 2),
            Text(day.title ?? trip.name, style: compact ? textTheme.headlineSmall : textTheme.headlineMedium),
            if (delay != null) ...[
              const SizedBox(height: 12),
              _DelayBanner(
                delay: delay,
                fromStop: day.stops.where((s) => s.id == delay.fromStopId).firstOrNull?.name,
                onClear: canEdit ? () => _clearDelay(day) : null,
              ),
            ],
            const SizedBox(height: 16),
            _NowCard(
              plan: plan,
              onNavigate: plan.nextStop == null ? null : () => navigateTo(context, ref, plan.nextStop!),
              onVisited: trip.role.canEdit && plan.currentStop != null ? (visited) => _setVisited(plan.currentStop!, visited) : null,
              onReviews: plan.currentStop == null ? null : () => showStopMemoriesSheet(context, trip.id, plan.currentStop!.id),
              onLeaveNow: canEdit && plan.next != null ? () => _setDelay(day, plan.next!, delayLeavingNow(day, plan.next!, minute)) : null,
              onLate: canEdit && plan.next != null ? (extra) => _setDelay(day, plan.next!, delayAdding(day, plan.next!, extra)) : null,
              onLateOther: canEdit && plan.next != null ? () => _askDelay(day, plan.next!) : null,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('today-nearby'),
                onPressed: () => _nearby(day, plan, minute),
                icon: const Icon(Icons.travel_explore, size: 20),
                label: Text(l10n.nearbyTitle),
              ),
            ),
            if (day.transfers.where((t) => trip.transfer(t.transferId) != null).toList() case final transfers when transfers.isNotEmpty) ...[
              const SizedBox(height: 28),
              Text(l10n.todayTransfers, style: textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final t in transfers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TransferCard(
                    transfer: trip.transfer(t.transferId)!,
                    dayTransfer: t,
                    members: trip.members,
                    onNavigate: t.arrival ? null : () => _navigateToTransfer(trip.transfer(t.transferId)!),
                  ),
                ),
            ],
            if (day.stops.isNotEmpty) ...[
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(child: Text(l10n.todayRest, style: textTheme.titleMedium)),
                  TextButton.icon(onPressed: () => widget.onOpenPlan(day), icon: const Icon(Icons.route_outlined, size: 18), label: Text(l10n.todayOpenPlan)),
                ],
              ),
              const SizedBox(height: 4),
              for (final (i, stop) in day.stops.indexed)
                _RestRow(
                  stop: stop,
                  index: i,
                  done: stop.departureMinute <= minute,
                  current: plan.phase == TodayPhase.atStop && plan.current == i,
                  onNavigate: () => navigateTo(context, ref, stop),
                ),
              if (day.end case final end?)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: InfoChip(icon: Icons.sports_score, label: l10n.todayBackAt(end.name, Fmt.clock(end.minute))),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Il riquadro principale: dove si è o dove si va, e quando partire.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.plan, this.onNavigate, this.onVisited, this.onReviews, this.onLeaveNow, this.onLate, this.onLateOther});

  final TodayPlan plan;
  final VoidCallback? onNavigate;

  /// Spunta "ci siamo stati" della tappa attuale (solo per chi modifica).
  final ValueChanged<bool>? onVisited;
  final VoidCallback? onReviews;
  final VoidCallback? onLeaveNow;
  final ValueChanged<int>? onLate;
  final VoidCallback? onLateOther;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final current = plan.currentStop;
    final next = plan.nextStop;
    final children = <Widget>[];
    // Sulla tappa attuale (o sull'ultima, a giornata finita): "ci siamo stati" e voti.
    List<Widget> memories(TripStop stop) => [
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (onVisited != null)
                stop.visit == null
                    ? OutlinedButton.icon(
                        key: const Key('today-visited'),
                        onPressed: () => onVisited!(true),
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(l10n.stopVisited),
                      )
                    : OutlinedButton.icon(
                        key: const Key('today-visited'),
                        onPressed: () => onVisited!(false),
                        icon: Icon(Icons.check_circle, color: AppColors.water),
                        label: Text(l10n.stopVisitedUndo),
                      )
              else if (stop.visit != null)
                InfoChip(icon: Icons.check_circle, label: l10n.stopVisited, color: AppColors.water),
              if (onReviews != null)
                TextButton.icon(key: const Key('today-reviews'), onPressed: onReviews, icon: const Icon(Icons.star_outline_rounded), label: Text(l10n.stopReviews)),
            ],
          ),
        ];

    switch (plan.phase) {
      case TodayPhase.free:
        children.addAll([
          Text(l10n.todayFreeTitle, style: textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(l10n.todayFreeBody, style: muted),
        ]);
      case TodayPhase.finished:
        children.addAll([
          Text(l10n.todayFinishedTitle, style: textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(l10n.todayFinishedBody(current!.name), style: muted),
          ...memories(current),
        ]);
      case TodayPhase.atStop:
        children.addAll([
          Text(l10n.todayYouAreAt, style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
          const SizedBox(height: 2),
          Text(current!.name, style: textTheme.headlineSmall),
          const SizedBox(height: 4),
          InfoChip(icon: Icons.hourglass_bottom, label: l10n.todayUntil(Fmt.clock(current.departureMinute))),
          ...memories(current),
        ]);
      case TodayPhase.beforeStart || TodayPhase.onTheWay:
        break;
    }

    if (next != null) {
      if (children.isNotEmpty) children.addAll([const SizedBox(height: 16), const Divider(height: 1), const SizedBox(height: 16)]);
      final toLeave = plan.minutesToLeave!;
      final countdown = toLeave > 0
          ? l10n.todayLeaveIn(Fmt.duration(toLeave))
          : toLeave == 0
              ? l10n.todayLeaveNowHint
              : l10n.todayLeaveLate(Fmt.duration(-toLeave));
      final onTheWay = plan.phase == TodayPhase.onTheWay && toLeave < 0;
      children.addAll([
        Text(plan.next == 0 && plan.phase == TodayPhase.beforeStart ? l10n.todayFirstStop : l10n.todayNextStop,
            style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
        const SizedBox(height: 2),
        Text(next.name, key: const Key('today-next'), style: textTheme.headlineSmall),
        if (next.address != null) Text(next.address!, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!onTheWay)
              Text(l10n.todayLeaveAt(Fmt.clock(plan.leaveAt!)), key: const Key('today-leave-at'), style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            Text(l10n.todayArriveAt(Fmt.clock(next.arrivalMinute)), style: onTheWay ? textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800) : textTheme.titleMedium),
            if (!onTheWay)
              InfoChip(
                key: const Key('today-countdown'),
                icon: toLeave < 0 ? Icons.warning_amber_rounded : Icons.timer_outlined,
                label: countdown,
                color: toLeave < 0 ? AppColors.error : AppColors.water,
              ),
          ],
        ),
        if (next.leg case final leg?) ...[
          const SizedBox(height: 10),
          InfoChip(icon: leg.mode.icon, label: '${Fmt.duration(leg.durationMinutes)} ${leg.mode.phrase}, ${legDetail(leg)}', color: modeColor(leg.mode), wrap: true),
        ],
        if (next.fixedTime != null) ...[
          const SizedBox(height: 6),
          InfoChip(icon: Icons.push_pin_outlined, label: l10n.stopAt(next.fixedTime!), color: AppColors.water),
        ],
        if (next.lateMinutes > 0) ...[
          const SizedBox(height: 6),
          InfoChip(icon: Icons.warning_amber_rounded, label: l10n.stopLate(Fmt.duration(next.lateMinutes)), color: AppColors.error, wrap: true),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(onPressed: onNavigate, icon: const Icon(Icons.navigation_outlined), label: Text(l10n.todayNavigate)),
            if (onLeaveNow != null) OutlinedButton.icon(onPressed: onLeaveNow, icon: const Icon(Icons.directions_run), label: Text(l10n.todayLeavingNow)),
            if (onLate != null)
              PopupMenuButton<int>(
                key: const Key('today-late'),
                tooltip: l10n.todayLate,
                onSelected: (minutes) => minutes == 0 ? onLateOther?.call() : onLate!(minutes),
                itemBuilder: (_) => [
                  for (final m in const [10, 20, 30]) PopupMenuItem(value: m, child: Text(l10n.todayLateBy(m))),
                  PopupMenuItem(value: 0, child: Text(l10n.todayLateOther)),
                ],
                child: IgnorePointer(
                  child: OutlinedButton.icon(onPressed: () {}, icon: const Icon(Icons.more_time), label: Text(l10n.todayLate)),
                ),
              ),
          ],
        ),
      ]);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.contour),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

/// Spostamento di oggi: quando partire o arrivare, entro quando essere lì, prenotazione e posti a portata di mano.
class _TransferCard extends StatelessWidget {
  const _TransferCard({required this.transfer, required this.dayTransfer, required this.members, this.onNavigate});

  final Transfer transfer;
  final DayTransfer dayTransfer;
  final List<TripMember> members;

  /// Indicazioni verso la partenza; null per gli arrivi.
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final arrival = dayTransfer.arrival;
    final details = transferDetails(transfer);
    final travellers = [for (final m in members) if (transfer.passengerIds.contains(m.userId)) m.displayName];
    return Container(
      key: ValueKey('today-transfer-${transfer.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paper,
        border: Border(left: const BorderSide(color: AppColors.trail, width: 4)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TransferMarker(kind: transfer.kind, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${arrival ? l10n.transferArrivalLabel : l10n.transferDepartureLabel} · ${transfer.title}',
                    style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
                Text(l10n.transferRoute(transfer.from.name, transfer.to.name), style: textTheme.titleMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    Text(
                      arrival ? l10n.transferArrivesAt(transfer.arrivalTime) : l10n.transferDepartsAt(transfer.departureTime),
                      style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (!arrival && transfer.checkInMinutes > 0)
                      InfoChip(
                        icon: Icons.login,
                        label: l10n.transferBeThereBy(Fmt.clock(dayTransfer.departureMinute - transfer.checkInMinutes)),
                        color: AppColors.water,
                      ),
                    if (transfer.crossesTimeZones) InfoChip(icon: Icons.public, label: l10n.transferLocalTime),
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  SelectableText(details, style: textTheme.bodyMedium),
                ],
                if (travellers.isNotEmpty) Text(l10n.transferTravellers(travellers.join(', ')), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                if (onNavigate != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onNavigate,
                    icon: const Icon(Icons.navigation_outlined),
                    label: Text(l10n.todayTransferDirections(transfer.from.name)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Avviso del ritardo del gruppo, con "Siamo in orario" per chi può modificare.
class _DelayBanner extends StatelessWidget {
  const _DelayBanner({required this.delay, required this.fromStop, this.onClear});

  final DayDelay delay;
  final String? fromStop;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const Key('today-delay'),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.trail.withValues(alpha: 0.16),
        border: Border.all(color: AppColors.trail),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.more_time, color: AppColors.attention),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(delayLabel(delay.minutes), style: textTheme.titleSmall?.copyWith(color: AppColors.attention)),
                if (fromStop != null) Text(l10n.delayHint(fromStop!), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
          if (onClear != null) TextButton(onPressed: onClear, child: Text(l10n.todayOnTime)),
        ],
      ),
    );
  }
}

/// Una tappa nel resto della giornata: orario, nome, indicazioni. Le passate sono spente.
class _RestRow extends StatelessWidget {
  const _RestRow({required this.stop, required this.index, required this.done, required this.current, required this.onNavigate});

  final TripStop stop;
  final int index;
  final bool done;
  final bool current;
  final VoidCallback onNavigate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = done ? AppColors.muted : null;
    return Container(
      decoration: BoxDecoration(
        color: current ? AppColors.trail.withValues(alpha: 0.14) : null,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(Fmt.clock(stop.arrivalMinute),
                style: textTheme.titleSmall?.copyWith(color: stop.lateMinutes > 0 && !done ? AppColors.error : color, fontWeight: FontWeight.w700)),
          ),
          Icon(done ? Icons.check_circle : Icons.circle_outlined, size: 18, color: done ? AppColors.water : AppColors.contour),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${index + 1}. ${stop.name}',
                style: textTheme.bodyLarge?.copyWith(color: color, decoration: done ? TextDecoration.lineThrough : null),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          if (!done) IconButton(tooltip: l10n.todayNavigate, onPressed: onNavigate, icon: Icon(Icons.navigation_outlined, size: 20, color: AppColors.water)),
          if (done) const SizedBox(height: 48),
        ],
      ),
    );
  }
}

/// Ritardo personalizzato, in minuti.
class _DelayDialog extends StatefulWidget {
  const _DelayDialog();

  @override
  State<_DelayDialog> createState() => _DelayDialogState();
}

class _DelayDialogState extends State<_DelayDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _minutes {
    final value = int.tryParse(_controller.text.trim());
    return value == null || value <= 0 || value > 720 ? null : value;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.todayLateDialogTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: l10n.todayLateDialogLabel, suffixText: 'min'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _minutes == null ? null : Navigator.of(context).pop(_minutes),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: _minutes == null ? null : () => Navigator.of(context).pop(_minutes), child: Text(l10n.commonSave)),
      ],
    );
  }
}
