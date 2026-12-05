import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import 'login_browser.dart';

LoginBrowser createLoginBrowser() => _AuthTabLoginBrowser();

/// Auth Tab di Chrome (o Custom Tab): Authelia riporta all'app con l'indirizzo travelplanner://auth?...,
/// intercettato dall'attività di flutter_web_auth_2 registrata in AndroidManifest.xml.
class _AuthTabLoginBrowser implements LoginBrowser {
  static const callbackScheme = 'travelplanner';

  @override
  String? get returnUrl => null;

  @override
  Future<Uri?> open(Uri url) async {
    try {
      return Uri.parse(await FlutterWebAuth2.authenticate(url: url.toString(), callbackUrlScheme: callbackScheme));
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') return null;
      rethrow;
    }
  }

  @override
  Uri? takePendingReturn() => null;

  /// In memoria: l'accesso si attende in [open], senza lasciare l'app.
  String? _verifier;

  @override
  void rememberVerifier(String verifier) => _verifier = verifier;

  @override
  String? takeVerifier() {
    final value = _verifier;
    _verifier = null;
    return value;
  }
}
