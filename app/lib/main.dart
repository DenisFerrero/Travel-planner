import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/l10n.dart';
import 'core/router.dart';
import 'core/theme/app_theme.dart';
import 'features/home_widget/home_widget_controller.dart';
import 'features/notifications/application/device_notifications.dart';

void main() {
  runApp(const ProviderScope(child: TravelPlannerApp()));
}

class TravelPlannerApp extends ConsumerWidget {
  const TravelPlannerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(appLanguageProvider).locale;
    // Notifiche di Android (solo sul telefono): resta attivo per tutta la vita dell'app, senza ricostruirla.
    ref.listen(deviceNotificationsProvider, (_, _) {});
    // Widget della schermata principale (solo sul telefono), come sopra.
    ref.listen(homeWidgetProvider, (_, _) {});
    return MaterialApp.router(
      onGenerateTitle: (_) => l10n.appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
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
        // Cambiando lingua si ricostruisce tutto: anche i testi presi da l10n fuori dai widget.
        return KeyedSubtree(key: ValueKey(locale), child: child!);
      },
    );
  }
}
