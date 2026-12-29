/// Che cosa è cambiato, secondo la cronologia del viaggio.
enum HistoryKind {
  trip,
  member,
  proposal,
  day,
  stop,
  lodging,
  journey,
  journeyDefaults,
  expense,
  attachment,
  checklist,
  budget,
  other;

  static HistoryKind parse(String? value) => values.firstWhere((k) => k.name.toLowerCase() == value?.toLowerCase(), orElse: () => other);
}

enum HistoryAction {
  modified,
  added,
  deleted,
  restored,
  moved,
  reordered,
  swapped,
  left;

  static HistoryAction parse(String? value) => values.firstWhere((a) => a.name.toLowerCase() == value?.toLowerCase(), orElse: () => modified);
}

/// Una modifica al viaggio: chi, che cosa e quando, mai i valori di prima e di dopo.
class HistoryEntry {
  const HistoryEntry({
    required this.version,
    required this.at,
    required this.userId,
    required this.userName,
    required this.kind,
    required this.action,
    this.subject,
    this.dates = const [],
    this.count = 1,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        version: json['version'] as int,
        at: DateTime.parse(json['at'] as String).toLocal(),
        userId: json['userId'] as String,
        userName: json['userName'] as String?,
        kind: HistoryKind.parse(json['kind'] as String?),
        action: HistoryAction.parse(json['action'] as String?),
        subject: json['subject'] as String?,
        dates: [for (final d in json['dates'] as List? ?? const []) DateTime.parse(d as String)],
        count: json['count'] as int? ?? 1,
      );

  final int version;
  final DateTime at;
  final String userId;
  final String? userName;
  final HistoryKind kind;
  final HistoryAction action;

  /// Nome attuale dell'elemento; null se non c'è più o sono più di uno.
  final String? subject;

  /// Giornate toccate, quando la voce riguarda una giornata.
  final List<DateTime> dates;
  final int count;
}

class HistoryPage {
  const HistoryPage({required this.entries, this.before});

  factory HistoryPage.fromJson(Map<String, dynamic> json) => HistoryPage(
        entries: [for (final e in json['entries'] as List) HistoryEntry.fromJson(e as Map<String, dynamic>)],
        before: json['before'] as int?,
      );

  final List<HistoryEntry> entries;

  /// Da chiedere per la pagina dopo; null se è l'ultima.
  final int? before;
}

/// Tappa eliminata che si può ancora recuperare.
class DeletedStop {
  const DeletedStop({
    required this.stopId,
    required this.name,
    required this.deletedAt,
    required this.restorableUntil,
    this.dayId,
    this.date,
    this.deletedById,
    this.deletedByName,
  });

  factory DeletedStop.fromJson(Map<String, dynamic> json) => DeletedStop(
        stopId: json['stopId'] as String,
        name: json['name'] as String,
        dayId: json['dayId'] as String?,
        date: json['date'] == null ? null : DateTime.parse(json['date'] as String),
        deletedById: json['deletedByUserId'] as String?,
        deletedByName: json['deletedByName'] as String?,
        deletedAt: DateTime.parse(json['deletedAt'] as String).toLocal(),
        restorableUntil: DateTime.parse(json['restorableUntil'] as String).toLocal(),
      );

  final String stopId;
  final String name;

  /// Null se la giornata non c'è più: per recuperare la tappa se ne sceglie un'altra.
  final String? dayId;
  final DateTime? date;
  final String? deletedById;
  final String? deletedByName;
  final DateTime deletedAt;
  final DateTime restorableUntil;

  /// Giorni interi rimasti, almeno 1 finché si può recuperare.
  int daysLeft(DateTime now) => (restorableUntil.difference(now).inHours / 24).ceil().clamp(1, 30);
}
