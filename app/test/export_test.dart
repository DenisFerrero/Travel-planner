import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_planner/core/offline/connectivity.dart';
import 'package:travel_planner/features/trips/presentation/documents_view.dart';

import 'budget_test.dart' show FakeDocumentsPlatform;
import 'helpers.dart';

Future<void> openExport(WidgetTester tester) async {
  await tester.tap(find.text('Roma in primavera'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Altre azioni'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Esporta'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('esportare il programma in PDF apre il link temporaneo e chiude la finestra', (tester) async {
    final platform = FakeDocumentsPlatform(null);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'),
        overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
    await openExport(tester);

    expect(find.text('Esporta il viaggio'), findsOneWidget);
    await tester.tap(find.text('Programma in PDF'));
    await tester.pumpAndSettle();

    expect(platform.opened.single.path, '/api/trips/t-roma/export/pdf');
    expect(find.text('Esporta il viaggio'), findsNothing);
  });

  testWidgets('senza connessione le esportazioni sono disattivate', (tester) async {
    final platform = FakeDocumentsPlatform(null);
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'),
        overrides: [documentsPlatformProvider.overrideWithValue(platform)]);
    await openExport(tester);
    ProviderScope.containerOf(tester.element(find.text('Esporta il viaggio'))).read(connectivityProvider.notifier).reportOffline();
    await tester.pumpAndSettle();

    expect(find.text('Per esportare serve la connessione.'), findsOneWidget);
    await tester.tap(find.text('Calendario (.ics)'));
    await tester.pumpAndSettle();
    expect(platform.opened, isEmpty);
  });
}
