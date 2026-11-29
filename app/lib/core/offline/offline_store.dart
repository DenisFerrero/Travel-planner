import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import 'offline_db.dart';

/// Risposta salvata per l'uso offline.
class CachedEntry {
  const CachedEntry(this.data, this.savedAt);

  final Object? data;
  final DateTime savedAt;
}

/// Modifica fatta senza connessione, in attesa di essere inviata al server.
class PendingChange {
  const PendingChange({
    required this.id,
    required this.tripId,
    required this.method,
    required this.path,
    required this.body,
    required this.label,
    required this.createdAt,
  });

  final int id;
  final String tripId;
  final String method;
  final String path;
  final Map<String, dynamic>? body;

  /// Descrizione per l'utente, es. "Modifica della tappa “Colosseo”".
  final String label;
  final DateTime createdAt;
}

final offlineStoreProvider = Provider<OfflineStore>((ref) {
  final store = OfflineStore(openOfflineDatabase);
  ref.onDispose(store.close);
  return store;
});

/// Modifiche in attesa di invio (aggiornato a ogni cambiamento della coda).
final pendingChangesProvider = StreamProvider<List<PendingChange>>((ref) => ref.watch(offlineStoreProvider).watchPending());

/// Dati salvati sul dispositivo: ultime risposte del server (viaggi, luoghi, utente) e coda delle modifiche offline.
class OfflineStore {
  OfflineStore(this._open);

  final Future<Database> Function() _open;
  Future<Database>? _opening;

  /// Il database si apre al primo uso.
  Future<Database> get _db => _opening ??= _open();
  final _cache = stringMapStoreFactory.store('cache');
  final _outbox = intMapStoreFactory.store('outbox');
  // Preferenze del dispositivo (es. lingua): non si cancellano uscendo dall'account.
  final _settings = stringMapStoreFactory.store('settings');

  Future<String?> setting(String key) async => (await _settings.record(key).get(await _db))?['value'] as String?;

  Future<void> setSetting(String key, String value) async => _settings.record(key).put(await _db, {'value': value});

  Future<CachedEntry?> read(String key) async {
    final record = await _cache.record(key).get(await _db);
    if (record == null) return null;
    return CachedEntry(record['data'], DateTime.parse(record['savedAt']! as String));
  }

  Future<void> write(String key, Object? data, {DateTime? at}) async =>
      _cache.record(key).put(await _db, {'data': data, 'savedAt': (at ?? DateTime.now()).toIso8601String()});

  Future<void> remove(String key) async => _cache.record(key).delete(await _db);

  /// Chiavi salvate che iniziano con [prefix] (es. "trip:" per i viaggi disponibili offline).
  Future<Set<String>> keys(String prefix) async {
    final keys = await _cache.findKeys(await _db, finder: Finder(filter: Filter.custom((r) => r.key.toString().startsWith(prefix))));
    return keys.toSet();
  }

  Future<int> enqueue({required String tripId, required String method, required String path, Map<String, dynamic>? body, required String label}) async =>
      _outbox.add(await _db, {
        'tripId': tripId,
        'method': method,
        'path': path,
        'body': body,
        'label': label,
        'createdAt': DateTime.now().toIso8601String(),
      });

  Future<List<PendingChange>> pending() async =>
      [for (final r in await _outbox.find(await _db, finder: Finder(sortOrders: [SortOrder(Field.key)]))) _change(r)];

  Stream<List<PendingChange>> watchPending() async* {
    final db = await _db;
    yield* _outbox.query(finder: Finder(sortOrders: [SortOrder(Field.key)])).onSnapshots(db).map((records) => [for (final r in records) _change(r)]);
  }

  Future<void> dequeue(int id) async => _outbox.record(id).delete(await _db);

  /// Dimentica tutto (all'uscita dall'account o se accede un altro utente).
  Future<void> clear() async {
    final db = await _db;
    await _cache.delete(db);
    await _outbox.delete(db);
  }

  Future<void> close() async {
    if (_opening != null) await (await _opening!).close();
  }

  static PendingChange _change(RecordSnapshot<int, Map<String, Object?>> r) => PendingChange(
        id: r.key,
        tripId: r['tripId']! as String,
        method: r['method']! as String,
        path: r['path']! as String,
        body: (r['body'] as Map?)?.cast<String, dynamic>(),
        label: r['label']! as String,
        createdAt: DateTime.parse(r['createdAt']! as String),
      );
}
