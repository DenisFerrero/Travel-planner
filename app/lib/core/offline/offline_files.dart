import 'offline_files_io.dart' if (dart.library.js_interop) 'offline_files_web.dart';

/// File salvati sul dispositivo in attesa di essere caricati (es. la foto di uno scontrino fatta senza rete).
abstract class OfflineFiles {
  Future<void> write(String name, List<int> bytes);

  /// Sposta qui un file già sul dispositivo (es. un video scelto, copiato nella cache) senza leggerlo.
  Future<void> adopt(String name, String path);

  Future<List<int>?> read(String name);

  /// Percorso del file sul dispositivo, per inviarlo senza leggerlo tutto; null in memoria o se manca.
  Future<String?> path(String name);
  Future<void> delete(String name);
  Future<void> clear();
}

/// In memoria: sul web (dove la coda dei file non serve) e nei test.
class MemoryOfflineFiles implements OfflineFiles {
  final _files = <String, List<int>>{};

  @override
  Future<void> write(String name, List<int> bytes) async => _files[name] = bytes;

  @override
  Future<void> adopt(String name, String path) => throw UnsupportedError('Solo con i file del dispositivo');

  @override
  Future<List<int>?> read(String name) async => _files[name];

  @override
  Future<String?> path(String name) async => null;

  @override
  Future<void> delete(String name) async => _files.remove(name);

  @override
  Future<void> clear() async => _files.clear();
}

/// File del dispositivo: la cartella privata dell'app su Android, la memoria sul web.
OfflineFiles deviceOfflineFiles() => createOfflineFiles();
