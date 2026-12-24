import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import 'package:timezone/timezone.dart' as tz;

import '../application/trip_today.dart';
import '../data/trip_models.dart';

/// Testi degli spostamenti, con i nomi dei partecipanti (Case comprese) presi dal viaggio.
class JourneyTexts {
  const JourneyTexts(this.trip, this.me);

  final Trip trip;

  /// Chi usa l'app: la sua Casa è "La tua casa", le sue tratte sono in evidenza.
  final String? me;

  String place(JourneyPoint point) => Journey.placeName(point, nameOf: trip.memberName, me: me);

  String title(Journey journey) => journey.displayTitle(nameOf: trip.memberName, me: me);

  /// "Taxi · Hotel → Aeroporto" o "Lascia l'auto · Parcheggio P1".
  String route(JourneyLeg leg) =>
      leg.family == JourneyLegFamily.stop ? place(leg.from) : l10n.transferRoute(place(leg.from), place(leg.to));

  /// "13:40 – 15:05" con i giorni dopo [day] se serve.
  String times(JourneyLeg leg, DateTime day) {
    final d = leg.departure, a = leg.arrival;
    if (d == null || a == null) return '';
    return '${clockOn(d, day)} – ${clockOn(a, day)}';
  }

  /// Ora di una [JourneyTime] vista da [day]: "19:35", "09:30 (+1)".
  static String clockOn(JourneyTime time, DateTime day) {
    final days = daysBetween(day, time.date);
    return days == 0 ? time.time : '${time.time}${days > 0 ? l10n.nextDaySuffix(days) : ' (−${-days})'}';
  }

  /// Chi fa la tratta: "Tu", "Anna", "Anna, Bruno"; vuoto per le tratte di tutti.
  String people(JourneyLeg leg) => [for (final id in leg.passengerIds) id == me ? l10n.journeyYou : trip.memberName(id) ?? '?'].join(', ');

  /// "Iberia · T1 · Prenotazione X7K2PQ · Posti 12A · Guida Anna"; per parcheggi e noleggi tariffa e dove è rimasta
  /// l'auto (riprendendola, quella della sosta dell'andata).
  String details(JourneyLeg leg) {
    final paired = trip.journeyLeg(leg.pairedLegId)?.$2;
    final parked = paired != null ? parkedCarSummary(paired) : leg.kind == JourneyLegKind.parkingDrop ? parkedCarSummary(leg) : '';
    return [
      ?leg.carrier,
      if (leg.terminal != null) l10n.legTerminalValue(leg.terminal!),
      if (leg.bookingCode != null) l10n.transferBooking(leg.bookingCode!),
      if (leg.seats != null) l10n.transferSeatsValue(leg.seats!),
      if (leg.rate != null) l10n.legRateValue(leg.rate!),
      if (parked.isNotEmpty) l10n.parkedCarValue(parked),
      if (leg.driverId != null) leg.driverId == me ? l10n.legDriverYou : l10n.legDriverValue(trip.memberName(leg.driverId!) ?? '?'),
    ].join(' · ');
  }

  /// Riassunto dei biglietti: "Volo IB 1234 13:40–15:05".
  String tickets(Journey journey, DateTime day) =>
      [for (final t in journey.tickets) '${t.title} ${times(t, day).replaceAll(' – ', '–')}'].join(' · ');

  /// "Anna parte da casa alle 13:35": per chi parte da una Casa, senza dire dove.
  List<String> homeDepartures(Journey journey) => [
        for (final leg in journey.legs)
          if (leg.from.homeUserId case final home? when leg.departure != null)
            home == me ? l10n.journeyYouFromHome(leg.departure!.time) : l10n.journeyFromHome(trip.memberName(home) ?? '?', leg.departure!.time),
      ];
}

/// "Piano -2 · Posto B14 · Ticket 0042": dove è rimasta l'auto, senza le indicazioni.
String parkedCarSummary(JourneyLeg leg) => [
      if (leg.parkingLevel != null) l10n.parkedLevel(leg.parkingLevel!),
      if (leg.parkingSpot != null) l10n.parkedSpot(leg.parkingSpot!),
      if (leg.parkingTicket != null) l10n.parkedTicket(leg.parkingTicket!),
    ].join(' · ');

/// Icona principale di uno spostamento: il primo biglietto, o la prima tratta.
IconData journeyIcon(Journey journey) => (journey.tickets.firstOrNull ?? journey.legs.firstOrNull)?.kind.icon ?? Icons.commute;

/// Segnaposto degli spostamenti, con il mezzo: uguale in elenco, programma e "Oggi".
class JourneyMarker extends StatelessWidget {
  const JourneyMarker({super.key, required this.icon, this.size = 28});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.inkFill,
          borderRadius: BorderRadius.circular(size / 2),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Icon(icon, size: size * 0.55, color: Colors.white),
      );
}

/// Avvisi di una tratta: biglietto da completare, ritardo annunciato, in ritardo sull'ora consigliata, coincidenza
/// stretta.
List<Widget> legWarnings(JourneyLeg leg) => [
      if (leg.needsTimes) InfoChip(icon: Icons.edit_calendar_outlined, label: l10n.legNeedsTimes, color: AppColors.attention, wrap: true),
      if (leg.isTicketed && leg.delayMinutes != 0)
        InfoChip(
          icon: Icons.schedule,
          label: leg.delayMinutes > 0 ? l10n.legDelayed(Fmt.duration(leg.delayMinutes)) : l10n.legEarly(Fmt.duration(-leg.delayMinutes)),
          color: leg.delayMinutes > 0 ? AppColors.error : AppColors.water,
          wrap: true,
        ),
      if (leg.lateMinutes > 0)
        InfoChip(icon: Icons.warning_amber_rounded, label: l10n.legLate(Fmt.duration(leg.lateMinutes)), color: AppColors.error, wrap: true),
      if (leg.shortConnection && leg.connectionMinutes != null)
        InfoChip(icon: Icons.warning_amber_rounded, label: l10n.legShortConnection(Fmt.duration(leg.connectionMinutes!.clamp(0, 1 << 20))), color: AppColors.error, wrap: true),
    ];

/// Una tratta in una riga: orari, mezzo, da dove a dove, chi la fa. Le tratte della persona sono in evidenza, quelle
/// degli altri attenuate.
class JourneyStepRow extends StatelessWidget {
  const JourneyStepRow({super.key, required this.leg, required this.texts, required this.day, this.onTap, this.dense = false});

  final JourneyLeg leg;
  final JourneyTexts texts;
  final DateTime day;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mine = leg.travels(texts.me);
    final people = texts.people(leg);
    final details = texts.details(leg);
    final color = mine ? null : AppColors.muted;
    return InkWell(
      key: ValueKey('journey-step-${leg.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 4 : 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 36,
              margin: const EdgeInsets.only(right: 10, top: 2),
              decoration: BoxDecoration(color: mine ? AppColors.water : AppColors.contour, borderRadius: BorderRadius.circular(2)),
            ),
            Icon(leg.kind.icon, size: 20, color: mine ? AppColors.water : AppColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: texts.times(leg, day), style: const TextStyle(fontWeight: FontWeight.w800)),
                      TextSpan(text: '  ${leg.title}'),
                    ]),
                    style: textTheme.titleSmall?.copyWith(color: color),
                  ),
                  Text(texts.route(leg), style: textTheme.bodyMedium?.copyWith(color: color ?? AppColors.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (people.isNotEmpty || details.isNotEmpty)
                    Text([if (people.isNotEmpty) people, if (details.isNotEmpty) details].join(' · '),
                        style: textTheme.bodySmall?.copyWith(color: AppColors.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ...legWarnings(leg),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blocco di uno spostamento nel programma della giornata. Chiuso: "Barcellona – Madrid · Volo IB 1234 13:40–15:05";
/// aperto: tutti i passi, quelli di chi usa l'app in evidenza.
class JourneyBlock extends StatefulWidget {
  const JourneyBlock({
    super.key,
    required this.trip,
    required this.journey,
    required this.dayJourney,
    required this.day,
    required this.me,
    required this.timeWidth,
    required this.lineWidth,
    this.onEdit,
    this.onDefaultPosition,
    this.dragHandle,
    this.initiallyOpen = false,
  });

  final Trip trip;
  final Journey journey;
  final DayJourney dayJourney;
  final TripDay day;
  final String? me;
  final double timeWidth;
  final double lineWidth;
  final VoidCallback? onEdit;

  /// Torna alla posizione predefinita nella giornata (solo se è stata scelta a mano).
  final VoidCallback? onDefaultPosition;
  final Widget? dragHandle;
  final bool initiallyOpen;

  @override
  State<JourneyBlock> createState() => _JourneyBlockState();
}

class _JourneyBlockState extends State<JourneyBlock> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final journey = widget.journey;
    final block = widget.dayJourney;
    final texts = JourneyTexts(widget.trip, widget.me);
    final inbound = block.inbound;
    final person = journey.personOf(widget.me);
    final mine = journey.travels(widget.me);
    final late = block.lateMinutes > 0 || journey.hasWarnings;
    final summary = texts.tickets(journey, widget.day.date);
    final homes = texts.homeDepartures(journey);
    final time = inbound ? block.arrivalMinute : (person != null && mine ? person.leaveBy.minuteOf(widget.day.date) : block.leaveByMinute);
    return IntrinsicHeight(
      key: ValueKey('journey-block-${journey.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: widget.timeWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(Fmt.clock(time), textAlign: TextAlign.end, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
          ),
          SizedBox(
            width: widget.lineWidth,
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(padding: const EdgeInsets.only(top: 10), child: JourneyMarker(icon: journeyIcon(journey), size: 32)),
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(4, 6, 0, 8),
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              decoration: BoxDecoration(
                color: AppColors.paper,
                borderRadius: BorderRadius.circular(8),
                border: Border(left: BorderSide(color: late ? AppColors.error : AppColors.trail, width: 3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(inbound ? l10n.transferArrivalLabel : l10n.transferDepartureLabel, style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
                            Text(texts.title(journey), style: textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                            if (summary.isNotEmpty) Text(summary, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                          ],
                        ),
                      ),
                      ?widget.dragHandle,
                      if (widget.onEdit != null || widget.onDefaultPosition != null)
                        PopupMenuButton<String>(
                          key: ValueKey('journey-block-menu-${journey.id}'),
                          tooltip: l10n.journeyBlockMenu,
                          onSelected: (v) => v == 'edit' ? widget.onEdit?.call() : widget.onDefaultPosition?.call(),
                          itemBuilder: (_) => [
                            if (widget.onEdit != null) PopupMenuItem(value: 'edit', child: Text(l10n.journeyEdit)),
                            if (widget.onDefaultPosition != null) PopupMenuItem(value: 'default', child: Text(l10n.journeyDefaultPosition)),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      if (!inbound && mine && person != null)
                        InfoChip(icon: Icons.directions_run, label: l10n.journeyLeaveAt(JourneyTexts.clockOn(person.leaveBy, widget.day.date)), color: AppColors.water),
                      if (!inbound && !mine) InfoChip(icon: Icons.login, label: l10n.transferBeThereBy(Fmt.clock(block.leaveByMinute))),
                      if (journey.meetingAt case final meeting?)
                        InfoChip(icon: Icons.groups_outlined, label: l10n.journeyMeeting(JourneyTexts.clockOn(meeting, widget.day.date))),
                      InfoChip(icon: Icons.flag_outlined, label: l10n.transferArrivesAt(Fmt.clock(block.arrivalMinute) + (block.continues ? l10n.nextDaySuffix(1) : ''))),
                      if (journey.legs.any((l) => l.crossesTimeZones)) InfoChip(icon: Icons.public, label: l10n.transferLocalTime, color: AppColors.water),
                    ],
                  ),
                  for (final home in homes) Text(home, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  if (block.lateMinutes > 0) ...[
                    const SizedBox(height: 4),
                    InfoChip(icon: Icons.warning_amber_rounded, label: l10n.transferLate(Fmt.duration(block.lateMinutes)), color: AppColors.error, wrap: true),
                  ],
                  if (_open) ...[
                    const SizedBox(height: 6),
                    for (final leg in journey.legs) JourneyStepRow(leg: leg, texts: texts, day: widget.day.date, dense: true),
                    if (journey.meetingNote != null) Text(journey.meetingNote!, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  ] else
                    for (final leg in journey.legs) ...legWarnings(leg),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: ValueKey('journey-block-toggle-${journey.id}'),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                      onPressed: () => setState(() => _open = !_open),
                      icon: Icon(_open ? Icons.expand_less : Icons.expand_more, size: 18),
                      label: Text(_open ? l10n.journeyStepsHide : l10n.journeyStepsShow(journey.legs.length)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Spostamento di oggi nella scheda Oggi, passo per passo: i passi di chi usa l'app con la spunta "fatto", il passo
/// attuale (il primo non fatto) con le indicazioni, il check-in online quando è aperto e il ritardo; lo stato del
/// ritrovo (chi è già arrivato) e la franchigia bagagli dei biglietti.
class TodayJourneyCard extends StatelessWidget {
  const TodayJourneyCard({
    super.key,
    required this.trip,
    required this.journey,
    required this.dayJourney,
    required this.day,
    required this.me,
    required this.now,
    this.onNavigate,
    this.onDone,
    this.onDelay,
    this.onCheckIn,
  });

  final Trip trip;
  final Journey journey;
  final DayJourney dayJourney;
  final TripDay day;
  final String? me;
  final DateTime now;

  /// Indicazioni verso il passo attuale (la destinazione di una tratta libera, la partenza di biglietti e soste).
  final void Function(JourneyPoint point)? onNavigate;

  /// Passo fatto o non più.
  final void Function(JourneyLeg leg, bool done)? onDone;

  /// Ritardo di un biglietto (solo chi può modificare).
  final void Function(JourneyLeg leg)? onDelay;

  /// Apre il check-in online.
  final void Function(String url)? onCheckIn;

  /// Dove portano le indicazioni per un passo: null per la Casa o senza posizione.
  static JourneyPoint? target(JourneyLeg leg) {
    final point = leg.family == JourneyLegFamily.free ? leg.to : leg.from;
    return point.isHome || point.latitude == null ? null : point;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final texts = JourneyTexts(trip, me);
    final legs = journey.legsOf(me);
    final person = journey.personOf(me);
    final inbound = dayJourney.inbound;
    final current = legs.where((l) => !l.isDoneBy(me)).firstOrNull;
    final done = legs.where((l) => l.isDoneBy(me)).length;
    final meeting = meetingStatus(journey);
    return Container(
      key: ValueKey('today-journey-${journey.id}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paper,
        border: Border(left: BorderSide(color: AppColors.trail, width: 4)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              JourneyMarker(icon: journeyIcon(journey), size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(inbound ? l10n.transferArrivalLabel : l10n.transferDepartureLabel, style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
                    Text(texts.title(journey), style: textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      current == null
                          ? l10n.todayJourneyDone
                          : inbound
                              ? l10n.transferArrivesAt(Fmt.clock(dayJourney.arrivalMinute))
                              : l10n.journeyLeaveAt(person == null ? Fmt.clock(dayJourney.leaveByMinute) : JourneyTexts.clockOn(person.leaveBy, day.date)),
                      style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (legs.isNotEmpty) Text(l10n.todayStepsDone(done, legs.length), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final leg in legs)
            _TodayStep(
              leg: leg,
              texts: texts,
              day: day.date,
              me: me,
              current: leg == current,
              now: now,
              onDone: onDone,
              onNavigate: onNavigate == null || target(leg) == null ? null : () => onNavigate!(target(leg)!),
              onDelay: onDelay,
              onCheckIn: onCheckIn,
            ),
          // Prima di cominciare: le indicazioni per il punto di partenza (es. tornare in hotel dalle tappe).
          if (legs.firstOrNull case final first? when done == 0 && !inbound && onNavigate != null && !first.from.isHome && first.from.latitude != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => onNavigate!(first.from),
              icon: const Icon(Icons.navigation_outlined),
              label: Text(l10n.todayTransferDirections(texts.place(first.from))),
            ),
          ],
          if (journey.meetingAt case final at?) ...[
            const SizedBox(height: 6),
            Text([l10n.journeyMeeting(JourneyTexts.clockOn(at, day.date)), ?journey.meetingNote].join(' · '), style: textTheme.bodyMedium),
            if (meeting.isNotEmpty)
              Wrap(
                key: const Key('meeting-status'),
                spacing: 12,
                runSpacing: 2,
                children: [
                  for (final (userId, arrived) in meeting)
                    InfoChip(
                      icon: arrived == null ? Icons.directions_walk : Icons.check_circle_outline,
                      color: arrived == null ? null : AppColors.water,
                      label: arrived == null
                          ? l10n.meetingOnTheWay(userId == me ? l10n.journeyYou : trip.memberName(userId) ?? '?')
                          : l10n.meetingArrived(userId == me ? l10n.journeyYou : trip.memberName(userId) ?? '?', _clock(arrived, at.timeZone)),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  static String _clock(DateTime at, String zone) {
    final local = tz.TZDateTime.from(at, zoneLocation(zone));
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

/// Stato del ritrovo: per chi ha tratte sue prima del ritrovo, quando ha segnato fatta l'ultima (null = in viaggio).
List<(String, DateTime?)> meetingStatus(Journey journey) {
  final index = journey.legs.indexWhere((l) => l.id == journey.meetingLegId);
  if (index <= 0) return const [];
  final before = journey.legs.take(index).toList();
  final people = <String>{for (final l in before) ...l.passengerIds};
  return [
    for (final p in people)
      if (before.lastWhere((l) => l.passengerIds.contains(p)) case final last) (p, last.doneBy[p]),
  ];
}

/// Il sito di un link, senza "www."; null se non si riconosce.
String? _hostOf(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? null : host.replaceFirst('www.', '');
}

class _TodayStep extends StatelessWidget {
  const _TodayStep({
    required this.leg,
    required this.texts,
    required this.day,
    required this.me,
    required this.current,
    required this.now,
    this.onDone,
    this.onNavigate,
    this.onDelay,
    this.onCheckIn,
  });

  final JourneyLeg leg;
  final JourneyTexts texts;
  final DateTime day;
  final String? me;
  final bool current;
  final DateTime now;
  final void Function(JourneyLeg leg, bool done)? onDone;
  final VoidCallback? onNavigate;
  final void Function(JourneyLeg leg)? onDelay;
  final void Function(String url)? onCheckIn;

  @override
  Widget build(BuildContext context) {
    final done = leg.isDoneBy(me);
    final opens = leg.checkInOpens;
    final checkIn = leg.checkInUrl != null && !done && leg.departure != null && now.isBefore(leg.departure!.at) && (opens == null || !now.isBefore(opens));
    return Container(
      key: ValueKey('today-step-${leg.id}'),
      margin: const EdgeInsets.only(top: 4),
      padding: EdgeInsets.all(current ? 8 : 0),
      decoration: current ? BoxDecoration(color: AppColors.water.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                key: ValueKey('step-done-${leg.id}'),
                value: done,
                onChanged: onDone == null ? null : (v) => onDone!(leg, v ?? false),
              ),
              Expanded(
                child: Opacity(opacity: done ? 0.55 : 1, child: JourneyStepRow(leg: leg, texts: texts, day: day, dense: true)),
              ),
            ],
          ),
          if (leg.baggageAllowance != null && !done)
            Padding(
              padding: const EdgeInsets.only(left: 48, bottom: 2),
              child: InfoChip(icon: Icons.luggage_outlined, label: leg.baggageAllowance!, wrap: true),
            ),
          if (current || checkIn)
            Padding(
              padding: const EdgeInsets.only(left: 40),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (current && onNavigate != null)
                    OutlinedButton.icon(
                      key: ValueKey('step-navigate-${leg.id}'),
                      onPressed: onNavigate,
                      icon: const Icon(Icons.navigation_outlined, size: 18),
                      label: Text(l10n.todayStepNavigate),
                    ),
                  if (checkIn && onCheckIn != null)
                    FilledButton.tonalIcon(
                      key: ValueKey('step-checkin-${leg.id}'),
                      onPressed: () => onCheckIn!(leg.checkInUrl!),
                      icon: const Icon(Icons.how_to_reg_outlined, size: 18),
                      // Il link l'ha scritto qualcuno del gruppo: si vede dove porta prima di aprirlo.
                      label: Text([l10n.todayCheckIn, ?_hostOf(leg.checkInUrl!)].join(' · ')),
                    ),
                  if (current && leg.isTicketed && !leg.needsTimes && onDelay != null)
                    TextButton.icon(
                      key: ValueKey('step-delay-${leg.id}'),
                      onPressed: () => onDelay!(leg),
                      icon: const Icon(Icons.more_time, size: 18),
                      label: Text(l10n.legDelayAction),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Fuso cambiato rispetto al giorno prima ("Fuso orario: +1 h") e, da 3 ore in su, un consiglio per il jet lag.
class TimeZoneShift extends StatelessWidget {
  const TimeZoneShift({super.key, required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) {
    final sign = minutes > 0 ? '+' : '−';
    final label = l10n.zoneShift('$sign${Fmt.duration(minutes.abs())}');
    final jetLag = minutes.abs() >= 180;
    return InfoChip(
      key: const Key('zone-shift'),
      icon: Icons.public,
      color: jetLag ? AppColors.attention : AppColors.water,
      wrap: jetLag,
      label: jetLag ? '$label · ${minutes > 0 ? l10n.jetLagEast : l10n.jetLagWest}' : label,
    );
  }
}
