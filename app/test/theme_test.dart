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

  test('Colori dei testi leggibili (almeno 4,5:1) su tutti i fondi, nei due temi', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
    }

    for (final (theme, p) in [('chiaro', AppPalette.light), ('scuro', AppPalette.dark)]) {
      final texts = {'ink': p.ink, 'muted': p.muted, 'water': p.water, 'attention': p.attention, 'success': p.success, 'error': p.error};
      final backgrounds = {'paper': p.paper, 'surface': p.surface, 'tint': p.tint, 'highlight': p.highlight};
      for (final MapEntry(key: text, value: color) in texts.entries) {
        for (final MapEntry(key: name, value: background) in backgrounds.entries) {
          expect(contrast(color, background), greaterThanOrEqualTo(4.5), reason: '$text su $name, tema $theme');
        }
      }
    }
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

  group('font', () {
    setUpAll(loadAppFonts);

    testWidgets('C-547: nel font il "·" e gli accenti da soli hanno la loro larghezza (app/tool/fix_fonts.py)', (tester) async {
      for (final weight in [FontWeight.w400, FontWeight.w600, FontWeight.w800]) {
        double width(String text) => (TextPainter(
              text: TextSpan(text: text, style: TextStyle(fontFamily: 'Overpass', fontSize: 100, fontWeight: weight)),
              textDirection: TextDirection.ltr,
            )..layout())
                .width;
        for (final char in ['·', '`', '´', '¨']) {
          expect(width('a $char b'), greaterThan(width('a  b') + 15), reason: '"$char" con peso $weight');
        }
      }
    });
  });
}
