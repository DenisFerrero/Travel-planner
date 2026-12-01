import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/l10n.dart';
import 'package:travel_planner/features/admin/system_status_repository.dart';
import 'package:travel_planner/features/admin/system_status_screen.dart';

import 'fakes_status.dart';
import 'helpers.dart';

Future<void> openStatus(WidgetTester tester, {Size size = desktopSize, FakeSystemStatusRepository? status, Locale locale = const Locale('it')}) async {
  await pumpApp(tester, size: size, storage: FakeTokenStorage('refresh'), systemStatus: status, locale: locale);
  await tester.tap(find.text(locale.languageCode == 'en' ? 'Users' : 'Utenti').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('status-card')));
  await tester.pumpAndSettle();
}

/// Scorre l'elenco della pagina (non i campi di testo selezionabili, che hanno un loro Scrollable) fino alla voce;
/// [top]: la porta in cima.
Future<void> scrollTo(WidgetTester tester, Finder finder, {bool top = false}) async {
  await tester.scrollUntilVisible(finder, 300, scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
  if (top) {
    await Scrollable.ensureVisible(tester.element(finder));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('dalla pagina Utenti si vede il riepilogo e si apre lo stato del sistema', (tester) async {
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'));
    await tester.tap(find.text('Utenti'));
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byKey(const Key('status-card')), matching: find.text('1 problema, 2 avvisi')), findsOneWidget);
    await tester.tap(find.byKey(const Key('status-card')));
    await tester.pumpAndSettle();

    expect(find.byType(SystemStatusScreen), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('status-overall')), matching: find.text('1 problema, 2 avvisi')), findsOneWidget);
    expect(find.text('Controllato alle 14:05'), findsOneWidget);
    // La voce Utenti resta selezionata nella navigazione.
    expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 3);

    final immich = find.byKey(const Key('status-immich'));
    await scrollTo(tester, immich);
    expect(find.descendant(of: immich, matching: find.text('Foto (Immich)')), findsOneWidget);
    expect(find.descendant(of: immich, matching: find.text('Non raggiungibile')), findsOneWidget);
    expect(find.descendant(of: immich, matching: find.text('Immich non raggiungibile: Connection refused (immich:2283)')), findsOneWidget);

    final folders = find.byKey(const Key('status-folderJob'));
    await scrollTo(tester, folders);
    expect(find.descendant(of: folders, matching: find.text('L’ultimo giro ha dato errori')), findsOneWidget);
    expect(find.descendant(of: folders, matching: find.text('13:48 (17 min fa)')), findsOneWidget);
    expect(find.descendant(of: folders, matching: find.text('30 min')), findsOneWidget);
  });

  testWidgets('Ricontrolla rifà i controlli e aggiorna la pagina', (tester) async {
    final repository = FakeSystemStatusRepository();
    await openStatus(tester, status: repository);

    repository.status = SystemStatus(
      checkedAt: DateTime(2026, 12, 1, 14, 9),
      overall: StatusLevel.ok,
      items: const [StatusItem(key: 'api', group: 'server', level: StatusLevel.ok, state: 'working')],
    );
    await tester.tap(find.byKey(const Key('status-recheck')));
    await tester.pumpAndSettle();

    expect(repository.refreshes, 1);
    expect(find.text('Tutto funziona'), findsOneWidget);
    expect(find.text('Controllato alle 14:09'), findsOneWidget);
  });

  testWidgets('sul telefono Ricontrolla è un’icona e le voci si leggono scorrendo', (tester) async {
    await openStatus(tester, size: mobileSize);

    expect(find.byTooltip('Ricontrolla'), findsOneWidget);
    final users = find.byKey(const Key('status-users'));
    await scrollTo(tester, users);
    expect(find.descendant(of: users, matching: find.text('Bloccati')), findsOneWidget);
    expect(find.descendant(of: users, matching: find.text('Mai entrati con Authelia')), findsOneWidget);
  });

  testWidgets('se lo stato non si carica lo dice e si può riprovare', (tester) async {
    final repository = FakeSystemStatusRepository(fail: true);
    await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), systemStatus: repository);
    await tester.tap(find.text('Utenti'));
    await tester.pumpAndSettle();
    expect(find.text('Stato del sistema non disponibile'), findsOneWidget);

    await tester.tap(find.byKey(const Key('status-card')));
    await tester.pumpAndSettle();
    repository.fail = false;
    await tester.tap(find.text('Riprova'));
    await tester.pumpAndSettle();
    expect(find.text('1 problema, 2 avvisi'), findsOneWidget);
  });

  testWidgets('in inglese', (tester) async {
    await openStatus(tester, locale: const Locale('en'));

    expect(find.text('System status'), findsWidgets);
    expect(find.text('1 problem, 2 warnings'), findsWidgets);
    expect(find.text('Server'), findsOneWidget);
    expect(find.text('Travel Planner API'), findsOneWidget);
  });

  group('valori', () {
    setUp(() => applyLocale(const Locale('it')));

    test('date relative al controllo, byte, durate e sì/no', () {
      final at = DateTime(2026, 12, 1, 14, 5);
      String format(StatusFact fact) => formatStatusFact(fact, at);

      expect(format(StatusFact('lastRun', DateTime(2026, 12, 1, 13, 48).toUtc().toIso8601String(), StatusFactKind.dateTime)), '13:48 (17 min fa)');
      expect(format(StatusFact('lastRun', DateTime(2026, 11, 30, 18, 40).toUtc().toIso8601String(), StatusFactKind.dateTime)), 'ieri, 18:40');
      expect(format(const StatusFact('free', '20317404160', StatusFactKind.bytes)), '18,9 GB');
      expect(format(const StatusFact('interval', '1800', StatusFactKind.duration)), '30 min');
      expect(format(const StatusFact('lastRates', '2026-11-30', StatusFactKind.date)), '30 nov 2026');
      expect(format(const StatusFact('rainAlerts', 'true', StatusFactKind.bool)), 'Sì');
      expect(format(const StatusFact('version', '1.4.0')), '1.4.0');
      expect(format(const StatusFact('lastMigration', '20261201114606_TripFoldersAndPhotos')), 'TripFoldersAndPhotos (1 dic 2026)');
    });

    test('lettura della risposta del server', () {
      final status = SystemStatus.fromJson({
        'checkedAt': '2026-12-01T13:05:00Z',
        'overall': 'Warning',
        'items': [
          {
            'key': 'photon',
            'group': 'Services',
            'level': 'Warning',
            'state': 'slow',
            'latencyMs': 2259,
            'facts': [
              {'key': 'url', 'value': 'https://photon.komoot.io', 'kind': 'Url'},
              {'key': 'lastRun', 'value': '2026-12-01T13:00:00Z', 'kind': 'DateTime'},
            ],
          },
        ],
      });
      expect(status.overall, StatusLevel.warning);
      expect(status.items.single.group, 'services');
      expect(status.items.single.facts.map((f) => f.kind), [StatusFactKind.url, StatusFactKind.dateTime]);
      expect(status.count(StatusLevel.warning), 1);
    });
  });
}
