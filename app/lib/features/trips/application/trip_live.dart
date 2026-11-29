import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/trip_realtime.dart';
import 'trip_controller.dart';

/// Cosa succede "dal vivo" sul viaggio aperto: chi c'è, stato della connessione e ultimo avviso da mostrare.
class TripLive {
  const TripLive({this.viewers = const [], this.status = RealtimeStatus.connecting, this.notice, this.closed});

  /// Altri partecipanti collegati (senza l'utente corrente).
  final List<Viewer> viewers;
  final RealtimeStatus status;

  /// Ultima modifica fatta da altri: (id avviso, chi l'ha fatta).
  final (int, String)? notice;

  /// Il viaggio non è più disponibile: 'deleted' oppure 'revoked'.
  final String? closed;

  TripLive copyWith({List<Viewer>? viewers, RealtimeStatus? status, (int, String)? notice, String? closed}) =>
      TripLive(viewers: viewers ?? this.viewers, status: status ?? this.status, notice: notice ?? this.notice, closed: closed ?? this.closed);
}

final tripLiveProvider = NotifierProvider.autoDispose.family<TripLiveController, TripLive, String>(TripLiveController.new);

class TripLiveController extends Notifier<TripLive> {
  TripLiveController(this.tripId);

  final String tripId;
  var _notices = 0;

  TripRealtime get _realtime => ref.read(tripRealtimeProvider);

  String? get _me => switch (ref.read(authControllerProvider)) {
        Authenticated(:final user) => user.id,
        _ => null,
      };

  @override
  TripLive build() {
    final realtime = ref.watch(tripRealtimeProvider);
    final events = realtime.events.where((e) => e.tripId == tripId).listen(_onEvent);
    final status = realtime.statusChanges.listen((s) => state = state.copyWith(status: s));
    ref.onDispose(() {
      events.cancel();
      status.cancel();
      unawaited(realtime.leave(tripId).catchError((_) {}));
    });
    return TripLive(status: realtime.status);
  }

  /// Entra nel viaggio guardando [dayId]; senza connessione l'app funziona lo stesso, solo senza aggiornamenti dal vivo.
  Future<void> join(String dayId) async {
    try {
      final viewers = await _realtime.join(tripId, dayId);
      if (ref.mounted) state = state.copyWith(viewers: _others(viewers), status: _realtime.status);
    } catch (_) {
      if (ref.mounted) state = state.copyWith(status: RealtimeStatus.offline);
    }
  }

  Future<void> viewDay(String dayId) => _realtime.viewDay(tripId, dayId).catchError((_) {});

  List<Viewer> _others(List<Viewer> viewers) => [for (final v in viewers) if (v.userId != _me) v];

  void _onEvent(RealtimeEvent event) {
    final trip = ref.read(tripControllerProvider(tripId).notifier);
    switch (event) {
      case TripChanged(:final version, :final userId):
        final current = ref.read(tripControllerProvider(tripId)).value?.version ?? 0;
        // La propria modifica arriva già con la risposta dell'API.
        if (version <= current) return;
        unawaited(trip.reload());
        if (userId != _me) state = state.copyWith(notice: (++_notices, userId));
      case PresenceChanged(:final viewers):
        state = state.copyWith(viewers: _others(viewers));
      case Resynced():
        unawaited(trip.reload());
      case TripDeleted():
        state = state.copyWith(closed: 'deleted');
      case AccessRevoked():
        state = state.copyWith(closed: 'revoked');
    }
  }
}
