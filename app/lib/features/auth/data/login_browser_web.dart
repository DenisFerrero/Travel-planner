import 'dart:async';

import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;

import 'login_browser.dart';

LoginBrowser createLoginBrowser() => _SameTabLoginBrowser();

/// Sul web l'accesso avviene nella stessa scheda: Authelia riporta alla pagina dell'app con
/// `?login_code=...` (o `login_error`), che l'app legge all'avvio e toglie dalla barra degli indirizzi.
class _SameTabLoginBrowser implements LoginBrowser {
  static const _parameters = {'login_code', 'login_error'};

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
    if (!current.queryParameters.keys.any(_parameters.contains)) return null;
    final rest = {...current.queryParameters}..removeWhere((key, _) => _parameters.contains(key));
    final clean = current.replace(queryParameters: rest.isEmpty ? null : rest).toString().replaceFirst(RegExp(r'\?(?=#|$)'), '');
    web.window.history.replaceState(null, '', clean);
    return current;
  }
}
