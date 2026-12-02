import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:workmanager/workmanager.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/l10n.dart';
import '../../auth/data/auth_repository.dart';
import '../../home_widget/home_widget_store.dart';
import '../../trips/data/trips_repository.dart';
import '../data/notifications_repository.dart';
import 'device_notifier.dart';
import 'device_state.dart';
import 'live_service.dart';
import 'local_notifications.dart';

/// Nome del lavoro periodico registrato in WorkManager.
const backgroundCheckTask = 'travel-planner-notifications';

/// Ogni quanto Android esegue il controllo con l'app chiusa (15 minuti è il minimo che WorkManager concede; in
/// risparmio energetico, Doze, può tardare anche di più).
const backgroundCheckInterval = Duration(minutes: 15);

/// Se l'app ha dato segni di vita da meno di così, è lei a occuparsi delle notifiche.
const aliveWindow = Duration(minutes: 3);

/// Sessione propria del controllo in background (vedi POST /api/auth/background): un refresh token diverso da
/// quello dell'app, così i due non si contendono lo stesso token, che il server ruota a ogni uso.
abstract interface class BackgroundSession {
  Future<String?> read();
  Future<void> write(String? refreshToken);
}

class SecureBackgroundSession implements BackgroundSession {
  SecureBackgroundSession() : _key = 'background_refresh_token';

  /// Sessione del servizio in primo piano durante il viaggio: separata da quella del controllo periodico, perché i
  /// due possono rinnovarla insieme e il server ruota il refresh token a ogni uso.
  SecureBackgroundSession.live() : _key = 'live_refresh_token';

  final String _key;
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? refreshToken) => refreshToken == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: refreshToken);
}

/// Punto d'ingresso di WorkManager, in un isolate separato dall'app.
@pragma('vm:entry-point')
void backgroundCheckDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await runBackgroundCheck();
    } catch (e) {
      // Un errore (rete, server) non deve far riprovare WorkManager a raffica: si aspetta il giro successivo.
      debugPrint('Controllo notifiche non riuscito: $e');
    }
    return true;
  });
}

/// Un giro del controllo con l'app chiusa: notifiche nuove del gruppo, promemoria aggiornati e, durante il viaggio,
/// il servizio in primo piano acceso.
Future<void> runBackgroundCheck({
  DeviceNotificationsStore? store,
  BackgroundSession? session,
  LocalNotifications? notifications,
  HomeWidgetStore? widgetStore,
  LiveService? live,
  DateTime Function() clock = DateTime.now,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  store ??= FileDeviceNotificationsStore();
  session ??= SecureBackgroundSession();
  final state = await store.load();
  if (!state.needsBackground) return;
  if (state.aliveAt case final alive? when clock().difference(alive) < aliveWindow) return;

  applyLocale(Locale(state.language));
  final refreshToken = await session.read();
  if (refreshToken == null) return;
  final String accessToken;
  final String userId;
  try {
    final renewed = await AuthRepository().refresh(refreshToken);
    await session.write(renewed.refreshToken);
    accessToken = renewed.accessToken;
    userId = renewed.user.id;
  } on ApiException catch (e) {
    // Sessione revocata o scaduta: si smette finché l'app non ne chiede una nuova.
    if (e.statusCode == 401) await session.write(null);
    return;
  }

  final dio = createDio()..options.headers['Authorization'] = 'Bearer $accessToken';
  tzdata.initializeTimeZones();
  final local = notifications ?? FlutterLocalNotifications();
  await local.init();
  final notifier = DeviceNotifier(notifications: local, store: store, clock: clock);
  // Servizio in primo piano vivo: le notifiche del gruppo le mostra lui.
  final liveFresh = state.liveAt != null && clock().difference(state.liveAt!) < liveWindow;
  if (state.groupEnabled && !liveFresh) {
    await notifier.showNew((await NotificationsRepository(dio).list()).items);
  }
  if (state.liveWanted && !liveFresh) {
    // Inizio del viaggio con l'app chiusa: il servizio si accende da qui (Android lo consente solo se l'app usa la
    // batteria senza limitazioni).
    try {
      final until = liveUntilOf(await TripsRepository(dio).list(), clock());
      final updated = (await store.load()).copyWith(liveUntil: () => until);
      await store.save(updated);
      final service = live ?? const ForegroundLiveService();
      if (updated.liveNow(clock()) && !await service.running()) await service.start();
    } catch (e) {
      // Promemoria e widget vanno aggiornati comunque.
      debugPrint('Servizio durante il viaggio non avviato: $e');
    }
  }
  if (state.remindersEnabled) {
    await notifier.syncReminders(await loadUpcomingTrips(TripsRepository(dio), clock()), userId: userId);
  }
  // Il widget rilegge il file da solo (al cambio di voce o ogni mezz'ora): da qui non si può chiedergli di ridisegnarsi.
  if (state.widgetActive) await writeHomeWidget(TripsRepository(dio), widgetStore ?? FileHomeWidgetStore(), clock());
}
