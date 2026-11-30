import '../../trips/data/trip_models.dart';
import '../../trips/data/trips_repository.dart';
import '../application/notification_texts.dart';
import '../data/notifications_repository.dart';
import 'device_state.dart';
import 'local_notifications.dart';
import 'reminders.dart';

/// Cosa mostrare e programmare sul telefono. La stessa logica gira nell'app (aperta o in background) e nel controllo
/// periodico di WorkManager con l'app chiusa; lo stato condiviso evita di mostrare due volte la stessa notifica.
class DeviceNotifier {
  DeviceNotifier({required this.notifications, required this.store, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LocalNotifications notifications;
  final DeviceNotificationsStore store;
  final DateTime Function() _clock;

  /// Mostra le notifiche del gruppo arrivate dopo l'ultima già vista; con [visible] (app aperta davanti agli occhi)
  /// le segna solo come viste, perché l'app le mostra già. Una notifica che si somma a una precedente ("ha fatto
  /// 3 modifiche") ha una data nuova e sostituisce quella sul telefono, che ha lo stesso id.
  Future<int> showNew(List<AppNotification> items, {bool visible = false}) async {
    var state = await store.load();
    if (!state.groupEnabled) return 0;
    final lastSeen = state.lastSeen;
    final fresh = [
      for (final n in items)
        if (!n.read && (lastSeen == null || n.createdAt.isAfter(lastSeen))) n,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final newest = items.isEmpty ? null : items.map((n) => n.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
    if (newest != null && (lastSeen == null || newest.isAfter(lastSeen))) state = state.copyWith(lastSeen: newest);
    if (visible || fresh.isEmpty) {
      await store.save(state);
      return 0;
    }

    final shown = [...state.shownGroupIds];
    final trips = <String, String>{};
    for (final n in fresh) {
      final id = notificationIdOf('group:${n.id}');
      final group = n.tripId == null ? null : 'trip:${n.tripId}';
      await notifications.show(
        id: id,
        channel: NotificationChannel.group,
        title: n.tripName,
        body: notificationText(n),
        route: notificationRoute(n),
        group: group,
      );
      shown.remove(id);
      shown.add(id);
      if (group != null) trips[group] = n.tripName;
    }
    // Riepilogo per viaggio: Android raccoglie sotto il nome del viaggio le sue notifiche.
    for (final MapEntry(key: group, value: name) in trips.entries) {
      final id = notificationIdOf('summary:$group');
      await notifications.showGroupSummary(id: id, group: group, title: name);
      shown.remove(id);
      shown.add(id);
    }
    final kept = shown.length > 100 ? shown.sublist(shown.length - 100) : shown;
    await store.save(state.copyWith(shownGroupIds: kept));
    return fresh.length;
  }

  /// Toglie dal telefono le notifiche del gruppo già mostrate (l'utente ha aperto l'app e le vede lì).
  Future<void> clearShown() async {
    final state = await store.load();
    if (state.shownGroupIds.isEmpty) return;
    for (final id in state.shownGroupIds) {
      await notifications.cancel(id);
    }
    await store.save(state.copyWith(shownGroupIds: const []));
  }

  /// Riprogramma i promemoria dai dati dei viaggi: toglie quelli che non servono più (tappa spostata o eliminata,
  /// promemoria spenti) e programma gli altri (lo stesso id sostituisce quello già programmato).
  /// [userId]: chi usa il telefono, per i promemoria dei soli spostamenti in cui viaggia.
  Future<int> syncReminders(List<Trip> trips, {String? userId}) async {
    final state = await store.load();
    final reminders =
        state.remindersEnabled ? computeReminders(trips, now: _clock(), leadMinutes: state.leadMinutes, userId: userId) : const <Reminder>[];
    final ids = {for (final r in reminders) r.id};
    for (final id in state.reminderIds) {
      if (!ids.contains(id)) await notifications.cancel(id);
    }
    if (reminders.isNotEmpty) {
      // Senza il permesso per gli allarmi esatti (Android 12+) si programma comunque, con qualche minuto di tolleranza.
      final exact = await notifications.exactAlarmsAllowed();
      for (final r in reminders) {
        await notifications.schedule(id: r.id, at: r.at, title: r.title, body: r.body, route: r.payload, exact: exact);
      }
    }
    await store.save(state.copyWith(reminderIds: ids.toList()));
    return reminders.length;
  }

  /// Toglie tutto (uscita dall'account o notifiche spente).
  Future<void> clearAll({bool reminders = true, bool group = true}) async {
    final state = await store.load();
    if (group) {
      for (final id in state.shownGroupIds) {
        await notifications.cancel(id);
      }
    }
    if (reminders) {
      for (final id in state.reminderIds) {
        await notifications.cancel(id);
      }
    }
    await store.save(state.copyWith(shownGroupIds: group ? const [] : null, reminderIds: reminders ? const [] : null));
  }
}

/// Viaggi dei prossimi giorni, completi di giornate e tappe, per i promemoria.
Future<List<Trip>> loadUpcomingTrips(TripsRepository repository, DateTime now) async {
  final summaries = await repository.list();
  return [
    for (final s in summaries)
      if (isUpcoming(s, now)) await repository.get(s.id),
  ];
}
