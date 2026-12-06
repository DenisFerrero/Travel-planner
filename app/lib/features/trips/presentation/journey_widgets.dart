import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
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
      if (leg.driverId != null) l10n.legDriverValue(leg.driverId == me ? l10n.journeyYou : trip.memberName(leg.driverId!) ?? '?'),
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

/// Spostamento di oggi nella scheda Oggi: quando uscire, i passi di chi usa l'app con prenotazioni e posti a portata di
/// mano e le indicazioni per la partenza.
class TodayJourneyCard extends StatelessWidget {
  const TodayJourneyCard({super.key, required this.trip, required this.journey, required this.dayJourney, required this.day, required this.me, this.onNavigate});

  final Trip trip;
  final Journey journey;
  final DayJourney dayJourney;
  final TripDay day;
  final String? me;

  /// Indicazioni verso il primo passo; null per gli arrivi.
  final void Function(JourneyPoint point)? onNavigate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final texts = JourneyTexts(trip, me);
    final legs = journey.legsOf(me);
    final person = journey.personOf(me);
    final inbound = dayJourney.inbound;
    final first = legs.firstOrNull;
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
                      inbound
                          ? l10n.transferArrivesAt(Fmt.clock(dayJourney.arrivalMinute))
                          : l10n.journeyLeaveAt(person == null ? Fmt.clock(dayJourney.leaveByMinute) : JourneyTexts.clockOn(person.leaveBy, day.date)),
                      style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final leg in legs) JourneyStepRow(leg: leg, texts: texts, day: day.date, dense: true),
          if (journey.meetingAt case final meeting?)
            Text([l10n.journeyMeeting(JourneyTexts.clockOn(meeting, day.date)), ?journey.meetingNote].join(' · '), style: textTheme.bodyMedium),
          if (!inbound && onNavigate != null && first != null && !first.from.isHome && first.from.latitude != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => onNavigate!(first.from),
              icon: const Icon(Icons.navigation_outlined),
              label: Text(l10n.todayTransferDirections(texts.place(first.from))),
            ),
          ],
        ],
      ),
    );
  }
}
