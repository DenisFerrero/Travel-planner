import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/dates.dart';
import '../../core/formatting.dart';
import '../../core/l10n.dart';
import '../trips/application/trip_today.dart';
import '../trips/data/trip_models.dart';

/// Che cosa mostra il widget in un certo momento: testi già nella lingua dell'app, così il codice Android si limita
/// a scriverli.
class HomeWidgetEntry {
  const HomeWidgetEntry({
    required this.from,
    required this.caption,
    required this.title,
    this.detail,
    this.time,
    this.timeLabel,
    required this.route,
    this.accent = false,
  });

  /// Da quando vale (istante assoluto): il widget mostra l'ultima voce già cominciata.
  final DateTime from;

  /// Riga piccola in alto (nome del viaggio, "Prossimo viaggio"…).
  final String caption;

  /// Riga principale (tappa, spostamento, viaggio).
  final String title;

  /// Riga sotto, solo nel formato medio (tratta, orari).
  final String? detail;

  /// Ora in evidenza a destra ("10:35"), se c'è, con che cosa indica ("partenza", "arrivo"…).
  final String? time;
  final String? timeLabel;

  /// Rotta dell'app aperta dal tocco.
  final String route;

  /// Ora da tenere d'occhio (si parte, c'è un aereo): l'ora prende il colore d'accento.
  final bool accent;

  bool sameContent(HomeWidgetEntry other) =>
      caption == other.caption &&
      title == other.title &&
      detail == other.detail &&
      time == other.time &&
      timeLabel == other.timeLabel &&
      route == other.route &&
      accent == other.accent;

  Map<String, dynamic> toJson() => {
        'from': from.toUtc().millisecondsSinceEpoch,
        'caption': caption,
        'title': title,
        'detail': ?detail,
        'time': ?time,
        'timeLabel': ?timeLabel,
        'route': route,
        'accent': accent,
      };

  factory HomeWidgetEntry.fromJson(Map<String, dynamic> json) => HomeWidgetEntry(
        from: DateTime.fromMillisecondsSinceEpoch(json['from'] as int, isUtc: true),
        caption: json['caption'] as String,
        title: json['title'] as String,
        detail: json['detail'] as String?,
        time: json['time'] as String?,
        timeLabel: json['timeLabel'] as String?,
        route: json['route'] as String,
        accent: json['accent'] as bool? ?? false,
      );

  @override
  String toString() => '${from.toIso8601String()} $caption | $title | $detail | $time';
}

/// Dati scritti per il widget: le voci dei prossimi giorni, in ordine. Il widget sceglie da solo quella del
/// momento e si ridisegna all'inizio della successiva, così resta giusto anche senza che l'app giri.
class HomeWidgetSnapshot {
  const HomeWidgetSnapshot({required this.entries, required this.createdAt});

  final List<HomeWidgetEntry> entries;
  final DateTime createdAt;

  /// Stato senza account: un invito ad accedere.
  factory HomeWidgetSnapshot.signedOut(DateTime now) => HomeWidgetSnapshot(
        createdAt: now,
        entries: [HomeWidgetEntry(from: now, caption: l10n.appTitle, title: l10n.widgetSignedOut, detail: l10n.widgetOpenApp, route: '/trips')],
      );

  /// La voce in vigore in [now] (la prima se nessuna è ancora cominciata).
  HomeWidgetEntry entryAt(DateTime now) {
    var current = entries.first;
    for (final entry in entries) {
      if (entry.from.isAfter(now)) break;
      current = entry;
    }
    return current;
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'createdAt': createdAt.toUtc().millisecondsSinceEpoch,
        // Oltre questo momento i dati sono vecchi (app mai aperta, niente controllo in background): il widget invita
        // ad aprire l'app invece di mostrare una giornata passata.
        'expiresAt': createdAt.add(homeWidgetHorizon).toUtc().millisecondsSinceEpoch,
        'entries': [for (final e in entries) e.toJson()],
      };
}

/// Quanto avanti si calcolano le voci: il resto lo aggiungono l'app o il controllo in background a un giro successivo.
const homeWidgetHorizon = Duration(days: 7);

/// Voci del widget dai viaggi: [summaries] tutti i viaggi, [trips] quelli completi che possono essere in corso nei
/// prossimi giorni (vedi [mayBeInProgress]). Si valuta il contenuto in ogni momento in cui può cambiare (partenze,
/// arrivi, spostamenti, mezzanotti) e si tengono solo i cambi.
/// [me]: chi usa il telefono, per i suoi orari e i suoi passi negli spostamenti (es. da casa prima del ritrovo).
HomeWidgetSnapshot computeHomeWidget(List<TripSummary> summaries, List<Trip> trips, DateTime now, {String? me}) {
  if (tz.timeZoneDatabase.locations.isEmpty) tzdata.initializeTimeZones();
  final until = now.add(homeWidgetHorizon);
  final moments = <DateTime>{now};
  // Mezzanotti del telefono: cambia "tra N giorni" e il viaggio del giorno.
  final localNow = now.toLocal();
  for (var d = 1; d <= homeWidgetHorizon.inDays; d++) {
    moments.add(DateTime(localNow.year, localNow.month, localNow.day + d));
  }
  for (final trip in trips) {
    for (final day in trip.days) {
      // Orari dell'orologio nel fuso della giornata: nei giorni del cambio dell'ora le 9:00 restano le 9:00.
      final location = zoneLocation(trip.zoneOf(day));
      DateTime at(int minute) => clockTime(location, day.date, minute);
      final dayStart = at(0);
      if (dayStart.isAfter(until) || at(1440 * 2).isBefore(now)) continue;
      moments
        ..add(dayStart)
        ..add(at(1440));
      for (final (i, stop) in day.stops.indexed) {
        moments
          ..add(at(leaveMinute(day, i)))
          ..add(at(stop.arrivalMinute))
          ..add(at(stop.departureMinute));
      }
      for (final j in day.journeys) {
        final journey = trip.journey(j.journeyId);
        // Istanti assoluti: partenza e arrivo possono essere in fusi diversi da quello della giornata.
        final person = journey?.personOf(me);
        for (final time in [?journey?.leaveBy, ?journey?.departure, ?journey?.arrival, ?person?.leaveBy, ?person?.departure, ?person?.arrival]) {
          moments.add(time.at);
        }
        // Passo per passo: il widget cambia a ogni tratta della persona (quelle di tutti più le sue).
        for (final leg in journey?.legsOf(me) ?? const <JourneyLeg>[]) {
          for (final time in [?leg.departure, ?leg.arrival]) {
            moments.add(time.at);
          }
        }
      }
    }
  }
  final sorted = moments.where((m) => !m.isBefore(now) && m.isBefore(until)).toList()..sort();

  final entries = <HomeWidgetEntry>[];
  for (final moment in sorted) {
    final entry = homeWidgetEntryAt(summaries, trips, moment, me: me);
    if (entries.isEmpty || !entries.last.sameContent(entry)) entries.add(entry);
  }
  return HomeWidgetSnapshot(entries: entries, createdAt: now);
}

/// Viaggi di cui servono i dati completi: in corso adesso o entro [homeWidgetHorizon] (un giorno di margine per i
/// fusi orari lontani).
bool mayBeInProgress(TripSummary trip, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return !trip.endDate.isBefore(addDays(today, -1)) && !trip.startDate.isAfter(addDays(today, homeWidgetHorizon.inDays));
}

/// Contenuto del widget in [now]: la giornata del viaggio in corso (come la scheda "Oggi"), altrimenti il prossimo
/// viaggio, altrimenti un invito ad aprire l'app.
HomeWidgetEntry homeWidgetEntryAt(List<TripSummary> summaries, List<Trip> trips, DateTime now, {String? me}) {
  final today = <HomeWidgetEntry>[];
  for (final trip in [...trips]..sort((a, b) => a.startDate.compareTo(b.startDate))) {
    // La giornata di oggi secondo il fuso del viaggio, il minuto nell'ora del luogo in cui si è quel giorno.
    final local = tripLocalNow(trip.timeZone, now);
    final day = trip.days.where((d) => d.date == local.date).firstOrNull;
    if (day != null) today.add(_todayEntry(trip, day, tripDayMinute(trip, day, now), now, me));
  }
  // Con più viaggi in corso conta quello con qualcosa da fare (un orario), non una giornata libera o finita.
  if (today.isNotEmpty) return today.where((e) => e.time != null).firstOrNull ?? today.first;

  final date = DateTime(now.toLocal().year, now.toLocal().month, now.toLocal().day);
  final next = (summaries.where((s) => s.startDate.isAfter(date)).toList()..sort((a, b) => a.startDate.compareTo(b.startDate))).firstOrNull;
  if (next != null) {
    final days = daysBetween(date, next.startDate);
    return HomeWidgetEntry(
      from: now,
      caption: l10n.widgetNextTrip,
      title: next.name,
      detail: '${days == 1 ? l10n.widgetTomorrow : l10n.widgetInDays(days)}, ${Fmt.dateRange(next.startDate, next.endDate)}',
      route: '/trips/${next.id}',
    );
  }
  return HomeWidgetEntry(from: now, caption: l10n.appTitle, title: l10n.widgetNoTrips, detail: l10n.widgetOpenApp, route: '/trips');
}

/// [minute]: minuto dell'orologio dalla mezzanotte della giornata, nel suo fuso. Negli spostamenti contano gli orari e
/// i passi di [me], come nella scheda "Oggi"; quelli che non fa non compaiono.
HomeWidgetEntry _todayEntry(Trip trip, TripDay day, int minute, DateTime now, String? me) {
  final route = '/trips/${trip.id}';
  final caption = day.title == null ? trip.name : '${trip.name}, ${day.title}';
  final plan = todayPlan(day, minute);

  // Spostamento in corso (partito e non ancora arrivato): l'ora d'arrivo, in quella del luogo d'arrivo.
  for (final j in day.journeys) {
    final journey = trip.journey(j.journeyId);
    if (journey == null || (me != null && !journey.travels(me))) continue;
    final person = journey.personOf(me);
    final departure = person?.departure ?? journey.departure, arrival = person?.arrival ?? journey.arrival;
    // Istanti assoluti: l'arrivo può essere in un altro fuso (Roma 18:00 → Lisbona 19:35).
    if (departure == null || arrival == null || now.isBefore(departure.at) || !now.isBefore(arrival.at)) continue;
    // Il passo in corso tra quelli della persona (auto, volo, treno, navetta...), con l'arrivo di quel passo.
    final step = journey.legsOf(me).where((l) => l.departure != null && l.arrival != null && !now.isBefore(l.departure!.at) && now.isBefore(l.arrival!.at)).firstOrNull;
    if (step != null) {
      return HomeWidgetEntry(
        from: now,
        caption: journey.displayTitle(nameOf: trip.memberName),
        title: step.title,
        detail: step.family == JourneyLegFamily.stop ? step.from.name : l10n.transferRoute(step.from.isHome ? l10n.journeyHome : step.from.name, step.to.isHome ? l10n.journeyHome : step.to.name),
        time: step.arrival!.time,
        timeLabel: step.family == JourneyLegFamily.stop ? l10n.widgetTimeUntil : l10n.widgetTimeArrive,
        route: route,
      );
    }
    return HomeWidgetEntry(
      from: now,
      caption: caption,
      title: journey.displayTitle(nameOf: trip.memberName),
      detail: l10n.transferArrivesAt(arrival.time),
      time: arrival.time,
      timeLabel: l10n.widgetTimeArrive,
      route: route,
    );
  }

  // Spostamento in partenza oggi non ancora partito: conta se viene prima della prossima tappa. Con i propri orari
  // (chi parte da casa esce prima del ritrovo).
  final departing = <({Journey journey, int leaveBy, int departure})>[];
  for (final j in day.journeys) {
    final journey = trip.journey(j.journeyId);
    if (j.inbound || journey == null || (me != null && !journey.travels(me))) continue;
    final person = journey.personOf(me);
    final departure = person?.departure.minuteOf(day.date) ?? j.departureMinute;
    if (minute < departure) departing.add((journey: journey, leaveBy: person?.leaveBy.minuteOf(day.date) ?? j.leaveByMinute, departure: departure));
  }
  departing.sort((a, b) => a.departure.compareTo(b.departure));
  final next = departing.firstOrNull;
  if (next != null) {
    final journey = next.journey;
    final stopFirst = plan.next != null && plan.leaveAt! <= next.leaveBy;
    if (!stopFirst && plan.phase != TodayPhase.atStop) {
      return HomeWidgetEntry(
        from: now,
        caption: caption,
        title: journey.displayTitle(nameOf: trip.memberName, me: me),
        detail: next.leaveBy < next.departure ? l10n.transferBeThereBy(Fmt.clock(next.leaveBy)) : null,
        time: Fmt.clock(next.departure),
        timeLabel: l10n.widgetTimeDeparts,
        route: route,
        accent: true,
      );
    }
  }

  switch (plan.phase) {
    case TodayPhase.free:
      return HomeWidgetEntry(from: now, caption: caption, title: l10n.todayFreeTitle, detail: l10n.todayFreeBody, route: route);
    case TodayPhase.finished:
      return HomeWidgetEntry(from: now, caption: caption, title: l10n.todayFinishedTitle, detail: l10n.todayFinishedBody(plan.currentStop!.name), route: route);
    case TodayPhase.atStop:
      final current = plan.currentStop!;
      final next = plan.nextStop;
      return HomeWidgetEntry(
        from: now,
        caption: caption,
        title: current.name,
        detail: next == null ? l10n.todayYouAreAt : l10n.widgetThen(next.name),
        time: Fmt.clock(next == null ? current.departureMinute : plan.leaveAt!),
        timeLabel: next == null ? l10n.widgetTimeUntil : l10n.widgetTimeLeave,
        route: route,
      );
    case TodayPhase.beforeStart || TodayPhase.onTheWay:
      final next = plan.nextStop!;
      final leaving = plan.minutesToLeave! > 0;
      final leg = next.leg;
      final legText = leg == null ? null : '${Fmt.duration(leg.durationMinutes)} ${leg.mode.phrase}';
      return HomeWidgetEntry(
        from: now,
        caption: caption,
        title: next.name,
        detail: leaving ? [?legText, l10n.todayArriveAt(Fmt.clock(next.arrivalMinute))].join(', ') : legText,
        time: Fmt.clock(leaving ? plan.leaveAt! : next.arrivalMinute),
        // Senza tratta (prima tappa senza punto di partenza) l'ora è quella d'arrivo.
        timeLabel: leaving && leg != null ? l10n.widgetTimeLeave : l10n.widgetTimeArrive,
        route: route,
        accent: leaving && leg != null,
      );
  }
}
