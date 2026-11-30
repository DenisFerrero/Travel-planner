import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n.dart';

/// Canali di Android: l'utente può silenziarli separatamente dalle impostazioni del telefono.
enum NotificationChannel { group, reminders }

/// Notifiche locali del telefono (nessun servizio push: le crea l'app stessa). Interfaccia per i test.
abstract interface class LocalNotifications {
  /// Prepara il plugin e i canali (con i nomi nella lingua attuale); [onTap] riceve la rotta della notifica toccata.
  Future<void> init({void Function(String route)? onTap});

  /// Rotta della notifica che ha aperto l'app, se è stata aperta così.
  Future<String?> launchRoute();

  Future<void> show({
    required int id,
    required NotificationChannel channel,
    required String title,
    required String body,
    required String route,
    String? group,
  });

  /// Riepilogo di un gruppo (le notifiche dello stesso viaggio stanno insieme).
  Future<void> showGroupSummary({required int id, required String group, required String title});

  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required String title,
    required String body,
    required String route,
    required bool exact,
  });

  Future<void> cancel(int id);

  Future<bool> notificationsAllowed();

  Future<bool> requestNotifications();

  Future<bool> exactAlarmsAllowed();

  Future<void> requestExactAlarms();
}

class FlutterLocalNotifications implements LocalNotifications {
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static String _channelId(NotificationChannel channel) => switch (channel) {
    NotificationChannel.group => 'group',
    NotificationChannel.reminders => 'reminders',
  };

  static String _channelName(NotificationChannel channel) => switch (channel) {
    NotificationChannel.group => l10n.channelGroupName,
    NotificationChannel.reminders => l10n.channelRemindersName,
  };

  static String _channelDescription(NotificationChannel channel) => switch (channel) {
    NotificationChannel.group => l10n.channelGroupDescription,
    NotificationChannel.reminders => l10n.channelRemindersDescription,
  };

  static NotificationDetails _details(NotificationChannel channel, {String? group, bool summary = false}) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId(channel),
      _channelName(channel),
      channelDescription: _channelDescription(channel),
      icon: 'ic_notification',
      color: const Color(0xFF12343B),
      importance: channel == NotificationChannel.reminders ? Importance.high : Importance.defaultImportance,
      priority: channel == NotificationChannel.reminders ? Priority.high : Priority.defaultPriority,
      category: channel == NotificationChannel.reminders ? AndroidNotificationCategory.reminder : AndroidNotificationCategory.social,
      groupKey: group,
      setAsGroupSummary: summary,
      styleInformation: const BigTextStyleInformation(''),
    ),
  );

  @override
  Future<void> init({void Function(String route)? onTap}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: onTap == null
          ? null
          : (response) {
              if (response.payload case final route? when route.isNotEmpty) onTap(route);
            },
    );
    // Ricreare un canale ne aggiorna solo nome e descrizione: così seguono la lingua dell'app.
    for (final channel in NotificationChannel.values) {
      await _android?.createNotificationChannel(
        AndroidNotificationChannel(
          _channelId(channel),
          _channelName(channel),
          description: _channelDescription(channel),
          importance: channel == NotificationChannel.reminders ? Importance.high : Importance.defaultImportance,
        ),
      );
    }
  }

  @override
  Future<String?> launchRoute() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true ? details!.notificationResponse?.payload : null;
  }

  @override
  Future<void> show({
    required int id,
    required NotificationChannel channel,
    required String title,
    required String body,
    required String route,
    String? group,
  }) => _plugin.show(
    id: id,
    title: title,
    body: body,
    payload: route,
    notificationDetails: _details(channel, group: group),
  );

  @override
  Future<void> showGroupSummary({required int id, required String group, required String title}) => _plugin.show(
    id: id,
    title: title,
    notificationDetails: _details(NotificationChannel.group, group: group, summary: true),
  );

  @override
  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required String title,
    required String body,
    required String route,
    required bool exact,
  }) => _plugin.zonedSchedule(
    id: id,
    scheduledDate: at,
    title: title,
    body: body,
    payload: route,
    notificationDetails: _details(NotificationChannel.reminders),
    androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<bool> notificationsAllowed() async => await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestNotifications() async => await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<bool> exactAlarmsAllowed() async => await _android?.canScheduleExactNotifications() ?? false;

  @override
  Future<void> requestExactAlarms() async => await _android?.requestExactAlarmsPermission();
}
