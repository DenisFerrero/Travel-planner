import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../offline/offline_store.dart';

/// Tema scelto: quello del dispositivo oppure uno fisso.
enum AppThemeChoice {
  system,
  light,
  dark;

  ThemeMode get mode => switch (this) {
        system => ThemeMode.system,
        light => ThemeMode.light,
        dark => ThemeMode.dark,
      };
}

final appThemeProvider = NotifierProvider<AppThemeController, AppThemeChoice>(AppThemeController.new);

/// Tema scelto, salvato sul dispositivo come la lingua (resta anche uscendo dall'account).
class AppThemeController extends Notifier<AppThemeChoice> {
  static const _key = 'theme';

  @override
  AppThemeChoice build() {
    ref.read(offlineStoreProvider).setting(_key).then((value) {
      final saved = AppThemeChoice.values.where((t) => t.name == value).firstOrNull;
      if (saved != null && ref.mounted) state = saved;
    }).catchError((_) {});
    return AppThemeChoice.system;
  }

  Future<void> set(AppThemeChoice choice) async {
    state = choice;
    await ref.read(offlineStoreProvider).setSetting(_key, choice.name);
  }
}
