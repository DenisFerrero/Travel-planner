import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/features/auth/application/auth_controller.dart';
import 'package:travel_planner/features/incoming/incoming_controller.dart';
import 'package:travel_planner/features/incoming/incoming_platform.dart';
import 'package:travel_planner/features/incoming/incoming_sheets.dart';
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';
import 'package:travel_planner/main.dart';

import 'boarding_pass_test.dart' show bcbp, flightPass, pkpass;
import 'fakes_trips.dart';
import 'helpers.dart';

/// Condivisione finta: quello che le altre app hanno mandato, in coda.
class FakeIncomingPlatform implements IncomingPlatform {
  FakeIncomingPlatform([IncomingShare? share]) : waiting = [?share];

  final List<IncomingShare> waiting;
  var discards = 0;
  void Function()? handler;

  void send(IncomingShare share) {
    waiting.add(share);
    handler?.call();
  }

  @override
  Future<IncomingShare?> take() async => waiting.isEmpty ? null : waiting.removeAt(0);

  @override
  Future<void> discard() async {
    discards++;
    waiting.clear();
  }

  @override
  void onIncoming(void Function() handler) => this.handler = handler;
}

/// Oggi: il 10 aprile 2027, primo giorno del viaggio d'esempio.
List<Override> incomingOverrides(IncomingPlatform platform) => [
      incomingSupportedProvider.overrideWithValue(true),
      incomingPlatformProvider.overrideWithValue(platform),
      tripClockProvider.overrideWithValue(() => DateTime(2027, 4, 10, 9)),
    ];

IncomingShare fileShare(String name, [List<int>? bytes]) => IncomingShare(file: (name: name, bytes: bytes ?? [1, 2, 3]));

/// Volo del 12 aprile (giorno 102 dell'anno) con l'ora, senza l'arrivo.
Uint8List samplePass({String number = '841', String from = 'FCO', String to = 'LIS'}) =>
    pkpass(flightPass(barcode: bcbp([('X7K2PQ', from, to, 'TP', number, 102, '14C')]), relevantDate: '2027-04-12T18:10+02:00')..['organizationName'] = 'TAP Air Portugal');

class FakePassPlatform extends DocumentsPlatform {
  FakePassPlatform(this.file);

  final PickedFile file;

  @override
  Future<PickedFile?> pickPass() async => file;

  @override
  Future<PickedFile?> pick() async => file;
}

/// Apre "Nuovo spostamento" e sceglie la carta d'imbarco [file].
Future<void> openPassFromEditor(WidgetTester tester, FakeTripsRepository trips, List<int> file, {Size size = desktopSize, Brightness brightness = Brightness.light}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, brightness: brightness,
      overrides: [documentsPlatformProvider.overrideWithValue(FakePassPlatform((name: 'carta.pkpass', bytes: file)))]);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Spostamenti').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('journey-add')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('journey-pass-open')));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
  await tester.scrollUntilVisible(finder, 120, scrollable: find.descendant(of: find.byKey(const Key('boarding-pass-sheet')), matching: list).first);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  final pass = find.byKey(const Key('boarding-pass-sheet'));
  final place = find.byKey(const Key('shared-place-sheet'));

  Future<void> pump(WidgetTester tester, FakeIncomingPlatform platform, {FakeTripsRepository? trips, FakePlacesRepository? places, FakeTokenStorage? storage, FakeLoginBrowser? loginBrowser}) =>
      pumpApp(tester, size: mobileSize, storage: storage ?? FakeTokenStorage('refresh'), trips: trips, places: places, loginBrowser: loginBrowser, overrides: incomingOverrides(platform));

  group('carta d’imbarco', () {
    testWidgets('nuovo spostamento: senza l’arrivo resta da completare, con la partenza nelle note', (tester) async {
      final trips = FakeTripsRepository();
      await openPassFromEditor(tester, trips, samplePass());
      expect(pass, findsOneWidget);
      expect(find.text('FCO'), findsOneWidget);
      expect(find.textContaining('potrebbe essere quella dell’imbarco'), findsOneWidget);
      expect(find.textContaining('non dice quando si arriva'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pass-save')));
      await tester.pumpAndSettle();
      expect(pass, findsNothing);
      final leg = trips.journeys.single.legs.single.$2;
      expect((leg.number, leg.bookingCode, leg.seats, leg.departureTime, leg.needsTimes), ('TP 841', 'X7K2PQ', '14C', null, true));
      expect(leg.notes, contains('18:10'));
      expect(trips.uploads, isEmpty);
      // L'editor passa allo spostamento creato.
      expect(find.byKey(ValueKey('leg-card-${trips.journeys.single.legs.single.$1}')), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('propone il biglietto con lo stesso numero; i dati diversi cambiano solo se lo si chiede; il file va nei documenti', (tester) async {
      final trips = FakeTripsRepository(withJourneys: true);
      await openPassFromEditor(tester, trips, pkpass(flightPass(
        barcode: bcbp([('NUOVO1', 'FCO', 'LIS', 'TP', '841', 102, '14C')]),
      )));
      expect(find.textContaining('Completa Volo TP 841'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('pass-replace')));
      await tapVisible(tester, find.byKey(const Key('pass-attach')));
      await tester.tap(find.byKey(const Key('pass-save')));
      await tester.pumpAndSettle();
      expect(pass, findsNothing);
      final (id, draft, base) = trips.legUpdates.single;
      expect((id, draft.bookingCode, draft.departureTime, base != null), ('jl-5', 'NUOVO1', sampleFlight.departureTime, true));
      expect(draft.seats, contains('14C'));
      expect(trips.uploads.keys, ['carta.pkpass']);
      expect(trips.attachments.last.journeyLegId, 'jl-5');
      await unmountApp(tester);
    });

    testWidgets('si aggiunge a uno spostamento, prima del biglietto che parte dopo', (tester) async {
      final trips = FakeTripsRepository(withJourneys: true);
      await openPassFromEditor(tester, trips, samplePass(number: '99', from: 'TRN', to: 'FCO'));
      await tapVisible(tester, find.byKey(const Key('pass-target')));
      await tester.tap(find.textContaining('Aggiungi a').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pass-save')));
      await tester.pumpAndSettle();
      expect(trips.journeys, hasLength(2));
      expect([for (final (_, l) in trips.journeys.last.legs) l.number], contains('TP 99'));
      await unmountApp(tester);
    });

    testWidgets('un file che non è una carta d’imbarco si dice, senza aprire il foglio', (tester) async {
      await openPassFromEditor(tester, FakeTripsRepository(), [1, 2, 3]);
      expect(pass, findsNothing);
      expect(find.textContaining('Il file non si legge'), findsOneWidget);
      await unmountApp(tester);
    });
  });

  group('condivisione da un’altra app', () {
    testWidgets('carta d’imbarco senza estensione, app chiusa: si sceglie il viaggio e si apre il foglio', (tester) async {
      final trips = FakeTripsRepository();
      await pump(tester, FakeIncomingPlatform(fileShare('file', samplePass())), trips: trips);
      expect(find.byKey(const Key('incoming-trip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('incoming-continue')));
      await tester.pumpAndSettle();
      expect(pass, findsOneWidget);
      await tester.tap(find.byKey(const Key('pass-save')));
      await tester.pumpAndSettle();
      expect(trips.journeys, hasLength(1));
      await unmountApp(tester);
    });

    testWidgets('un PDF va tra i documenti, con l’app già aperta', (tester) async {
      final trips = FakeTripsRepository();
      final platform = FakeIncomingPlatform();
      await pump(tester, platform, trips: trips);
      expect(find.byKey(const Key('incoming-trip')), findsNothing);
      platform.send(fileShare('hotel.pdf'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('incoming-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-attachment')));
      await tester.pumpAndSettle();
      expect(trips.uploads.keys, ['hotel.pdf']);
      expect(find.text('hotel.pdf'), findsOneWidget);
      await unmountApp(tester);
    });

    testWidgets('file non ammesso, troppo grande o illeggibile: un messaggio', (tester) async {
      final platform = FakeIncomingPlatform();
      await pump(tester, platform);
      for (final (share, text) in [
        (fileShare('programma.exe'), 'Da un’altra app si aggiungono'),
        (const IncomingShare(error: IncomingError.tooLarge, name: 'video.pdf'), '“video.pdf” supera 20 MB'),
        (const IncomingShare(error: IncomingError.unreadable), 'Il file condiviso non si legge'),
        (const IncomingShare(text: ' '), 'Da un’altra app si aggiungono'),
      ]) {
        platform.send(share);
        await tester.pumpAndSettle();
        expect(find.textContaining(text), findsOneWidget);
      }
      await unmountApp(tester);
    });

    testWidgets('senza accesso aspetta; uscendo si butta', (tester) async {
      final platform = FakeIncomingPlatform(const IncomingShare(text: 'https://maps.app.goo.gl/abc'));
      await pump(tester, platform, storage: FakeTokenStorage(), loginBrowser: FakeLoginBrowser(back: Uri.parse('travelplanner://auth?login_code=424242')));
      expect(place, findsNothing);
      expect((platform.waiting.length, platform.discards), (1, 0));

      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      expect(place, findsOneWidget);

      final container = ProviderScope.containerOf(tester.element(find.byType(TravelPlannerApp)));
      await tester.tap(find.byTooltip('Chiudi'));
      await tester.pumpAndSettle();
      await inFakeTime(tester, () => container.read(authControllerProvider.notifier).logout());
      await tester.pumpAndSettle();
      expect(platform.discards, 1);
      await unmountApp(tester);
    });
  });

  group('luogo da un link', () {
    testWidgets('il punto del link si salva con il suo nome nei propri luoghi', (tester) async {
      final places = FakePlacesRepository();
      await pump(tester, FakeIncomingPlatform(const IncomingShare(text: 'https://maps.app.goo.gl/abc')), places: places);
      expect(places.sharedTexts, ['https://maps.app.goo.gl/abc']);
      await tester.tap(find.byKey(const Key('shared-save')));
      await tester.pumpAndSettle();
      expect((places.places.last.name, places.places.last.latitude), ('Trattoria da Enzo', 41.888));
      expect(place, findsNothing);
      await unmountApp(tester);
    });

    testWidgets('senza posizione si sceglie tra i risultati, e si aggiunge a una giornata', (tester) async {
      final trips = FakeTripsRepository();
      final places = FakePlacesRepository()..shared = const SharedPlace(name: 'Fontana', query: 'Fontana, Roma');
      await pump(tester, FakeIncomingPlatform(const IncomingShare(text: 'Fontana')), trips: trips, places: places);
      await tester.tap(find.byKey(const Key('shared-save')));
      await tester.pumpAndSettle();
      expect(find.text('Scegli il luogo da salvare.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shared-result-0')));
      await tester.tap(find.byKey(const Key('shared-trip')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Roma in primavera').last);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('shared-save'))).onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('shared-day-t-roma-3')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('12 apr').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shared-save')));
      await tester.pumpAndSettle();
      expect(places.places.last.name, 'Fontana di Trevi');
      // Il viaggio finto non conosce i luoghi nuovi e gli dà un nome suo: conta che la tappa sia nella giornata scelta.
      expect((await trips.get('t-roma')).days.last.stops, hasLength(1));
      await unmountApp(tester);
    });

    testWidgets('link senza un luogo: il motivo, e si cerca a mano', (tester) async {
      final places = FakePlacesRepository()..sharedError = ApiException('In questo link non c’è un luogo riconoscibile: cercalo per nome.', statusCode: 400);
      await pump(tester, FakeIncomingPlatform(const IncomingShare(text: 'https://example.com')), places: places);
      expect(find.textContaining('non c’è un luogo riconoscibile'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('shared-search')), 'Trevi');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shared-result-0')), findsOneWidget);
      await unmountApp(tester);
    });
  });

  test('viaggi in cui aggiungere: solo quelli modificabili, prima quello in corso e i prossimi', () {
    TripSummary trip(String id, int start, int end, [TripRole role = TripRole.editor]) =>
        TripSummary(id: id, name: id, startDate: DateTime(2027, 4, start), endDate: DateTime(2027, 4, end), role: role, memberCount: 1, stopCount: 0);
    final list = editableTrips([trip('dopo', 20, 22), trip('finito', 1, 3), trip('finito-ieri', 5, 9), trip('altri', 10, 12, TripRole.viewer), trip('ora', 9, 11)], DateTime(2027, 4, 10));
    expect([for (final t in list) t.id], ['ora', 'dopo', 'finito-ieri', 'finito']);
  });
}
