import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device_platform.dart';
import '../../core/router.dart';
import '../auth/application/auth_controller.dart';
import '../notifications/application/device_notifications.dart';
import '../trips/application/trip_today.dart';
import '../trips/data/trip_realtime.dart';
import '../trips/data/trips_repository.dart';
import 'home_widget_data.dart';
import 'home_widget_store.dart';

/// Widget della schermata principale: solo nell'app per Android.
final homeWidgetSupportedProvider = Provider<bool>((ref) => isAndroidDevice);

final homeWidgetStoreProvider = Provider<HomeWidgetStore>((ref) => FileHomeWidgetStore());

final homeWidgetPlatformProvider = Provider<HomeWidgetPlatform>((ref) => ChannelHomeWidgetPlatform());

/// Aggiornamenti a intervalli mentre l'app è aperta; spenti nei test.
final homeWidgetTimersProvider = Provider<bool>((ref) => true);

final homeWidgetProvider = NotifierProvider<HomeWidgetController, HomeWidgetSnapshot?>(HomeWidgetController.new);

/// Tiene aggiornati i dati del widget mentre l'app è viva: all'avvio, quando l'app va in secondo piano (è il momento
/// in cui si guarda la schermata principale), al ritorno, quando un viaggio cambia e ogni quarto d'ora. Con l'app
/// chiusa ci pensa il controllo in background (vedi runBackgroundCheck). Gestisce anche il tocco sul widget.
class HomeWidgetController extends Notifier<HomeWidgetSnapshot?> {
  Timer? _timer;
  Timer? _debounce;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<RealtimeEvent>? _events;
  var _started = false;

  @override
  HomeWidgetSnapshot? build() {
    if (!ref.watch(homeWidgetSupportedProvider)) return null;
    final auth = ref.watch(authControllerProvider);
    ref.onDispose(_stop);
    if (auth is Authenticated) {
      Future.microtask(_start);
    } else if (auth is! AuthRestoring) {
      Future.microtask(_signedOut);
    }
    return stateOrNull;
  }

  HomeWidgetPlatform get _platform => ref.read(homeWidgetPlatformProvider);

  Future<void> _start() async {
    if (_started || !ref.mounted) return;
    _started = true;
    _platform.onOpen(_open);
    if (ref.read(homeWidgetTimersProvider)) _timer = Timer.periodic(const Duration(minutes: 15), (_) => update());
    _lifecycle = AppLifecycleListener(
      onResume: update,
      // Uscendo dall'app (tasto Home) il widget mostra subito le ultime modifiche.
      onHide: update,
    );
    _events = ref.read(tripRealtimeProvider).events.where((e) => e is TripChanged).listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 5), update);
    });
    await update();
    try {
      if (await _platform.launchRoute() case final route?) _open(route);
    } catch (_) {
      // Canale assente (test, web): nessun tocco da gestire.
    }
  }

  void _stop() {
    _timer?.cancel();
    _debounce?.cancel();
    _lifecycle?.dispose();
    _events?.cancel();
    _timer = _debounce = null;
    _lifecycle = null;
    _events = null;
    _started = false;
  }

  void _open(String route) {
    if (ref.mounted) ref.read(routerProvider).go(route);
  }

  /// Ricalcola e scrive i dati, poi chiede al widget di ridisegnarsi.
  Future<void> update() async {
    if (!ref.mounted) return;
    try {
      final me = switch (ref.read(authControllerProvider)) {
        Authenticated(:final user) => user.id,
        _ => null,
      };
      bool stillIn() => ref.mounted && switch (ref.read(authControllerProvider)) {
        Authenticated(:final user) => user.id == me,
        _ => me == null,
      };
      final snapshot = await writeHomeWidget(ref.read(tripsRepositoryProvider), ref.read(homeWidgetStoreProvider), ref.read(tripClockProvider)(),
          me: me, stillIn: stillIn);
      if (!stillIn()) return;
      state = snapshot;
      await _refreshPlatform();
    } catch (_) {
      // Senza viaggi leggibili (offline al primo avvio) resta quello che c'era.
    }
  }

  /// Ridisegno e, se un widget è stato aggiunto o tolto, controllo in background acceso o spento di conseguenza.
  Future<void> _refreshPlatform() async {
    try {
      await _platform.refresh();
      final installed = await _platform.installed();
      if (ref.mounted) await ref.read(deviceNotificationsProvider.notifier).setWidgetActive(installed > 0);
    } catch (_) {
      // Canale assente (test, web).
    }
  }

  /// Fuori dall'account il widget invita ad accedere (niente viaggi di chi è uscito).
  Future<void> _signedOut() async {
    final snapshot = HomeWidgetSnapshot.signedOut(ref.read(tripClockProvider)());
    await ref.read(homeWidgetStoreProvider).save(snapshot);
    if (!ref.mounted) return;
    state = snapshot;
    try {
      await _platform.refresh();
    } catch (_) {
      // Canale assente (test, web).
    }
  }
}
