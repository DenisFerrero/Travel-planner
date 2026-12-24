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
    this.owner,
    this.remindersEnabled = false,
    this.leadMinutes = 30,
    this.language = 'it',
    this.aliveAt,
    this.shownGroupIds = const [],
    this.reminders = const {},
    this.widgetActive = false,
  });

  /// Di chi sono le scelte: dopo una sessione scaduta valgono ancora per la stessa persona, non per chi entra dopo.
  final String? owner;

  /// Promemoria prima della partenza delle giornate e delle tappe a orario fisso.
  final bool remindersEnabled;
  final int leadMinutes;

  /// Lingua dell'app, per i testi scritti dal controllo in background.
  final String language;

  /// Ultimo segno di vita dell'app: se è recente il controllo in background lascia fare all'app.
  final DateTime? aliveAt;

  /// Notifiche del gruppo arrivate per push e mostrate sul telefono (per toglierle quando si apre l'app).
  final List<int> shownGroupIds;

  /// Promemoria programmati con la loro ora: si tolgono quando cambiano le tappe, ma non quelli già scattati o in
  /// arrivo (senza allarmi esatti Android li consegna fino a un'ora dopo), che toglierebbero anche la notifica mostrata.
  final Map<int, DateTime> reminders;

  List<int> get reminderIds => reminders.keys.toList();

  /// C'è almeno un widget sulla schermata principale: anche lui va aggiornato con l'app chiusa.
  final bool widgetActive;

  /// Serve il controllo periodico in background (con la sua sessione): le notifiche del gruppo arrivano per push.
  bool get needsBackground => remindersEnabled || widgetActive;

  DeviceNotificationsState copyWith({
    String? owner,
    bool? remindersEnabled,
    int? leadMinutes,
    String? language,
    DateTime? aliveAt,
    List<int>? shownGroupIds,
    Map<int, DateTime>? reminders,
    bool? widgetActive,
  }) => DeviceNotificationsState(
    owner: owner ?? this.owner,
    remindersEnabled: remindersEnabled ?? this.remindersEnabled,
    leadMinutes: leadMinutes ?? this.leadMinutes,
    language: language ?? this.language,
    aliveAt: aliveAt ?? this.aliveAt,
    shownGroupIds: shownGroupIds ?? this.shownGroupIds,
    reminders: reminders ?? this.reminders,
    widgetActive: widgetActive ?? this.widgetActive,
  );

  Map<String, dynamic> toJson() => {
    'owner': owner,
    'remindersEnabled': remindersEnabled,
    'leadMinutes': leadMinutes,
    'language': language,
    'aliveAt': aliveAt?.toUtc().toIso8601String(),
    'shownGroupIds': shownGroupIds,
    'reminders': {for (final MapEntry(:key, :value) in reminders.entries) '$key': value.toUtc().toIso8601String()},
    'widgetActive': widgetActive,
  };

  factory DeviceNotificationsState.fromJson(Map<String, dynamic> json) => DeviceNotificationsState(
    owner: json['owner'] as String?,
    remindersEnabled: json['remindersEnabled'] as bool? ?? false,
    leadMinutes: reminderLeadChoices.contains(json['leadMinutes']) ? json['leadMinutes'] as int : 30,
    language: json['language'] as String? ?? 'it',
    aliveAt: DateTime.tryParse(json['aliveAt'] as String? ?? ''),
    shownGroupIds: [for (final id in json['shownGroupIds'] as List? ?? const []) id as int],
    reminders: {
      for (final MapEntry(:key, :value) in (json['reminders'] as Map? ?? const {}).entries)
        if (int.tryParse('$key') case final id? when value is String && DateTime.tryParse(value) != null) id: DateTime.parse(value),
    },
    widgetActive: json['widgetActive'] as bool? ?? false,
  );
}

abstract interface class DeviceNotificationsStore {
  Future<DeviceNotificationsState> load();
  Future<void> save(DeviceNotificationsState state);

  /// Cambia lo stato partendo da quello salvato in quel momento: chi scrive nel frattempo (un ricalcolo dei promemoria
  /// mentre si spegne l'interruttore, l'altro isolate) non si perde.
  Future<DeviceNotificationsState> update(DeviceNotificationsState Function(DeviceNotificationsState current) change);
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

  /// Una scrittura alla volta nello stesso isolate; tra isolate diversi ci pensa il blocco del file.
  static Future<void> _turn = Future.value();

  @override
  Future<DeviceNotificationsState> update(DeviceNotificationsState Function(DeviceNotificationsState current) change) {
    final result = _turn.then((_) async {
      final file = await _file;
      await file.parent.create(recursive: true);
      final lock = await File('${file.path}.lock').open(mode: FileMode.write);
      try {
        await lock.lock(FileLock.blockingExclusive);
        final updated = change(await load());
        await save(updated);
        return updated;
      } finally {
        await lock.close();
      }
    });
    _turn = result.then((_) {}, onError: (_) {});
    return result;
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

  @override
  Future<DeviceNotificationsState> update(DeviceNotificationsState Function(DeviceNotificationsState current) change) async => state = change(state);
}

/// Identificativo numerico stabile per una notifica di Android (FNV-1a a 31 bit).
int notificationIdOf(String key) {
  var hash = 0x811c9dc5;
  for (final unit in utf8.encode(key)) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}
