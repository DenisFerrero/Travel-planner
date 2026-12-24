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
    this.requestKey,
    this.baseVersion,
  });

  /// Identificativo della richiesta: se il primo tentativo era arrivato e si è persa solo la risposta, il server
  /// riconosce la ripetizione.
  final String? requestKey;

  /// Per le eliminazioni, versione del viaggio che la persona aveva davanti.
  final int? baseVersion;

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
    required this.file,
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

  /// Nome della copia nella cartella privata dell'app.
  final String file;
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
///
/// La coda (modifiche e file) è di chi l'ha fatta ([owner]): resta sul dispositivo anche se la sessione scade, non la
/// vede né la invia chi entra dopo con un altro account, e riparte quando la stessa persona rientra.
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

  String? _owner;
  var _session = 0;
  final _ownerChanges = StreamController<void>.broadcast();

  /// Persona a cui appartengono le modifiche messe in coda da ora; null fuori dall'account.
  String? get owner => _owner;

  /// Cambia quando una persona esce: ciò che era in corso per lei non si salva né si invia a nome di chi entra dopo.
  int get session => _session;

  void useOwner(String? userId) {
    if (_owner == userId) return;
    if (_owner != null) _session++;
    _owner = userId;
    if (!_ownerChanges.isClosed) _ownerChanges.add(null);
  }

  Finder get _mine => Finder(filter: Filter.custom((r) => (r.value as Map)['owner'] == _owner), sortOrders: [SortOrder(Field.key)]);

  /// Le voci di [store] di chi è dentro, a ogni cambiamento della coda o della persona.
  Stream<List<T>> _watch<T>(StoreRef<int, Map<String, Object?>> store, T Function(RecordSnapshot<int, Map<String, Object?>>) map) {
    late final StreamController<List<T>> out;
    StreamSubscription<Object?>? records;
    StreamSubscription<void>? owners;
    List<RecordSnapshot<int, Map<String, Object?>>>? last;
    void emit() {
      if (last case final all? when !out.isClosed) out.add([for (final r in all) if (r['owner'] == _owner) map(r)]);
    }

    out = StreamController<List<T>>(
      onListen: () async {
        owners = _ownerChanges.stream.listen((_) => emit());
        final db = await _db;
        if (out.isClosed || owners == null) return;
        records = store.query(finder: Finder(sortOrders: [SortOrder(Field.key)])).onSnapshots(db).listen((all) {
          last = all;
          emit();
        });
      },
      onCancel: () async {
        final o = owners;
        owners = null;
        await o?.cancel();
        await records?.cancel();
      },
    );
    return out.stream;
  }

  Future<String?> setting(String key) async => (await _settings.record(key).get(await _db))?['value'] as String?;

  Future<void> setSetting(String key, String value) async => _settings.record(key).put(await _db, {'value': value});

  Future<void> removeSetting(String key) async => _settings.record(key).delete(await _db);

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

  Future<int> enqueue(
          {required String tripId,
          required String method,
          required String path,
          Map<String, dynamic>? body,
          required String label,
          String? requestKey,
          int? baseVersion}) async =>
      _outbox.add(await _db, {
        'requestKey': requestKey ?? newId(),
        'baseVersion': baseVersion,
        'owner': _owner,
        'tripId': tripId,
        'method': method,
        'path': path,
        'body': body,
        'label': label,
        'createdAt': DateTime.now().toIso8601String(),
      });

  Future<List<PendingChange>> pending() async =>
      [for (final r in await _outbox.find(await _db, finder: _mine)) _change(r)];

  Stream<List<PendingChange>> watchPending() => _watch(_outbox, _change);

  /// Quante modifiche e file di [userId] aspettano di partire.
  Future<int> waitingOf(String userId) async {
    final filter = Filter.equals('owner', userId);
    return await _outbox.count(await _db, filter: filter) + await _uploads.count(await _db, filter: filter);
  }

  /// Modifiche e file in coda di chiunque, anche di chi non è dentro: cambiando server si perdono tutti.
  Future<int> waitingOfAnyone() async => await _outbox.count(await _db) + await _uploads.count(await _db);

  /// La modifica aspetta ancora (non è stata scartata mentre si inviavano le altre).
  Future<bool> isPending(int id) async => await _outbox.record(id).exists(await _db);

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
    // Prima il file e poi la voce: un invio che parte in questo momento non trova mai una voce senza contenuto.
    final file = 'upload-${newId()}';
    final owner = _owner;
    if (path != null) {
      await _files.adopt(file, path);
    } else {
      await _files.write(file, bytes!);
    }
    return _uploads.add(db, {
      'owner': owner,
      'file': file,
      'tripId': tripId,
      'fileName': fileName,
      'links': links,
      'kind': kind,
      'modifiedAt': modifiedAt?.toIso8601String(),
      'createdAt': DateTime.now().toIso8601String(),
      if (kind == PendingUpload.attachment) 'uploadId': newId(),
    });
  }

  Future<List<PendingUpload>> pendingUploads() async =>
      [for (final r in await _uploads.find(await _db, finder: _mine)) _upload(r)];

  /// File in coda, aggiornati a ogni cambiamento.
  Stream<List<PendingUpload>> watchUploads() => _watch(_uploads, _upload);

  static PendingUpload _upload(RecordSnapshot<int, Map<String, Object?>> r) => PendingUpload(
        id: r.key,
        tripId: r['tripId']! as String,
        file: r['file']! as String,
        fileName: r['fileName']! as String,
        links: (r['links'] as Map? ?? const {}).cast<String, String>(),
        kind: r['kind'] as String? ?? PendingUpload.attachment,
        modifiedAt: r['modifiedAt'] == null ? null : DateTime.parse(r['modifiedAt']! as String),
        uploadId: r['uploadId'] as String?,
      );

  /// Contenuto del file in coda; null se è andato perso (es. cartella svuotata dal sistema).
  Future<List<int>?> uploadBytes(PendingUpload upload) => _files.read(upload.file);

  /// Percorso del file in coda sul dispositivo (per inviarlo senza leggerlo tutto); null in memoria o se manca.
  Future<String?> uploadPath(PendingUpload upload) => _files.path(upload.file);

  Future<void> dequeueUpload(PendingUpload upload) async {
    await _uploads.record(upload.id).delete(await _db);
    await _files.delete(upload.file);
  }

  /// Dimentica i dati leggibili (viaggi, luoghi, utente) e tiene la coda: sessione scaduta, o entra un'altra persona.
  Future<void> clearCache() async => _cache.delete(await _db);

  /// Uscita voluta di [userId]: via i dati leggibili e la sua coda, non quella di altri rimasta in attesa.
  Future<void> forget(String userId) async {
    final db = await _db;
    final finder = Finder(filter: Filter.equals('owner', userId));
    final uploads = [for (final r in await _uploads.find(db, finder: finder)) _upload(r)];
    await db.transaction((t) async {
      await _cache.delete(t);
      await _outbox.delete(t, finder: finder);
      await _uploads.delete(t, finder: finder);
    });
    for (final upload in uploads) {
      await _files.delete(upload.file);
    }
  }

  /// Dimentica tutto, anche le code di altre persone (cambio di server).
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
    await _ownerChanges.close();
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
        requestKey: r['requestKey'] as String?,
        baseVersion: r['baseVersion'] as int?,
      );
}
