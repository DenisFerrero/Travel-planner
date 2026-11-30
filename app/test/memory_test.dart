import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';

import 'budget_test.dart' show FakeDocumentsPlatform;
import 'fakes_trips.dart';
import 'helpers.dart';

Future<void> openMemory(WidgetTester tester) async {
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Pagina ricordo'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('crea il link con le opzioni scelte, lo apre e lo ritira', (tester) async {
    final trips = FakeTripsRepository();
    final platform = FakeDocumentsPlatform(null);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips,
        overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
    await openMemory(tester);

    expect(find.text('Crea il link'), findsOneWidget);
    await tester.tap(find.text('1 anno'));
    await tester.tap(find.text('English'));
    await tester.scrollUntilVisible(find.text('Totale speso'), 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Totale speso'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crea il link'));
    await tester.pumpAndSettle();

    final link = trips.memoryLink!;
    expect(link.language, 'en');
    expect(link.options.includeExpenses, isTrue);
    expect(link.options.includeNotes, isFalse);
    expect(link.expiresAt, DateTime(2027, 11, 30));
    expect(find.text('Salva le modifiche'), findsOneWidget);
    // Senza il menu di sistema (web) non c'è "Condividi".
    expect(find.byTooltip('Condividi'), findsNothing);

    await tester.scrollUntilVisible(find.byTooltip('Apri'), -100, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.byTooltip('Apri'));
    await tester.pumpAndSettle();
    expect(platform.opened.single.toString(), link.url);

    await tester.tap(find.text('Ritira il link'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ritira il link'));
    await tester.pumpAndSettle();
    expect(trips.memoryLink, isNull);
    expect(find.text('Crea il link'), findsOneWidget);
  });

  testWidgets('su Android il link si condivide con il menu di sistema', (tester) async {
    final trips = FakeTripsRepository();
    await trips.saveMemory('t-roma', days: 30);
    final platform = FakeDocumentsPlatform(null, canShare: true);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips,
        overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
    await openMemory(tester);

    await tester.tap(find.byTooltip('Condividi'));
    await tester.pumpAndSettle();
    expect(platform.shared.single, (trips.memoryLink!.url, 'Roma in primavera'));
  });

  testWidgets('un nuovo link sostituisce il precedente senza cambiare le opzioni', (tester) async {
    final trips = FakeTripsRepository();
    await trips.saveMemory('t-roma', days: 30, language: 'es');
    final first = trips.memoryLink!.url;
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: trips);
    await openMemory(tester);

    expect(find.text(first), findsOneWidget);
    await tester.tap(find.text('Nuovo link'));
    await tester.pumpAndSettle();
    expect(trips.memoryLink!.url, isNot(first));
    expect(trips.memoryLink!.language, 'es');
  });

  testWidgets('chi è in sola lettura non vede la pagina ricordo nel menu', (tester) async {
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), trips: FakeTripsRepository(role: TripRole.viewer));
    await tester.tap(find.text('Roma in primavera'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Altre azioni'));
    await tester.pumpAndSettle();
    expect(find.text('Esporta'), findsOneWidget);
    expect(find.text('Pagina ricordo'), findsNothing);
  });
}
