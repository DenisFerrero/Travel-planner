import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

/// Verde, giallo, rosso; [off] = disattivato o non configurato.
enum StatusLevel { ok, warning, error, off }

enum StatusFactKind { text, dateTime, date, bytes, count, bool, url, duration }

/// Un dato di una voce: [key] e [kind] li traduce e formatta l'app, [value] arriva dal server così com'è.
class StatusFact {
  const StatusFact(this.key, this.value, [this.kind = StatusFactKind.text]);

  final String key;
  final String value;
  final StatusFactKind kind;

  factory StatusFact.fromJson(Map<String, dynamic> json) => StatusFact(
        json['key'] as String,
        json['value'] as String,
        _enum(StatusFactKind.values, json['kind'], StatusFactKind.text),
      );
}

/// Una voce della pagina: [state] è un codice ("working", "unreachable", ...) e [error] il dettaglio tecnico.
class StatusItem {
  const StatusItem({
    required this.key,
    required this.group,
    required this.level,
    required this.state,
    this.facts = const [],
    this.latencyMs,
    this.error,
  });

  final String key;
  final String group;
  final StatusLevel level;
  final String state;
  final List<StatusFact> facts;
  final int? latencyMs;
  final String? error;

  factory StatusItem.fromJson(Map<String, dynamic> json) => StatusItem(
        key: json['key'] as String,
        group: _lowerFirst(json['group'] as String),
        level: _enum(StatusLevel.values, json['level'], StatusLevel.off),
        state: json['state'] as String,
        facts: [for (final fact in json['facts'] as List? ?? const []) StatusFact.fromJson(fact as Map<String, dynamic>)],
        latencyMs: json['latencyMs'] as int?,
        error: json['error'] as String?,
      );
}

class SystemStatus {
  const SystemStatus({required this.checkedAt, required this.overall, required this.items});

  final DateTime checkedAt;
  final StatusLevel overall;
  final List<StatusItem> items;

  int count(StatusLevel level) => items.where((i) => i.level == level).length;

  factory SystemStatus.fromJson(Map<String, dynamic> json) => SystemStatus(
        checkedAt: DateTime.parse(json['checkedAt'] as String).toLocal(),
        overall: _enum(StatusLevel.values, json['overall'], StatusLevel.ok),
        items: [for (final item in json['items'] as List) StatusItem.fromJson(item as Map<String, dynamic>)],
      );
}

/// Gli enum arrivano come "Ok", "DateTime": stesso nome con l'iniziale maiuscola.
T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == _lowerFirst(name as String? ?? '')).firstOrNull ?? fallback;

String _lowerFirst(String value) => value.isEmpty ? value : value[0].toLowerCase() + value.substring(1);

final systemStatusRepositoryProvider = Provider<SystemStatusRepository>((ref) => SystemStatusRepository(ref.watch(apiClientProvider)));

class SystemStatusRepository {
  SystemStatusRepository(this._dio);

  final Dio _dio;

  /// [refresh]: rifà i controlli invece di riusare quelli degli ultimi secondi.
  Future<SystemStatus> load({bool refresh = false}) async {
    final response = await callApi(() => _dio.get('/api/admin/status', queryParameters: {if (refresh) 'refresh': true}));
    return SystemStatus.fromJson(response.data as Map<String, dynamic>);
  }
}

// Nessun nuovo tentativo automatico: c'è il pulsante Ricontrolla (e Riprova se il server non risponde).
final systemStatusProvider = AsyncNotifierProvider.autoDispose<SystemStatusController, SystemStatus>(
  SystemStatusController.new,
  retry: (_, _) => null,
);

class SystemStatusController extends AsyncNotifier<SystemStatus> {
  @override
  Future<SystemStatus> build() => ref.watch(systemStatusRepositoryProvider).load();

  /// "Ricontrolla": la pagina resta com'è finché arriva il nuovo controllo.
  Future<void> recheck() async {
    final result = await AsyncValue.guard(() => ref.read(systemStatusRepositoryProvider).load(refresh: true));
    if (ref.mounted) state = result;
  }
}
