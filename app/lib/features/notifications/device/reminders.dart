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
/// mettersi in strada verso le tappe a orario fisso (orario fisso meno la durata della tratta) e prima dell'ora in
/// cui essere alla partenza di uno spostamento (solo se [userId] viaggia: passeggeri vuoti = tutti). Gli orari sono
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
        final arrival = _minutes(fixed);
        reminders.add(
          Reminder(
            id: notificationIdOf('reminder:stop:${stop.id}'),
            at: at(arrival, Duration(minutes: leg.durationMinutes) + lead),
            title: l10n.reminderStopTitle(leadMinutes, stop.name),
            body: l10n.reminderStopBody(Fmt.clock(arrival), Fmt.duration(leg.durationMinutes), leg.mode.phrase),
            payload: payload,
            tripId: trip.id,
          ),
        );
      }
    }

    // Spostamenti: per quando bisogna essere alla partenza (controlli e imbarco compresi), nel fuso di quel luogo.
    for (final transfer in trip.transfers) {
      if (userId != null && transfer.passengerIds.isNotEmpty && !transfer.passengerIds.contains(userId)) continue;
      final [hour, minute] = transfer.departureTime.split(':').map(int.parse).toList();
      final d = transfer.departureDate;
      final departure = tz.TZDateTime(zoneLocation(transfer.departureTimeZone), d.year, d.month, d.day, hour, minute);
      final beThere = departure.subtract(Duration(minutes: transfer.checkInMinutes));
      reminders.add(
        Reminder(
          id: notificationIdOf('reminder:transfer:${transfer.id}'),
          at: beThere.subtract(lead),
          title: l10n.reminderTransferTitle(leadMinutes, transfer.from.name),
          body: l10n.reminderTransferBody(transfer.title, transfer.departureTime),
          payload: payload,
          tripId: trip.id,
        ),
      );
    }
  }
  final upcoming = [
    for (final r in reminders)
      if (r.at.isAfter(now) && r.at.isBefore(until)) r,
  ]..sort((a, b) => a.at.compareTo(b.at));
  return upcoming.take(max).toList();
}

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
