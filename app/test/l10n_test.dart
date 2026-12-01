import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/formatting.dart';
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/features/trips/presentation/budget_view.dart';

import 'helpers.dart';

void main() {
  group('formattazione', () {
    tearDown(() => applyLocale(const Locale('it')));

    test('in italiano', () {
      applyLocale(const Locale('it'));
      expect(Fmt.shortDate(DateTime(2027, 4, 10)), 'sab 10 apr');
      expect(Fmt.money(123450, 'EUR'), '1.234,50 €');
      expect(Fmt.distance(1240), '1,2 km');
      expect(parseCents('1.234,56'), 123456);
    });

    test('in inglese', () {
      applyLocale(const Locale('en'));
      expect(Fmt.shortDate(DateTime(2027, 4, 10)), 'Sat 10 Apr');
      expect(Fmt.longDate(DateTime(2027, 4, 10)), 'Saturday 10 April');
      expect(Fmt.money(123450, 'EUR'), '€1,234.50');
      expect(Fmt.money(12000, 'SEK'), 'SEK 120.00');
      expect(Fmt.distance(1240), '1.2 km');
      expect([parseCents('1,234.56'), parseCents('12.5'), parseCents('12,50'), parseCents('1,234')], [123456, 1250, 1250, 123400]);
    });

    test('plurali e segnaposto', () {
      applyLocale(const Locale('en'));
      expect(l10n.tripsDays(1), '1 day');
      expect(l10n.tripsDays(3), '3 days');
      expect(l10n.docMeta('242 KB', 'Marco', 'Sat 10 Apr'), '242 KB, uploaded by Marco Sat 10 Apr');
      applyLocale(const Locale('it'));
      expect(l10n.listAnd('Giulia, Marco', 'Anna'), 'Giulia, Marco e Anna');
    });
  });

  testWidgets('dispositivo in inglese: app in inglese', (tester) async {
    await pumpApp(tester, size: mobileSize, locale: const Locale('en'));
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Send code'), findsOneWidget);
  });

  testWidgets('lingua del dispositivo non supportata: inglese', (tester) async {
    await pumpApp(tester, size: mobileSize, locale: const Locale('fr'));
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('la lingua scelta vince su quella del dispositivo', (tester) async {
    final offline = memoryOfflineStore();
    await tester.runAsync(() => offline.setSetting('language', 'it'));
    await pumpApp(tester, size: mobileSize, locale: const Locale('en'), offline: offline);
    // La preferenza si legge dal database in modo asincrono.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('Accedi'), findsOneWidget);
  });

  testWidgets('dalla schermata di accesso si passa all’inglese, senza toccare il profilo', (tester) async {
    final offline = memoryOfflineStore();
    final saved = <String>[];
    await pumpApp(tester, size: mobileSize, offline: offline, savedLanguages: saved);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Italiano'), findsOneWidget);
    expect(saved, isEmpty);
    expect(await tester.runAsync(() => offline.setting('language')), 'en');

    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(await tester.runAsync(() => offline.setting('language')), 'es');
  });

  testWidgets('dall’account si cambia lingua e si salva nel profilo', (tester) async {
    final saved = <String>[];
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), savedLanguages: saved);
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(saved, ['en']);

    // "Device" c'è anche nel tema, più in basso: il primo è quello della lingua.
    await tester.tap(find.text('Device').first);
    await tester.pumpAndSettle();
    // Il dispositivo del test è in italiano.
    expect(find.text('Esci'), findsOneWidget);
    expect(saved, ['en', 'it']);

    await tester.tap(find.text('Español'));
    await tester.pumpAndSettle();
    expect(find.text('Idioma'), findsOneWidget);
    expect(saved, ['en', 'it', 'es']);
  });
}
