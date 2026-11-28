import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Conserva il refresh token tra un avvio e l'altro. Sul web non serve: lo gestisce il browser come cookie HttpOnly.
abstract interface class TokenStorage {
  Future<String?> readRefreshToken();
  Future<void> writeRefreshToken(String? token);
}

class SecureTokenStorage implements TokenStorage {
  static const _key = 'refresh_token';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _key);

  @override
  Future<void> writeRefreshToken(String? token) =>
      token == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: token);
}

class CookieTokenStorage implements TokenStorage {
  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> writeRefreshToken(String? token) async {}
}

TokenStorage createTokenStorage() => kIsWeb ? CookieTokenStorage() : SecureTokenStorage();
