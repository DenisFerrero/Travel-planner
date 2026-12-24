import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:signalr_netcore/signalr_client.dart';

import '../../../core/config.dart';
import '../../auth/application/auth_controller.dart';

/// Chi sta guardando il viaggio e quale giornata.
class Viewer {
  const Viewer({required this.userId, required this.displayName, this.dayId});

  final String userId;
  final String displayName;
  final String? dayId;

  factory Viewer.fromJson(Map<String, dynamic> json) =>
      Viewer(userId: json['userId'] as String, displayName: json['displayName'] as String, dayId: json['dayId'] as String?);
}

sealed class RealtimeEvent {
  const RealtimeEvent(this.tripId);

  final String tripId;
}

/// Modifica salvata da qualcuno (anche da un'altra scheda dello stesso utente).
class TripChanged extends RealtimeEvent {
  const TripChanged(super.tripId, {required this.version, required this.userId});

  final int version;
  final String userId;
}

class PresenceChanged extends RealtimeEvent {
  const PresenceChanged(super.tripId, this.viewers);

  final List<Viewer> viewers;
}

class TripDeleted extends RealtimeEvent {
  const TripDeleted(super.tripId);
}

class AccessRevoked extends RealtimeEvent {
  const AccessRevoked(super.tripId);
}

/// Connessione ripresa dopo un'interruzione: le modifiche nel frattempo vanno ricaricate.
class Resynced extends RealtimeEvent {
  const Resynced(super.tripId);
}

enum RealtimeStatus { connecting, connected, reconnecting, offline }

/// Canale in tempo reale con il server (hub SignalR /hubs/trips).
abstract class TripRealtime {
  Stream<RealtimeEvent> get events;

  Stream<RealtimeStatus> get statusChanges;

  RealtimeStatus get status;

  /// Il server segnala nuove notifiche per l'utente (solo mentre la connessione è aperta).
  Stream<void> get notificationsChanged;

  /// Entra nel viaggio aperto; restituisce chi lo sta guardando.
  Future<List<Viewer>> join(String tripId, String dayId);

  Future<void> viewDay(String tripId, String dayId);

  Future<void> leave(String tripId);
}

final tripRealtimeProvider = Provider<TripRealtime>((ref) {
  // Con un'altra persona la connessione si rifà: quella di prima è aperta con il suo accesso e riceverebbe i suoi avvisi.
  ref.watch(authControllerProvider.select((s) => s is Authenticated ? s.user.id : null));
  final realtime = SignalRTripRealtime(
    url: '$apiBaseUrl/hubs/trips',
    // Il server chiude la connessione alla scadenza del token: ricollegandosi serve un token ancora valido.
    accessToken: () async => await ref.read(authControllerProvider.notifier).freshAccessToken() ?? '',
    refreshToken: () => ref.read(authControllerProvider.notifier).refreshSession(),
  );
  ref.onDispose(realtime.dispose);
  return realtime;
});

class SignalRTripRealtime implements TripRealtime {
  SignalRTripRealtime({required this.url, required this.accessToken, required this.refreshToken});

  final String url;
  final Future<String> Function() accessToken;
  final Future<bool> Function() refreshToken;

  final _events = StreamController<RealtimeEvent>.broadcast();
  final _status = StreamController<RealtimeStatus>.broadcast();
  final _notifications = StreamController<void>.broadcast();
  var _current = RealtimeStatus.connecting;
  HubConnection? _connection;
  Future<void>? _starting;
  Timer? _retry;

  /// Viaggio e giornata aperti, per rientrare dopo una riconnessione.
  (String, String)? _joined;

  @override
  Stream<RealtimeEvent> get events => _events.stream;

  @override
  Stream<RealtimeStatus> get statusChanges => _status.stream;

  @override
  RealtimeStatus get status => _current;

  @override
  Stream<void> get notificationsChanged => _notifications.stream;

  void _setStatus(RealtimeStatus value) {
    if (_current == value) return;
    _current = value;
    _status.add(value);
  }

  HubConnection _build() {
    final connection = HubConnectionBuilder()
        .withUrl(url, options: HttpConnectionOptions(accessTokenFactory: accessToken))
        .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000, 20000])
        .build();
    connection.on('TripChanged', (args) {
      final e = args!.first as Map<String, dynamic>;
      _events.add(TripChanged(e['tripId'] as String, version: e['version'] as int, userId: e['userId'] as String));
    });
    connection.on('Presence', (args) => _events.add(_presence(args!.first as Map<String, dynamic>)));
    connection.on('TripDeleted', (args) => _events.add(TripDeleted(args!.first as String)));
    connection.on('AccessRevoked', (args) => _events.add(AccessRevoked(args!.first as String)));
    connection.on('NotificationsChanged', (_) => _notifications.add(null));
    connection.onreconnecting(({error}) => _setStatus(RealtimeStatus.reconnecting));
    connection.onreconnected(({connectionId}) async {
      _setStatus(RealtimeStatus.connected);
      await _rejoin();
    });
    connection.onclose(({error}) {
      _setStatus(RealtimeStatus.offline);
      // Tentativi automatici esauriti (es. server spento): si riprova con calma finché il viaggio è aperto.
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 30), () {
        if (_joined != null) unawaited(_ensureStarted().then((_) => _rejoin()).catchError((_) {}));
      });
    });
    return connection;
  }

  static PresenceChanged _presence(Map<String, dynamic> json) => PresenceChanged(
        json['tripId'] as String,
        [for (final v in json['viewers'] as List) Viewer.fromJson(v as Map<String, dynamic>)],
      );

  Future<void> _ensureStarted() {
    final connection = _connection ??= _build();
    if (connection.state == HubConnectionState.Connected) return Future.value();
    return _starting ??= () async {
      _setStatus(RealtimeStatus.connecting);
      try {
        await connection.start();
      } catch (_) {
        // Token scaduto: si rinnova una volta e si riprova.
        if (!await refreshToken()) rethrow;
        await connection.start();
      }
      _setStatus(RealtimeStatus.connected);
    }()
        .catchError((Object e) {
      _setStatus(RealtimeStatus.offline);
      throw e;
    }).whenComplete(() => _starting = null);
  }

  Future<void> _rejoin() async {
    final joined = _joined;
    if (joined == null) return;
    try {
      final result = await _connection!.invoke('JoinTrip', args: [joined.$1, joined.$2]);
      _events.add(_presence(result! as Map<String, dynamic>));
      _events.add(Resynced(joined.$1));
    } catch (_) {
      // Ci riproverà la prossima riconnessione.
    }
  }

  @override
  Future<List<Viewer>> join(String tripId, String dayId) async {
    _joined = (tripId, dayId);
    await _ensureStarted();
    final result = await _connection!.invoke('JoinTrip', args: [tripId, dayId]);
    return _presence(result! as Map<String, dynamic>).viewers;
  }

  @override
  Future<void> viewDay(String tripId, String dayId) async {
    if (_joined?.$1 == tripId) _joined = (tripId, dayId);
    if (_connection?.state != HubConnectionState.Connected) return;
    await _connection!.invoke('ViewDay', args: [tripId, dayId]);
  }

  @override
  Future<void> leave(String tripId) async {
    if (_joined?.$1 == tripId) _joined = null;
    _retry?.cancel();
    if (_connection?.state != HubConnectionState.Connected) return;
    await _connection!.invoke('LeaveTrip', args: [tripId]);
  }

  Future<void> dispose() async {
    _retry?.cancel();
    await _connection?.stop();
    await _events.close();
    await _status.close();
    await _notifications.close();
  }
}
