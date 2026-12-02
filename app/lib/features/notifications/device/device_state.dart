import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Anticipi dei promemoria tra cui scegliere, in minuti.
const reminderLeadChoices = [15, 30, 60];

/// Scelte e stato delle notifiche di Android, condivisi tra l'app e il controllo periodico in background (che gira
/// in un isolate separato e non può aprire il database dell'app mentre l'app lo usa): per questo stanno in un
/// piccolo file JSON nella cartella privata dell'app.
class DeviceNotificationsState {
  const DeviceNotificationsState({
    this.groupEnabled = false,
    this.remindersEnabled = false,
    this.leadMinutes = 30,
    this.language = 'it',
    this.lastSeen,
    this.aliveAt,
    this.shownGroupIds = const [],
    this.reminderIds = const [],
    this.widgetActive = false,
    this.liveEnabled = false,
    this.liveUntil,
    this.liveAt,
  });

  /// Notifiche del gruppo (modifiche, spese, proposte…) anche con l'app chiusa.
  final bool groupEnabled;

  /// Promemoria prima della partenza delle giornate e delle tappe a orario fisso.
  final bool remindersEnabled;
  final int leadMinutes;

  /// Lingua dell'app, per i testi scritti dal controllo in background.
  final String language;

  /// Data dell'ultima notifica del gruppo già mostrata o vista nell'app: quelle fino a qui non si mostrano.
  final DateTime? lastSeen;

  /// Ultimo segno di vita dell'app: se è recente il controllo in background lascia fare all'app.
  final DateTime? aliveAt;

  /// Notifiche del gruppo mostrate sul telefono (per toglierle quando si apre l'app).
  final List<int> shownGroupIds;

  /// Promemoria programmati (per toglierli quando cambiano le tappe).
  final List<int> reminderIds;

  /// C'è almeno un widget sulla schermata principale: anche lui va aggiornato con l'app chiusa.
  final bool widgetActive;

  /// Durante il viaggio le notifiche del gruppo arrivano subito: un servizio in primo piano resta collegato al server.
  final bool liveEnabled;

  /// Fine del viaggio in corso (vedi [liveUntilOf]); null se non c'è un viaggio in corso.
  final DateTime? liveUntil;

  /// Ultimo segno di vita del servizio in primo piano: se è recente il controllo periodico non mostra le notifiche del
  /// gruppo, per non farlo in due.
  final DateTime? liveAt;

  bool get anyEnabled => groupEnabled || remindersEnabled;

  /// Serve il controllo periodico in background (con la sua sessione).
  bool get needsBackground => anyEnabled || widgetActive;

  /// Scelta accesa: notifiche del gruppo subito durante i viaggi.
  bool get liveWanted => groupEnabled && liveEnabled;

  /// Il servizio in primo piano deve essere acceso adesso.
  bool liveNow(DateTime now) => liveWanted && liveUntil != null && now.isBefore(liveUntil!);

  DeviceNotificationsState copyWith({
    bool? groupEnabled,
    bool? remindersEnabled,
    int? leadMinutes,
    String? language,
    DateTime? lastSeen,
    DateTime? aliveAt,
    List<int>? shownGroupIds,
    List<int>? reminderIds,
    bool? widgetActive,
    bool? liveEnabled,
    DateTime? Function()? liveUntil,
    DateTime? Function()? liveAt,
  }) => DeviceNotificationsState(
    groupEnabled: groupEnabled ?? this.groupEnabled,
    remindersEnabled: remindersEnabled ?? this.remindersEnabled,
    leadMinutes: leadMinutes ?? this.leadMinutes,
    language: language ?? this.language,
    lastSeen: lastSeen ?? this.lastSeen,
    aliveAt: aliveAt ?? this.aliveAt,
    shownGroupIds: shownGroupIds ?? this.shownGroupIds,
    reminderIds: reminderIds ?? this.reminderIds,
    widgetActive: widgetActive ?? this.widgetActive,
    liveEnabled: liveEnabled ?? this.liveEnabled,
    liveUntil: liveUntil == null ? this.liveUntil : liveUntil(),
    liveAt: liveAt == null ? this.liveAt : liveAt(),
  );

  Map<String, dynamic> toJson() => {
    'groupEnabled': groupEnabled,
    'remindersEnabled': remindersEnabled,
    'leadMinutes': leadMinutes,
    'language': language,
    'lastSeen': lastSeen?.toUtc().toIso8601String(),
    'aliveAt': aliveAt?.toUtc().toIso8601String(),
    'shownGroupIds': shownGroupIds,
    'reminderIds': reminderIds,
    'widgetActive': widgetActive,
    'liveEnabled': liveEnabled,
    'liveUntil': liveUntil?.toUtc().toIso8601String(),
    'liveAt': liveAt?.toUtc().toIso8601String(),
  };

  factory DeviceNotificationsState.fromJson(Map<String, dynamic> json) => DeviceNotificationsState(
    groupEnabled: json['groupEnabled'] as bool? ?? false,
    remindersEnabled: json['remindersEnabled'] as bool? ?? false,
    leadMinutes: reminderLeadChoices.contains(json['leadMinutes']) ? json['leadMinutes'] as int : 30,
    language: json['language'] as String? ?? 'it',
    lastSeen: DateTime.tryParse(json['lastSeen'] as String? ?? ''),
    aliveAt: DateTime.tryParse(json['aliveAt'] as String? ?? ''),
    shownGroupIds: [for (final id in json['shownGroupIds'] as List? ?? const []) id as int],
    reminderIds: [for (final id in json['reminderIds'] as List? ?? const []) id as int],
    widgetActive: json['widgetActive'] as bool? ?? false,
    liveEnabled: json['liveEnabled'] as bool? ?? false,
    liveUntil: DateTime.tryParse(json['liveUntil'] as String? ?? '')?.toLocal(),
    liveAt: DateTime.tryParse(json['liveAt'] as String? ?? '')?.toLocal(),
  );
}

abstract interface class DeviceNotificationsStore {
  Future<DeviceNotificationsState> load();
  Future<void> save(DeviceNotificationsState state);
}

class FileDeviceNotificationsStore implements DeviceNotificationsStore {
  Future<File> get _file async => File(p.join((await getApplicationSupportDirectory()).path, 'device_notifications.json'));

  @override
  Future<DeviceNotificationsState> load() async {
    try {
      final file = await _file;
      if (!await file.exists()) return const DeviceNotificationsState();
      return DeviceNotificationsState.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      // File illeggibile: si riparte dalle scelte predefinite (tutto spento).
      return const DeviceNotificationsState();
    }
  }

  @override
  Future<void> save(DeviceNotificationsState state) async {
    final file = await _file;
    // Scrittura in un file temporaneo e rinomina: l'altro isolate non legge mai un file a metà.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(state.toJson()), flush: true);
    await temp.rename(file.path);
  }
}

class MemoryDeviceNotificationsStore implements DeviceNotificationsStore {
  MemoryDeviceNotificationsStore([this.state = const DeviceNotificationsState()]);

  DeviceNotificationsState state;

  @override
  Future<DeviceNotificationsState> load() async => state;

  @override
  Future<void> save(DeviceNotificationsState state) async => this.state = state;
}

/// Identificativo numerico stabile per una notifica di Android (FNV-1a a 31 bit).
int notificationIdOf(String key) {
  var hash = 0x811c9dc5;
  for (final unit in utf8.encode(key)) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
