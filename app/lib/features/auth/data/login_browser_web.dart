import 'dart:async';

import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

import 'login_browser.dart';

LoginBrowser createLoginBrowser() => _SameTabLoginBrowser();

/// Sul web l'accesso avviene nella stessa scheda: Authelia riporta alla pagina dell'app con
/// `?login_code=...` (o `login_error`), che l'app legge all'avvio e toglie dalla barra degli indirizzi.
class _SameTabLoginBrowser implements LoginBrowser {
  @override
  String? get returnUrl => '${Uri.base.origin}${Uri.base.path}';

  @override
  Future<Uri?> open(Uri url) async {
    await launchUrl(url, webOnlyWindowName: '_self');
    // La pagina sta per essere sostituita da quella di Authelia.
    return Completer<Uri?>().future;
  }

  @override
  Uri? takePendingReturn() {
    final current = Uri.base;
    if (!current.queryParameters.keys.any(loginReturnParameters.contains)) return null;
    web.window.history.replaceState(null, '', withoutLoginReturn(current).toString());
    return current;
  }

  /// In sessionStorage: resta nella scheda durante il giro da Authelia, non passa ad altre schede né a un link aperto
  /// da fuori (che quindi non ha il verificatore e non può far entrare nell'account di un altro).
  static const _verifierKey = 'tp_login_verifier';

  @override
  void rememberVerifier(String verifier) => web.window.sessionStorage.setItem(_verifierKey, verifier);

  @override
  String? takeVerifier() {
    final value = web.window.sessionStorage.getItem(_verifierKey);
    web.window.sessionStorage.removeItem(_verifierKey);
    return value;
  }
}
