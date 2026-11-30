import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import 'budget_models.dart';

/// Lista del viaggio: cose da fare o bagagli.
enum ChecklistKind {
  todo('Todo'),
  packing('Packing');

  const ChecklistKind(this.apiName);

  final String apiName;

  String get label => switch (this) {
        todo => l10n.checklistTodo,
        packing => l10n.checklistPacking,
      };

  static ChecklistKind fromApi(String? value) => values.firstWhere((k) => k.apiName == value, orElse: () => todo);
}

/// Voce di una lista. Una voce del gruppo è fatta quando qualcuno la spunta ([doneBy]); una voce dei bagagli
/// "per ognuno" ([perPerson]) la spunta ciascuno per sé ([checkedBy]).
class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.kind,
    required this.text,
    required this.position,
    this.notes,
    this.assignee,
    this.dueDate,
    this.perPerson = false,
    this.doneBy,
    this.doneAt,
    this.checkedBy = const [],
  });

  final String id;
  final ChecklistKind kind;
  final String text;
  final String? notes;
  final PersonRef? assignee;
  final DateTime? dueDate;
  final bool perPerson;
  final int position;
  final PersonRef? doneBy;
  final DateTime? doneAt;
  final List<PersonRef> checkedBy;

  /// Spuntata per [userId]: la propria spunta per le voci "per ognuno", altrimenti fatta da qualcuno.
  bool doneFor(String? userId) => perPerson ? checkedBy.any((p) => p.userId == userId) : doneBy != null;

  factory ChecklistItem.fromJson(Map<String, dynamic> json) => ChecklistItem(
        id: json['id'] as String,
        kind: ChecklistKind.fromApi(json['kind'] as String?),
        text: json['text'] as String,
        notes: json['notes'] as String?,
        assignee: json['assignee'] == null ? null : PersonRef.fromJson(json['assignee'] as Map<String, dynamic>),
        dueDate: json['dueDate'] == null ? null : DateTime.parse(json['dueDate'] as String),
        perPerson: json['perPerson'] as bool? ?? false,
        position: json['position'] as int? ?? 0,
        doneBy: json['doneBy'] == null ? null : PersonRef.fromJson(json['doneBy'] as Map<String, dynamic>),
        doneAt: json['doneAt'] == null ? null : DateTime.parse(json['doneAt'] as String).toLocal(),
        checkedBy: [for (final p in json['checkedBy'] as List? ?? const []) PersonRef.fromJson(p as Map<String, dynamic>)],
      );
}

/// Voce nuova o modificata.
class ChecklistDraft {
  const ChecklistDraft({required this.kind, required this.text, this.notes, this.assigneeUserId, this.dueDate, this.perPerson = false});

  final ChecklistKind kind;
  final String text;
  final String? notes;
  final String? assigneeUserId;
  final DateTime? dueDate;
  final bool perPerson;

  Map<String, dynamic> toJson() => {
        'kind': kind.apiName,
        'text': text.trim(),
        'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        'assigneeUserId': assigneeUserId,
        'dueDate': kind == ChecklistKind.todo && dueDate != null ? Fmt.isoDate(dueDate!) : null,
        'perPerson': kind == ChecklistKind.packing && perPerson,
      };
}
