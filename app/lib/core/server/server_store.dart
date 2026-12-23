import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config.dart';

/// Server scelto nell'app Android.
class SavedServer {
  const SavedServer({this.address, this.cleanupPending = false});

  /// Null finché non se ne sceglie uno.
  final String? address;

  /// Il server è appena cambiato: prima di usare quello nuovo vanno cancellati i dati di quello vecchio (all'avvio).
  final bool cleanupPending;

  Map<String, dynamic> toJson() => {'address': address, 'cleanupPending': cleanupPending};

  factory SavedServer.fromJson(Map<String, dynamic> json) =>
      SavedServer(address: json['address'] as String?, cleanupPending: json['cleanupPending'] as bool? ?? false);
}

/// Dove si salva il server scelto: un file nella cartella privata dell'app, non nel database dei dati offline, perché
/// lo legge anche il controllo in background (un altro isolate, che non può aprire il database mentre l'app lo usa).
abstract interface class ServerStore {
  Future<SavedServer> load();
  Future<void> save(SavedServer server);
}

class FileServerStore implements ServerStore {
  Future<File> get _file async => File(p.join((await getApplicationSupportDirectory()).path, 'server.json'));

  @override
  Future<SavedServer> load() async {
    final file = await _file;
    if (!await file.exists()) return const SavedServer();
    try {
      return SavedServer.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      // Illeggibile: si chiede di nuovo l'indirizzo.
      return const SavedServer();
    }
  }

  @override
  Future<void> save(SavedServer server) async {
    final file = await _file;
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(server.toJson()), flush: true);
    await temp.rename(file.path);
  }
}

class MemoryServerStore implements ServerStore {
  MemoryServerStore([this.server = const SavedServer()]);

  SavedServer server;

  @override
  Future<SavedServer> load() async => server;

  @override
  Future<void> save(SavedServer server) async => this.server = server;
}

/// Indirizzo da usare in questo isolate, attivato con [useApiBaseUrl]: quello scelto o, in sviluppo, quello della
/// build. Null se non c'è ancora o se il cambio di server non è finito: non si chiama nessuno.
Future<String?> activateSavedServer(ServerStore store) async {
  final saved = await store.load();
  if (saved.cleanupPending) return null;
  final address = saved.address ?? definedApiBaseUrl;
  useApiBaseUrl(address);
  return address;
}
