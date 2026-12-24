import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/device_platform.dart';
import '../../../core/l10n.dart';
import 'device_notifier.dart';
import 'device_state.dart';
import 'local_notifications.dart';
import 'push.dart';

// Notifiche push su Android: Firebase Cloud Messaging porta un messaggio di soli dati con il contenuto cifrato per
// questo telefono; l'app lo decifra e lo mostra nel canale delle notifiche del gruppo. Firebase parte con le opzioni
// date dal server (GET /api/push/config): l'APK non contiene google-services.json; le opzioni restano salvate per
// ripartire quando un messaggio sveglia l'app chiusa.
// Il token di registrazione di FCM (getToken) è quello che accetta l'API HTTP v1 usata dal server: le chiamate
// deprecate restano finché il server non passa all'altro modo di invio.
// ignore_for_file: deprecated_member_use

const _storage = FlutterSecureStorage();
const _optionsKey = 'push_firebase';
const _keyKey = 'push_key';
const _tokenKey = 'push_token';

PushDevice platformPushDevice() => isAndroidDevice ? AndroidPushDevice() : const NoPushDevice();

Future<void> _startFirebase(Map<String, dynamic> options) async {
  if (Firebase.apps.isNotEmpty) return;
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: options['apiKey'] as String,
      appId: options['appId'] as String,
      messagingSenderId: options['senderId'] as String,
      projectId: options['projectId'] as String,
    ),
  );
}

/// Il messaggio del server, decifrato con la chiave di questo telefono (null: non è per questa chiave).
Future<PushMessage?> _open(RemoteMessage remote) async {
  final sealed = remote.data['c'];
  final key = await _storage.read(key: _keyKey);
  if (sealed is! String || key == null) return null;
  try {
    return openPhoneMessage(sealed, base64.decode(key));
  } catch (_) {
    // Cifrato per una chiave precedente (app reinstallata): arriveranno quelli nuovi.
    return null;
  }
}

/// Messaggio arrivato con l'app in background o chiusa, in un isolate separato: mostrato con i canali dell'app nella
/// lingua salvata dall'app, e segnato tra quelli da togliere quando si apre l'app.
@pragma('vm:entry-point')
Future<void> pushBackgroundMessage(RemoteMessage remote) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final options = await _storage.read(key: _optionsKey);
  if (options == null) return;
  await _startFirebase(jsonDecode(options) as Map<String, dynamic>);
  final message = await _open(remote);
  if (message == null) return;
  final store = FileDeviceNotificationsStore();
  applyLocale(Locale((await store.load()).language));
  final notifications = FlutterLocalNotifications();
  await notifications.init();
  await DeviceNotifier(notifications: notifications, store: store).showPushed(message);
}

class AndroidPushDevice implements PushDevice {
  final _received = StreamController<PushMessage>.broadcast();
  final _changed = StreamController<void>.broadcast();
  bool _started = false;

  @override
  bool get available => true;

  @override
  bool supported(PushConfig config) => config.android != null;

  @override
  Stream<PushMessage> get received => _received.stream;

  @override
  Stream<String> get opened => const Stream.empty();

  @override
  Stream<void> get changed => _changed.stream;

  Future<void> _start(PushConfig config) async {
    final options = config.android!;
    await _storage.write(key: _optionsKey, value: jsonEncode(options));
    await _startFirebase(options);
    if (_started) return;
    _started = true;
    FirebaseMessaging.onBackgroundMessage(pushBackgroundMessage);
    FirebaseMessaging.onMessage.listen((remote) async {
      if (await _open(remote) case final message?) _received.add(message);
    });
    FirebaseMessaging.instance.onTokenRefresh.listen((_) => _changed.add(null));
  }

  /// Chiave di questo telefono per il contenuto dei messaggi: creata una volta, custodita dal sistema.
  Future<String> _key() async {
    final stored = await _storage.read(key: _keyKey);
    if (stored != null) return stored;
    final random = Random.secure();
    final key = base64.encode(Uint8List.fromList(List.generate(32, (_) => random.nextInt(256))));
    await _storage.write(key: _keyKey, value: key);
    return key;
  }

  @override
  Future<PushRegistration?> subscribe(PushConfig config, String language) async {
    await _start(config);
    final settings = await FirebaseMessaging.instance.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return null;
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return null;
    await _storage.write(key: _tokenKey, value: token);
    return PushRegistration(kind: 'Fcm', address: token, key: await _key());
  }

  @override
  Future<PushRegistration?> current() async {
    final token = await _storage.read(key: _tokenKey);
    final key = await _storage.read(key: _keyKey);
    return token == null || key == null ? null : PushRegistration(kind: 'Fcm', address: token, key: key);
  }

  @override
  Future<void> unsubscribe() async {
    // Prima la chiave: anche se il resto non riesce (senza rete), i messaggi per chi è uscito non si leggono più.
    await _storage.delete(key: _keyKey);
    await _storage.delete(key: _tokenKey);
    // Anche dopo un riavvio dell'app (uscita dall'account all'avvio): Firebase riparte dalle opzioni salvate.
    if (Firebase.apps.isEmpty) {
      final options = await _storage.read(key: _optionsKey);
      if (options == null) return;
      await _startFirebase(jsonDecode(options) as Map<String, dynamic>);
    }
    await FirebaseMessaging.instance.deleteToken();
  }
}
