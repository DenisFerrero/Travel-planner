import '../../trips/data/trip_models.dart';
import '../../trips/data/trips_repository.dart';
import 'device_state.dart';
import 'local_notifications.dart';
import 'push.dart';
import 'reminders.dart';

/// Cosa mostrare e programmare sul telefono. La stessa logica gira nell'app (aperta o in background), nel controllo
/// periodico di WorkManager e nella ricezione delle notifiche push con l'app chiusa, con lo stato condiviso.
class DeviceNotifier {
  DeviceNotifier({required this.notifications, required this.store, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final LocalNotifications notifications;
  final DeviceNotificationsStore store;
  final DateTime Function() _clock;

  /// Mostra una notifica del gruppo arrivata per push. Una notifica che si somma a una precedente ("ha fatto 3
  /// modifiche") ha lo stesso id e sostituisce quella sul telefono; quelle dello stesso viaggio stanno insieme, sotto
  /// il suo nome.
  Future<void> showPushed(PushMessage message) async {
    final id = notificationIdOf('group:${message.id}');
    final group = message.tripId == null ? null : 'trip:${message.tripId}';
    await notifications.show(
      id: id,
      channel: NotificationChannel.group,
      title: message.title,
      body: message.body,
      route: message.route,
      group: group,
    );
    final ids = [id];
    if (group != null) {
      ids.add(notificationIdOf('summary:$group'));
      await notifications.showGroupSummary(id: ids.last, group: group, title: message.title);
    }
    await store.update((state) {
      final shown = [...state.shownGroupIds.where((s) => !ids.contains(s)), ...ids];
      return state.copyWith(shownGroupIds: shown.length > 100 ? shown.sublist(shown.length - 100) : shown);
    });
  }

  /// Toglie dal telefono le notifiche del gruppo già mostrate (l'utente ha aperto l'app e le vede lì).
  Future<void> clearShown() async {
    final state = await store.load();
    if (state.shownGroupIds.isEmpty) return;
    for (final id in state.shownGroupIds) {
      await notifications.cancel(id);
    }
    await store.update((now) => now.copyWith(shownGroupIds: [for (final id in now.shownGroupIds) if (!state.shownGroupIds.contains(id)) id]));
  }

  /// Riprogramma i promemoria dai dati dei viaggi: toglie quelli futuri che non servono più (tappa spostata o eliminata,
  /// promemoria spenti) e programma gli altri (lo stesso id sostituisce quello già programmato). Quelli la cui ora è
  /// passata restano: sono già sulla tendina o stanno per arrivare (allarmi non esatti), e toglierli li perderebbe.
  /// [userId]: chi usa il telefono, per i promemoria dei soli spostamenti in cui viaggia.
  Future<int> syncReminders(List<Trip> trips, {String? userId}) async {
    final state = await store.load();
    final now = _clock();
    final reminders =
        state.remindersEnabled ? computeReminders(trips, now: now, leadMinutes: state.leadMinutes, userId: userId) : const <Reminder>[];
    final ids = {for (final r in reminders) r.id};
    for (final MapEntry(key: id, value: at) in state.reminders.entries) {
      if (!ids.contains(id) && at.isAfter(now)) await notifications.cancel(id);
    }
    if (reminders.isNotEmpty) {
      // Senza il permesso per gli allarmi esatti (Android 12+) si programma comunque, con qualche minuto di tolleranza.
      final exact = await notifications.exactAlarmsAllowed();
      for (final r in reminders) {
        await notifications.schedule(id: r.id, at: r.at, title: r.title, body: r.body, route: r.payload, exact: exact);
      }
    }
    // Promemoria spenti (o uscita) mentre si programmava: quelli appena messi si tolgono.
    final saved = await store.update((now) => now.copyWith(reminders: now.remindersEnabled ? {for (final r in reminders) r.id: r.at} : const {}));
    if (!saved.remindersEnabled && reminders.isNotEmpty) {
      for (final r in reminders) {
        await notifications.cancel(r.id);
      }
      return 0;
    }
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
    await store.update((now) => now.copyWith(shownGroupIds: group ? const [] : null, reminders: reminders ? const {} : null));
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
