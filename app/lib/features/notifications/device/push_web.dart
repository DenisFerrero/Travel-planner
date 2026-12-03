import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'push.dart';

// Notifiche push nel browser: Web Push standard (niente Firebase). Il service worker web/push-sw.js le mostra e
// riporta i clic all'app; il contenuto lo cifra il server per questa iscrizione (RFC 8291).

PushDevice platformPushDevice() => WebPushDevice();

String _base64Url(JSArrayBuffer? buffer) => base64Url.encode(buffer!.toDart.asUint8List()).replaceAll('=', '');

Uint8List _decode(String value) => base64Url.decode(base64Url.normalize(value));

class WebPushDevice implements PushDevice {
  WebPushDevice() {
    if (_available) {
      web.window.navigator.serviceWorker.onmessage = (web.MessageEvent event) {
        final data = event.data.dartify();
        if (data is Map && data['type'] == 'push-open' && data['route'] is String) _opened.add(data['route'] as String);
      }.toJS;
    }
  }

  final _opened = StreamController<String>.broadcast();

  static bool get _available => web.window.isSecureContext && web.window.navigator.has('serviceWorker') && web.window.has('Notification');

  @override
  bool get available => _available;

  @override
  bool supported(PushConfig config) => config.webKey != null && _available;

  @override
  Stream<PushMessage> get received => const Stream.empty();

  @override
  Stream<String> get opened => _opened.stream;

  @override
  Stream<void> get changed => const Stream.empty();

  Future<web.ServiceWorkerRegistration> _registration() async {
    await web.window.navigator.serviceWorker.register('push-sw.js'.toJS).toDart;
    return web.window.navigator.serviceWorker.ready.toDart;
  }

  @override
  Future<PushRegistration?> subscribe(PushConfig config, String language) async {
    // Chiesto solo dopo un clic (l'interruttore nell'account): le volte dopo la risposta c'è già.
    var permission = web.Notification.permission;
    if (permission == 'default') permission = (await web.Notification.requestPermission().toDart).toDart;
    if (permission != 'granted') return null;
    final key = _decode(config.webKey!);
    final manager = (await _registration()).pushManager;
    var subscription = await manager.getSubscription().toDart;
    // Fatta per un altro server (o un'altra chiave): sostituita.
    final existing = subscription?.options.applicationServerKey;
    if (subscription != null && (existing == null || _base64Url(existing) != _base64Url(key.buffer.toJS))) {
      await subscription.unsubscribe().toDart;
      subscription = null;
    }
    subscription ??= await manager.subscribe(web.PushSubscriptionOptionsInit(userVisibleOnly: true, applicationServerKey: key.toJS)).toDart;
    return _toRegistration(subscription);
  }

  @override
  Future<PushRegistration?> current() async {
    if (!_available) return null;
    final registration = await web.window.navigator.serviceWorker.getRegistration().toDart;
    final subscription = await registration?.pushManager.getSubscription().toDart;
    return subscription == null ? null : _toRegistration(subscription);
  }

  PushRegistration _toRegistration(web.PushSubscription subscription) => PushRegistration(
    kind: 'Web',
    address: subscription.endpoint,
    key: _base64Url(subscription.getKey('p256dh')),
    auth: _base64Url(subscription.getKey('auth')),
  );

  @override
  Future<void> unsubscribe() async {
    if (!_available) return;
    final registration = await web.window.navigator.serviceWorker.getRegistration().toDart;
    final subscription = await registration?.pushManager.getSubscription().toDart;
    await subscription?.unsubscribe().toDart;
  }
}
