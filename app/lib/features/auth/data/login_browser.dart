import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'login_browser_io.dart' if (dart.library.js_interop) 'login_browser_web.dart';

/// Pagina di accesso di Authelia nel browser di sistema.
abstract class LoginBrowser {
  /// Pagina dell'app web a cui tornare dopo l'accesso (null nell'app Android).
  String? get returnUrl;

  /// Apre l'accesso. Nell'app Android attende il ritorno e restituisce l'indirizzo con `login_code` o
  /// `login_error` (null se la persona chiude la pagina); sul web la scheda passa ad Authelia e non ritorna.
  Future<Uri?> open(Uri url);

  /// Sul web, ritorno da Authelia nell'indirizzo della pagina: letto una volta e tolto dall'indirizzo.
  Uri? takePendingReturn();

  /// Verificatore dell'accesso che sta per partire (vedi `newLoginVerifier`): sul web deve sopravvivere al passaggio
  /// della scheda da Authelia, nell'app Android basta la memoria.
  void rememberVerifier(String verifier);

  /// Verificatore dell'ultimo accesso avviato da qui, letto una volta (null = nessun accesso in corso: il codice nel
  /// ritorno non è nostro, o è già stato scambiato).
  String? takeVerifier();
}

final loginBrowserProvider = Provider<LoginBrowser>((ref) => createLoginBrowser());

/// Parametri con cui Authelia, tramite l'API, riporta all'app web.
const loginReturnParameters = {'login_code', 'login_error'};

/// [url] senza i parametri del ritorno da Authelia; gli altri e il frammento con la pagina restano.
/// Si ricompone a mano: `Uri.replace(queryParameters: null)` lascerebbe la query com'era (C-370).
Uri withoutLoginReturn(Uri url) {
  final rest = {...url.queryParameters}..removeWhere((key, _) => loginReturnParameters.contains(key));
  final query = rest.isEmpty ? '' : '?${Uri(queryParameters: rest).query}';
  final fragment = url.hasFragment ? '#${url.fragment}' : '';
  return Uri.parse('${url.origin}${url.path}$query$fragment');
}
