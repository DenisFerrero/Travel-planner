import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:travel_planner/core/dates.dart';
import 'package:travel_planner/features/home_widget/home_widget_data.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

// Il fuso del dispositivo nei test non si può fissare (su Windows TZ non vale): i giorni del cambio dell'ora si
// riproducono con date TZDateTime di Roma, che si comportano come le mezzanotti locali di un telefono in Italia.

/// Ultima domenica di marzo 2027: alle 2 si passa all'ora legale, la giornata dura 23 ore.
final _springForward = DateTime(2027, 3, 28);

/// Ultima domenica di ottobre 2027: alle 3 si torna all'ora solare, la giornata dura 25 ore.
final _fallBack = DateTime(2027, 10, 31);

Leg _leg(int minutes) => Leg(
      mode: TravelMode.walk, isDefaultMode: true, source: 'valhalla', durationMinutes: minutes, distanceMeters: minutes * 80,
      optionIndex: 0, options: const [], path: const [],
    );

TripStop _stop(String id, String dayId, int arrival, int duration, {int? leg, String? fixedTime}) => TripStop(
      id: id, dayId: dayId, name: id, latitude: 41.9, longitude: 12.5, category: PlaceCategory.sight, durationMinutes: duration,
      arrivalMinute: arrival, departureMinute: arrival + duration, waitMinutes: 0, lateMinutes: 0, fixedTime: fixedTime,
      leg: leg == null ? null : _leg(leg),
    );

/// Giornata dalle 9:00: Pantheon alle 10:00 (un'ora), poi pranzo a orario fisso alle 13:00 con 20 minuti a piedi.
TripDay _day(String id, DateTime date, {String? timeZone}) => TripDay(
      id: id, date: date, startTime: '09:00', timeZone: timeZone,
      stops: [_stop('Pantheon-$id', id, 600, 60), _stop('Pranzo-$id', id, 780, 60, leg: 20, fixedTime: '13:00')],
    );

Trip _trip(List<TripDay> days) => Trip(
      id: 't-1', name: 'Roma', startDate: days.first.date, endDate: days.last.date, timeZone: 'Europe/Rome', currency: 'EUR',
      role: TripRole.owner, version: 1, members: const [], days: days,
    );

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('date di calendario', () {
    test('i giorni si contano sulle date, anche quando una giornata dura 23 o 25 ore', () {
      final rome = tz.getLocation('Europe/Rome');
      final saturday = tz.TZDateTime(rome, 2027, 3, 27), sunday = tz.TZDateTime(rome, 2027, 3, 28), monday = tz.TZDateTime(rome, 2027, 3, 29);
      // Tra le mezzanotti di domenica e lunedì passano 23 ore: inDays direbbe 0.
      expect(monday.difference(sunday).inDays, 0);
      expect(daysBetween(sunday, monday), 1);
      expect(daysBetween(saturday, tz.TZDateTime(rome, 2027, 3, 31)), 4);
      expect(daysBetween(monday, saturday), -2);
      expect(daysBetween(tz.TZDateTime(rome, 2027, 10, 30), tz.TZDateTime(rome, 2027, 11, 1)), 2);

      final summary = TripSummary(id: 't', name: 'Pasqua', startDate: saturday, endDate: tz.TZDateTime(rome, 2027, 3, 31), role: TripRole.owner, memberCount: 1, stopCount: 0);
      expect(summary.dayCount, 5);
    });

    test('aggiungere giorni dà sempre una mezzanotte', () {
      expect(addDays(DateTime(2027, 3, 27), 1), DateTime(2027, 3, 28));
      expect(addDays(DateTime(2027, 3, 27, 18, 30), 2), DateTime(2027, 3, 29));
      expect(addDays(DateTime(2027, 10, 31), -1), DateTime(2027, 10, 30));
      expect(addDays(DateTime(2027, 12, 31), 1), DateTime(2028, 1, 1));
    });

    test('il widget conta i giorni al prossimo viaggio sulle date', () {
      // Con il telefono in Italia, dal 27 al 29 marzo passano 47 ore: prima risultava "domani".
      final next = TripSummary(id: 't', name: 'Pasqua', startDate: DateTime(2027, 3, 29), endDate: DateTime(2027, 4, 2), role: TripRole.owner, memberCount: 1, stopCount: 0);
      final entry = homeWidgetEntryAt([next], const [], DateTime(2027, 3, 27, 20));
      expect(entry.detail, startsWith('tra 2 giorni'));
    });
  });

  group('orari nel fuso della giornata', () {
    test('le 9:00 restano le 9:00 nei giorni del cambio dell\'ora', () {
      final rome = tz.getLocation('Europe/Rome');
      expect(clockTime(rome, _springForward, 9 * 60).toUtc(), DateTime.utc(2027, 3, 28, 7));
      expect(clockTime(rome, _fallBack, 9 * 60).toUtc(), DateTime.utc(2027, 10, 31, 8));
      // Oltre mezzanotte: l'una del giorno dopo.
      expect(clockTime(rome, _fallBack, 25 * 60).toUtc(), DateTime.utc(2027, 11, 1, 0));

      expect(minuteOfDay('Europe/Rome', _springForward, DateTime.utc(2027, 3, 28, 7)), 9 * 60);
      expect(minuteOfDay('Europe/Rome', _fallBack, DateTime.utc(2027, 10, 31, 8)), 9 * 60);
      // Ancora il giorno prima a Lisbona, già il giorno dopo a Roma.
      expect(minuteOfDay('Europe/Lisbon', DateTime(2027, 4, 11), DateTime.utc(2027, 4, 10, 22, 30)), -30);
    });

    test('promemoria all\'ora giusta a fine marzo e a fine ottobre', () {
      final trip = _trip([_day('marzo', _springForward), _day('ottobre', _fallBack)]);
      for (final (now, dayId, start, lunch) in [
        // 9:00 − 30 min = 8:30 di Roma (UTC+2); pranzo 13:00 − 20 − 30 = 12:10.
        (DateTime.utc(2027, 3, 27, 12), 'marzo', DateTime.utc(2027, 3, 28, 6, 30), DateTime.utc(2027, 3, 28, 10, 10)),
        // Ora solare (UTC+1).
        (DateTime.utc(2027, 10, 30, 12), 'ottobre', DateTime.utc(2027, 10, 31, 7, 30), DateTime.utc(2027, 10, 31, 11, 10)),
      ]) {
        final reminders = computeReminders([trip], now: now, leadMinutes: 30);
        expect(reminders.firstWhere((r) => r.id == notificationIdOf('reminder:day:$dayId')).at.toUtc(), start, reason: dayId);
        expect(reminders.firstWhere((r) => r.id == notificationIdOf('reminder:stop:Pranzo-$dayId')).at.toUtc(), lunch, reason: dayId);
      }
    });

    test('dopo un volo per Lisbona i promemoria seguono l\'ora di Lisbona', () {
      // Viaggio nel fuso di Roma, giornata a Lisbona (UTC+1 in aprile, Roma UTC+2).
      final trip = _trip([_day('roma', DateTime(2027, 4, 10)), _day('lisbona', DateTime(2027, 4, 11), timeZone: 'Europe/Lisbon')]);
      final reminders = computeReminders([trip], now: DateTime.utc(2027, 4, 9, 12), leadMinutes: 30);
      expect(reminders.firstWhere((r) => r.id == notificationIdOf('reminder:day:roma')).at.toUtc(), DateTime.utc(2027, 4, 10, 6, 30));
      expect(reminders.firstWhere((r) => r.id == notificationIdOf('reminder:day:lisbona')).at.toUtc(), DateTime.utc(2027, 4, 11, 7, 30));
    });

    test('il widget cambia voce all\'ora giusta nei giorni del cambio dell\'ora e a Lisbona', () {
      final trip = _trip([
        _day('marzo', _springForward),
        _day('ottobre', _fallBack),
        _day('lisbona', DateTime(2027, 4, 11), timeZone: 'Europe/Lisbon'),
      ]);
      for (final (start, instants) in [
        // Al Pantheon dalle 10:00 alle 11:00 di Roma: 8:00–9:00 UTC in marzo, 9:00–10:00 in ottobre.
        (DateTime.utc(2027, 3, 28), [DateTime.utc(2027, 3, 28, 7, 50), DateTime.utc(2027, 3, 28, 8, 30), DateTime.utc(2027, 3, 28, 9, 30)]),
        (DateTime.utc(2027, 10, 31), [DateTime.utc(2027, 10, 31, 8, 50), DateTime.utc(2027, 10, 31, 9, 30), DateTime.utc(2027, 10, 31, 10, 30)]),
        // A Lisbona dalle 10:00 alle 11:00 di lì: 9:00–10:00 UTC.
        (DateTime.utc(2027, 4, 11), [DateTime.utc(2027, 4, 11, 8, 50), DateTime.utc(2027, 4, 11, 9, 30), DateTime.utc(2027, 4, 11, 10, 30)]),
      ]) {
        final snapshot = computeHomeWidget(const [], [trip], start);
        for (final at in instants) {
          final expected = homeWidgetEntryAt(const [], [trip], at);
          expect(snapshot.entryAt(at).sameContent(expected), isTrue, reason: '$at: ${snapshot.entryAt(at)} invece di $expected');
        }
      }

      // Alle 10:30 di Lisbona (le 11:30 di Roma) si è al Pantheon, non a giornata finita.
      final atLisbon = homeWidgetEntryAt(const [], [trip], DateTime.utc(2027, 4, 11, 9, 30));
      expect((atLisbon.title, atLisbon.time), ('Pantheon-lisbona', '12:40'));
    });
  });
}
