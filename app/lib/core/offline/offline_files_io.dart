import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'offline_files.dart';

OfflineFiles createOfflineFiles() => DirectoryOfflineFiles(() async {
      final support = await getApplicationSupportDirectory();
      return Directory(p.join(support.path, 'offline_files'));
    });

/// Un file per nome nella cartella privata dell'app.
class DirectoryOfflineFiles implements OfflineFiles {
  DirectoryOfflineFiles(this._root);

  final Future<Directory> Function() _root;

  Future<File> _file(String name) async => File(p.join((await _root()).path, p.basename(name)));

  @override
  Future<void> write(String name, List<int> bytes) async {
    final file = await _file(name);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<List<int>?> read(String name) async {
    final file = await _file(name);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> delete(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
  }
}
