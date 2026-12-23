import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/map/offline_maps.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/server/server_controller.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';
import '../data/login_browser.dart';
import '../data/login_verifier.dart';
import '../data/token_storage.dart';

sealed class AuthState {
  const AuthState();
}

/// Avvio dell'app: si tenta di riprendere la sessione precedente.
class AuthRestoring extends AuthState {
  const AuthRestoring();
}

/// App Android senza ancora un server: prima dell'accesso va scelto.
class NeedsServer extends AuthState {
  const NeedsServer();
}

class Unauthenticated extends AuthState {
  const Unauthenticated({this.error});

  /// Motivo dell'ultimo accesso non riuscito, mostrato nella schermata di accesso.
  final LoginError? error;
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

  /// Token di accesso valido ancora per almeno [margin], rinnovato prima se serve. Lo usa la connessione in tempo
  /// reale: il server la chiude alla scadenza del token, e ricollegarsi con quello scaduto fallirebbe.
  Future<String?> freshAccessToken({Duration margin = const Duration(minutes: 1)}) async {
    final token = _accessToken;
    final expiry = token == null ? null : accessTokenExpiry(token);
    if (token == null || (expiry != null && expiry.difference(DateTime.now().toUtc()) < margin)) await refreshSession();
    return _accessToken;
  }

  AuthRepository get _repository => ref.read(authRepositoryProvider);
  TokenStorage get _storage => ref.read(tokenStorageProvider);
  OfflineStore get _offline => ref.read(offlineStoreProvider);

  /// Utente dell'ultima sessione, per aprire l'app anche senza rete.
  static const _userKey = 'auth:user';

  LoginBrowser get _browser => ref.read(loginBrowserProvider);

  @override
  AuthState build() {
    if (ref.watch(serverProvider) == null) return const NeedsServer();
    Future.microtask(_start);
    return const AuthRestoring();
  }

  /// All'avvio: ritorno da Authelia (web, stessa scheda) oppure ripresa della sessione salvata.
  Future<void> _start() async {
    final back = _browser.takePendingReturn();
    if (back != null) return _completeLogin(back, fallBackToSession: true);
    await refreshSession();
  }

  /// Accesso con Authelia nel browser di sistema. Sul web la pagina passa ad Authelia e il seguito avviene al
  /// ritorno ([_start]); nell'app Android si attende qui il ritorno.
  Future<void> signIn() async {
    // Il codice monouso del ritorno vale solo con questo verificatore, che non esce dall'app.
    final verifier = newLoginVerifier();
    _browser.rememberVerifier(verifier);
    final back = await _browser.open(_repository.loginUrl(returnUrl: _browser.returnUrl, challenge: loginChallenge(verifier)));
    if (back != null) {
      await _completeLogin(back);
    } else {
      _browser.takeVerifier();
    }
  }

  Future<void> _completeLogin(Uri back, {bool fallBackToSession = false}) async {
    final code = back.queryParameters['login_code'];
    final verifier = _browser.takeVerifier();
    if (code == null) {
      state = Unauthenticated(error: LoginError.fromQuery(back.queryParameters['login_error']));
      return;
    }
    if (verifier == null) {
      // Nessun accesso avviato da qui: codice già scambiato rimasto nell'indirizzo (pagina ricaricata, "indietro")
      // o link con il codice di un altro, che farebbe entrare nel suo account. Non si scambia: se la sessione c'è
      // si resta dentro, altrimenti si chiede di riprovare.
      if (fallBackToSession && await refreshSession()) return;
      state = const Unauthenticated(error: LoginError.expired);
      return;
    }
    try {
      await _apply(await _repository.exchange(code, verifier));
    } on ApiException catch (e) {
      // Sul web un codice già usato può tornare con l'indirizzo (pagina salvata, "indietro"): se la sessione
      // c'è ancora si resta dentro.
      if (fallBackToSession && e.statusCode != null && await refreshSession()) return;
      state = Unauthenticated(error: e.statusCode == null ? LoginError.network : LoginError.expired);
    }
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
    // Su un dispositivo condiviso i viaggi non devono restare leggibili dopo l'uscita, nemmeno le zone nelle mappe.
    await _offline.clear();
    await _deleteMaps();
    _signOutLocally();
  }

  Future<void> _deleteMaps() async {
    try {
      await ref.read(offlineMapStoreProvider).deleteAll();
    } catch (e) {
      // Un file che non si riesce a cancellare non deve impedire l'uscita.
      debugPrint('Mappe scaricate non cancellate: $e');
    }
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
      // Solo 401 vuol dire sessione non più valida: con l'API ferma (502/503/504), troppe richieste (429) o un errore
      // del server si continua come senza rete, senza perdere le modifiche in coda.
      if (e.statusCode == 401) {
        // Sessione non più valida: si esce e si dimenticano i dati salvati.
        await _storage.writeRefreshToken(null);
        await _offline.clear();
        _signOutLocally();
        return false;
      }
      // Errore di rete o temporaneo: il token resta salvato per riprovare e si continua con i dati sul dispositivo.
      if (state is! Authenticated) {
        final cached = await _offline.read(_userKey);
        if (cached?.data case final Map<String, Object?> user) {
          state = Authenticated(AppUser.fromJson(user.cast<String, dynamic>()));
        } else {
          _signOutLocally();
        }
      }
      return false;
    }
  }

  Future<void> _apply(AuthSession session) async {
    final previous = await _offline.read(_userKey);
    if (previous != null && (previous.data as Map?)?['id'] != session.user.id) await _offline.clear();
    await _offline.write(_userKey, session.user.toJson());
    _accessToken = session.accessToken;
    if (session.refreshToken != null) await _storage.writeRefreshToken(session.refreshToken);
    state = Authenticated(session.user);
  }

  void _signOutLocally() {
    _accessToken = null;
    state = const Unauthenticated();
  }
}

/// Scadenza ("exp") di un access token JWT; null se non si legge.
DateTime? accessTokenExpiry(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
    if (payload case {'exp': final num exp}) return DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000, isUtc: true);
  } on FormatException {
    // Non è un JWT leggibile.
  }
  return null;
}
