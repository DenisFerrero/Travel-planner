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

/// Pulsanti per passare alle altre lingue (schermata di accesso).
class LanguageToggle extends ConsumerWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final others = [for (final l in AppLanguage.values) if (l != AppLanguage.system && l.name != currentLanguage) l];
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.translate, size: 20)),
        for (final language in others)
          TextButton(
            onPressed: () => changeLanguage(ref, language, signedIn: false),
            child: Text(language.nativeName),
          ),
      ],
    );
  }
}
