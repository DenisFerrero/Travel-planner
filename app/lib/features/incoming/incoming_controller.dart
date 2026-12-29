import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device_platform.dart';
import '../../core/router.dart';
import '../auth/application/auth_controller.dart';
import 'incoming_platform.dart';
import 'incoming_sheets.dart';

/// Condivisione da altre app: solo nell'app per Android.
final incomingSupportedProvider = Provider<bool>((ref) => isAndroidDevice);

final incomingProvider = NotifierProvider<IncomingController, void>(IncomingController.new);

/// Apre quello che un'altra app ha condiviso, dopo aver aspettato server e accesso. Il contenuto resta in Android
/// finché qualcuno è dentro; uscendo dall'account si butta, così non lo vede chi entra dopo.
class IncomingController extends Notifier<void> {
  String? _user;
  var _showing = false;

  @override
  void build() {
    if (!ref.watch(incomingSupportedProvider)) return;
    _platform.onIncoming(_show);
    ref.listen(authControllerProvider, (_, auth) => _onAuth(auth), fireImmediately: true);
  }

  IncomingPlatform get _platform => ref.read(incomingPlatformProvider);

  void _onAuth(AuthState auth) {
    switch (auth) {
      case Authenticated(:final user):
        final changed = _user != null && _user != user.id;
        _user = user.id;
        Future.microtask(() async {
          if (changed) await _discard();
          await _show();
        });
      case AuthRestoring():
        break;
      case Unauthenticated() || NeedsServer():
        // All'avvio senza accesso quello che si è condiviso aspetta; dopo un'uscita no.
        if (_user != null) Future.microtask(_discard);
        _user = null;
    }
  }

  Future<void> _discard() async {
    try {
      await _platform.discard();
    } catch (_) {
      // Canale assente (test, web).
    }
  }

  Future<void> _show() async {
    // Uno alla volta: il secondo si prende quando si chiude il primo.
    if (_showing || !ref.mounted || ref.read(authControllerProvider) is! Authenticated) return;
    _showing = true;
    try {
      final context = await _readyContext();
      while (context != null && context.mounted && ref.mounted && ref.read(authControllerProvider) is Authenticated) {
        final share = await _platform.take();
        if (share == null || !context.mounted) break;
        await showIncoming(context, share);
      }
    } catch (_) {
      // Canale assente (test, web): niente da mostrare.
    } finally {
      _showing = false;
    }
  }

  /// Il navigatore, quando la schermata d'avvio ha lasciato il posto a quella dei viaggi: un foglio aperto prima
  /// sparirebbe con lei.
  Future<BuildContext?> _readyContext() async {
    final router = ref.read(routerProvider);
    var settled = false;
    for (var frame = 0; frame < 60; frame++) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      final path = router.routerDelegate.currentConfiguration.uri.path;
      final ready = context != null && path.isNotEmpty && !const {'/', '/splash', '/login', '/server'}.contains(path);
      // L'indirizzo cambia prima delle pagine: si aspetta che il fotogramma dopo le abbia sostituite.
      if (ready && settled) return context;
      settled = ready;
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
      if (!ref.mounted) return null;
    }
    return null;
  }
}
