import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Verificatore casuale dell'accesso, come in PKCE (RFC 7636) ma tra l'app e l'API: l'app manda a `/oidc/start` solo
/// la challenge ([loginChallenge]) e tiene il verificatore fino allo scambio del codice monouso. Il codice vale così
/// solo per l'app che ha avviato l'accesso: non per chi lo riceve in un link (login CSRF sul web) né per un'altra app
/// che intercetta `travelplanner://auth` su Android.
String newLoginVerifier() {
  final random = Random.secure();
  return _base64UrlNoPadding(Uint8List.fromList(List.generate(32, (_) => random.nextInt(256))));
}

/// Challenge S256 del verificatore: SHA-256 in base64url senza "=".
String loginChallenge(String verifier) =>
    _base64UrlNoPadding(SHA256Digest().process(Uint8List.fromList(utf8.encode(verifier))));

String _base64UrlNoPadding(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');
