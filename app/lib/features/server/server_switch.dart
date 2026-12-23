import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/server/device_data.dart';
import '../../core/server/server_controller.dart';
import '../../core/server/server_store.dart';
import '../auth/application/auth_controller.dart';
import '../notifications/application/device_notifications.dart';
import '../notifications/application/push_notifications.dart';

/// Passa a un altro server, già controllato: esce da quello attuale, cancella i dati sul telefono e riavvia l'app.
///
/// L'ordine conta. Finché l'app è viva l'indirizzo resta quello vecchio: uscita, disiscrizione dalle notifiche push e
/// chiusura della sessione in background portano token e chiavi di quel server e non devono arrivare al nuovo, che si
/// usa solo dal riavvio, a pulizia finita. Il riavvio serve anche a Firebase, che in un processo già partito non può
/// passare a un altro progetto.
final serverSwitchProvider = Provider<Future<void> Function(String address)>(
  (ref) => (address) async {
    if (ref.read(authControllerProvider) is Authenticated) await ref.read(authControllerProvider.notifier).logout();
    await ref.read(pushNotificationsProvider.notifier).signOut();
    await ref.read(deviceNotificationsProvider.notifier).signOut();
    // Da qui il controllo in background non chiama più nessuno, e un'app interrotta riparte dalla pulizia.
    await ref.read(serverStoreProvider).save(SavedServer(address: address, cleanupPending: true));
    await ref.read(deviceDataWiperProvider)();
    await ref.read(appRestarterProvider)();
  },
);
