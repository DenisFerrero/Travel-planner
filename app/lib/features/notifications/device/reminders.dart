import 'package:timezone/timezone.dart' as tz;

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../trips/application/trip_today.dart';
import '../../trips/data/trip_models.dart';
import 'device_state.dart';

/// Promemoria da programmare sul telefono.
class Reminder {
  const Reminder({required this.id, required this.at, required this.title, required this.body, required this.payload, required this.tripId});

  final int id;

  /// Quando suonare, nel fuso della giornata (o del luogo di partenza dello spostamento).
  final tz.TZDateTime at;
  final String title;
  final String body;

  /// Dove porta il tocco (rotta dell'app).
  final String payload;
  final String tripId;
}

/// Promemoria dei prossimi giorni: [leadMinutes] prima della partenza di ogni giornata con tappe, prima di
/// mettersi in strada verso le tappe a orario fisso (orario fisso meno la durata della tratta) e prima di uscire per uno
/// spostamento con biglietti o partenza fissa (il percorso di [userId], solo se lo fa: tratte senza passeggeri = tutti) e,
/// sui suoi passi, per la navetta dal parcheggio, l'imbarco e l'apertura del check-in online. Gli orari sono
/// quelli del luogo in cui si è quel giorno (il fuso della giornata), così un viaggio a Lisbona suona all'ora giusta
/// anche con il telefono ancora sull'ora italiana, e nei giorni del cambio dell'ora le 9:00 restano le 9:00. Solo nel
/// futuro, entro [horizon], al massimo [max] (Android limita gli allarmi per app).
List<Reminder> computeReminders(
  List<Trip> trips, {
  required DateTime now,
  required int leadMinutes,
  String? userId,
  Duration horizon = const Duration(days: 7),
  int max = 60,
}) {
  final until = now.add(horizon);
  final reminders = <Reminder>[];
  final lead = Duration(minutes: leadMinutes);
  for (final trip in trips) {
    final payload = '/trips/${trip.id}';
    for (final day in trip.days) {
      if (day.stops.isEmpty) continue;
      final location = zoneLocation(trip.zoneOf(day));
      // Orario dell'orologio della giornata; anticipo e tratta sono durate vere e si tolgono dall'istante.
      tz.TZDateTime at(int minuteOfDay, [Duration before = Duration.zero]) => clockTime(location, day.date, minuteOfDay).subtract(before);

      // Con il ritardo del gruppo dalla prima tappa ("partiamo più tardi") anche la partenza si sposta.
      final start = day.startMinute + (day.delayIndex == 0 ? day.delay!.minutes : 0);
      final place = day.start?.name;
      reminders.add(
        Reminder(
          id: notificationIdOf('reminder:day:${day.id}'),
          at: at(start, lead),
          title: l10n.reminderDayTitle(leadMinutes),
          body: place == null
              ? l10n.reminderDayBody(day.title ?? trip.name, Fmt.clock(start))
              : l10n.reminderDayBodyFrom(day.title ?? trip.name, Fmt.clock(start), place),
          payload: payload,
          tripId: trip.id,
        ),
      );

      for (final stop in day.stops) {
        final fixed = stop.fixedTime;
        // La prima tappa (senza tratta) è coperta dal promemoria della partenza.
        if (fixed == null || stop.leg == null) continue;
        final leg = stop.leg!;
        // Come sul programma: l'ora fissa può cadere dopo la mezzanotte della giornata.
        final arrival = _minutes(fixed) + ((stop.arrivalMinute - stop.lateMinutes - _minutes(fixed)) / 1440).round() * 1440;
        // Dopo uno spostamento verso un altro fuso la tappa ha il suo.
        final stopLocation = zoneLocation(trip.zoneOfStop(day, stop));
        reminders.add(
          Reminder(
            id: notificationIdOf('reminder:stop:${stop.id}'),
            at: clockTime(stopLocation, day.date, arrival).subtract(Duration(minutes: leg.durationMinutes) + lead),
            title: l10n.reminderStopTitle(leadMinutes, stop.name),
            body: l10n.reminderStopBody(Fmt.clock(arrival), Fmt.duration(leg.durationMinutes), leg.mode.phrase),
            payload: payload,
            tripId: trip.id,
          ),
        );
      }
    }

    // Spostamenti con biglietti o partenza fissa: per quando uscire (il primo passo della persona, o l'ora in cui essere
    // alla partenza del biglietto), nel fuso di quel luogo. Solo per chi fa lo spostamento.
    for (final journey in trip.journeys) {
      if (!journey.anchored || (userId != null && !journey.travels(userId))) continue;
      final person = journey.personOf(userId);
      if (person == null) continue;
      final first = journey.leg(person.firstLegId);
      final leave = tz.TZDateTime.from(person.leaveBy.at, zoneLocation(person.leaveBy.timeZone));
      final title = journey.displayTitle(nameOf: trip.memberName, me: userId);
      reminders.add(
        Reminder(
          id: notificationIdOf('reminder:journey:${journey.id}'),
          at: leave.subtract(lead),
          title: l10n.reminderJourneyTitle(leadMinutes, title),
          body: first == null
              ? l10n.reminderJourneyBodyShort(person.leaveBy.time)
              : l10n.reminderJourneyBody(person.leaveBy.time, Journey.placeName(first.from, nameOf: trip.memberName, me: userId), first.title),
          payload: payload,
          tripId: trip.id,
        ),
      );

      // Durante lo spostamento, sui passi della persona: la navetta dal parcheggio, l'imbarco del volo e l'apertura del
      // check-in online. Già in viaggio basta poco anticipo (al più 15 minuti).
      final stepLead = Duration(minutes: leadMinutes < 15 ? leadMinutes : 15);
      for (final leg in journey.legsOf(userId)) {
        final departure = leg.departure, arrival = leg.arrival;
        if (departure == null || arrival == null || leg.needsTimes) continue;
        final location = zoneLocation(departure.timeZone);
        if (leg.kind == JourneyLegKind.parkingDrop && leg.shuttle) {
          final shuttle = tz.TZDateTime.from(arrival.at, location).subtract(Duration(minutes: leg.shuttleMinutes ?? trip.journeyDefaults.shuttle));
          reminders.add(Reminder(
            id: notificationIdOf('reminder:shuttle:${leg.id}'),
            at: shuttle.subtract(stepLead),
            title: l10n.reminderShuttleTitle(stepLead.inMinutes),
            body: l10n.reminderShuttleBody(Fmt.clock(shuttle.hour * 60 + shuttle.minute), Journey.placeName(leg.from, nameOf: trip.memberName, me: userId)),
            payload: payload,
            tripId: trip.id,
          ));
        }
        if (leg.kind == JourneyLegKind.flight) {
          final boarding = tz.TZDateTime.from(departure.at, location).subtract(const Duration(minutes: boardingMinutes));
          reminders.add(Reminder(
            id: notificationIdOf('reminder:boarding:${leg.id}'),
            at: boarding.subtract(stepLead),
            title: l10n.reminderBoardingTitle(leg.title),
            body: l10n.reminderBoardingBody(Fmt.clock(boarding.hour * 60 + boarding.minute), departure.time),
            payload: payload,
            tripId: trip.id,
          ));
        }
        if (leg.checkInOpens case final opens? when leg.isTicketed) {
          reminders.add(Reminder(
            id: notificationIdOf('reminder:checkin:${leg.id}'),
            at: tz.TZDateTime.from(opens, location),
            title: l10n.reminderCheckInTitle(leg.title),
            body: l10n.reminderCheckInBody(Fmt.shortDate(departure.date), departure.time),
            payload: payload,
            tripId: trip.id,
          ));
        }
      }
    }
  }
  final upcoming = [
    for (final r in reminders)
      if (r.at.isAfter(now) && r.at.isBefore(until)) r,
  ]..sort((a, b) => a.at.compareTo(b.at));
  return upcoming.take(max).toList();
}

/// Minuti prima della partenza del volo in cui di solito comincia l'imbarco.
const boardingMinutes = 40;

/// Viaggi che possono avere promemoria nei prossimi giorni.
bool isUpcoming(TripSummary trip, DateTime now, {Duration horizon = const Duration(days: 7)}) {
  final today = DateTime(now.year, now.month, now.day);
  // Un giorno di margine per i fusi orari lontani (giorni di calendario, non 24 ore).
  return !trip.endDate.isBefore(addDays(today, -1)) && !trip.startDate.isAfter(addDays(today, horizon.inDays));
}

int _minutes(String hhmm) {
  final parts = hhmm.split(':').map(int.parse).toList();
  return parts[0] * 60 + parts[1];
}
