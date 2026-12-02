import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:workmanager/workmanager.dart';

import '../../../core/api/api_client.dart';
import '../../../core/device_platform.dart';
import '../../../core/l10n.dart';
import '../../../core/router.dart';
import '../../auth/application/auth_controller.dart';
import '../../trips/application/trip_today.dart';
import '../../trips/data/trip_realtime.dart';
import '../../trips/data/trips_repository.dart';
import '../data/notifications_repository.dart';
import '../device/background_check.dart';
import '../device/device_notifier.dart';
import '../device/device_state.dart';
import '../device/live_service.dart';
import '../device/local_notifications.dart';
import 'unread_notifications.dart';

/// Notifiche di Android disponibili: solo nell'app per Android (non nel browser né nei test sul computer).
final deviceNotificationsSupportedProvider = Provider<bool>((ref) => isAndroidDevice);

final localNotificationsProvider = Provider<LocalNotifications>((ref) => FlutterLocalNotifications());

final deviceNotificationsStoreProvider = Provider<DeviceNotificationsStore>((ref) => FileDeviceNotificationsStore());

final backgroundSessionProvider = Provider<BackgroundSession>((ref) => SecureBackgroundSession());

/// Chiede al server la sessione per il controllo in background; restituisce il suo refresh token.
final backgroundSessionIssuerProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final response = await callApi(() => ref.read(apiClientProvider).post('/api/auth/background', data: {'device': 'android-background'}));
    return (response.data as Map<String, dynamic>)['refreshToken'] as String?;
  },
);

/// Servizio in primo piano durante il viaggio e la sua sessione.
final liveServiceProvider = Provider<LiveService>((ref) => const ForegroundLiveService());

final liveSessionProvider = Provider<BackgroundSession>((ref) => SecureBackgroundSession.live());

final liveSessionIssuerProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final response = await callApi(() => ref.read(apiClientProvider).post('/api/auth/background', data: {'device': 'android-live'}));
    return (response.data as Map<String, dynamic>)['refreshToken'] as String?;
  },
);

/// Chiude sul server la sessione del controllo in background.
final backgroundSessionRevokerProvider = Provider<Future<void> Function(String refreshToken)>(
  (ref) => (token) async {
    await callApi(() => ref.read(apiClientProvider).post('/api/auth/logout', data: {'refreshToken': token}));
  },
);

/// Controllo periodico di WorkManager con l'app chiusa.
abstract interface class BackgroundScheduler {
  Future<void> register();
  Future<void> cancel();
}

class WorkmanagerScheduler implements BackgroundScheduler {
  static bool _initialized = false;

  @override
  Future<void> register() async {
    if (!_initialized) {
      await Workmanager().initialize(backgroundCheckDispatcher);
      _initialized = true;
    }
    await Workmanager().registerPeriodicTask(
      backgroundCheckTask,
      backgroundCheckTask,
      frequency: backgroundCheckInterval,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  @override
  Future<void> cancel() async {
    if (_initialized) await Workmanager().cancelByUniqueName(backgroundCheckTask);
  }
}

final backgroundSchedulerProvider = Provider<BackgroundScheduler>((ref) => WorkmanagerScheduler());

/// Controlli a intervalli (segno di vita, notifiche con l'app in background, promemoria); spenti nei test.
final deviceNotificationsTimersProvider = Provider<bool>((ref) => true);

/// Scelte e permessi per la sezione dell'account.
class DeviceNotificationsView {
  const DeviceNotificationsView({
    this.settings = const DeviceNotificationsState(),
    this.allowed = true,
    this.exactAllowed = true,
    this.batteryUnrestricted = true,
    this.ready = false,
  });

  final DeviceNotificationsState settings;

  /// Android consente all'app di mostrare notifiche (Android 13+ lo chiede all'utente).
  final bool allowed;

  /// Allarmi esatti consentiti (Android 12+; da Android 14 li concede l'utente).
  final bool exactAllowed;

  /// Batteria senza limitazioni: il servizio durante il viaggio può accendersi anche con l'app chiusa.
  final bool batteryUnrestricted;
  final bool ready;
}

final deviceNotificationsProvider = NotifierProvider<DeviceNotificationsController, DeviceNotificationsView>(DeviceNotificationsController.new);

/// Notifiche di Android mentre l'app è viva (anche in background): notifiche del gruppo appena arrivano, promemoria
/// riprogrammati quando cambiano i viaggi, segno di vita per il controllo di WorkManager, tocchi sulle notifiche.
class DeviceNotificationsController extends Notifier<DeviceNotificationsView> {
  Timer? _minute;
  Timer? _quarter;
  Timer? _debounce;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<RealtimeEvent>? _events;
  var _resumed = true;
  var _started = false;
  String? _channelsLanguage;

  @override
  DeviceNotificationsView build() {
    if (!ref.watch(deviceNotificationsSupportedProvider)) return const DeviceNotificationsView();
    final auth = ref.watch(authControllerProvider);
    ref.onDispose(_stop);
    if (auth is Authenticated) {
      // Una notifica nuova (o letta altrove) cambia il numero delle non lette: si guarda se mostrarla.
      ref.listen(unreadNotificationsProvider, (previous, next) {
        if (next != previous) checkGroup();
      });
      Future.microtask(_start);
    } else if (auth is! AuthRestoring) {
      Future.microtask(_signedOut);
    }
    return stateOrNull ?? const DeviceNotificationsView();
  }

  LocalNotifications get _notifications => ref.read(localNotificationsProvider);
  DeviceNotificationsStore get _store => ref.read(deviceNotificationsStoreProvider);
  DeviceNotifier get _notifier => DeviceNotifier(notifications: _notifications, store: _store);

  Future<void> _start() async {
    if (_started || !ref.mounted) return;
    _started = true;
    tzdata.initializeTimeZones();
    await _initChannels();
    await _heartbeat();
    await refreshPermissions();
    if (!ref.mounted) return;

    if (ref.read(deviceNotificationsTimersProvider)) {
      _minute = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
      _quarter = Timer.periodic(const Duration(minutes: 15), (_) => syncReminders());
    }
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    _events = ref.read(tripRealtimeProvider).events.listen((_) {
      // Più modifiche di fila (un riordino) diventano un solo ricalcolo.
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 5), syncReminders);
    });

    final settings = (await _store.load());
    if (settings.needsBackground) await _applyBackground(settings);
    await syncReminders();
    await syncLive();
    await _notifier.clearShown();
    if (await _notifications.launchRoute() case final route?) _open(route);
  }

  void _stop() {
    _minute?.cancel();
    _quarter?.cancel();
    _debounce?.cancel();
    _lifecycle?.dispose();
    _events?.cancel();
    _minute = _quarter = _debounce = null;
    _lifecycle = null;
    _events = null;
    _started = false;
  }

  Future<void> _initChannels() async {
    _channelsLanguage = currentLanguage;
    await _notifications.init(onTap: _open);
  }

  void _open(String route) {
    if (ref.mounted) ref.read(routerProvider).go(route);
  }

  void _onLifecycle(AppLifecycleState lifecycle) {
    final resumed = lifecycle == AppLifecycleState.resumed;
    if (resumed == _resumed) return;
    _resumed = resumed;
    if (resumed) {
      // Di ritorno dall'app: quello che c'è da leggere lo mostra l'app; i permessi possono essere cambiati.
      _notifier.clearShown();
      refreshPermissions();
      checkGroup();
      syncReminders();
      syncLive();
    }
  }

  /// Segno di vita (il controllo in background lascia fare all'app) e lingua per i testi scritti da lì.
  Future<void> _heartbeat() async {
    final settings = await _store.load();
    await _store.save(settings.copyWith(aliveAt: DateTime.now(), language: currentLanguage));
    if (ref.mounted) {
      state = DeviceNotificationsView(
        settings: settings,
        allowed: state.allowed,
        exactAllowed: state.exactAllowed,
        batteryUnrestricted: state.batteryUnrestricted,
        ready: true,
      );
    }
  }

  Future<void> _tick() async {
    await _heartbeat();
    if (_channelsLanguage != currentLanguage) await _initChannels();
    if (!_resumed) await checkGroup();
  }

  /// Notifiche del gruppo arrivate: sul telefono se l'app non è davanti agli occhi, altrimenti solo segnate come viste.
  Future<void> checkGroup() async {
    if (!ref.mounted || !(await _store.load()).groupEnabled) return;
    try {
      final page = await ref.read(notificationsRepositoryProvider).list();
      await _notifier.showNew(page.items, visible: _resumed);
    } catch (_) {
      // Offline o server non raggiungibile: si riprova al giro successivo.
    }
  }

  /// Promemoria dei prossimi giorni dai viaggi (anche dai dati salvati per l'offline).
  Future<void> syncReminders() async {
    if (!ref.mounted) return;
    try {
      final settings = await _store.load();
      final trips = settings.remindersEnabled ? await loadUpcomingTrips(ref.read(tripsRepositoryProvider), DateTime.now()) : const <Never>[];
      final auth = ref.read(authControllerProvider);
      await _notifier.syncReminders(trips, userId: auth is Authenticated ? auth.user.id : null);
    } catch (_) {
      // Senza dati dei viaggi restano i promemoria già programmati.
    }
  }

  Future<void> refreshPermissions() async {
    final allowed = await _notifications.notificationsAllowed();
    final exact = await _notifications.exactAlarmsAllowed();
    final battery = await ref.read(liveServiceProvider).batteryUnrestricted();
    if (!ref.mounted) return;
    state = DeviceNotificationsView(settings: await _store.load(), allowed: allowed, exactAllowed: exact, batteryUnrestricted: battery, ready: true);
  }

  /// Servizio in primo piano: acceso durante il viaggio (dal giorno prima della partenza all'ultimo giorno) se la
  /// scelta è accesa, spento altrimenti.
  Future<void> syncLive() async {
    if (!ref.mounted) return;
    final live = ref.read(liveServiceProvider);
    try {
      var settings = await _store.load();
      if (!settings.liveWanted) {
        await live.stop();
        return;
      }
      final now = ref.read(tripClockProvider)();
      final until = liveUntilOf(await ref.read(tripsRepositoryProvider).list(), now);
      settings = (await _store.load()).copyWith(liveUntil: () => until);
      await _store.save(settings);
      if (!settings.liveNow(now)) {
        await live.stop();
        return;
      }
      final session = ref.read(liveSessionProvider);
      if (await session.read() == null) {
        final token = await ref.read(liveSessionIssuerProvider)();
        if (token == null) return;
        await session.write(token);
      }
      await live.start();
    } catch (_) {
      // Offline: si riprova al prossimo ritorno nell'app o dal controllo periodico.
    }
  }

  Future<void> setGroup(bool enabled) async {
    final settings = (await _store.load()).copyWith(groupEnabled: enabled, lastSeen: enabled ? DateTime.now() : null);
    await _save(settings);
    if (!enabled) await _notifier.clearAll(reminders: false);
    await syncLive();
  }

  /// Notifiche del gruppo subito durante il viaggio. Accendendole si chiede la batteria senza limitazioni, perché il
  /// servizio possa partire da solo all'inizio del viaggio; spegnendole si chiude anche la sua sessione.
  Future<void> setLive(bool enabled) async {
    await _store.save((await _store.load()).copyWith(liveEnabled: enabled));
    final live = ref.read(liveServiceProvider);
    if (enabled) {
      if (!await live.batteryUnrestricted()) await live.requestBatteryUnrestricted();
      await refreshPermissions();
      await syncLive();
    } else {
      await live.stop();
      await _revokeLiveSession();
      await refreshPermissions();
    }
  }

  Future<void> requestBatteryUnrestricted() async {
    await ref.read(liveServiceProvider).requestBatteryUnrestricted();
    await refreshPermissions();
  }

  Future<void> setReminders(bool enabled) async {
    await _save((await _store.load()).copyWith(remindersEnabled: enabled));
    await syncReminders();
  }

  Future<void> setLead(int minutes) async {
    await _save((await _store.load()).copyWith(leadMinutes: minutes));
    await syncReminders();
  }

  Future<void> requestPermission() async {
    await _notifications.requestNotifications();
    await refreshPermissions();
  }

  /// Apre le impostazioni di Android per gli allarmi esatti; al ritorno nell'app si rilegge il permesso.
  Future<void> requestExactAlarms() async {
    await _notifications.requestExactAlarms();
    await refreshPermissions();
  }

  Future<void> _save(DeviceNotificationsState settings) async {
    await _store.save(settings);
    if (settings.anyEnabled && !await _notifications.notificationsAllowed()) await _notifications.requestNotifications();
    await refreshPermissions();
    await _applyBackground(settings);
  }

  /// Widget aggiunto o tolto dalla schermata principale: con un widget il controllo in background serve anche con
  /// le notifiche spente, per tenerlo aggiornato ad app chiusa.
  Future<void> setWidgetActive(bool active) async {
    final settings = await _store.load();
    if (settings.widgetActive == active) return;
    final updated = settings.copyWith(widgetActive: active);
    await _store.save(updated);
    await _applyBackground(updated);
  }

  /// Con almeno una scelta accesa (o un widget) serve il controllo periodico con la sua sessione; con tutto spento si
  /// chiudono.
  Future<void> _applyBackground(DeviceNotificationsState settings) async {
    final session = ref.read(backgroundSessionProvider);
    final scheduler = ref.read(backgroundSchedulerProvider);
    try {
      if (settings.needsBackground) {
        if (await session.read() == null) {
          final token = await ref.read(backgroundSessionIssuerProvider)();
          if (token != null) await session.write(token);
        }
        await scheduler.register();
      } else {
        await scheduler.cancel();
        await _revokeSession();
      }
    } catch (_) {
      // Offline: la sessione si chiede al prossimo avvio; intanto l'app viva fa da sola.
    }
  }

  Future<void> _revokeLiveSession() async {
    final session = ref.read(liveSessionProvider);
    final token = await session.read();
    if (token == null) return;
    await session.write(null);
    try {
      await ref.read(backgroundSessionRevokerProvider)(token);
    } catch (_) {
      // Il token scade da solo.
    }
  }

  Future<void> _revokeSession() async {
    final session = ref.read(backgroundSessionProvider);
    final token = await session.read();
    if (token == null) return;
    await session.write(null);
    try {
      await ref.read(backgroundSessionRevokerProvider)(token);
    } catch (_) {
      // Il token scade da solo.
    }
  }

  /// Uscendo dall'account: niente più notifiche né promemoria su questo telefono, scelte azzerate.
  Future<void> _signedOut() async {
    final settings = await _store.load();
    if (!settings.needsBackground && !settings.liveEnabled && settings.reminderIds.isEmpty && settings.shownGroupIds.isEmpty) return;
    await _notifier.clearAll();
    await _store.save(const DeviceNotificationsState());
    try {
      await ref.read(liveServiceProvider).stop();
      await ref.read(backgroundSchedulerProvider).cancel();
      await _revokeSession();
      await _revokeLiveSession();
    } catch (_) {
      // Meglio comunque azzerare le scelte sul telefono.
    }
    if (ref.mounted) state = const DeviceNotificationsView(ready: true);
  }
}
