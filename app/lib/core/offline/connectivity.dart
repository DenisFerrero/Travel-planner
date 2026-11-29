import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';

enum NetworkStatus { online, offline }

/// Verifica se il server risponde (usata mentre si è offline per accorgersi del ritorno della rete).
final serverProbeProvider = Provider<Future<bool> Function()>((ref) {
  final dio = createDio();
  return () async {
    try {
      await dio.get<Object?>('/api/version');
      return true;
    } on DioException catch (e) {
      return e.response != null;
    }
  };
});

final connectivityProvider = NotifierProvider<ConnectivityController, NetworkStatus>(ConnectivityController.new);

/// Si passa offline quando una chiamata non raggiunge il server e si torna online alla prima risposta,
/// oppure quando il controllo periodico trova di nuovo il server.
class ConnectivityController extends Notifier<NetworkStatus> {
  static const probeInterval = Duration(seconds: 15);

  Timer? _probe;

  @override
  NetworkStatus build() {
    ref.onDispose(() => _probe?.cancel());
    return NetworkStatus.online;
  }

  void reportOnline() {
    _probe?.cancel();
    _probe = null;
    if (state != NetworkStatus.online) state = NetworkStatus.online;
  }

  void reportOffline() {
    if (state == NetworkStatus.offline) return;
    state = NetworkStatus.offline;
    _probe ??= Timer.periodic(probeInterval, (_) => checkNow());
  }

  /// Controlla subito se il server è raggiungibile (es. tocco su "Riprova").
  Future<bool> checkNow() async {
    final reachable = await ref.read(serverProbeProvider)();
    if (reachable && ref.mounted) reportOnline();
    return reachable;
  }
}
