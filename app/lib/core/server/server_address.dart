import 'dart:io' show HandshakeException;

import 'package:dio/dio.dart';

/// Perché l'indirizzo scritto non va bene.
enum ServerProblem {
  /// Non è un indirizzo.
  invalid,

  /// `http://` verso un server su Internet: accesso e viaggi passerebbero in chiaro.
  insecure,

  /// Il server non risponde (o è ferma l'API dietro il proxy).
  unreachable,

  /// Certificato HTTPS non valido (autofirmato, scaduto, di un altro dominio).
  certificate,

  /// Risponde, ma non è Travel Planner.
  notTravelPlanner,
}

class ServerException implements Exception {
  const ServerException(this.problem);

  final ServerProblem problem;

  @override
  String toString() => 'ServerException(${problem.name})';
}

/// Indirizzo del server da quello scritto a mano o incollato: `https://` se manca, solo il dominio (un link a una
/// pagina dell'app va bene lo stesso). `http://` solo verso il telefono stesso o una rete privata.
String parseServerAddress(String input) {
  final text = input.trim();
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http')) || !_validHost(uri.host) || uri.userInfo.isNotEmpty) {
    throw const ServerException(ServerProblem.invalid);
  }
  if (uri.isScheme('http') && !isPrivateHost(uri.host)) throw const ServerException(ServerProblem.insecure);
  return uri.origin;
}

bool _validHost(String host) => RegExp(r'^([a-z0-9_]([a-z0-9_-]*[a-z0-9_])?)(\.[a-z0-9_]([a-z0-9_-]*[a-z0-9_])?)*\.?$').hasMatch(host) || host.contains(':');

/// Questo dispositivo o un indirizzo IP di rete privata (RFC 1918, IPv6 ULA e link-local): non si raggiunge da
/// Internet.
bool isPrivateHost(String host) {
  if (host == 'localhost' || host.endsWith('.localhost')) return true;
  if (host.contains(':')) {
    try {
      final bytes = Uri.parseIPv6Address(host);
      final loopback = bytes.last == 1 && bytes.take(15).every((b) => b == 0);
      return loopback || (bytes[0] & 0xfe) == 0xfc || (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80);
    } on FormatException {
      return false;
    }
  }
  try {
    final [a, b, _, _] = Uri.parseIPv4Address(host);
    return a == 127 || a == 10 || (a == 172 && b >= 16 && b < 32) || (a == 192 && b == 168);
  } on FormatException {
    return false;
  }
}

/// Controlla che a [address] risponda un server Travel Planner (GET /api/version, senza accesso) e restituisce
/// l'indirizzo da usare: quello finale, se il server rimanda a un altro dominio (es. da `www.`), perché le chiamate
/// che scrivono non seguono i rimandi.
Future<String> checkServer(String address, {Dio? dio}) async {
  final client = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 10)));
  final requested = Uri.parse('$address/api/version');
  final Response<dynamic> response;
  try {
    response = await client.getUri<dynamic>(requested);
  } on DioException catch (e) {
    if (e.type == DioExceptionType.badCertificate || e.error is HandshakeException) throw const ServerException(ServerProblem.certificate);
    final status = e.response?.statusCode;
    // 502, 503 e 504: il proxy c'è ma l'API è ferma (es. durante un aggiornamento).
    if (status == null || (status >= 502 && status <= 504)) throw const ServerException(ServerProblem.unreachable);
    throw const ServerException(ServerProblem.notTravelPlanner);
  } finally {
    if (dio == null) client.close();
  }
  if (response.data case {'name': 'TravelPlanner.Api'}) return parseServerAddress(requested.resolveUri(response.realUri).origin);
  throw const ServerException(ServerProblem.notTravelPlanner);
}
