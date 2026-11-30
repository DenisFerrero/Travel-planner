import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/connectivity.dart';
import '../../auth/application/auth_controller.dart';
import '../../trips/data/trip_realtime.dart';
import '../data/notifications_repository.dart';

/// Ogni quanto si controllano le notifiche non lette; nullo = mai (test).
final notificationsPollIntervalProvider = Provider<Duration?>((ref) => const Duration(minutes: 1));

final unreadNotificationsProvider = NotifierProvider<UnreadNotificationsController, int>(UnreadNotificationsController.new);

/// Numero delle notifiche non lette, per il segno sulla navigazione. Si aggiorna a intervalli, al ritorno della rete
/// e subito quando il server lo segnala (se il canale in tempo reale è aperto, cioè con un viaggio aperto).
class UnreadNotificationsController extends Notifier<int> {
  @override
  int build() {
    if (ref.watch(authControllerProvider) is! Authenticated) return 0;

    final interval = ref.watch(notificationsPollIntervalProvider);
    final timer = interval == null ? null : Timer.periodic(interval, (_) => refresh());
    final subscription = ref.watch(tripRealtimeProvider).notificationsChanged.listen((_) => refresh());
    ref.listen(connectivityProvider, (previous, next) {
      if (previous == NetworkStatus.offline && next == NetworkStatus.online) refresh();
    });
    ref.onDispose(() {
      timer?.cancel();
      subscription.cancel();
    });
    Future.microtask(refresh);
    return 0;
  }

  NotificationsRepository get _repository => ref.read(notificationsRepositoryProvider);

  Future<void> refresh() async {
    if (!ref.mounted || ref.read(connectivityProvider) == NetworkStatus.offline) return;
    try {
      final count = await _repository.unreadCount();
      if (ref.mounted) state = count;
    } catch (_) {
      // Riproverà al prossimo controllo.
    }
  }

  /// Aggiorna il numero già noto (es. dalla pagina delle notifiche).
  void set(int count) => state = count;

  /// Aprendo un viaggio le sue notifiche diventano lette. Si chiede al server anche con il numero a zero: aprendo
  /// l'app da una notifica del telefono il primo controllo non è ancora arrivato, e il numero tornerebbe a salire.
  Future<void> markTripRead(String tripId) async {
    if (ref.read(connectivityProvider) == NetworkStatus.offline) return;
    try {
      final count = await _repository.markRead(tripId: tripId);
      if (ref.mounted) state = count;
    } catch (_) {
      // Resteranno da leggere.
    }
  }
}
