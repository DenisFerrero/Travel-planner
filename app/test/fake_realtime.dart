import 'dart:async';

import 'package:travel_planner/features/trips/data/trip_realtime.dart';

/// Canale in tempo reale finto: i test decidono chi è collegato e quali avvisi arrivano.
class FakeTripRealtime implements TripRealtime {
  FakeTripRealtime({this.viewers = const [], this.status = RealtimeStatus.connected});

  /// Chi risulta collegato quando l'app entra nel viaggio (utente corrente compreso, come fa il server).
  List<Viewer> viewers;

  @override
  RealtimeStatus status;

  final _events = StreamController<RealtimeEvent>.broadcast();
  final _status = StreamController<RealtimeStatus>.broadcast();

  /// Giornate guardate, nell'ordine in cui l'app le comunica.
  final viewedDays = <String>[];
  String? joinedTrip;

  @override
  Stream<RealtimeEvent> get events => _events.stream;

  @override
  Stream<RealtimeStatus> get statusChanges => _status.stream;

  final _notifications = StreamController<void>.broadcast();

  @override
  Stream<void> get notificationsChanged => _notifications.stream;

  void emitNotificationsChanged() => _notifications.add(null);

  @override
  Future<List<Viewer>> join(String tripId, String dayId) async {
    joinedTrip = tripId;
    viewedDays.add(dayId);
    if (status == RealtimeStatus.offline) throw Exception('offline');
    return viewers;
  }

  @override
  Future<void> viewDay(String tripId, String dayId) async => viewedDays.add(dayId);

  @override
  Future<void> leave(String tripId) async => joinedTrip = null;

  void emit(RealtimeEvent event) => _events.add(event);

  void setStatus(RealtimeStatus value) {
    status = value;
    _status.add(value);
  }
}
