import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/theme/app_theme.dart';

import 'helpers.dart';

Brightness appBrightness(WidgetTester tester) => Theme.of(tester.element(find.text('Account').last)).brightness;

void main() {
  test('M34: colori dal tema attuale, tinte pensate per il chiaro schiarite nello scuro', () {
    addTearDown(() => AppColors.applyBrightness(Brightness.light));
    const food = Color(0xFFC0792A);
    expect(AppColors.ink, AppPalette.light.ink);
    expect(AppColors.adapt(food), food);

    AppColors.applyBrightness(Brightness.dark);
    expect(AppColors.isDark, isTrue);
    expect(AppColors.ink, AppPalette.dark.ink);
    expect(AppColors.paper, AppPalette.dark.paper);
    expect(AppColors.adapt(food).computeLuminance(), greaterThan(food.computeLuminance()));
    // Il sentiero e i fondi pieni con testo bianco restano uguali.
    expect(AppColors.trail, const Color(0xFFF2B134));
    expect(AppColors.errorFill, const Color(0xFFB3261E));
  });

  testWidgets('M34: l’app segue il tema del dispositivo', (tester) async {
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), brightness: Brightness.dark);
    expect(appBrightness(tester), Brightness.dark);
    expect(AppColors.isDark, isTrue);
  });

  testWidgets('M34: dall’account si sceglie il tema, salvato sul dispositivo', (tester) async {
    final offline = memoryOfflineStore();
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), offline: offline);
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(appBrightness(tester), Brightness.light);

    await tester.ensureVisible(find.text('Scuro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scuro'));
    await tester.pumpAndSettle();
    // Si resta sull'account, ricostruito con i colori scuri.
    expect(find.text('Tema'), findsOneWidget);
    expect(appBrightness(tester), Brightness.dark);
    expect(AppColors.isDark, isTrue);
    expect(Theme.of(tester.element(find.text('Tema'))).scaffoldBackgroundColor, AppPalette.dark.paper);
    expect(await inFakeTime(tester, () => offline.setting('theme')), 'dark');

    await tester.tap(find.text('Chiaro'));
    await tester.pumpAndSettle();
    expect(appBrightness(tester), Brightness.light);
    expect(await inFakeTime(tester, () => offline.setting('theme')), 'light');
  });

  testWidgets('M34: il tema scelto vince su quello del dispositivo', (tester) async {
    final offline = memoryOfflineStore();
    await inFakeTime(tester, () => offline.setSetting('theme', 'light'));
    await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), offline: offline, brightness: Brightness.dark);
    expect(appBrightness(tester), Brightness.light);
  });
}
