import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

export 'push_web.dart' if (dart.library.io) 'push_io.dart' show platformPushDevice;

/// Configurazione del server (GET /api/push/config): Firebase dell'app Android (null = niente push su Android) e
/// chiave pubblica di Web Push.
class PushConfig {
  const PushConfig({this.android, this.webKey});

  factory PushConfig.fromJson(Map<String, dynamic> json) =>
      PushConfig(android: (json['android'] as Map?)?.cast<String, dynamic>(), webKey: json['webKey'] as String?);

  /// apiKey, appId, senderId, projectId.
  final Map<String, dynamic>? android;
  final String? webKey;
}

/// Notifica del gruppo arrivata per push: testo scritto dal server nella lingua del dispositivo, titolo = nome del
/// viaggio, rotta dell'app da aprire.
class PushMessage {
  const PushMessage({required this.id, this.tripId, required this.title, required this.body, required this.route});

  factory PushMessage.fromJson(Map<String, dynamic> json) => PushMessage(
    id: json['id'] as String,
    tripId: json['trip'] as String?,
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    route: json['route'] as String? ?? '/notifications',
  );

  final String id;
  final String? tripId;
  final String title;
  final String body;
  final String route;
}

/// Android: il contenuto passa da Google cifrato con la chiave di questo telefono (AES-256-GCM: IV di 12 byte, testo
/// cifrato, tag di 16 byte, in base64).
PushMessage openPhoneMessage(String sealed, Uint8List key) {
  final data = base64.decode(sealed);
  final cipher = GCMBlockCipher(AESEngine())
    ..init(false, AEADParameters(KeyParameter(key), 128, Uint8List.sublistView(data, 0, 12), Uint8List(0)));
  final plain = cipher.process(Uint8List.sublistView(data, 12));
  return PushMessage.fromJson(jsonDecode(utf8.decode(plain)) as Map<String, dynamic>);
}

/// Dispositivo registrato sul server: indirizzo (token di FCM o endpoint del browser) e chiavi.
class PushRegistration {
  const PushRegistration({required this.kind, required this.address, required this.key, this.auth});

  /// 'Fcm' o 'Web'.
  final String kind;
  final String address;

  /// Android: chiave AES in base64. Browser: chiave "p256dh" in base64url.
  final String key;

  /// Browser: segreto "auth" in base64url.
  final String? auth;

  /// Corpo di PUT /api/push.
  Map<String, dynamic> toJson(String language) => {'kind': kind, 'address': address, 'key': key, 'auth': auth, 'language': language};

  /// Corpo di POST /api/push/remove: l'indirizzo e, come prova, la chiave segreta (anche senza sessione).
  Map<String, dynamic> get removal => {'address': address, 'key': auth ?? key};
}

/// Dove arrivano le notifiche push: il telefono Android (Firebase Cloud Messaging) o il browser (Web Push). Altrove
/// (test, computer) niente.
abstract class PushDevice {
  /// La piattaforma le consente (app Android, browser con service worker in un contesto sicuro).
  bool get available;

  /// Anche il server le consente.
  bool supported(PushConfig config);

  /// Permesso (chiesto dal sistema la prima volta) e iscrizione; null se l'utente non le consente.
  Future<PushRegistration?> subscribe(PushConfig config, String language);

  /// Iscrizione ancora valida su questo dispositivo, per toglierla dal server; null se non ce n'è.
  Future<PushRegistration?> current();

  Future<void> unsubscribe();

  /// Android con l'app davanti: il messaggio arriva all'app, che decide se mostrarlo.
  Stream<PushMessage> get received;

  /// Browser: notifiche toccate, con la rotta da aprire (su Android passano dalle notifiche locali).
  Stream<String> get opened;

  /// L'indirizzo del dispositivo è cambiato (nuovo token di Firebase): va registrato di nuovo.
  Stream<void> get changed;
}

/// Nessuna notifica push su questa piattaforma.
class NoPushDevice implements PushDevice {
  const NoPushDevice();

  @override
  bool get available => false;

  @override
  bool supported(PushConfig config) => false;

  @override
  Future<PushRegistration?> subscribe(PushConfig config, String language) async => null;

  @override
  Future<PushRegistration?> current() async => null;

  @override
  Future<void> unsubscribe() async {}

  @override
  Stream<PushMessage> get received => const Stream.empty();

  @override
  Stream<String> get opened => const Stream.empty();

  @override
  Stream<void> get changed => const Stream.empty();
}
