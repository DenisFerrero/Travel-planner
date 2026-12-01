import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import 'trip_models.dart';

/// Voce di una lista modello: come quelle del viaggio, senza incaricato e con la scadenza relativa alla partenza.
class ChecklistTemplateItem {
  const ChecklistTemplateItem({required this.kind, required this.text, this.notes, this.perPerson = false, this.dueDaysBefore});

  final ChecklistKind kind;
  final String text;
  final String? notes;
  final bool perPerson;

  /// Solo cose da fare: giorni prima della partenza (negativo = durante il viaggio), null senza scadenza.
  final int? dueDaysBefore;

  factory ChecklistTemplateItem.fromJson(Map<String, dynamic> json) => ChecklistTemplateItem(
        kind: ChecklistKind.fromApi(json['kind'] as String?),
        text: json['text'] as String,
        notes: json['notes'] as String?,
        perPerson: json['perPerson'] as bool? ?? false,
        dueDaysBefore: json['dueDaysBefore'] as int?,
      );

  /// La voce di un viaggio diventa una voce del modello: la scadenza si conta dalla partenza.
  factory ChecklistTemplateItem.fromTripItem(ChecklistItem item, DateTime startDate) => ChecklistTemplateItem(
        kind: item.kind,
        text: item.text,
        notes: item.notes,
        perPerson: item.perPerson,
        dueDaysBefore: item.kind == ChecklistKind.todo && item.dueDate != null
            ? _utcDay(startDate).difference(_utcDay(item.dueDate!)).inDays.clamp(minDueDaysBefore, maxDueDaysBefore)
            : null,
      );

  /// Giorno senza ora in UTC: così i giorni si contano giusti anche a cavallo del cambio dell'ora legale.
  static DateTime _utcDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static const minDueDaysBefore = -60;
  static const maxDueDaysBefore = 365;

  Map<String, dynamic> toJson() => {
        'kind': kind.apiName,
        'text': text,
        'notes': notes,
        'perPerson': kind == ChecklistKind.packing && perPerson,
        'dueDaysBefore': kind == ChecklistKind.todo ? dueDaysBefore : null,
      };

  /// Stessa lista e stesso testo, senza badare a maiuscole e spazi: come il server riconosce le voci già presenti.
  String get sameTextKey => '${kind.apiName}|${text.trim().toLowerCase()}';
}

/// Lista modello personale (es. "Weekend in città"): voci da aggiungere a un viaggio con un tocco.
class ChecklistTemplate {
  const ChecklistTemplate({required this.id, required this.name, required this.items});

  final String id;
  final String name;
  final List<ChecklistTemplateItem> items;

  int countOf(ChecklistKind kind) => items.where((i) => i.kind == kind).length;

  factory ChecklistTemplate.fromJson(Map<String, dynamic> json) => ChecklistTemplate(
        id: json['id'] as String,
        name: json['name'] as String,
        items: [for (final i in json['items'] as List? ?? const []) ChecklistTemplateItem.fromJson(i as Map<String, dynamic>)],
      );

  /// Voci da aggiungere a [trip]: quelle che non ci sono già, con la scadenza calcolata dalla partenza.
  List<ChecklistDraft> missingIn(Trip trip) {
    final present = {for (final i in trip.checklist) ChecklistTemplateItem(kind: i.kind, text: i.text).sameTextKey};
    return [
      for (final item in items)
        if (present.add(item.sameTextKey))
          ChecklistDraft(
            kind: item.kind,
            text: item.text,
            notes: item.notes,
            perPerson: item.perPerson,
            // Per giorni del calendario, non ore: con il cambio dell'ora legale "30 giorni" non sono 720 ore.
            dueDate: item.dueDaysBefore == null ? null : DateTime(trip.startDate.year, trip.startDate.month, trip.startDate.day - item.dueDaysBefore!),
          ),
    ];
  }
}

final checklistTemplatesRepositoryProvider =
    Provider<ChecklistTemplatesRepository>((ref) => ChecklistTemplatesRepository(ref.watch(apiClientProvider)));

/// Liste modello dell'utente, in ordine di nome. Restano sul dispositivo per usarle anche offline.
final checklistTemplatesProvider =
    FutureProvider.autoDispose<List<ChecklistTemplate>>((ref) => ref.watch(checklistTemplatesRepositoryProvider).list());

class ChecklistTemplatesRepository {
  ChecklistTemplatesRepository(this._dio);

  final Dio _dio;

  static const _path = '/api/checklist-templates';

  Future<List<ChecklistTemplate>> list() async {
    final response = await callApi(() => _dio.get<List<dynamic>>(_path));
    return [for (final t in response.data ?? const []) ChecklistTemplate.fromJson(t as Map<String, dynamic>)];
  }

  Future<ChecklistTemplate> create(String name, List<ChecklistTemplateItem> items) async => ChecklistTemplate.fromJson(
      (await callApi(() => _dio.post<Map<String, dynamic>>(_path, data: _body(name, items)))).data!);

  Future<ChecklistTemplate> update(String id, String name, List<ChecklistTemplateItem> items) async => ChecklistTemplate.fromJson(
      (await callApi(() => _dio.put<Map<String, dynamic>>('$_path/$id', data: _body(name, items)))).data!);

  Future<void> delete(String id) async => callApi(() => _dio.delete<void>('$_path/$id'));

  static Map<String, dynamic> _body(String name, List<ChecklistTemplateItem> items) =>
      {'name': name.trim(), 'items': [for (final i in items) i.toJson()]};
}
