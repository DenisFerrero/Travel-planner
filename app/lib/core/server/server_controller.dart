import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../device_platform.dart';
import 'device_data.dart';
import 'server_address.dart';
import 'server_store.dart';

/// Il server si sceglie nell'app: solo su Android. L'app web usa il dominio da cui è aperta.
final serverChoiceSupportedProvider = Provider<bool>((ref) => isAndroidDevice);

/// Indirizzo attivato all'avvio da `prepareServer` (main.dart); null = da scegliere.
final startupServerProvider = Provider<String?>((ref) => null);

final serverStoreProvider = Provider<ServerStore>((ref) => FileServerStore());

/// Controllo di un indirizzo prima di usarlo; restituisce quello definitivo o lancia [ServerException].
final serverCheckerProvider = Provider<Future<String> Function(String address)>((ref) => checkServer);

/// Riavvia l'app (MainActivity, canale travel_planner/app).
final appRestarterProvider = Provider<Future<void> Function()>(
  (ref) => () => const MethodChannel('travel_planner/app').invokeMethod<void>('restart'),
);

final serverProvider = NotifierProvider<ServerController, String?>(ServerController.new);

/// Server in uso; null se nell'app Android va ancora scelto. Per cambiarlo vedi `serverSwitchProvider`.
class ServerController extends Notifier<String?> {
  @override
  String? build() => ref.watch(serverChoiceSupportedProvider) ? ref.watch(startupServerProvider) : apiBaseUrl;

  /// Primo avvio: controlla l'indirizzo, lo salva e lo usa. Lancia [ServerException] se non va bene.
  Future<void> connect(String input) async {
    final address = await ref.read(serverCheckerProvider)(parseServerAddress(input));
    // Di solito non c'è niente; dopo un cambio di server interrotto ci sono ancora i dati di quello vecchio.
    await ref.read(deviceDataWiperProvider)();
    await ref.read(serverStoreProvider).save(SavedServer(address: address));
    useApiBaseUrl(address);
    if (ref.mounted) state = address;
  }
}

/// Nome del server da mostrare: il dominio, con la porta se non è quella solita.
String serverLabel(String address) => Uri.parse(address).authority;
