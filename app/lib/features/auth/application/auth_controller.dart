import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';
import '../data/token_storage.dart';

sealed class AuthState {
  const AuthState();
}

/// Avvio dell'app: si tenta di riprendere la sessione precedente.
class AuthRestoring extends AuthState {
  const AuthRestoring();
}

class Unauthenticated extends AuthState {
  const Unauthenticated();
}

class Authenticated extends AuthState {
  const Authenticated(this.user);

  final AppUser user;
}

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository());

final tokenStorageProvider = Provider<TokenStorage>((ref) => createTokenStorage());

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  String? _accessToken;
  Future<bool>? _refreshing;

  /// Token di accesso in memoria: non viene mai salvato su disco.
  String? get accessToken => _accessToken;

  AuthRepository get _repository => ref.read(authRepositoryProvider);
  TokenStorage get _storage => ref.read(tokenStorageProvider);

  @override
  AuthState build() {
    Future.microtask(refreshSession);
    return const AuthRestoring();
  }

  Future<void> requestOtp(String email) => _repository.requestOtp(email);

  Future<void> verifyOtp(String email, String code) async {
    await _apply(await _repository.verifyOtp(email, code));
  }

  /// Rinnova la sessione con il refresh token. Richieste concorrenti condividono lo stesso rinnovo,
  /// perché il server ruota il token a ogni uso.
  Future<bool> refreshSession() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> logout() async {
    final refreshToken = await _storage.readRefreshToken();
    try {
      await _repository.logout(refreshToken);
    } on ApiException {
      // La sessione locale si chiude comunque; il token lato server scade da solo.
    }
    await _storage.writeRefreshToken(null);
    _signOutLocally();
  }

  Future<bool> _refresh() async {
    final stored = await _storage.readRefreshToken();
    if (!kIsWeb && stored == null) {
      _signOutLocally();
      return false;
    }

    try {
      await _apply(await _repository.refresh(stored));
      return true;
    } on ApiException catch (e) {
      // Su errore di rete il token resta salvato, così si potrà riprovare.
      if (e.statusCode != null) await _storage.writeRefreshToken(null);
      _signOutLocally();
      return false;
    }
  }

  Future<void> _apply(AuthSession session) async {
    _accessToken = session.accessToken;
    if (session.refreshToken != null) await _storage.writeRefreshToken(session.refreshToken);
    state = Authenticated(session.user);
  }

  void _signOutLocally() {
    _accessToken = null;
    state = const Unauthenticated();
  }
}
