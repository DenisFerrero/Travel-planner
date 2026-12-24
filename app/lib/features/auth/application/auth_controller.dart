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
  const Unauthenticated({this.error, this.expired = false, this.waiting = 0});

  /// La sessione è finita senza che la persona sia uscita: le sue scelte e la sua coda l'aspettano.
  final bool expired;

  /// Modifiche e file non ancora inviati, conservati sul dispositivo per quando rientra.
  final int waiting;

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

  /// Chi è entrato per ultimo e non è uscito: resta anche dopo una sessione scaduta.
  static const _lastUserKey = 'auth:last';

  /// "Esci" che il server non ha ancora saputo: sul web il cookie della sessione lo toglie solo lui.
  static const _logoutKey = 'auth:logout';

  /// Cresce a ogni uscita: un rinnovo o un accesso cominciato prima non riporta dentro nessuno.
  var _generation = 0;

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
  Future<bool> refreshSession() {
    if (_refreshing case final running?) return running;
    late final Future<bool> running;
    running = _refresh().whenComplete(() {
      if (identical(_refreshing, running)) _refreshing = null;
    });
    return _refreshing = running;
  }

  /// Prima si chiude tutto sul dispositivo, poi si avvisa il server: ciò che è ancora in corso non trova più né la
  /// sessione né la persona.
  Future<void> logout() async {
    _generation++;
    _refreshing = null;
    final userId = _offline.owner;
    final refreshToken = await _storage.readRefreshToken();
    await _storage.writeRefreshToken(null);
    _accessToken = null;
    _offline.useOwner(null);
    if (kIsWeb) await _offline.setSetting(_logoutKey, '1');
    await _offline.removeSetting(_lastUserKey);
    // Su un dispositivo condiviso i viaggi non devono restare leggibili dopo l'uscita, nemmeno le zone nelle mappe.
    if (userId == null) {
      await _offline.clearCache();
    } else {
      await _offline.forget(userId);
    }
    await _deleteMaps();
    try {
      await _repository.logout(refreshToken);
      await _offline.removeSetting(_logoutKey);
    } on ApiException {
      // Il token lato server scade da solo; sul web si riprova al prossimo avvio.
    }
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
    final generation = _generation;
    final stored = await _storage.readRefreshToken();
    if (generation != _generation) return false;
    if (!kIsWeb && stored == null) {
      await _signOutExpired();
      return false;
    }
    if (kIsWeb && await _offline.setting(_logoutKey) != null) {
      try {
        await _repository.logout(null);
        await _offline.removeSetting(_logoutKey);
      } on ApiException {
        // Ancora senza server: si resta comunque fuori.
      }
      if (generation == _generation) _signOutLocally();
      return false;
    }

    try {
      final session = await _repository.refresh(stored);
      if (generation != _generation) {
        // Uscita durante il rinnovo: la sessione nuova si chiude subito.
        try {
          await _repository.logout(session.refreshToken);
        } on ApiException {
          // Scade da sola.
        }
        return false;
      }
      return await _apply(session);
    } on ApiException catch (e) {
      if (generation != _generation) return false;
      // Solo 401 vuol dire sessione non più valida: con l'API ferma (502/503/504), troppe richieste (429) o un errore
      // del server si continua come senza rete, senza perdere le modifiche in coda.
      if (e.statusCode == 401) {
        // Sessione non più valida: si esce e i viaggi non si leggono più, ma ciò che non è ancora partito resta sul
        // dispositivo e riparte quando la stessa persona rientra.
        await _storage.writeRefreshToken(null);
        await _signOutExpired();
        return false;
      }
      // Errore di rete o temporaneo: il token resta salvato per riprovare e si continua con i dati sul dispositivo.
      if (state is! Authenticated) {
        final cached = await _offline.read(_userKey);
        if (generation != _generation) return false;
        if (cached?.data case final Map<String, Object?> user) {
          final known = AppUser.fromJson(user.cast<String, dynamic>());
          _offline.useOwner(known.id);
          state = Authenticated(known);
        } else {
          _signOutLocally();
        }
      }
      return false;
    }
  }

  /// Falso se nel frattempo si è usciti.
  Future<bool> _apply(AuthSession session) async {
    final generation = _generation;
    // Il token per primo: il server ha già ruotato quello di prima, e perdere questo vorrebbe dire uscire.
    if (session.refreshToken != null) await _storage.writeRefreshToken(session.refreshToken);
    final previous = await _offline.read(_userKey);
    final last = await _offline.setting(_lastUserKey) ?? (previous?.data as Map?)?['id'];
    if (last != null && last != session.user.id) {
      // Entra un'altra persona dopo una sessione scaduta: niente di leggibile di chi c'era prima. La coda di quella
      // persona resta, legata a lei.
      _offline.useOwner(null);
      await _offline.clearCache();
      await _deleteMaps();
    }
    if (generation != _generation) {
      await _storage.writeRefreshToken(null);
      return false;
    }
    _offline.useOwner(session.user.id);
    await _offline.write(_userKey, session.user.toJson());
    await _offline.setSetting(_lastUserKey, session.user.id);
    await _offline.removeSetting(_logoutKey);
    if (generation != _generation) return false;
    _accessToken = session.accessToken;
    state = Authenticated(session.user);
    return true;
  }

  /// Fuori senza averlo chiesto: i dati leggibili si cancellano, la coda resta di chi l'ha fatta.
  Future<void> _signOutExpired() async {
    final generation = _generation;
    _accessToken = null;
    final last = await _offline.setting(_lastUserKey);
    if (last == null) {
      await _offline.clearCache();
      if (generation == _generation) _signOutLocally();
      return;
    }
    _offline.useOwner(null);
    final waiting = await _offline.waitingOf(last);
    await _offline.clearCache();
    if (generation == _generation) state = Unauthenticated(expired: true, waiting: waiting);
  }

  void _signOutLocally() {
    _accessToken = null;
    _offline.useOwner(null);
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
