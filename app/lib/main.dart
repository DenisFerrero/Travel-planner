import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n.dart';
import 'core/router.dart';
import 'core/device_platform.dart';
import 'core/server/device_data.dart';
import 'core/server/server_controller.dart';
import 'core/server/server_store.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_choice.dart';
import 'features/home_widget/home_widget_controller.dart';
import 'features/incoming/incoming_controller.dart';
import 'features/notifications/application/device_notifications.dart';
import 'features/notifications/application/push_notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Il server scelto si legge prima di tutto il resto: nessuna chiamata deve partire verso un altro indirizzo.
  final server = isAndroidDevice ? await prepareServer(FileServerStore()) : null;
  runApp(ProviderScope(overrides: [startupServerProvider.overrideWithValue(server)], child: const TravelPlannerApp()));
}

class TravelPlannerApp extends ConsumerWidget {
  const TravelPlannerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(appLanguageProvider).locale;
    // Notifiche di Android (solo sul telefono): resta attivo per tutta la vita dell'app, senza ricostruirla.
    ref.listen(deviceNotificationsProvider, (_, _) {});
    // Notifiche push del gruppo (telefono e browser), come sopra.
    ref.listen(pushNotificationsProvider, (_, _) {});
    // Widget della schermata principale (solo sul telefono), come sopra.
    ref.listen(homeWidgetProvider, (_, _) {});
    // Contenuti condivisi da altre app (solo sul telefono), come sopra.
    ref.listen(incomingProvider, (_, _) {});
    return MaterialApp.router(
      onGenerateTitle: (_) => l10n.appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: ref.watch(appThemeProvider).mode,
      // Senza dissolvenza: i colori presi da AppColors cambiano tutti insieme, alla ricostruzione.
      themeAnimationStyle: AnimationStyle.noAnimation,
      locale: chosen,
      supportedLocales: supportedLocales,
      // Delegati di material_ui (non quelli di flutter_localizations, che localizzano il Material del framework).
      localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
      // Con "lingua del dispositivo" segue anche i cambi fatti nelle impostazioni del sistema.
      localeListResolutionCallback: (device, _) => chosen ?? resolveDeviceLocale(device),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) {
        final locale = Localizations.localeOf(context);
        applyLocale(locale);
        final brightness = Theme.of(context).brightness;
        AppColors.applyBrightness(brightness);
        // Cambiando lingua o tema si ricostruisce tutto: anche i testi presi da l10n e i colori presi da AppColors
        // fuori dai widget che dipendono dal tema.
        return KeyedSubtree(key: ValueKey((locale, brightness)), child: child!);
      },
    );
  }
}
