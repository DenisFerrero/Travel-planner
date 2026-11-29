import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../l10n.dart';

/// Salva la lingua nel profilo, così anche le email del server arrivano in quella lingua.
final profileLanguageSaverProvider = Provider<Future<void> Function(String language)>(
  (ref) => (language) => ref.read(apiClientProvider).patch<void>('/api/me', data: {'locale': language}),
);

/// Cambia lingua dell'app e, se c'è un utente collegato, del suo profilo (senza bloccare se manca la rete).
Future<void> changeLanguage(WidgetRef ref, AppLanguage language, {bool signedIn = true}) async {
  await ref.read(appLanguageProvider.notifier).set(language);
  if (!signedIn) return;
  final effective = language.locale?.languageCode ?? resolveDeviceLocale(WidgetsBinding.instance.platformDispatcher.locales).languageCode;
  try {
    await ref.read(profileLanguageSaverProvider)(effective);
  } catch (_) {
    // Offline o server non raggiungibile: la lingua dell'app è cambiata comunque.
  }
}

/// Pulsante per passare all'altra lingua (schermata di accesso).
class LanguageToggle extends ConsumerWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = currentLanguage == 'it' ? AppLanguage.en : AppLanguage.it;
    return TextButton.icon(
      onPressed: () => changeLanguage(ref, other, signedIn: false),
      icon: const Icon(Icons.translate, size: 20),
      // Il nome della lingua è sempre scritto in quella lingua.
      label: Text(other == AppLanguage.en ? 'English' : 'Italiano'),
    );
  }
}
