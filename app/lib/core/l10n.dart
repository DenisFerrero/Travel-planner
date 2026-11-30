import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import 'offline/offline_store.dart';

export '../l10n/app_localizations.dart';

/// Lingue dell'app: italiano (lingua di partenza dei testi), inglese e spagnolo.
const supportedLocales = [Locale('it'), Locale('en'), Locale('es')];

AppLocalizations _current = lookupAppLocalizations(const Locale('it'));

/// Testi nella lingua attuale. Globale perché servono anche fuori dai widget (formattazione, modelli, errori):
/// cambiando lingua l'app ricostruisce tutto l'albero (vedi TravelPlannerApp), quindi nessun testo resta indietro.
AppLocalizations get l10n => _current;

/// Lingua attuale ("it", "en" o "es").
String get currentLanguage => _current.localeName;

void applyLocale(Locale locale) => _current = lookupAppLocalizations(locale);

/// Lingua del dispositivo se supportata, altrimenti inglese.
Locale resolveDeviceLocale(List<Locale>? device) {
  for (final locale in device ?? const <Locale>[]) {
    if (supportedLocales.any((s) => s.languageCode == locale.languageCode)) return Locale(locale.languageCode);
  }
  return const Locale('en');
}

/// Scelta dell'utente: lingua del dispositivo oppure una lingua fissa.
enum AppLanguage {
  system,
  it,
  en,
  es;

  Locale? get locale => this == system ? null : Locale(name);

  /// Nome della lingua scritto in quella lingua, per ritrovarla anche se non si capisce quella attuale.
  String get nativeName => switch (this) {
        system => '',
        it => 'Italiano',
        en => 'English',
        es => 'Español',
      };
}

final appLanguageProvider = NotifierProvider<AppLanguageController, AppLanguage>(AppLanguageController.new);

/// Lingua scelta, salvata sul dispositivo (resta anche uscendo dall'account).
class AppLanguageController extends Notifier<AppLanguage> {
  static const _key = 'language';

  @override
  AppLanguage build() {
    ref.read(offlineStoreProvider).setting(_key).then((value) {
      final saved = AppLanguage.values.where((l) => l.name == value).firstOrNull;
      if (saved != null && ref.mounted) state = saved;
    }).catchError((_) {});
    return AppLanguage.system;
  }

  Future<void> set(AppLanguage language) async {
    state = language;
    await ref.read(offlineStoreProvider).setSetting(_key, language.name);
  }
}
