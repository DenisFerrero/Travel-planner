import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'offline_maps.dart';

OfflineMapStore createOfflineMapStore() => FileOfflineMapStore(() async {
      final support = await getApplicationSupportDirectory();
      return Directory(p.join(support.path, 'offline_maps'));
    });

/// Una cartella per viaggio con due file: `tiles.bin` (i tile uno dopo l'altro) e `area.json` (descrizione e
/// indice tile → posizione). Una mappa nuova si scrive in `<viaggio>.part` e sostituisce la vecchia solo a fine
/// scaricamento.
class FileOfflineMapStore implements OfflineMapStore {
  FileOfflineMapStore(this._root);

  final Future<Directory> Function() _root;
  Future<Map<int, _Located>>? _index;

  @override
  bool get supported => true;

  Future<Directory> _folder(String tripId) async => Directory(p.join((await _root()).path, tripId));

  @override
  Future<OfflineArea?> area(String tripId) async {
    final file = File(p.join((await _folder(tripId)).path, 'area.json'));
    if (!await file.exists()) return null;
    return OfflineArea.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
  }

  @override
  Future<StoredTile?> tile(int tileId) async {
    final found = (await (_index ??= _loadIndex()))[tileId];
    if (found == null) return null;
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in found.file.openRead(found.offset, found.offset + found.length)) {
        builder.add(chunk);
      }
    } on FileSystemException {
      return null;
    }
    return (bytes: builder.takeBytes(), compression: found.compression);
  }

  /// Indice di tutte le mappe scaricate, caricato al primo tile richiesto.
  Future<Map<int, _Located>> _loadIndex() async {
    final index = <int, _Located>{};
    final root = await _root();
    if (!await root.exists()) return index;
    await for (final dir in root.list()) {
      if (dir is! Directory || dir.path.endsWith('.part')) continue;
      final file = File(p.join(dir.path, 'area.json'));
      if (!await file.exists()) continue;
      try {
        final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final tiles = File(p.join(dir.path, 'tiles.bin'));
        final compression = json['tileCompression'] as int;
        (json['index'] as Map<String, dynamic>).forEach((id, at) {
          final [offset, length] = (at as List).cast<int>();
          index[int.parse(id)] = _Located(tiles, offset, length, compression);
        });
      } on FormatException {
        continue;
      }
    }
    return index;
  }

  @override
  Future<OfflineAreaWriter> begin(String tripId) async {
    final folder = await _folder(tripId);
    final part = Directory('${folder.path}.part');
    if (await part.exists()) await part.delete(recursive: true);
    await part.create(recursive: true);
    final raf = await File(p.join(part.path, 'tiles.bin')).open(mode: FileMode.write);
    return _FileWriter(raf, part, folder, () => _index = null);
  }

  @override
  Future<void> delete(String tripId) async {
    final folder = await _folder(tripId);
    if (await folder.exists()) await folder.delete(recursive: true);
    _index = null;
  }

  @override
  Future<void> deleteAll() async {
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
    _index = null;
  }
}

class _Located {
  const _Located(this.file, this.offset, this.length, this.compression);

  final File file;
  final int offset;
  final int length;
  final int compression;
}

class _FileWriter implements OfflineAreaWriter {
  _FileWriter(this._raf, this._part, this._target, this._onChanged);

  final RandomAccessFile _raf;
  final Directory _part;
  final Directory _target;
  final void Function() _onChanged;
  final _index = <String, List<int>>{};
  var _length = 0;

  // Le scritture arrivano da più scaricamenti in parallelo: si accodano.
  Future<void> _queue = Future.value();

  @override
  Future<void> add(Iterable<int> tileIds, Uint8List bytes) => _queue = _queue.then((_) async {
        await _raf.writeFrom(bytes);
        for (final id in tileIds) {
          _index['$id'] = [_length, bytes.length];
        }
        _length += bytes.length;
      });

  @override
  Future<void> commit(OfflineArea area) async {
    await _queue;
    await _raf.close();
    await File(p.join(_part.path, 'area.json')).writeAsString(jsonEncode({...area.toJson(), 'index': _index}));
    if (await _target.exists()) await _target.delete(recursive: true);
    await _part.rename(_target.path);
    _onChanged();
  }

  @override
  Future<void> abort() async {
    try {
      await _queue;
    } finally {
      await _raf.close();
      if (await _part.exists()) await _part.delete(recursive: true);
    }
  }
}
