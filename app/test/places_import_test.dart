import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/features/places/presentation/import_places_sheet.dart';

import 'fakes_trips.dart';
import 'helpers.dart';

/// Scelta file finta: conta le aperture e restituisce sempre lo stesso file.
class FakePlaceFilePicker extends PlaceFilePicker {
  var picks = 0;

  @override
  Future<PlaceFile?> pick() async {
    picks++;
    return (name: 'Roma con gli amici.kml', bytes: utf8.encode('<kml/>'));
  }
}

Future<(FakePlacesRepository, FakePlaceFilePicker)> openImport(WidgetTester tester, {Size size = mobileSize, FakePlacesRepository? places}) async {
  final repository = places ?? FakePlacesRepository();
  final picker = FakePlaceFilePicker();
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), places: repository,
      overrides: [placeFilePickerProvider.overrideWithValue(picker)]);
  await tester.tap(find.text('Luoghi'));
  await tester.pumpAndSettle();
  await tester.tap(size == mobileSize ? find.byTooltip('Importa luoghi') : find.text('Importa luoghi'));
  await tester.pumpAndSettle();
  return (repository, picker);
}

Finder checkbox(String name) => find.descendant(of: find.widgetWithText(CheckboxListTile, name), matching: find.byType(Checkbox));

void main() {
  testWidgets('anteprima: nuovi e da controllare scelti, doppioni no, senza posizione non si possono scegliere', (tester) async {
    final (places, _) = await openImport(tester);

    expect(find.text('5 luoghi nel file'), findsOneWidget);
    expect(find.text('1 elemento ignorato: senza nome o non è un punto.'), findsOneWidget);
    expect(find.text('Le cartelle del file diventano tag.'), findsOneWidget);
    expect(find.text('Importa 3 luoghi'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('import-collection-name')), 'Roma 2027');
    await tester.enterText(find.byKey(const Key('import-tags')), 'amici, primavera ,');

    // Fuori la trattoria, dentro il Pantheon già salvato.
    final list = find.descendant(of: find.byType(ImportPlacesSheet), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Mercato senza indirizzo'), 200, scrollable: list);
    expect(find.text('Già salvato'), findsOneWidget);
    expect(find.text('Da controllare'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, 'Mercato senza indirizzo')).onChanged, isNull);
    await tester.ensureVisible(checkbox('Pantheon'));
    await tester.tap(checkbox('Pantheon'));
    await tester.ensureVisible(checkbox('Trattoria da Enzo'));
    await tester.tap(checkbox('Trattoria da Enzo'));
    await tester.pump();
    await tester.tap(find.text('Importa 3 luoghi'));
    await tester.pumpAndSettle();

    final request = places.imports.single;
    expect(request.places.map((p) => p.name), ['Fontana di Trevi', 'Pantheon', 'Gelateria del Teatro']);
    expect(request.newCollectionName, 'Roma 2027');
    expect(request.collectionId, isNull);
    expect(request.tags, ['amici', 'primavera']);
    expect(find.text('3 luoghi importati.'), findsOneWidget);
    // L'elenco mostra la collezione in cui sono finiti.
    expect(find.text('Gelateria del Teatro'), findsOneWidget);
    expect(tester.widget<FilterChip>(find.ancestor(of: find.textContaining('Roma ('), matching: find.byType(FilterChip))).selected, isTrue);
  });

  testWidgets('in una collezione esistente, con Tutti e Nessuno', (tester) async {
    final (places, _) = await openImport(tester, size: desktopSize);

    await tester.tap(find.text('Nessuno'));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('import-places'))).onPressed, isNull);
    await tester.tap(find.text('Tutti'));
    await tester.pump();
    expect(find.text('Importa 4 luoghi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-collection')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dove mangiare').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-collection-name')), findsNothing);
    await tester.tap(find.text('Importa 4 luoghi'));
    await tester.pumpAndSettle();

    final request = places.imports.single;
    expect(request.collectionId, 'c-mangiare');
    expect(request.newCollectionName, isNull);
    expect(request.places, hasLength(4));
  });

  testWidgets('file non riconosciuto: il messaggio del server', (tester) async {
    final places = FakePlacesRepository()..importPreviewError = 'Formato non riconosciuto: usa un file di Google Takeout (JSON o CSV), KML, KMZ o GPX.';
    await openImport(tester, places: places);
    expect(find.textContaining('Formato non riconosciuto'), findsOneWidget);
    expect(find.byKey(const Key('import-places')), findsNothing);
  });

  testWidgets('offline non si sceglie nemmeno il file', (tester) async {
    final picker = FakePlaceFilePicker();
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), overrides: [placeFilePickerProvider.overrideWithValue(picker)]);
    await tester.tap(find.text('Luoghi'));
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byTooltip('Importa luoghi'))).read(connectivityProvider.notifier).reportOffline();
    await tester.pump();
    await tester.tap(find.byTooltip('Importa luoghi'));
    await tester.pumpAndSettle();
    expect(picker.picks, 0);
    expect(find.text('Serve la connessione per importare i luoghi.'), findsOneWidget);
  });
}
