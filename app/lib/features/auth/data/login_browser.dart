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
}

final loginBrowserProvider = Provider<LoginBrowser>((ref) => createLoginBrowser());
