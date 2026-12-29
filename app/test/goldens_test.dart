@Tags(['golden'])
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:travel_planner/core/server/server_controller.dart';
import 'package:travel_planner/features/home/home_place.dart';
import 'package:travel_planner/features/incoming/incoming_platform.dart';
import 'package:travel_planner/features/notifications/application/device_notifications.dart';
import 'package:travel_planner/features/notifications/application/push_notifications.dart';
import 'package:travel_planner/features/notifications/device/device_state.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/application/budget.dart';
import 'package:travel_planner/core/map/regions.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/core/offline/offline_interceptor.dart';
import 'package:travel_planner/main.dart';

import 'package:travel_planner/features/trips/data/trip_realtime.dart';
import 'package:travel_planner/features/trips/receipts/receipt_camera.dart';

import 'fakes_notifications.dart';
import 'fake_realtime.dart';
import 'offline_map_test.dart' show basemap, offlineMapOverrides, openOfflineMap;
import 'fakes_trips.dart';
import 'nearby_test.dart' show openNearbyFromToday;
import 'helpers.dart';
import 'history_test.dart' show openHistory;
import 'incoming_test.dart' show FakeIncomingPlatform, fileShare, incomingOverrides, openPassFromEditor, samplePass;
import 'journey_comforts_test.dart' show tripWithParking;
import 'journey_day_test.dart' show tripDayOfTravel;
import 'package:travel_planner/features/home/travel_documents.dart';
import 'receipt_photo_test.dart' show FakeReceiptCamera, receiptPhoto;
import 'weather_test.dart' show sampleForecast;
import 'photos_test.dart' show FakePhotosPlatform, sampleAlbum;
import 'places_import_test.dart' show openImport;
import 'system_status_test.dart' show openStatus, scrollTo;
import 'trip_budget_test.dart' show sampleBudget;
import 'trip_planning_test.dart' show scrollDayTo;
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/trips/presentation/photos_view.dart';
import 'device_notifications_test.dart' show FakeBackgroundSession, FakeLocalNotifications, FakePushApi, FakePushDevice, FakeScheduler;

/// flutter_test disegna le ombre come bordi pieni: nei riferimenti grafici le vogliamo come le vede l'utente.
void goldenTest(String description, Future<void> Function(WidgetTester tester) body) => testWidgets(description, (tester) async {
      debugDisableShadows = false;
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    });

/// Miniatura di uno scontrino (carta con righe di testo) per i riferimenti grafici, già nella cache delle immagini.
Future<ReceiptPhoto> receiptWithPhoto(WidgetTester tester) async {
  final bytes = (await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawColor(const Color(0xFF9AA5A1), BlendMode.src);
    canvas.drawRect(const Rect.fromLTWH(14, 6, 92, 148), Paint()..color = const Color(0xFFFBFAF6));
    final ink = Paint()..color = const Color(0xFF6B6B6B);
    canvas.drawRect(const Rect.fromLTWH(28, 16, 64, 7), ink);
    for (var i = 0; i < 11; i++) {
      final y = 34.0 + i * 9;
      canvas.drawRect(Rect.fromLTWH(22, y, i == 9 ? 46 : 36 + (i * 7) % 20, 3), ink);
      canvas.drawRect(Rect.fromLTWH(i == 9 ? 76 : 82, y, i == 9 ? 22 : 16, 3), ink);
    }
    final image = await recorder.endRecording().toImage(120, 160);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }))!;
  final receipt = receiptPhoto(bytes);
  await tester.runAsync(() => precacheImage(MemoryImage(bytes), tester.element(find.byType(TravelPlannerApp))));
  return receipt;
}

/// Miniature delle foto di prova: cielo, prato e pietra in tinte diverse, così la galleria si legge.
Future<Map<String, Uint8List>> photoTiles(WidgetTester tester) async {
  const palette = [
    (Color(0xFFF2B134), Color(0xFF8C5E14)),
    (Color(0xFF9CC3D5), Color(0xFFC9A27E)),
    (Color(0xFF7FB2C9), Color(0xFFB98B5E)),
    (Color(0xFFA9C7DA), Color(0xFF6E8F5A)),
    (Color(0xFFE7B07A), Color(0xFF4F6E52)),
    (Color(0xFF8FB6CF), Color(0xFF2F7F8A)),
  ];
  final result = <String, Uint8List>{};
  for (final (i, photo) in sampleAlbum.photos.indexed) {
    final bytes = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final (sky, ground) = palette[i % palette.length];
      final canvas = Canvas(recorder)..drawColor(sky, BlendMode.src);
      canvas.drawRect(Rect.fromLTWH(0, 70.0 + i * 6, 160, 120), Paint()..color = ground);
      canvas.drawCircle(Offset(40.0 + i * 15, 40), 14, Paint()..color = const Color(0xFFFBFAF6).withValues(alpha: 0.85));
      final image = await recorder.endRecording().toImage(160, 160);
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    }))!;
    result[photo.thumbnailUrl] = bytes;
    await tester.runAsync(() => precacheImage(MemoryImage(bytes), tester.element(find.byType(TravelPlannerApp))));
  }
  return result;
}

/// App Android con il server [address] (null = ancora da scegliere).
List<Override> serverOverrides(String? address) => [
      serverChoiceSupportedProvider.overrideWithValue(true),
      startupServerProvider.overrideWithValue(address),
    ];

/// Riferimenti grafici per desktop e mobile. Rigenerarli con `flutter test --update-goldens test/goldens_test.dart`.
void main() {
  setUpAll(loadAppFonts);

  const sizes = {'desktop': desktopSize, 'mobile': mobileSize};

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    goldenTest('login - $name', (tester) async {
      await pumpApp(tester, size: size);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/login_$name.png'));
    });

    // App Android: il server si sceglie al primo avvio e si cambia da accesso e account.
    goldenTest('scelta del server - $name', (tester) async {
      await pumpApp(tester, size: size, overrides: serverOverrides(null));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/server_$name.png'));
    });

    goldenTest('login con il server scelto, cambio con errore - $name', (tester) async {
      await pumpApp(tester, size: size, overrides: serverOverrides('https://viaggi.example.com'));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/login_server_$name.png'));
      await tester.ensureVisible(find.byKey(const Key('login-server')));
      await tester.tap(find.byKey(const Key('login-server')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('server-address')), 'http://altro.example.com');
      await tester.tap(find.byKey(const Key('server-submit')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/server_change_error_$name.png'));
    });

    goldenTest('scelta del server scura - $name', (tester) async {
      await pumpApp(tester, size: size, overrides: serverOverrides(null), brightness: Brightness.dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_server_$name.png'));
    });

    goldenTest('login con errore - $name', (tester) async {
      await pumpApp(tester, size: size, loginBrowser: FakeLoginBrowser(back: Uri.parse('travelplanner://auth?login_error=unauthorized')));
      await tester.tap(find.byKey(const Key('login-button')));
      await tester.pumpAndSettle();

      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/login_error_$name.png'));
    });

    goldenTest('viaggi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trips_$name.png'));
    });

    goldenTest('viaggi vuoto - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(empty: true));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trips_empty_$name.png'));
    });

    goldenTest('nuovo viaggio - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.byTooltip('Nuovo viaggio').evaluate().isNotEmpty ? find.byTooltip('Nuovo viaggio') : find.text('Nuovo viaggio'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('trip-name-field')), 'Weekend a Torino');
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_form_$name.png'));
    });

    goldenTest('giornata - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_$name.png'));
    });

    goldenTest('giornata con hotel - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_hotel_$name.png'));
    });

    goldenTest('giornata con altri collegati - $name', (tester) async {
      final realtime = FakeTripRealtime(viewers: const [
        Viewer(userId: 'u-admin', displayName: 'Giulia Bianchi', dayId: 'd-1'),
        Viewer(userId: 'u-2', displayName: 'Marco Rossi', dayId: 'd-2'),
      ]);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), realtime: realtime);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_live_$name.png'));
    });

    goldenTest('giornata offline - $name', (tester) async {
      final offline = memoryOfflineStore();
      final today = DateTime.now();
      await inFakeTime(tester, () => offline.write(tripCacheKey('t-roma'), {'id': 't-roma'}, at: DateTime(today.year, today.month, today.day, 14, 32)));
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), offline: offline, serverProbe: () async => false);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(TravelPlannerApp))).read(connectivityProvider.notifier).reportOffline();
      // Due modifiche fatte da offline, in attesa della rete.
      await inFakeTime(tester, () async {
        for (final stop in ['Colosseo', 'Fori Imperiali']) {
          await offline.enqueue(tripId: 't-roma', method: 'PUT', path: '/api/trips/t-roma/stops/x', body: {}, label: 'Modifica della tappa “$stop”');
        }
      });
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_offline_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('viaggi disponibili offline - $name', (tester) async {
      final offline = memoryOfflineStore();
      await inFakeTime(tester, () => offline.write(tripCacheKey('t-roma'), {'id': 't-roma'}));
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), offline: offline);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trips_offline_$name.png'));
    });

    goldenTest('pernottamenti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      if (size == desktopSize) {
        await tester.tap(find.text('Gestisci'));
      } else {
        await tester.tap(find.byTooltip('Altre azioni'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pernottamenti'));
      }
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/lodgings_$name.png'));
    });

    goldenTest('spostamenti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journeys_$name.png'));
    });

    goldenTest('giornata dopo un treno - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_journey_arrival_$name.png'));
    });

    goldenTest('giornata che finisce con un volo - $name', (tester) async {
      final trips = FakeTripsRepository(withHotel: true, withJourneys: true);
      // Una tappa lunga nel pomeriggio: si arriva in hotel dopo l'ora del taxi per l'aeroporto.
      final added = (await trips.addStopFromPlace('t-roma', 'd-3', 'p-vaticani')).days.last.stops.single;
      await trips.updateStop('t-roma', added.id, name: added.name, durationMinutes: 420);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '12' : 'lun 12 apr'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-block-toggle-j-2')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('journey-block-j-2')), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_journey_departure_$name.png'));
    });

    goldenTest('modifica spostamento - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-2')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_editor_$name.png'));
    });

    goldenTest('tratta - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true),
          home: FakeHomeRepository(const HomePlace(name: 'Via Garibaldi 10', latitude: 45.07, longitude: 7.68)));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-step-jl-5')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_leg_$name.png'));
    });

    Future<void> openParkingEditor(WidgetTester tester, String journeyId, {Brightness brightness = Brightness.light}) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: tripWithParking(pickup: true, photo: true), brightness: brightness);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('journey-tile-$journeyId')));
      await tester.pumpAndSettle();
    }

    goldenTest('sosta al parcheggio - $name', (tester) async {
      await openParkingEditor(tester, 'j-out');
      await tester.tap(find.byKey(const ValueKey('journey-step-jl-park')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('parked-car-photo')), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_leg_parking_$name.png'));
    });

    goldenTest('ritiro dell\'auto - $name', (tester) async {
      await openParkingEditor(tester, 'j-back');
      await tester.tap(find.byKey(const ValueKey('journey-step-jl-pick')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('parked-car-jl-park')), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_leg_pickup_$name.png'));
    });

    goldenTest('crea il ritorno - $name', (tester) async {
      await openParkingEditor(tester, 'j-out');
      await tester.ensureVisible(find.byKey(const Key('journey-reverse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-reverse')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_reverse_$name.png'));
    });

    goldenTest('nuovo spostamento - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_new_$name.png'));
    });

    Future<void> openWizard(WidgetTester tester, {Brightness brightness = Brightness.light, bool next = true}) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true), brightness: brightness,
          home: FakeHomeRepository(const HomePlace(name: 'Via Garibaldi 10', latitude: 45.07, longitude: 7.68)));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-template-carParkingFlight')));
      await tester.pumpAndSettle();
      for (final (key, place) in [('wizard-from', 'Colosseo'), ('wizard-to', 'Terrazza del Pincio')]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(place).last);
        await tester.pumpAndSettle();
      }
      if (!next) return;
      await tester.tap(find.byKey(const Key('wizard-next')));
      await tester.pumpAndSettle();
    }

    goldenTest('carta d’imbarco, spostamento nuovo - $name', (tester) async {
      await openPassFromEditor(tester, FakeTripsRepository(withHotel: true), samplePass(), size: size);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/boarding_pass_$name.png'));
    });

    goldenTest('carta d’imbarco, biglietto già nel viaggio - $name', (tester) async {
      await openPassFromEditor(tester, FakeTripsRepository(withHotel: true, withJourneys: true), samplePass(), size: size);
      await tester.drag(find.byKey(const Key('pass-0-number')), const Offset(0, -500));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/boarding_pass_existing_$name.png'));
    });

    goldenTest('condivisione: scelta del viaggio - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), overrides: incomingOverrides(FakeIncomingPlatform(fileShare('hotel.pdf'))));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/incoming_trip_$name.png'));
    });

    goldenTest('condivisione: luogo da un link - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'),
          overrides: incomingOverrides(FakeIncomingPlatform(const IncomingShare(text: 'https://maps.app.goo.gl/abc'))));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/shared_place_$name.png'));
    });

    goldenTest('procedura del nuovo spostamento - $name', (tester) async {
      await openWizard(tester);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_wizard_$name.png'));
    });

    goldenTest('procedura del nuovo spostamento, orari del biglietto - $name', (tester) async {
      await openWizard(tester, next: false);
      await tester.tap(find.byKey(const Key('wizard-departure-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('wizard-number')), 'AZ 610');
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_wizard_times_$name.png'));
    });

    goldenTest('anticipi degli spostamenti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('journey-defaults')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journey_defaults_$name.png'));
    });

    goldenTest('conti chiusi - $name', (tester) async {
      final trips = FakeTripsRepository(withBudget: true);
      for (final s in BudgetSummary.of(await trips.get('t-roma')).settlements) {
        await trips.createExpense('t-roma', ExpenseDraft(
          description: 'Rimborso', category: ExpenseCategory.settlement, amountCents: s.cents, currency: 'EUR',
          paidByUserId: s.from.userId, splitBetween: [s.to.userId],
        ));
      }
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Conti chiusi'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_closed_$name.png'));
    });

    goldenTest('meteo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(forecast: sampleForecast));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '11' : 'dom 11 apr'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/weather_$name.png'));
    });

    goldenTest('pioggia e giornate vicine - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(forecast: sampleForecast));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '11' : 'dom 11 apr'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('day-rain-options')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/rain_$name.png'));
    });

    goldenTest('duplica viaggio - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Duplica'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/copy_trip_$name.png'));
    });

    goldenTest('copia giornata - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Copia la giornata'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/copy_day_$name.png'));
    });

    goldenTest('foto - $name', (tester) async {
      final platform = FakePhotosPlatform();
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(album: sampleAlbum),
          overrides: [photosPlatformProvider.overrideWithValue(platform)]);
      platform.images.addAll(await photoTiles(tester));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Foto'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/photos_$name.png'));
    });

    goldenTest('foto per persona - $name', (tester) async {
      final platform = FakePhotosPlatform();
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(album: sampleAlbum)..photosByPerson = true,
          overrides: [photosPlatformProvider.overrideWithValue(platform)]);
      platform.images.addAll(await photoTiles(tester));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Foto'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/photos_by_person_$name.png'));
    });

    goldenTest('mappa delle foto - $name', (tester) async {
      final platform = FakePhotosPlatform();
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(album: sampleAlbum),
          overrides: [photosPlatformProvider.overrideWithValue(platform)]);
      platform.images.addAll(await photoTiles(tester));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Foto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mappa').evaluate().isEmpty ? find.text('Mappa') : find.byTooltip('Mappa'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/photos_map_$name.png'));
    });

    goldenTest('spese - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'),
          trips: FakeTripsRepository(withHotel: true, withBudget: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_$name.png'));
    });

    goldenTest('spese a viaggio finito - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withBudget: true),
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 20, 10))]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      // In basso, con i rimborsi da fare sopra.
      await Scrollable.ensureVisible(tester.element(find.byKey(const Key('debt-reminders'))), alignment: 0.8);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_reminders_$name.png'));
    });

    goldenTest('spese con budget previsto - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withBudget: true, budget: sampleBudget));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('budget-plan')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_plan_$name.png'));
    });

    goldenTest('budget previsto da modificare - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withBudget: true, budget: sampleBudget));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('edit-budget')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-budget')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_plan_dialog_$name.png'));
    });

    goldenTest('liste da fare - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withChecklist: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/checklist_$name.png'));
    });

    goldenTest('liste bagagli - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withChecklist: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();
      // Su schermi larghi le due liste sono già affiancate: si apre il dettaglio di una voce.
      if (find.byKey(const Key('checklist-kind')).evaluate().isNotEmpty) {
        await tester.tap(find.text('Bagagli'));
      } else {
        await tester.tap(find.text('Documento d’identità'));
      }
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/checklist_packing_$name.png'));
    });

    goldenTest('usa una lista modello - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withChecklist: true),
          templates: FakeChecklistTemplatesRepository(sample: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('templates-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usa una lista modello'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/template_use_$name.png'));
    });

    goldenTest('salva come lista modello - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withChecklist: true),
          templates: FakeChecklistTemplatesRepository(sample: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Liste'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('templates-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salva come lista modello'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/template_save_$name.png'));
    });

    goldenTest('liste modello - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), templates: FakeChecklistTemplatesRepository(sample: true));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/templates_$name.png'));
    });

    goldenTest('modifica lista modello - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), templates: FakeChecklistTemplatesRepository(sample: true));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Montagna'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/template_editor_$name.png'));
    });

    goldenTest('proposte - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withProposals: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Proposte'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/proposals_$name.png'));
    });

    goldenTest('proposta da chiudere - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withProposals: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Proposte'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('close-proposal-pr-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close-proposal-pr-1')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/proposal_close_$name.png'));
    });

    goldenTest('nuova proposta - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Proposte'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-proposal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('proposal-question')), 'Dove ceniamo sabato sera?');
      await tester.enterText(find.byKey(const Key('proposal-option-0')), 'Da Enzo al 29');
      await tester.enterText(find.byKey(const Key('proposal-option-1')), 'Roscioli');
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/proposal_new_$name.png'));
    });

    goldenTest('mappa offline da scaricare - $name', (tester) async {
      await pumpApp(tester,
          size: size,
          storage: FakeTokenStorage('refresh'),
          trips: FakeTripsRepository(withHotel: true, basemapConfig: basemap),
          overrides: await offlineMapOverrides(tester));
      await openOfflineMap(tester);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/offline_map_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('mappa offline scaricata - $name', (tester) async {
      await pumpApp(tester,
          size: size,
          storage: FakeTokenStorage('refresh'),
          trips: FakeTripsRepository(withHotel: true, basemapConfig: basemap),
          overrides: await offlineMapOverrides(tester));
      await openOfflineMap(tester);
      await tester.tap(find.text('Scarica'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/offline_map_saved_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('spese vuoto - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_empty_$name.png'));
    });

    goldenTest('nuova spesa in altra valuta - $name', (tester) async {
      // Il cambio arriva da solo, quello BCE del giorno lavorativo prima.
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'),
          trips: FakeTripsRepository(withBudget: true)..exchangeRateDate = DateTime(2027, 4, 9));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-description')), 'Cioccolata svizzera');
      await tester.enterText(find.byKey(const Key('expense-amount')), '24,90');
      await tester.tap(find.byKey(const Key('expense-currency')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CHF').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Acquisti'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/expense_dialog_$name.png'));
    });

    goldenTest('nuova spesa divisa per quote - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withBudget: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-description')), 'Appartamento a Trastevere');
      await tester.enterText(find.byKey(const Key('expense-amount')), '360');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Alloggio'));
      tester.widget<SegmentedButton<SplitMode>>(find.byKey(const Key('expense-split-mode'))).onSelectionChanged!({SplitMode.shares});
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-weight-u-admin')), '2');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('expense-weight-u-3'), skipOffstage: false));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/expense_shares_$name.png'));
    });

    goldenTest('nuova spesa divisa per importi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withBudget: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-expense')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-description')), 'Cena da Roscioli');
      await tester.enterText(find.byKey(const Key('expense-amount')), '120');
      tester.widget<SegmentedButton<SplitMode>>(find.byKey(const Key('expense-split-mode'))).onSelectionChanged!({SplitMode.amounts});
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-weight-u-admin')), '55');
      await tester.enterText(find.byKey(const Key('expense-weight-u-2')), '35');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('expense-weight-u-3'), skipOffstage: false));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/expense_amounts_$name.png'));
    });

    goldenTest('spesa da scontrino - $name', (tester) async {
      final camera = FakeReceiptCamera();
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withBudget: true),
          overrides: [receiptCameraProvider.overrideWithValue(camera)]);
      camera.photo = await receiptWithPhoto(tester);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      if (name == 'mobile') {
        await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/budget_receipt_$name.png'));
      }
      await tester.tap(find.byKey(const Key('receipt-photo')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/expense_receipt_$name.png'));
    });

    goldenTest('documenti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withBudget: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection(size == mobileSize ? 'Documenti' : 'Documenti (3)'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/documents_$name.png'));
    });

    goldenTest('nuovo pernottamento - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Modifica giornata'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/edit_day_hotel_$name.png'));
    });

    goldenTest('ottimizza con hotel - $name', (tester) async {
      final trips = FakeTripsRepository(withHotel: true);
      await trips.moveStop('t-roma', 's-2', position: 3);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ottimizza l’ordine'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/optimize_hotel_$name.png'));
    });

    goldenTest('giornata con ritardo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '11' : 'dom 11 apr'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_late_$name.png'));
    });

    goldenTest('giornata libera - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '12' : 'lun 12 apr'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_empty_$name.png'));
    });

    goldenTest('aggiungi tappa - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ReorderableListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aggiungi tappa'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/add_stop_$name.png'));
    });

    goldenTest('modifica tappa - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      // Su mobile la tappa è sotto la piega: senza scorrere il tocco va a vuoto e il dialogo non si apre.
      await tester.scrollUntilVisible(find.text('Trattoria da Enzo'), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trattoria da Enzo'));
      await tester.pumpAndSettle();
      expect(find.text('Modifica tappa'), findsOneWidget);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/edit_stop_$name.png'));
    });

    goldenTest('diario e voti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withDiary: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('day-diary')), 200, scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_diary_$name.png'));
    });

    goldenTest('voti della tappa - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withDiary: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Azioni sulla tappa').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voti e commenti'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/stop_reviews_$name.png'));
    });

    goldenTest('tratta a piedi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a piedi').at(1));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/leg_walk_$name.png'));
    });

    goldenTest('tratta con i mezzi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('Tram 8'),
        200,
        scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first,
      );
      await tester.tap(find.textContaining('Tram 8'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/leg_transit_$name.png'));
    });

    goldenTest('ottimizza ordine - $name', (tester) async {
      final trips = FakeTripsRepository();
      await trips.moveStop('t-roma', 's-2', position: 3);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ottimizza l’ordine'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/optimize_$name.png'));
    });

    goldenTest('scelta delle strade - $name', (tester) async {
      final trips = FakeTripsRepository();
      await trips.updateLeg('t-roma', 's-2', via: [[41.8935, 12.4880]]);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('a piedi').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Modifica i punti di passaggio'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/route_editor_$name.png'));
    });

    goldenTest('giornata senza servizi di percorso - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(estimateReason: 'unavailable'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_estimates_$name.png'));
    });

    goldenTest('giornata con una tratta a piedi troppo lunga - $name', (tester) async {
      final trips = FakeTripsRepository(estimateReason: 'unavailable')
        ..addStopAt(const Place(id: 'p-milano', name: 'Duomo di Milano', latitude: 45.4642, longitude: 9.1900, category: PlaceCategory.sight));
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_too_far_$name.png'));
      await scrollDayTo(tester, find.text('Duomo di Milano'));
      await tester.drag(find.text('Duomo di Milano'), const Offset(0, -200));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_too_far_leg_$name.png'));
    });

    goldenTest('giornata fuori dalle zone coperte - $name', (tester) async {
      const centro = CoverageRegion(id: 'roma', name: 'Roma centro', west: 12.46, south: 41.85, east: 12.55, north: 41.95, routing: true, basemap: true);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, coverage: const [centro]));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_day_outside_$name.png'));
    });

    goldenTest('modifica giornata - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Modifica giornata'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/edit_day_$name.png'));
    });

    if (size == mobileSize) {
      goldenTest('mappa della giornata - $name', (tester) async {
        await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
        await tester.tap(find.text('Roma in primavera'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mappa'));
        await tester.pumpAndSettle();
        await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/trip_map_$name.png'));
      });
    }

    goldenTest('notifiche - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), notifications: FakeNotificationsRepository(sample: true));
      await tester.tap(find.text('Notifiche'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/notifications_$name.png'));
    });

    goldenTest('esporta - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Esporta'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/export_$name.png'));
    });

    goldenTest('oggi in viaggio - $name', (tester) async {
      final trips = FakeTripsRepository(withHotel: true);
      await trips.setDelay('t-roma', 'd-1', fromStopId: 's-2', minutes: 15);
      // Le 10:05 a Roma del primo giorno, con 15 minuti di ritardo dai Fori.
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips,
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 10, 8, 5))]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/today_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('qui vicino - $name', (tester) async {
      await openNearbyFromToday(tester, size);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/nearby_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('oggi con un volo - $name', (tester) async {
      // Le 13:00 a Roma dell'ultimo giorno: il volo per Lisbona parte alle 18, il taxi dall'hotel prima.
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true),
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 12, 11))]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('today-journey-j-2')), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/today_journey_$name.png'));
      await unmountApp(tester);
    });

    Future<void> openDayOfTravel(WidgetTester tester, {Brightness brightness = Brightness.light}) async {
      // Le 15:40 dell'ultimo giorno: Giulia ha lasciato l'auto (fatto) ed è al parcheggio, Marco in taxi.
      final trips = tripDayOfTravel()..legsDone['jl-car'] = {'u-admin': DateTime.utc(2027, 4, 12, 13, 35)};
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, brightness: brightness,
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 12, 13, 40))]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('today-journey-j-day')), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
    }

    goldenTest('oggi passo per passo - $name', (tester) async {
      await openDayOfTravel(tester);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/today_steps_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('oggi passo per passo, scuro - $name', (tester) async {
      await openDayOfTravel(tester, brightness: Brightness.dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_today_steps_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('documento per viaggiare - $name', (tester) async {
      final home = FakeHomeRepository()..documents = [TravelDocument(kind: TravelDocumentKind.idCard, country: 'IT', expiresOn: DateTime(2027, 4, 11))];
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), home: home);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('travel-document-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('travel-document-add')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/travel_document_$name.png'));
    });

    goldenTest('spostamenti con l\'avviso dei documenti - $name', (tester) async {
      final home = FakeHomeRepository()..documents = [TravelDocument(kind: TravelDocumentKind.idCard, country: 'IT', expiresOn: DateTime(2027, 4, 11))];
      final trips = tripDayOfTravel()..countries = const [TripCountry(code: 'IT', place: 'Hotel Monti'), TripCountry(code: 'GB', place: 'London Heathrow')];
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, home: home);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/journeys_documents_$name.png'));
    });

    goldenTest('partecipanti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      if (size == mobileSize) {
        await tester.tap(find.byTooltip('Altre azioni'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Partecipanti'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/members_$name.png'));
    });

    goldenTest('luoghi - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), places: FakePlacesRepository(placeVisits: samplePlaceVisits));
      await tester.tap(find.text('Luoghi'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/places_$name.png'));
    });

    goldenTest('importa luoghi - $name', (tester) async {
      await openImport(tester, size: size);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/places_import_$name.png'));
    });

    goldenTest('utenti - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Utenti'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/admin_users_$name.png'));
    });

    goldenTest('stato del sistema - $name', (tester) async {
      await openStatus(tester, size: size);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/system_status_$name.png'));
    });

    goldenTest('stato del sistema, servizi e lavori - $name', (tester) async {
      await openStatus(tester, size: size);
      await scrollTo(tester, find.byKey(const Key('status-photonFallback')), top: true);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/system_status_services_$name.png'));
    });

    goldenTest('account - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/account_$name.png'));
    });

    goldenTest('calendario in abbonamento - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), calendarFeed: FakeCalendarFeedRepository(existing: true));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Calendario in abbonamento'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/calendar_feed_$name.png'));
    });

    goldenTest('esporta i miei dati - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-export')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-export')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/account_export_$name.png'));
    });

    // Viaggi da eliminare, da passare e da lasciare, un saldo aperto e le foto nei viaggi condivisi.
    goldenTest('eliminazione account - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'));
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-delete')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/account_delete_$name.png'));
      // In fondo: la conferma con il nome scritto e il pulsante attivo.
      await tester.enterText(find.byKey(const Key('delete-confirmation')), 'Giulia Bianchi');
      await tester.ensureVisible(find.byKey(const Key('delete-confirmation')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/account_delete_confirm_$name.png'));
    });

    // Sull'app Android: le notifiche del telefono, quelle del gruppo per push e i promemoria accesi, senza il permesso
    // per gli orari precisi.
    goldenTest('account con le notifiche del telefono - $name', (tester) async {
      final offline = memoryOfflineStore();
      await inFakeTime(tester, () => offline.setSetting('push_notifications', 'on'));
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), overrides: [
        ...serverOverrides('https://viaggi.example.com'),
        deviceNotificationsSupportedProvider.overrideWithValue(true),
        localNotificationsProvider.overrideWithValue(FakeLocalNotifications(exact: false)),
        deviceNotificationsStoreProvider.overrideWithValue(
          MemoryDeviceNotificationsStore(const DeviceNotificationsState(remindersEnabled: true)),
        ),
        backgroundSchedulerProvider.overrideWithValue(FakeScheduler()),
        backgroundSessionProvider.overrideWithValue(FakeBackgroundSession()..token = 'refresh-background'),
        pushDeviceProvider.overrideWithValue(FakePushDevice()),
        pushApiProvider.overrideWithValue(FakePushApi()),
      ], offline: offline);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/account_device_$name.png'));
    });
    // In inglese: dispositivo in inglese, stessi dati.
    goldenTest('login inglese - $name', (tester) async {
      await pumpApp(tester, size: size, locale: const Locale('en'));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/en_login_$name.png'));
    });

    goldenTest('viaggi inglese - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), locale: const Locale('en'));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/en_trips_$name.png'));
    });

    goldenTest('giornata inglese - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true), locale: const Locale('en'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/en_trip_day_$name.png'));
    });

    goldenTest('spese inglese - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), locale: const Locale('en'),
          trips: FakeTripsRepository(withHotel: true, withBudget: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Expenses'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/en_budget_$name.png'));
    });

    // In spagnolo: dispositivo in spagnolo, stessi dati.
    goldenTest('login spagnolo - $name', (tester) async {
      await pumpApp(tester, size: size, locale: const Locale('es'));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/es_login_$name.png'));
    });

    goldenTest('giornata spagnolo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true), locale: const Locale('es'));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/es_trip_day_$name.png'));
    });

    goldenTest('spese spagnolo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), locale: const Locale('es'),
          trips: FakeTripsRepository(withHotel: true, withBudget: true, budget: sampleBudget));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Gastos'));
      await tester.pumpAndSettle();
      // Il budget è la parte con le scritte più lunghe.
      await tester.ensureVisible(find.byKey(const Key('budget-plan')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/es_budget_$name.png'));
    });

    goldenTest('liste spagnolo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), locale: const Locale('es'),
          trips: FakeTripsRepository(withHotel: true, withChecklist: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Listas'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/es_checklist_$name.png'));
    });

    goldenTest('proposte spagnolo - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), locale: const Locale('es'),
          trips: FakeTripsRepository(withHotel: true, withProposals: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Propuestas'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/es_proposals_$name.png'));
    });

    // Tema scuro: dispositivo in tema scuro, stessi dati.
    const dark = Brightness.dark;
    goldenTest('giornata con un volo, scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '12' : 'lun 12 apr'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-block-toggle-j-2')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_trip_day_journey_$name.png'));
    });

    goldenTest('modifica spostamento, scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withJourneys: true), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Altre azioni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spostamenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-tile-j-2')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_journey_editor_$name.png'));
    });

    goldenTest('carta d’imbarco, scuro - $name', (tester) async {
      await openPassFromEditor(tester, FakeTripsRepository(withHotel: true), samplePass(), size: size, brightness: dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_boarding_pass_$name.png'));
    });

    goldenTest('condivisione: luogo da un link, scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark,
          overrides: incomingOverrides(FakeIncomingPlatform(const IncomingShare(text: 'https://maps.app.goo.gl/abc'))));
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_shared_place_$name.png'));
    });

    goldenTest('procedura del nuovo spostamento, scuro - $name', (tester) async {
      await openWizard(tester, brightness: dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_journey_wizard_$name.png'));
    });

    goldenTest('sosta al parcheggio, scuro - $name', (tester) async {
      await openParkingEditor(tester, 'j-out', brightness: dark);
      await tester.tap(find.byKey(const ValueKey('journey-step-jl-park')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('parked-car-photo')), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_journey_leg_parking_$name.png'));
    });

    goldenTest('login scuro - $name', (tester) async {
      await pumpApp(tester, size: size, brightness: dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_login_$name.png'));
    });

    goldenTest('viaggi scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_trips_$name.png'));
    });

    goldenTest('tratta con i mezzi, scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('Tram 8'),
        200,
        scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first,
      );
      await tester.tap(find.textContaining('Tram 8'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_leg_transit_$name.png'));
    });

    goldenTest('giornata scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_trip_day_$name.png'));
    });

    if (size == mobileSize) {
      goldenTest('mappa della giornata scuro - $name', (tester) async {
        await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
        await tester.tap(find.text('Roma in primavera'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mappa'));
        await tester.pumpAndSettle();
        await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_trip_map_$name.png'));
      });
    }

    goldenTest('modifica tappa scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Trattoria da Enzo'), 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trattoria da Enzo'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_edit_stop_$name.png'));
    });

    goldenTest('pioggia scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(forecast: sampleForecast), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(size == mobileSize ? '11' : 'dom 11 apr'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_weather_$name.png'));
    });

    goldenTest('spese scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark,
          trips: FakeTripsRepository(withHotel: true, withBudget: true));
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_budget_$name.png'));
    });

    goldenTest('documenti scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withHotel: true, withBudget: true), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.tap(findSection(size == mobileSize ? 'Documenti' : 'Documenti (3)'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_documents_$name.png'));
    });

    goldenTest('oggi in viaggio scuro - $name', (tester) async {
      final trips = FakeTripsRepository(withHotel: true);
      await trips.setDelay('t-roma', 'd-1', fromStopId: 's-2', minutes: 15);
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, brightness: dark,
          overrides: [tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 10, 8, 5))]);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_today_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('qui vicino scuro - $name', (tester) async {
      await openNearbyFromToday(tester, size, brightness: dark);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_nearby_$name.png'));
      await unmountApp(tester);
    });

    goldenTest('diario e voti scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(withDiary: true), brightness: dark);
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('day-diary')), 200, scrollable: find.descendant(of: find.byType(ReorderableListView), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_trip_diary_$name.png'));
    });

    goldenTest('luoghi scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), places: FakePlacesRepository(placeVisits: samplePlaceVisits), brightness: dark);
      await tester.tap(find.text('Luoghi'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_places_$name.png'));
    });

    goldenTest('notifiche scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), notifications: FakeNotificationsRepository(sample: true), brightness: dark);
      await tester.tap(find.text('Notifiche'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_notifications_$name.png'));
    });

    goldenTest('account scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_account_$name.png'));
    });

    goldenTest('eliminazione account scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-delete')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_account_delete_$name.png'));
    });

    for (final (prefix, title, brightness) in [('', '', Brightness.light), ('dark_', ', scuro', dark)]) {
      goldenTest('cronologia$title - $name', (tester) async {
        await openHistory(tester, size: size, trips: FakeTripsRepository()..sampleHistory(), brightness: brightness);
        await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/${prefix}history_$name.png'));
        await tester.tap(find.text('Tappe eliminate'));
        await tester.pumpAndSettle();
        await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/${prefix}history_deleted_$name.png'));
      });
    }

    goldenTest('calendario in abbonamento scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), calendarFeed: FakeCalendarFeedRepository(existing: true), brightness: dark);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Calendario in abbonamento'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_calendar_feed_$name.png'));
    });

    goldenTest('modifica lista modello scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), templates: FakeChecklistTemplatesRepository(sample: true), brightness: dark);
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-templates')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Montagna'));
      await tester.pumpAndSettle();
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_template_editor_$name.png'));
    });

    goldenTest('stato del sistema scuro - $name', (tester) async {
      await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), brightness: dark);
      await tester.tap(find.text('Utenti').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('status-card')));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byKey(const Key('status-photonFallback')), top: true);
      await expectLater(find.byType(TravelPlannerApp), matchesGoldenFile('goldens/dark_system_status_$name.png'));
    });
  }
}
