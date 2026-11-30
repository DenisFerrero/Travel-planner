import 'offline_files_io.dart' if (dart.library.js_interop) 'offline_files_web.dart';

/// File salvati sul dispositivo in attesa di essere caricati (es. la foto di uno scontrino fatta senza rete).
abstract class OfflineFiles {
  Future<void> write(String name, List<int> bytes);
  Future<List<int>?> read(String name);
  Future<void> delete(String name);
  Future<void> clear();
}

/// In memoria: sul web (dove la coda dei file non serve) e nei test.
class MemoryOfflineFiles implements OfflineFiles {
  final _files = <String, List<int>>{};

  @override
  Future<void> write(String name, List<int> bytes) async => _files[name] = bytes;

  @override
  Future<List<int>?> read(String name) async => _files[name];

  @override
  Future<void> delete(String name) async => _files.remove(name);

  @override
  Future<void> clear() async => _files.clear();
}

/// File del dispositivo: la cartella privata dell'app su Android, la memoria sul web.
OfflineFiles deviceOfflineFiles() => createOfflineFiles();
