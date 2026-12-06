import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/features/home/calendar_feed_repository.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';

import 'budget_test.dart' show FakeDocumentsPlatform;
import 'export_test.dart' show openExport;
import 'helpers.dart';

Future<void> openCalendarFeed(WidgetTester tester) async {
  await tester.tap(find.text('Account'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Calendario in abbonamento'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Calendario in abbonamento'));
  await tester.pumpAndSettle();
}

Future<void> confirm(WidgetTester tester, String action) async {
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

void main() {
  test('il link per i calendari: webcal e la pagina di Google che propone l\'abbonamento', () {
    final url = Uri.parse('https://viaggi.example/api/calendar/abc/chiave.ics');
    expect(webcalUrl(url).toString(), 'webcal://viaggi.example/api/calendar/abc/chiave.ics');
    expect(googleCalendarUrl(url).toString(),
        'https://calendar.google.com/calendar/r?cid=webcal%3A%2F%2Fviaggi.example%2Fapi%2Fcalendar%2Fabc%2Fchiave.ics');
  });

  testWidgets('si crea il link, si copia e si aggiunge a Google Calendar', (tester) async {
    final feed = FakeCalendarFeedRepository();
    final platform = FakeDocumentsPlatform(null);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), calendarFeed: feed,
        overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
    await openCalendarFeed(tester);

    // Senza link: la spiegazione e il pulsante per crearlo, niente istruzioni.
    expect(find.textContaining('Un link personale'), findsOneWidget);
    expect(find.text('Come si aggiunge'), findsNothing);
    await tester.tap(find.text('Crea il link'));
    await tester.pumpAndSettle();
    expect(feed.calls, ['create']);
    expect(find.text('https://viaggi.example/api/calendar/u-plain/chiave1.ics'), findsOneWidget);
    expect(find.text('Come si aggiunge'), findsOneWidget);
    expect(find.text('Crea il link'), findsNothing);

    await tester.tap(find.byTooltip('Copia il link'));
    await tester.pumpAndSettle();
    expect(copied, 'https://viaggi.example/api/calendar/u-plain/chiave1.ics');

    await tester.tap(find.text('Aggiungi a Google Calendar'));
    await tester.pumpAndSettle();
    expect(platform.opened.single.host, 'calendar.google.com');
    expect(platform.opened.single.queryParameters['cid'], 'webcal://viaggi.example/api/calendar/u-plain/chiave1.ics');

    // Fuori da Android c'è anche l'apertura diretta nell'app del calendario.
    await tester.tap(find.text('Apri nel calendario'));
    await tester.pumpAndSettle();
    expect(platform.opened.last.scheme, 'webcal');
  });

  testWidgets('nuovo link e ritiro chiedono conferma', (tester) async {
    final feed = FakeCalendarFeedRepository(existing: true);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), calendarFeed: feed,
        overrides: [documentsPlatformProvider.overrideWithValue(FakeDocumentsPlatform(null, canShare: true))]);
    await openCalendarFeed(tester);
    expect(find.text('https://viaggi.example/api/calendar/u-plain/chiave1.ics'), findsOneWidget);
    expect(find.byTooltip('Condividi'), findsOneWidget);

    await tester.tap(find.text('Nuovo link'));
    await tester.pumpAndSettle();
    expect(find.textContaining('andrà sostituito in ogni calendario'), findsOneWidget);
    await confirm(tester, 'Annulla');
    expect(feed.calls, isEmpty);

    await tester.tap(find.text('Nuovo link'));
    await tester.pumpAndSettle();
    await confirm(tester, 'Nuovo link');
    expect(feed.calls, ['create']);
    expect(find.text('https://viaggi.example/api/calendar/u-plain/chiave2.ics'), findsOneWidget);

    await tester.tap(find.text('Ritira il link'));
    await tester.pumpAndSettle();
    expect(find.textContaining('smetteranno di aggiornarsi'), findsOneWidget);
    await confirm(tester, 'Ritira il link');
    expect(feed.calls, ['create', 'revoke']);
    expect(find.textContaining('chiave'), findsNothing);
    expect(find.text('Crea il link'), findsOneWidget);
  });

  testWidgets('senza connessione non si crea il link', (tester) async {
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'));
    await openCalendarFeed(tester);
    ProviderScope.containerOf(tester.element(find.text('Crea il link'))).read(connectivityProvider.notifier).reportOffline();
    await tester.pumpAndSettle();

    expect(find.text('Per gestire il calendario in abbonamento serve la connessione.'), findsOneWidget);
    await tester.tap(find.text('Crea il link'));
    await tester.pumpAndSettle();
    expect(find.textContaining('chiave'), findsNothing);
  });

  testWidgets('dall\'esportazione del viaggio si arriva al calendario in abbonamento', (tester) async {
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), calendarFeed: FakeCalendarFeedRepository(existing: true));
    await openExport(tester);
    await tester.ensureVisible(find.text('Calendario in abbonamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendario in abbonamento'));
    await tester.pumpAndSettle();

    expect(find.text('Esporta il viaggio'), findsNothing);
    expect(find.text('https://viaggi.example/api/calendar/u-plain/chiave1.ics'), findsOneWidget);
  });
}
