import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/places/presentation/place_visits.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/memory_models.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'fake_server.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

void main() {
  group('offline', () {
    Map<String, dynamic> trip() => tripJson()
      ..['members'] = [
        {'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'},
        {'userId': 'u-2', 'email': 'marco@example.com', 'displayName': 'Marco Rossi', 'role': 'Viewer'},
      ];
    String firstStop(Map<String, dynamic> json) => (stopsOf(json).first as Map)['id'] as String;

    test('"ci siamo stati" e voti di più persone, uno a testa', () {
      final json = trip();
      final stopId = firstStop(json);
      final base = '/api/trips/t-1/stops/$stopId';

      var edit = applyOffline(json, 'PUT', '$base/visit', null)!;
      expect(Trip.fromJson(edit.trip).days.first.stops.first.visit, isNotNull);

      edit = applyOffline(edit.trip, 'PUT', '$base/reviews/u-admin', {'rating': 5, 'comment': ' Stupendo '})!;
      edit = applyOffline(edit.trip, 'PUT', '$base/reviews/u-2', {'rating': 2})!;
      // Un secondo voto della stessa persona sostituisce il primo.
      edit = applyOffline(edit.trip, 'PUT', '$base/reviews/u-2', {'rating': 4, 'comment': 'Bello'})!;
      var model = Trip.fromJson(edit.trip);
      expect([for (final r in model.reviewsOf(stopId)) (r.user.displayName, r.rating, r.comment)], [('Giulia Bianchi', 5, 'Stupendo'), ('Marco Rossi', 4, 'Bello')]);
      expect((model.ratingOf(stopId)!.average, model.ratingOf(stopId)!.count), (4.5, 2));
      // Voti fuori scala: decide il server.
      expect(applyOffline(edit.trip, 'PUT', '$base/reviews/u-2', {'rating': 6}), isNull);

      edit = applyOffline(edit.trip, 'DELETE', '$base/reviews/u-admin', null)!;
      edit = applyOffline(edit.trip, 'DELETE', '$base/visit', null)!;
      model = Trip.fromJson(edit.trip);
      expect((model.reviewsOf(stopId).single.user.userId, model.days.first.stops.first.visit), ('u-2', null));
    });

    test('diario: voci nuove (una sola anche se reinviata), modificate ed eliminate', () {
      const path = '/api/trips/t-1/diary';
      final entry = {'id': 'e-1', 'dayId': 'd-1', 'userId': 'u-2', 'text': ' Cena ottima '};
      var edit = applyOffline(trip(), 'POST', path, entry)!;
      edit = applyOffline(edit.trip, 'POST', path, entry)!;
      expect(edit.label, 'Nuova voce del diario');
      var model = Trip.fromJson(edit.trip);
      expect([for (final e in model.diaryOf('d-1')) (e.author.firstName, e.text)], [('Marco', 'Cena ottima')]);
      // Una giornata che non c'è si lascia al server.
      expect(applyOffline(edit.trip, 'POST', path, {...entry, 'id': 'e-2', 'dayId': 'd-x'}), isNull);

      edit = applyOffline(edit.trip, 'PUT', '$path/e-1', {'text': 'Cena ottima, carbonara da rifare'})!;
      expect(Trip.fromJson(edit.trip).diary.single.text, 'Cena ottima, carbonara da rifare');
      edit = applyOffline(edit.trip, 'DELETE', '$path/e-1', null)!;
      model = Trip.fromJson(edit.trip);
      expect(model.diary, isEmpty);
    });
  });

  test('luoghi: voti e ultimo viaggio in cui ci si è stati', () {
    expect(placeVisitsLabel(samplePlaceVisits['p-colosseo']), '4,5 su 5 · 2 voti · Ci siete stati: apr 2027, Roma in primavera e un altro viaggio');
    expect(placeVisitsLabel(samplePlaceVisits['p-pantheon']), 'Ci siete stati: apr 2027, Roma in primavera');
    expect(placeVisitsLabel(const PlaceVisits(placeId: 'p-x')), isNull);
  });

  test('pagina ricordo: "Diario e voti" è spento di base', () {
    expect(const MemoryOptions().includeDiary, isFalse);
    expect(MemoryOptions.fromJson(const {}).includeDiary, isFalse);
    expect(const MemoryOptions(includeDiary: true).toJson()['includeDiary'], isTrue);
  });

  group('schermate', () {
    Future<void> openTrip(WidgetTester tester, FakeTripsRepository trips) async {
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
    }

    Future<void> openReviews(WidgetTester tester, {int stop = 0}) async {
      await tester.tap(find.byTooltip('Azioni sulla tappa').at(stop));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voti e commenti'));
      await tester.pumpAndSettle();
    }

    testWidgets('chi modifica segna "ci siamo stati" e vota; la tappa mostra spunta e media', (tester) async {
      final trips = FakeTripsRepository();
      await openTrip(tester, trips);
      await openReviews(tester);

      await tester.tap(find.byKey(const Key('stop-visited')));
      await tester.pumpAndSettle();
      expect(trips.visits.keys, ['s-1']);

      // Senza stelle non si salva.
      await tester.tap(find.byKey(const Key('review-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scegli da 1 a 5 stelle.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('review-star-4')));
      await tester.enterText(find.byKey(const Key('review-comment')), 'Arena da brividi');
      await tester.tap(find.byKey(const Key('review-save')));
      await tester.pumpAndSettle();
      expect([for (final r in trips.reviews) (r.userId, r.rating, r.comment)], [('u-admin', 4, 'Arena da brividi')]);
      expect(find.text('Giulia Bianchi'), findsOneWidget);

      await tester.tap(find.byTooltip('Chiudi'));
      await tester.pumpAndSettle();
      expect(find.text('Ci siamo stati'), findsOneWidget);
      expect(find.text('4,0 (1)'), findsOneWidget);
    });

    testWidgets('in sola lettura si vota ma non si segna "ci siamo stati"', (tester) async {
      final trips = FakeTripsRepository(withDiary: true, role: TripRole.viewer);
      await openTrip(tester, trips);
      await openReviews(tester);

      expect(find.byKey(const Key('stop-visited')), findsNothing);
      // Il voto già dato si ritrova e si può togliere; si vedono quelli degli altri con il nome.
      expect(find.text('Marco Rossi'), findsOneWidget);
      expect(find.text('Tanta coda anche con il biglietto.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review-remove')));
      await tester.pumpAndSettle();
      expect([for (final r in trips.reviews.where((r) => r.stopId == 's-1')) r.userId], ['u-2']);
    });

    testWidgets('diario: ognuno scrive, cambia ed elimina solo le proprie voci', (tester) async {
      final trips = FakeTripsRepository(withDiary: true)..diaryClock = DateTime(2027, 4, 10, 23);
      await openTrip(tester, trips);
      await tester.scrollUntilVisible(find.byKey(const Key('day-diary')), 200, scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      expect(find.text('Gelato da Giolitti dopo il Pantheon: promosso.'), findsOneWidget);
      expect(find.text('Marco · 18:40'), findsOneWidget);
      // Solo la voce di Giulia ha il menu.
      expect(find.byTooltip('Azioni sulla voce'), findsOneWidget);

      await tester.tap(find.byKey(const Key('diary-write')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('diary-text')), 'Tramonto dal Pincio');
      await tester.tap(find.byKey(const Key('diary-save')));
      await tester.pumpAndSettle();
      expect(trips.diary.last.text, 'Tramonto dal Pincio');
      expect(trips.diary.last.userId, 'u-admin');

      await tester.scrollUntilVisible(find.text('Tramonto dal Pincio'), 200, scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first);
      await tester.tap(find.byTooltip('Azioni sulla voce').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Elimina la voce'));
      await tester.pumpAndSettle();
      expect([for (final e in trips.diary) e.id], ['e-1', 'e-2']);
    });

    testWidgets('Oggi: "Ci siamo stati" sulla tappa in cui si è', (tester) async {
      final trips = FakeTripsRepository();
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips,
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 10, 8, 5))]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('today-visited')));
      await tester.pumpAndSettle();
      expect(trips.visits.keys, ['s-1']);
      expect(find.text('Togli “ci siamo stati”'), findsOneWidget);
      await unmountApp(tester);
    });
  });
}
