import 'dart:async';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:signalr_netcore/signalr_client.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/config.dart';
import '../../../core/l10n.dart';
import '../../auth/data/auth_repository.dart';
import '../../trips/data/trip_models.dart';
import '../../trips/data/trips_repository.dart';
import '../data/notifications_repository.dart';
import 'background_check.dart';
import 'device_notifier.dart';
import 'device_state.dart';
import 'local_notifications.dart';

/// Se il servizio in primo piano ha dato segni di vita da meno di così, le notifiche del gruppo le mostra lui.
const liveWindow = Duration(minutes: 12);

/// Ogni quanto il servizio si guarda intorno: segno di vita, viaggio finito, connessione da riaprire.
const liveRepeat = Duration(minutes: 5);

/// Fine della finestra "in viaggio" che contiene [now]: dal giorno prima della partenza fino a fine dell'ultimo giorno
/// (ora del telefono). Con più viaggi in corso vale quello che finisce più tardi; null se non c'è un viaggio in corso.
DateTime? liveUntilOf(Iterable<TripSummary> trips, DateTime now) {
  DateTime? until;
  for (final trip in trips) {
    final from = DateTime(trip.startDate.year, trip.startDate.month, trip.startDate.day - 1);
    final to = DateTime(trip.endDate.year, trip.endDate.month, trip.endDate.day + 1);
    if (!now.isBefore(from) && now.isBefore(to) && (until == null || to.isAfter(until))) until = to;
  }
  return until;
}

/// Servizio in primo piano di Android che tiene aperto il canale in tempo reale durante il viaggio. Interfaccia per i
/// test.
abstract interface class LiveService {
  Future<bool> running();

  /// Avvia il servizio; false se Android non lo consente (da background serve la batteria senza limitazioni).
  Future<bool> start();

  Future<void> stop();

  /// L'app è esclusa dall'ottimizzazione della batteria: può avviare il servizio anche dal controllo periodico.
  Future<bool> batteryUnrestricted();

  /// Chiede ad Android (finestra di sistema) di usare la batteria senza limitazioni.
  Future<void> requestBatteryUnrestricted();
}

class ForegroundLiveService implements LiveService {
  const ForegroundLiveService();

  void _init() => FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: 'live',
      channelName: l10n.liveChannelName,
      channelDescription: l10n.liveChannelDescription,
      channelImportance: NotificationChannelImportance.MIN,
      priority: NotificationPriority.MIN,
      onlyAlertOnce: true,
    ),
    iosNotificationOptions: const IOSNotificationOptions(showNotification: false),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.repeat(liveRepeat.inMilliseconds),
      autoRunOnBoot: true,
      autoRunOnMyPackageReplaced: true,
      // Niente blocchi su CPU e Wi-Fi: i pacchetti in arrivo dal server svegliano il telefono da soli.
      allowWakeLock: false,
      allowWifiLock: false,
    ),
  );

  @override
  Future<bool> running() => FlutterForegroundTask.isRunningService;

  @override
  Future<bool> start() async {
    if (await running()) return true;
    _init();
    final result = await FlutterForegroundTask.startService(
      serviceId: 4701,
      serviceTypes: const [ForegroundServiceTypes.specialUse],
      notificationTitle: l10n.liveServiceTitle,
      notificationText: l10n.liveServiceText,
      notificationIcon: const NotificationIcon(metaDataName: 'travel_planner.live_icon'),
      notificationInitialRoute: '/',
      callback: liveServiceCallback,
    );
    return result is ServiceRequestSuccess;
  }

  @override
  Future<void> stop() async {
    if (await running()) await FlutterForegroundTask.stopService();
  }

  @override
  Future<bool> batteryUnrestricted() => FlutterForegroundTask.isIgnoringBatteryOptimizations;

  @override
  Future<void> requestBatteryUnrestricted() async {
    await FlutterForegroundTask.requestIgnoreBatteryOptimization();
  }
}

/// Punto d'ingresso del servizio, in un isolate separato dall'app.
@pragma('vm:entry-point')
void liveServiceCallback() => FlutterForegroundTask.setTaskHandler(LiveTaskHandler());

/// Cosa fa il servizio a ogni occasione (avvio, notifica segnalata dal server, giro periodico), senza la connessione:
/// così si prova senza telefono.
class LiveWatcher {
  LiveWatcher({
    required this.store,
    required this.session,
    required this.notifications,
    Future<({String accessToken, String? refreshToken})> Function(String refreshToken)? refresh,
    Future<List<AppNotification>> Function(String accessToken)? fetchNotifications,
    Future<List<TripSummary>> Function(String accessToken)? fetchTrips,
    DateTime Function()? clock,
  }) : _refresh = refresh ?? _refreshWithApi,
       _fetchNotifications = fetchNotifications ?? ((token) async => (await NotificationsRepository(_dio(token)).list()).items),
       _fetchTrips = fetchTrips ?? ((token) => TripsRepository(_dio(token)).list()),
       _clock = clock ?? DateTime.now;

  final DeviceNotificationsStore store;
  final BackgroundSession session;
  final LocalNotifications notifications;
  final Future<({String accessToken, String? refreshToken})> Function(String refreshToken) _refresh;
  final Future<List<AppNotification>> Function(String accessToken) _fetchNotifications;
  final Future<List<TripSummary>> Function(String accessToken) _fetchTrips;
  final DateTime Function() _clock;

  String? _accessToken;
  DateTime? _renewAt;

  static Future<({String accessToken, String? refreshToken})> _refreshWithApi(String refreshToken) async {
    final session = await AuthRepository().refresh(refreshToken);
    return (accessToken: session.accessToken, refreshToken: session.refreshToken);
  }

  static Dio _dio(String token) => createDio()..options.headers['Authorization'] = 'Bearer $token';

  /// Token d'accesso valido (si rinnova poco prima che scada); null se la sessione non vale più.
  Future<String?> accessToken() async {
    if (_accessToken case final token? when _clock().isBefore(_renewAt!)) return token;
    final refreshToken = await session.read();
    if (refreshToken == null) return null;
    try {
      final renewed = await _refresh(refreshToken);
      await session.write(renewed.refreshToken);
      _accessToken = renewed.accessToken;
      // Il server lo dà per 15 minuti: si rinnova prima.
      _renewAt = _clock().add(const Duration(minutes: 10));
      return _accessToken;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await session.write(null);
        _accessToken = null;
        return null;
      }
      rethrow;
    }
  }

  /// Un giro: false se il servizio deve spegnersi (scelta spenta, viaggio finito, sessione revocata).
  Future<bool> check() async {
    var state = await store.load();
    if (!state.liveWanted) return false;
    final now = _clock();
    applyLocale(Locale(state.language));
    final String? token;
    try {
      token = await accessToken();
    } catch (_) {
      // Rete assente: si resta accesi finché dura il viaggio e si riprova al giro successivo.
      return state.liveNow(now);
    }
    if (token == null) return false;

    try {
      if (!state.liveNow(now)) {
        // Finito un viaggio: forse ne comincia subito un altro.
        final until = liveUntilOf(await _fetchTrips(token), now);
        state = state.copyWith(liveUntil: () => until);
        await store.save(state);
        if (!state.liveNow(now)) return false;
      }
      await store.save(state.copyWith(liveAt: () => now));
      // App viva: le notifiche le mostra lei.
      if (state.aliveAt case final alive? when now.difference(alive) < aliveWindow) return true;
      final notifier = DeviceNotifier(notifications: notifications, store: store, clock: _clock);
      await notifier.showNew(await _fetchNotifications(token));
    } catch (_) {
      // Server non raggiungibile: al prossimo segnale o giro.
    }
    return true;
  }

  /// Il servizio si è spento: il controllo periodico torna a mostrare le notifiche.
  Future<void> stopped() async {
    final state = await store.load();
    await store.save(state.copyWith(liveAt: () => null));
  }
}

/// Il servizio: connessione all'hub del server, che segnala le notifiche nuove dell'utente appena nascono.
class LiveTaskHandler extends TaskHandler {
  LiveWatcher? _watcher;
  HubConnection? _connection;
  Future<bool>? _running;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    DartPluginRegistrant.ensureInitialized();
    tzdata.initializeTimeZones();
    final notifications = FlutterLocalNotifications();
    await notifications.init();
    _watcher = LiveWatcher(store: FileDeviceNotificationsStore(), session: SecureBackgroundSession.live(), notifications: notifications);
    if (await _check()) await _connect();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    unawaited(_check().then((on) => on ? _connect() : null));
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _connection?.stop();
    _connection = null;
    await _watcher?.stopped();
  }

  /// Un giro alla volta: più segnali di fila diventano uno solo. False se il servizio si spegne.
  Future<bool> _check() {
    return _running ??= () async {
      try {
        final on = await _watcher!.check();
        if (!on) await FlutterForegroundTask.stopService();
        return on;
      } finally {
        _running = null;
      }
    }();
  }

  Future<void> _connect() async {
    final connection = _connection ??= _build();
    if (connection.state != HubConnectionState.Disconnected) return;
    try {
      await connection.start();
    } catch (e) {
      // Riprova il prossimo giro.
      debugPrint('Collegamento in viaggio non riuscito: $e');
    }
  }

  HubConnection _build() {
    final connection = HubConnectionBuilder()
        .withUrl('$apiBaseUrl/hubs/trips', options: HttpConnectionOptions(accessTokenFactory: () async => await _watcher!.accessToken() ?? ''))
        .withAutomaticReconnect(retryDelays: [0, 5000, 30000, 60000])
        .build();
    // Con lo schermo spento i timer arrivano in ritardo: si aspetta di più prima di dare la connessione per persa.
    connection.serverTimeoutInMilliseconds = 90000;
    connection.on('NotificationsChanged', (_) => _check());
    // Durante l'interruzione possono essere nate notifiche.
    connection.onreconnected(({connectionId}) => _check());
    return connection;
  }
}
