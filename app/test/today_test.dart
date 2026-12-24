import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:travel_planner/core/dates.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/home_widget/home_widget_data.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/notifications/device/reminders.dart';
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/trips/application/navigation.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Indicazioni finte: ricorda verso dove si è chiesto di andare.
class FakeNavigationLauncher extends NavigationLauncher {
  final targets = <String>[];

  @override
  Future<bool> navigate({required double latitude, required double longitude, required String name, TravelMode? mode}) async {
    targets.add(name);
    return true;
  }
}

Leg _leg(int minutes) => Leg(
      mode: TravelMode.walk, isDefaultMode: true, source: 'valhalla', durationMinutes: minutes, distanceMeters: minutes * 80,
      optionIndex: 0, options: const [], path: const [],
    );

TripStop _stop(String id, int arrival, int duration, {int wait = 0, int? leg, String? fixedTime}) => TripStop(
      id: id, dayId: 'd-1', name: id, latitude: 41.9, longitude: 12.5, category: PlaceCategory.sight, durationMinutes: duration,
      arrivalMinute: arrival, departureMinute: arrival + duration, waitMinutes: wait, lateMinutes: 0, fixedTime: fixedTime,
      leg: leg == null ? null : _leg(leg),
    );

/// 9:00 A (60 min) → 20 min → B (60 min) → 10 min → C alle 12:00 (si arriva alle 11:30 e si aspetta).
TripDay _day({List<TripStop>? stops}) => TripDay(
      id: 'd-1', date: DateTime(2027, 4, 10), startTime: '09:00',
      stops: stops ?? [_stop('A', 540, 60), _stop('B', 620, 60, leg: 20), _stop('C', 720, 60, wait: 30, leg: 10, fixedTime: '12:00')],
    );

Map<String, dynamic> _savedJson(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Map<String, dynamic>;

/// Una risposta vera dell'API con dati inventati.
Trip _saved(String name) => Trip.fromJson(_savedJson(name));

/// Un viaggio qualunque, per i conti su una giornata senza spostamenti.
final _trip = _saved('viaggio-new-york');

/// Le 9:30 del 10 aprile 2027 a Roma (UTC+2): Colosseo, prima tappa della giornata d'esempio.
final _romeMorning = DateTime.utc(2027, 4, 10, 7, 30);

Future<FakeNavigationLauncher> _openToday(WidgetTester tester, FakeTripsRepository trips, {DateTime? now, Size size = mobileSize}) async {
  final launcher = FakeNavigationLauncher();
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, overrides: [
    tripClockProvider.overrideWithValue(() => now ?? _romeMorning),
    navigationLauncherProvider.overrideWithValue(launcher),
  ]);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  return launcher;
}

void main() {
  group('calcoli', () {
    test('ora nel fuso del viaggio', () {
      final now = DateTime.utc(2027, 4, 10, 8, 0);
      expect(tripLocalNow('Europe/Rome', now), (date: DateTime(2027, 4, 10), minute: 600));
      expect(tripLocalNow('Europe/Lisbon', now), (date: DateTime(2027, 4, 10), minute: 540));
      // Già il giorno dopo a Tokyo.
      expect(tripLocalNow('Asia/Tokyo', DateTime.utc(2027, 4, 10, 16, 0)).date, DateTime(2027, 4, 11));
    });

    test('a che punto è la giornata', () {
      final day = _day();
      expect(todayPlan(day, 530).phase, TodayPhase.beforeStart);
      expect(todayPlan(day, 530).leaveAt, 540);

      final atA = todayPlan(day, 560);
      expect((atA.phase, atA.current, atA.next, atA.leaveAt), (TodayPhase.atStop, 0, 1, 600));

      final toB = todayPlan(day, 610);
      expect((toB.phase, toB.next, toB.minutesToLeave), (TodayPhase.onTheWay, 1, -10));

      // Tra B e C, che è a orario fisso: si può partire alle 11:50.
      final toC = todayPlan(day, 700);
      expect((toC.phase, toC.next, toC.leaveAt, toC.minutesToLeave), (TodayPhase.onTheWay, 2, 710, 10));

      expect(todayPlan(day, 800).phase, TodayPhase.finished);
      expect(todayPlan(_day(stops: []), 600).phase, TodayPhase.free);
    });

    test('ritardo da aggiungere e "partiamo adesso"', () {
      final day = _day();
      expect(plannedReadyMinutes(_trip, day), [540, 620, 690]);
      expect(delayAdding(_trip, day, 1, 20), 20);
      expect(delayLeavingNow(_trip, day, 1, 650), 50);

      // Già 20 minuti di ritardo da B: C (orario fisso) è pronta alle 11:50; 15 minuti in più la fanno arrivare alle 12:05.
      final late = TripDay(
        id: 'd-1', date: DateTime(2027, 4, 10), startTime: '09:00', delay: const DayDelay(fromStopId: 'B', minutes: 20),
        stops: [_stop('A', 540, 60), _stop('B', 640, 60, leg: 20), _stop('C', 720, 60, wait: 10, leg: 10, fixedTime: '12:00')],
      );
      expect(late.delayIndex, 1);
      expect(delayAdding(_trip, late, 2, 15), 35);
    });

    test('ritardo dopo un treno: si conta dagli orari del server, non dall\'inizio della giornata', () {
      // R2-11: "+15" dopo il treno salvava anche le ore del viaggio.
      final trip = _saved('viaggio-spezzato');
      final day = trip.days.first;
      expect(plannedReadyMinutes(trip, day), [540, 885, 957]);
      expect(delayAdding(trip, day, 1, 15), 15);
      expect(delayAdding(trip, day, 2, 15), 15);

      // Con 30 minuti di ritardo già salvati dalla prima tappa il treno parte lo stesso: dopo si è in orario.
      final json = _savedJson('viaggio-spezzato');
      final first = (json['days'] as List).first as Map<String, dynamic>;
      final stops = first['stops'] as List;
      first['delay'] = {'fromStopId': (stops.first as Map)['id'], 'minutes': 30};
      stops[0] = {...stops[0] as Map<String, dynamic>, 'arrivalMinute': 570, 'departureMinute': 630};
      final late = Trip.fromJson(json);
      expect(plannedReadyMinutes(late, late.days.first), [540, 885, 957]);
      expect(delayAdding(late, late.days.first, 1, 15), 15);
    });

    test('la giornata di oggi è quella del luogo in cui si è', () {
      // R2-12: il viaggio è creato in Italia, le giornate sono a New York.
      final trip = _saved('viaggio-new-york');
      DateTime newYork(int day, int hour) => tz.TZDateTime(zoneLocation('America/New_York'), 2027, 4, day, hour).toUtc();
      expect(todayOf(trip, newYork(9, 23)), isNull);
      expect(todayOf(trip, newYork(10, 0))?.date, DateTime(2027, 4, 10));
      expect(todayOf(trip, newYork(10, 19))?.date, DateTime(2027, 4, 10));
      expect(todayOf(trip, newYork(11, 0))?.date, DateTime(2027, 4, 11));
      expect(isTripInProgress(trip, newYork(12, 23)), isTrue);
      expect(isTripInProgress(trip, newYork(13, 0)), isFalse);
      expect(homeWidgetEntryAt(const [], [trip], newYork(10, 19)).title, 'Tappa del 10');
    });

    test('promemoria di una tappa a orario fisso dopo mezzanotte: la notte dopo, non quella prima', () {
      Trip withSecond(String fixed, int arrival) {
        final json = _savedJson('viaggio-new-york');
        final stops = ((json['days'] as List).first as Map)['stops'] as List;
        stops.add({
          ...stops.first as Map<String, dynamic>, 'id': 's2', 'name': 'Concerto', 'fixedTime': fixed, 'arrivalMinute': arrival, 'departureMinute': arrival + 60,
          'leg': {'mode': 'Walk', 'isDefaultMode': true, 'source': 'estimate', 'durationMinutes': 10, 'distanceMeters': 600, 'optionIndex': 0, 'options': [], 'path': []},
        });
        return Trip.fromJson(json);
      }

      DateTime newYork(int hour, int minute) => tz.TZDateTime(zoneLocation('America/New_York'), 2027, 4, 10, hour, minute).toUtc();
      DateTime? at(Trip trip) => computeReminders([trip], now: DateTime.utc(2027, 4, 9, 12), leadMinutes: 30)
          .where((r) => r.id == notificationIdOf('reminder:stop:s2')).firstOrNull?.at.toUtc();
      expect(at(withSecond('22:30', 1350)), newYork(21, 50));
      expect(at(withSecond('00:30', 1470)), newYork(23, 50));
    });

    test('ora fissa dopo mezzanotte come sul server', () {
      expect(fixedMinuteOf(1382, 30), 1470);
      expect(fixedMinuteOf(1450, 30), 1470);
      expect(fixedMinuteOf(1300, 1260), 1260);
      expect(fixedMinuteOf(330, 270), 270);
    });

    test('nel vuoto tra due fusi resta la giornata cominciata', () {
      // Roma il 10, New York l'11: tra le due mezzanotti passano sei ore in cui si è ancora in viaggio.
      final json = _savedJson('viaggio-new-york');
      ((json['days'] as List).first as Map<String, dynamic>)['timeZone'] = 'Europe/Rome';
      final trip = Trip.fromJson(json);
      expect(todayOf(trip, DateTime.utc(2027, 4, 11, 1))?.date, DateTime(2027, 4, 10));
      expect(todayOf(trip, DateTime.utc(2027, 4, 11, 4))?.date, DateTime(2027, 4, 11));
    });

    test('indicazioni', () {
      final android = navigationUri(latitude: 41.8902, longitude: 12.4922, name: 'Colosseo (Anfiteatro Flavio)', android: true);
      expect(android.toString(), 'geo:41.890200,12.492200?q=41.890200,12.492200(Colosseo%20%20Anfiteatro%20Flavio)');
      final web = navigationUri(latitude: 41.8902, longitude: 12.4922, name: 'Colosseo', mode: TravelMode.transit, android: false);
      expect(web.host, 'www.google.com');
      expect(web.queryParameters, {'api': '1', 'destination': '41.890200,12.492200', 'travelmode': 'transit'});
    });

    test('ritardo offline: orari spostati come sul server', () {
      Map<String, dynamic> stop(String id, int duration, {int? leg, String? fixed}) =>
          {'id': id, 'durationMinutes': duration, 'fixedTime': fixed, 'leg': leg == null ? null : {'durationMinutes': leg}};
      final trip = {
        'id': 't-1',
        'days': [
          {
            'id': 'd-1', 'date': '2027-04-10', 'startTime': '09:00', 'start': null, 'end': null,
            'stops': [stop('A', 60), stop('B', 60, leg: 20), stop('C', 60, leg: 10, fixed: '12:00')],
          },
        ],
      };
      final late = applyOffline(trip, 'PUT', '/api/trips/t-1/days/d-1/delay', {'fromStopId': 'B', 'minutes': 40})!;
      final stops = ((late.trip['days'] as List).first as Map)['stops'] as List;
      expect([for (final s in stops) (s as Map)['arrivalMinute']], [540, 660, 730]);
      expect((stops[2] as Map)['lateMinutes'], 10);
      expect(((late.trip['days'] as List).first as Map)['delay'], {'fromStopId': 'B', 'minutes': 40});

      final onTime = applyOffline(late.trip, 'DELETE', '/api/trips/t-1/days/d-1/delay', null)!;
      final again = ((onTime.trip['days'] as List).first as Map)['stops'] as List;
      expect([for (final s in again) (s as Map)['arrivalMinute']], [540, 620, 720]);
      // Una tappa che non è della giornata non si può usare offline.
      expect(applyOffline(trip, 'PUT', '/api/trips/t-1/days/d-1/delay', {'fromStopId': 'X', 'minutes': 10}), isNull);
    });
  });

  group('schermata', () {
    testWidgets('durante il viaggio si apre su Oggi: tappa attuale, prossima, partenza e Naviga', (tester) async {
      final launcher = await _openToday(tester, FakeTripsRepository());

      expect(find.text('Siete qui'), findsOneWidget);
      expect(find.text('Colosseo'), findsWidgets);
      expect(find.byKey(const Key('today-next')), findsOneWidget);
      expect(find.text('Fori Imperiali'), findsWidgets);
      expect(find.text('Partite alle 10:30'), findsOneWidget);
      expect(find.text('tra 1 h'), findsOneWidget);

      await tester.ensureVisible(find.text('Naviga').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Naviga').first);
      await tester.pumpAndSettle();
      expect(launcher.targets, ['Fori Imperiali']);
      await unmountApp(tester);
    });

    testWidgets('"Siamo in ritardo" sposta gli orari per tutti, "Siamo in orario" li riporta', (tester) async {
      final trips = FakeTripsRepository();
      await _openToday(tester, trips);

      await tester.ensureVisible(find.byKey(const Key('today-late')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('today-late')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+20 min'));
      await tester.pumpAndSettle();
      // L'avviso sta in cima, sopra il riquadro della tappa attuale.
      await tester.drag(find.byKey(const Key('today-next')), const Offset(0, 800));
      await tester.pumpAndSettle();
      expect(find.text('In ritardo di 20 min'), findsOneWidget);
      expect(find.text('Partite alle 10:50'), findsOneWidget);
      expect((await trips.get('t-roma')).days.first.delay?.fromStopId, 's-2');

      // Nel programma l'avviso c'è anche nell'intestazione della giornata.
      await tester.tap(find.byTooltip('Programma'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-delay')), findsOneWidget);

      await tester.tap(find.byTooltip('Oggi'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Siamo in orario'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Siamo in orario'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today-delay')), findsNothing);
      expect(find.text('Partite alle 10:30'), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('"Partiamo adesso" fa partire dalla tappa in quel momento', (tester) async {
      final trips = FakeTripsRepository();
      // Le 10:35: il Colosseo finiva alle 10:30, il gruppo è ancora lì.
      await _openToday(tester, trips, now: DateTime.utc(2027, 4, 10, 8, 35));
      expect(find.text('arrivo alle 10:41'), findsOneWidget);
      final before = (await trips.get('t-roma')).days.first.stops[1];

      await tester.ensureVisible(find.text('Partiamo adesso'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partiamo adesso'));
      await tester.pumpAndSettle();
      final after = (await trips.get('t-roma')).days.first.stops[1];
      expect(after.arrivalMinute, 10 * 60 + 35 + before.leg!.durationMinutes);
      await unmountApp(tester);
    });

    testWidgets('chi può solo vedere ha le indicazioni ma non cambia il ritardo', (tester) async {
      await _openToday(tester, FakeTripsRepository(role: TripRole.viewer));

      expect(find.text('Naviga'), findsWidgets);
      expect(find.text('Partiamo adesso'), findsNothing);
      expect(find.byKey(const Key('today-late')), findsNothing);
      await unmountApp(tester);
    });

    testWidgets('prima o dopo il viaggio non c\'è "Oggi" e si apre il programma', (tester) async {
      await _openToday(tester, FakeTripsRepository(), now: DateTime.utc(2027, 3, 1, 9));

      expect(find.byTooltip('Oggi'), findsNothing);
      expect(find.text('Roma antica'), findsWidgets);
    });

    testWidgets('nell\'elenco il viaggio in corso è segnato', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: [
        tripClockProvider.overrideWithValue(() => DateTime(2027, 4, 11, 12)),
      ]);
      expect(find.byKey(const Key('trip-in-progress')), findsOneWidget);
    });
  });
}
