import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../ids.dart';
import 'offline_db.dart';
import 'offline_files.dart';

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

/// File in attesa di essere caricato: un allegato (es. la foto di uno scontrino) o una foto dell'album del viaggio.
class PendingUpload {
  const PendingUpload({
    required this.id,
    required this.tripId,
    required this.fileName,
    required this.links,
    this.kind = attachment,
    this.modifiedAt,
    this.uploadId,
  });

  static const attachment = 'attachment';
  static const photo = 'photo';

  final int id;
  final String tripId;
  final String fileName;
  final Map<String, String> links;
  final String kind;

  /// Data del file sul telefono (per le foto: Immich la usa se mancano i metadati dello scatto).
  final DateTime? modifiedAt;

  /// Identificativo dell'allegato, scelto quando il file entra in coda: lo stesso a ogni tentativo, così un
  /// caricamento ripetuto dopo una risposta persa non duplica l'allegato. Le foto non ne hanno bisogno (Immich
  /// riconosce i doppioni dal contenuto).
  final String? uploadId;
}

final offlineStoreProvider = Provider<OfflineStore>((ref) {
  final store = OfflineStore(openOfflineDatabase, files: deviceOfflineFiles());
  ref.onDispose(store.close);
  return store;
});

/// Modifiche in attesa di invio (aggiornato a ogni cambiamento della coda).
final pendingChangesProvider = StreamProvider<List<PendingChange>>((ref) => ref.watch(offlineStoreProvider).watchPending());

/// Dati salvati sul dispositivo: ultime risposte del server (viaggi, luoghi, utente) e coda delle modifiche offline.
class OfflineStore {
  OfflineStore(this._open, {OfflineFiles? files}) : _files = files ?? MemoryOfflineFiles();

  final Future<Database> Function() _open;
  final OfflineFiles _files;
  Future<Database>? _opening;

  /// Il database si apre al primo uso.
  Future<Database> get _db => _opening ??= _open();
  final _cache = stringMapStoreFactory.store('cache');
  final _outbox = intMapStoreFactory.store('outbox');
  // File da caricare (es. la foto di uno scontrino): i dati qui, il contenuto in [_files].
  final _uploads = intMapStoreFactory.store('uploads');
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

  /// Mette in coda un file da caricare: un allegato del viaggio con i collegamenti (es. `expenseId`) oppure,
  /// con [kind] [PendingUpload.photo], una foto per l'album. Il contenuto sono i byte o un file del dispositivo
  /// ([path], spostato nella coda senza leggerlo).
  Future<int> enqueueUpload({
    required String tripId,
    required String fileName,
    List<int>? bytes,
    String? path,
    Map<String, String> links = const {},
    String kind = PendingUpload.attachment,
    DateTime? modifiedAt,
  }) async {
    final db = await _db;
    final id = await _uploads.add(db, {
      'tripId': tripId,
      'fileName': fileName,
      'links': links,
      'kind': kind,
      'modifiedAt': modifiedAt?.toIso8601String(),
      'createdAt': DateTime.now().toIso8601String(),
      if (kind == PendingUpload.attachment) 'uploadId': newId(),
    });
    if (path != null) {
      await _files.adopt('upload-$id', path);
    } else {
      await _files.write('upload-$id', bytes!);
    }
    return id;
  }

  Future<List<PendingUpload>> pendingUploads() async =>
      [for (final r in await _uploads.find(await _db, finder: Finder(sortOrders: [SortOrder(Field.key)]))) _upload(r)];

  /// File in coda, aggiornati a ogni cambiamento.
  Stream<List<PendingUpload>> watchUploads() async* {
    final db = await _db;
    yield* _uploads.query(finder: Finder(sortOrders: [SortOrder(Field.key)])).onSnapshots(db).map((records) => [for (final r in records) _upload(r)]);
  }

  static PendingUpload _upload(RecordSnapshot<int, Map<String, Object?>> r) => PendingUpload(
        id: r.key,
        tripId: r['tripId']! as String,
        fileName: r['fileName']! as String,
        links: (r['links'] as Map? ?? const {}).cast<String, String>(),
        kind: r['kind'] as String? ?? PendingUpload.attachment,
        modifiedAt: r['modifiedAt'] == null ? null : DateTime.parse(r['modifiedAt']! as String),
        uploadId: r['uploadId'] as String?,
      );

  /// Contenuto del file in coda; null se è andato perso (es. cartella svuotata dal sistema).
  Future<List<int>?> uploadBytes(int id) => _files.read('upload-$id');

  /// Percorso del file in coda sul dispositivo (per inviarlo senza leggerlo tutto); null in memoria o se manca.
  Future<String?> uploadPath(int id) => _files.path('upload-$id');

  Future<void> dequeueUpload(int id) async {
    await _uploads.record(id).delete(await _db);
    await _files.delete('upload-$id');
  }

  /// Dimentica tutto (all'uscita dall'account o se accede un altro utente).
  Future<void> clear() async {
    final db = await _db;
    await _cache.delete(db);
    await _outbox.delete(db);
    await _uploads.delete(db);
    await _files.clear();
  }

  /// Dimentica le preferenze del dispositivo, tranne [keep] (cambio di server).
  Future<void> clearSettings({Set<String> keep = const {}}) async =>
      _settings.delete(await _db, finder: Finder(filter: Filter.custom((r) => !keep.contains(r.key))));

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
