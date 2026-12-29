import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/features/trips/application/trip_today.dart';
import 'package:travel_planner/features/trips/data/photo_models.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';
import 'package:travel_planner/features/trips/presentation/photos_view.dart';
import 'package:travel_planner/features/trips/presentation/trip_screen.dart';

import 'budget_test.dart' show FakeDocumentsPlatform;
import 'fakes_trips.dart';
import 'helpers.dart';

/// PNG 1×1 trasparente: le immagini nei test non vanno in rete.
final transparentPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class FakePhotosPlatform extends PhotosPlatform {
  FakePhotosPlatform({this.picked = const []});

  final List<PickedPhoto> picked;

  /// Immagini per indirizzo (golden); le altre sono trasparenti.
  final images = <String, Uint8List>{};

  @override
  Future<List<PickedPhoto>> pick() async => picked;

  @override
  ImageProvider image(String url) => MemoryImage(images[url] ?? transparentPng);
}

TripPhoto samplePhoto(String id,
        {String? dayId, String? stopId, DateTime? takenAt, bool isVideo = false, double? lat, double? lon, String? by, bool derived = false}) =>
    TripPhoto(
      id: id,
      dayId: dayId,
      stopId: stopId,
      takenAt: takenAt,
      isVideo: isVideo,
      latitude: lat,
      longitude: lon,
      uploadedBy: by,
      locationDerived: derived,
      thumbnailUrl: 'https://example.com/api/photos/t-roma/$id/thumbnail',
      previewUrl: 'https://example.com/api/photos/t-roma/$id/preview',
      originalUrl: 'https://example.com/api/photos/t-roma/$id/original',
    );

/// Album del viaggio di prova: due foto al Colosseo, una ai Fori senza tappa vicina, il Pincio e un video il giorno dopo,
/// una foto della partenza in aeroporto il giorno prima (senza posizione e senza sapere chi l'ha caricata).
final sampleAlbum = TripPhotos(available: true, albumUrl: 'https://foto.example.com/albums/a-1', photos: [
  samplePhoto('f-0', takenAt: DateTime(2027, 4, 9, 18, 5)),
  samplePhoto('f-1', dayId: 'd-1', stopId: 's-1', takenAt: DateTime(2027, 4, 10, 9, 40), lat: 41.8905, lon: 12.4917, by: 'u-admin'),
  samplePhoto('f-2', dayId: 'd-1', stopId: 's-1', takenAt: DateTime(2027, 4, 10, 10, 2), lat: 41.8902, lon: 12.4922, by: 'u-2', derived: true),
  samplePhoto('f-3', dayId: 'd-1', takenAt: DateTime(2027, 4, 10, 11, 15), lat: 41.8936, lon: 12.4868, by: 'u-admin'),
  samplePhoto('f-4', dayId: 'd-2', stopId: 's-6', takenAt: DateTime(2027, 4, 11, 14, 20), lat: 41.9113, lon: 12.4797, by: 'u-3'),
  samplePhoto('f-5', dayId: 'd-2', stopId: 's-6', takenAt: DateTime(2027, 4, 11, 14, 31), isVideo: true, lat: 41.9110, lon: 12.4790, by: 'u-2'),
]);

Future<FakeTripsRepository> openPhotos(WidgetTester tester,
    {Size size = desktopSize, TripPhotos? album, FakePhotosPlatform? platform, FakeDocumentsPlatform? documents, FakeTripsRepository? repository}) async {
  final trips = repository ?? FakeTripsRepository(album: album ?? sampleAlbum);
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), trips: trips, overrides: [
    photosPlatformProvider.overrideWithValue(platform ?? FakePhotosPlatform()),
    if (documents != null) documentsPlatformProvider.overrideWithValue(documents),
  ]);
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  // Con il font dei test (più largo) le schede non stanno nell'intestazione: si sceglie dal pulsante.
  if (size == mobileSize) {
    await tester.ensureVisible(find.byKey(const ValueKey('trip-section-photos')));
    await tester.tap(find.byKey(const ValueKey('trip-section-photos')));
  } else {
    tester.widget<SegmentedButton<TripSection>>(find.byKey(const Key('trip-sections'))).onSelectionChanged!({TripSection.photos});
  }
  await tester.pumpAndSettle();
  return trips;
}

void main() {
  test('legge l’elenco del server con indirizzi assoluti e ora locale', () {
    final album = TripPhotos.fromJson({
      'available': true,
      'albumUrl': 'https://foto.example.com/albums/a-1',
      'maxBytes': 1000,
      'maxVideoBytes': 5000,
      'photos': [
        {'id': 'f-1', 'isVideo': false, 'takenAt': '2027-04-10T09:40:00', 'dayId': 'd-1', 'stopId': null, 'width': 4000, 'height': 3000,
         'thumbnailUrl': '/api/photos/t/f-1/thumbnail?x', 'previewUrl': '/api/photos/t/f-1/preview?x', 'originalUrl': '/api/photos/t/f-1/original?x'},
      ],
    }, 'https://viaggi.example.com');

    final photo = album.photos.single;
    expect(photo.thumbnailUrl, 'https://viaggi.example.com/api/photos/t/f-1/thumbnail?x');
    expect(photo.takenAt, DateTime(2027, 4, 10, 9, 40));
    expect((album.maxBytes, album.maxVideoBytes), (1000, 5000));
  });

  testWidgets('su un telefono stretto le sette sezioni si aprono tutte e solo quella aperta ha il nome', (tester) async {
    await pumpApp(tester, size: const Size(360, 740), storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(album: sampleAlbum), locale: const Locale('es'), overrides: [
      tripClockProvider.overrideWithValue(() => DateTime.utc(2027, 4, 10, 8, 5)),
      photosPlatformProvider.overrideWithValue(FakePhotosPlatform()),
    ]);
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();

    final bar = find.byKey(const Key('trip-sections'));
    final names = {
      TripSection.today: l10n.tripSectionToday,
      TripSection.plan: l10n.tripSectionPlan,
      TripSection.budget: l10n.tripSectionBudget,
      TripSection.lists: l10n.tripSectionLists,
      TripSection.proposals: l10n.tripSectionProposals,
      TripSection.documents: l10n.tripSectionDocuments,
      TripSection.photos: l10n.tripSectionPhotos,
    };
    expect(names.keys, unorderedEquals(TripSection.values));
    for (final section in names.keys) {
      final button = find.byKey(ValueKey('trip-section-${section.name}'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      for (final other in names.entries) {
        expect(find.descendant(of: bar, matching: find.text(other.value)), other.key == section ? findsOneWidget : findsNothing);
      }
      // Il nome della sezione aperta si legge per intero, dentro la barra.
      final name = tester.getRect(find.descendant(of: bar, matching: find.text(names[section]!)));
      final visible = tester.getRect(bar);
      expect(name.left >= visible.left && name.right <= visible.right, isTrue, reason: '$section: $name in $visible');
      expect(tester.takeException(), isNull);
    }
    await unmountApp(tester);
  });

  testWidgets('senza Immich la scheda Foto non c’è', (tester) async {
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'));
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();

    expect(find.text('Foto'), findsNothing);
    expect(find.text('Documenti'), findsOneWidget);
  });

  testWidgets('le foto si raggruppano per giornata e tappa', (tester) async {
    await openPhotos(tester, size: tallDesktopSize);

    expect(find.text('6 foto'), findsOneWidget);
    expect(find.text('Giorno 1, sabato 10 aprile'), findsOneWidget);
    expect(find.text('Colosseo'), findsOneWidget);
    expect(find.text('Durante la giornata'), findsOneWidget);
    expect(find.text('Giorno 2, domenica 11 aprile'), findsOneWidget);
    expect(find.text('Terrazza del Pincio'), findsOneWidget);
    expect(find.text('Fuori dalle date del viaggio'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_outline), findsOneWidget);
  });

  test('legge chi ha caricato la foto e la posizione ricavata dalla tappa', () {
    final photo = TripPhoto.fromJson({
      'id': 'f-1', 'takenAt': '2027-04-10T09:40:00', 'uploadedByUserId': 'u-2', 'locationDerived': true,
      'thumbnailUrl': '/t', 'previewUrl': '/p', 'originalUrl': '/o',
    }, 'https://viaggi.example.com');
    expect((photo.uploadedBy, photo.locationDerived), ('u-2', true));
  });

  testWidgets('M37: la galleria si divide per persona, per tutto il gruppo', (tester) async {
    final trips = await openPhotos(tester, size: tallDesktopSize);

    await tester.tap(find.text('Per persona'));
    await tester.pumpAndSettle();
    expect(trips.photosByPerson, isTrue);
    // In ordine di ruolo nel viaggio, poi la foto di cui non si sa chi l'ha caricata.
    final titles = ['Giulia Bianchi', 'Marco Rossi', 'Anna Verdi'];
    final ys = [for (final t in titles) tester.getTopLeft(find.text(t).last).dy];
    expect(ys, [...ys]..sort());
    expect(find.text('Giorno 1, sabato 10 aprile'), findsNWidgets(2));
    expect(find.text('Colosseo'), findsNothing);
    await tester.scrollUntilVisible(find.text('Altre foto'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Altre foto'), findsOneWidget);

    await tester.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Per giornata'));
    await tester.pumpAndSettle();
    expect(trips.photosByPerson, isFalse);
    expect(find.text('Colosseo'), findsOneWidget);
  });

  testWidgets('M37: chi è in sola lettura vede la divisione ma non la cambia', (tester) async {
    final repository = FakeTripsRepository(role: TripRole.viewer, album: sampleAlbum)..photosByPerson = true;
    await openPhotos(tester, size: tallDesktopSize, repository: repository);

    expect(find.text('Marco Rossi'), findsWidgets);
    final grouping = tester.widget<SegmentedButton<bool>>(find.byKey(const Key('photos-grouping')));
    expect(grouping.onSelectionChanged, isNull);
    expect(grouping.selected, {true});
  });

  testWidgets('una foto si apre a tutto schermo e si scorre alle altre', (tester) async {
    final documents = FakeDocumentsPlatform(null);
    await openPhotos(tester, documents: documents);

    await tester.tap(find.byKey(const Key('photo-f-1')));
    await tester.pumpAndSettle();
    expect(find.text('sab 10 apr, 09:40, Colosseo'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-800, 0));
    await tester.pumpAndSettle();
    // M37: senza GPS, la posizione è quella della tappa.
    expect(find.text('sab 10 apr, 10:02, Colosseo, posizione della tappa'), findsOneWidget);

    await tester.tap(find.byTooltip('Apri l’originale'));
    await tester.pumpAndSettle();
    expect(documents.opened.single.toString(), 'https://example.com/api/photos/t-roma/f-2/original');
  });

  testWidgets('carica le foto scelte e scarta quelle troppo grandi; i video hanno il loro limite', (tester) async {
    final trips = await openPhotos(tester,
        album: const TripPhotos(available: true, maxBytes: 10, maxVideoBytes: 60),
        platform: FakePhotosPlatform(picked: [
          PickedPhoto(name: 'IMG_1.jpg', bytes: List.filled(5, 1), modifiedAt: null),
          PickedPhoto(name: 'VID_2.mp4', bytes: List.filled(50, 1), modifiedAt: null),
          PickedPhoto(name: 'IMG_3.jpg', bytes: List.filled(8, 1), modifiedAt: null),
          PickedPhoto(name: 'IMG_4.jpg', bytes: List.filled(12, 1), modifiedAt: null),
          PickedPhoto(name: 'VID_5.MOV', bytes: List.filled(70, 1), modifiedAt: null),
        ]));

    expect(find.text('Ancora nessuna foto'), findsOneWidget);
    await tester.tap(find.byKey(const Key('upload-photos')));
    await tester.pumpAndSettle();

    expect(trips.photoUploads, [('t-roma', 'IMG_1.jpg', 5), ('t-roma', 'VID_2.mp4', 50), ('t-roma', 'IMG_3.jpg', 8)]);
    expect(find.text('1 file supera i 0 MB e non è stato caricato. 1 video supera i 0 MB e non è stato caricato.'), findsOneWidget);
  });

  testWidgets('M22: senza rete le foto vanno in coda e partono con "Invia ora"', (tester) async {
    final platform = FakePhotosPlatform(picked: [
      PickedPhoto(name: 'IMG_1.jpg', bytes: transparentPng, modifiedAt: DateTime(2027, 4, 10, 9)),
      PickedPhoto(name: 'VID_2.mp4', bytes: List.filled(8, 1), modifiedAt: null),
    ]);
    final trips = await openPhotos(tester, album: const TripPhotos(available: true), platform: platform);
    trips.photoUploadError = ApiException('Nessuna connessione');

    await tester.tap(find.byKey(const Key('upload-photos')));
    await tester.pumpAndSettle();
    expect(find.text('2 foto in coda: partiranno appena torna la rete.'), findsOneWidget);
    expect(find.text('2 foto in attesa di invio'), findsOneWidget);
    expect(find.byIcon(Icons.videocam_outlined), findsOneWidget);
    expect(trips.photoUploads, isEmpty);

    // Torna la rete (o Immich risponde di nuovo).
    trips.photoUploadError = null;
    await tester.tap(find.byKey(const Key('send-pending-photos')));
    await tester.pumpAndSettle();
    expect(trips.photoUploads, [('t-roma', 'IMG_1.jpg', transparentPng.length), ('t-roma', 'VID_2.mp4', 8)]);
    expect(find.byKey(const Key('pending-photos')), findsNothing);
  });

  testWidgets('oltre il limite di caricamenti al minuto (429) le foto vanno in coda, non si perdono', (tester) async {
    final platform = FakePhotosPlatform(picked: [
      PickedPhoto(name: 'IMG_1.jpg', bytes: List.filled(5, 1), modifiedAt: null),
      PickedPhoto(name: 'IMG_2.jpg', bytes: List.filled(6, 1), modifiedAt: null),
    ]);
    final trips = await openPhotos(tester, album: const TripPhotos(available: true), platform: platform);
    trips.photoUploadError = ApiException('Troppe richieste: riprova tra poco.', statusCode: 429, retryAfter: const Duration(seconds: 30));

    await tester.tap(find.byKey(const Key('upload-photos')));
    await tester.pumpAndSettle();

    expect(find.text('2 foto in attesa di invio'), findsOneWidget);
    expect(find.textContaining('Troppe richieste'), findsNothing);

    // Passato il tempo detto dal server la coda parte da sola, con la rete sempre presente.
    trips.photoUploadError = null;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
    await tester.pumpAndSettle();
    expect(trips.photoUploads.map((u) => u.$2), ['IMG_1.jpg', 'IMG_2.jpg']);
    expect(find.byKey(const Key('pending-photos')), findsNothing);
  });

  testWidgets('M22: una foto rifiutata dal server non blocca la coda', (tester) async {
    final platform = FakePhotosPlatform(picked: [PickedPhoto(name: 'IMG_1.jpg', bytes: List.filled(5, 1), modifiedAt: null)]);
    final trips = await openPhotos(tester, album: const TripPhotos(available: true), platform: platform);
    trips.photoUploadError = ApiException('Nessuna connessione');
    await tester.tap(find.byKey(const Key('upload-photos')));
    await tester.pumpAndSettle();
    expect(find.text('1 foto in attesa di invio'), findsOneWidget);

    trips.photoUploadError = ApiException('Si possono caricare solo foto e video.', statusCode: 400);
    await tester.tap(find.byKey(const Key('send-pending-photos')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pending-photos')), findsNothing);
    expect(find.textContaining('Si possono caricare solo foto e video.'), findsOneWidget);
  });

  testWidgets('M22: le foto con la posizione si vedono sulla mappa e si aprono', (tester) async {
    await openPhotos(tester);

    await tester.tap(find.text('Mappa'));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoMap), findsOneWidget);
    expect(find.text('1 foto senza posizione non è sulla mappa.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('photo-map-f-3')));
    await tester.pumpAndSettle();
    expect(find.text('sab 10 apr, 11:15'), findsOneWidget);
  });
}
