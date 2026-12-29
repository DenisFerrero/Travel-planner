import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/incoming/incoming_platform.dart';
import '../map/offline_maps.dart';
import '../offline/offline_db.dart';
import '../offline/offline_files.dart';
import '../offline/offline_store.dart';
import 'server_store.dart';

/// Cancella dal telefono tutto quello che viene da un server: sessioni, chiavi e opzioni delle notifiche push
/// (archivio sicuro), dati e file offline, mappe scaricate, contenuti condivisi da altre app, preferenze legate all'account. Restano lingua e tema.
Future<void> wipeServerData(OfflineStore offline, OfflineMapStore maps,
    {Future<void> Function()? wipeSecrets, IncomingPlatform incoming = const ChannelIncomingPlatform()}) async {
  // Prima i segreti: se il resto non riesce, almeno nessun token può arrivare a un altro server.
  await (wipeSecrets ?? const FlutterSecureStorage().deleteAll)();
  await offline.clear();
  await offline.clearSettings(keep: const {'language', 'theme'});
  await maps.deleteAll();
  try {
    await incoming.discard();
  } catch (_) {
    // Canale assente (test): niente di condiviso da un'altra app.
  }
}

/// Come [wipeServerData], con gli archivi dell'app.
final deviceDataWiperProvider = Provider<Future<void> Function()>(
  (ref) => () => wipeServerData(ref.read(offlineStoreProvider), ref.read(offlineMapStoreProvider)),
);

/// App Android, prima di mostrare qualcosa: se il server è appena cambiato finisce la pulizia (l'archivio sicuro di
/// Android scrive su disco con calma, e il riavvio può averne interrotto le cancellazioni), poi attiva l'indirizzo
/// scelto. Null: va chiesto.
Future<String?> prepareServer(ServerStore store, {Future<void> Function()? wipe}) async {
  final saved = await store.load();
  if (saved.cleanupPending) {
    try {
      await (wipe ?? _wipeAtStart)();
    } catch (_) {
      // Dati vecchi ancora sul telefono: niente server finché non si riesce a cancellarli (ci riprova la scelta del
      // server, o il prossimo avvio).
      return null;
    }
    await store.save(SavedServer(address: saved.address));
  }
  return activateSavedServer(store);
}

Future<void> _wipeAtStart() async {
  final offline = OfflineStore(openOfflineDatabase, files: deviceOfflineFiles());
  try {
    await wipeServerData(offline, deviceOfflineMapStore());
  } finally {
    await offline.close();
  }
}
