import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/router.dart';
import '../../auth/application/auth_controller.dart';
import '../device/device_notifier.dart';
import '../device/push.dart';
import 'device_notifications.dart';

/// Chiamate dell'API per le notifiche push. Interfaccia per i test.
abstract interface class PushApi {
  Future<PushConfig> config();
  Future<void> register(Map<String, dynamic> body);

  /// Funziona anche senza sessione: la prova è la chiave del dispositivo.
  Future<void> remove(Map<String, dynamic> body);
}

class DioPushApi implements PushApi {
  DioPushApi(this._dio);

  final Dio _dio;

  @override
  Future<PushConfig> config() async {
    final response = await callApi(() => _dio.get('/api/push/config'));
    return PushConfig.fromJson(response.data as Map<String, dynamic>);
  }

  @override
  Future<void> register(Map<String, dynamic> body) => callApi(() => _dio.put('/api/push', data: body));

  @override
  Future<void> remove(Map<String, dynamic> body) => callApi(() => _dio.post('/api/push/remove', data: body));
}

final pushApiProvider = Provider<PushApi>((ref) => DioPushApi(ref.read(apiClientProvider)));

final pushDeviceProvider = Provider<PushDevice>((ref) => platformPushDevice());

/// Stato dell'interruttore "Notifiche del gruppo" nell'account.
class PushView {
  const PushView({this.available = false, this.supported = false, this.enabled = false, this.refused = false, this.ready = false});

  /// La piattaforma le consente (app Android o browser con service worker).
  final bool available;

  /// Anche il server le consente (su Android serve Firebase configurato).
  final bool supported;

  /// Scelta dell'utente su questo dispositivo.
  final bool enabled;

  /// Permesso negato dall'utente (nel browser si ridà solo dalle impostazioni del sito).
  final bool refused;
  final bool ready;

  PushView copyWith({bool? supported, bool? enabled, bool? refused, bool? ready}) => PushView(
    available: available,
    supported: supported ?? this.supported,
    enabled: enabled ?? this.enabled,
    refused: refused ?? this.refused,
    ready: ready ?? this.ready,
  );
}

final pushNotificationsProvider = NotifierProvider<PushNotificationsController, PushView>(PushNotificationsController.new);

/// Notifiche del gruppo per push (Firebase Cloud Messaging su Android, Web Push nel browser): il dispositivo si
/// registra a ogni avvio e quando cambia la lingua, così il server ha sempre indirizzo e lingua giusti; uscendo
/// dall'account si toglie dal server, anche senza più una sessione.
class PushNotificationsController extends Notifier<PushView> {
  static const _choiceKey = 'push_notifications';

  /// Di chi è la scelta: dopo una sessione scaduta vale ancora per la stessa persona, non per chi entra dopo.
  static const _ownerKey = 'push_notifications_owner';

  /// Dispositivi da togliere dal server, se uscendo non rispondeva.
  static const _removalsKey = 'push_removals';

  final _subscriptions = <StreamSubscription<Object?>>[];
  AppLifecycleListener? _lifecycle;
  PushConfig? _config;
  String? _userId;
  String? _registered;
  var _resumed = true;

  @override
  PushView build() {
    final device = ref.watch(pushDeviceProvider);
    if (!device.available) return const PushView(ready: true);
    final auth = ref.watch(authControllerProvider);
    ref.onDispose(_stop);
    // Cambiando lingua il testo delle notifiche segue: si registra di nuovo dopo che l'app l'ha applicata.
    ref.listen(appLanguageProvider, (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) => _sync()));
    if (auth is Authenticated) {
      Future.microtask(() => _start(auth.user.id));
    } else if (auth is Unauthenticated) {
      Future.microtask(auth.expired ? _suspend : _signedOut);
    }
    ref.listen(connectivityProvider, (_, next) {
      if (next == NetworkStatus.online) unawaited(_sendRemovals());
    });
    return stateOrNull ?? const PushView(available: true);
  }

  PushDevice get _device => ref.read(pushDeviceProvider);
  PushApi get _api => ref.read(pushApiProvider);

  Future<void> _start(String userId) async {
    if (!ref.mounted || _userId == userId) return;
    _stop();
    _userId = userId;
    _subscriptions
      ..add(_device.opened.listen((route) => ref.read(routerProvider).go(route)))
      ..add(_device.received.listen(_received))
      ..add(_device.changed.listen((_) => _sync(force: true)));
    _lifecycle = AppLifecycleListener(
      onStateChange: (lifecycle) {
        final resumed = lifecycle == AppLifecycleState.resumed;
        if (resumed && !_resumed) _sync();
        _resumed = resumed;
      },
    );
    final settings = ref.read(offlineStoreProvider);
    final owner = await settings.setting(_ownerKey);
    if (owner != null && owner != userId) await _setWanted(false);
    await settings.setSetting(_ownerKey, userId);
    // Prima della registrazione nuova: lo stesso telefono risulterebbe ancora di chi c'era prima.
    await _sendRemovals();
    await _sync();
  }

  void _stop() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _lifecycle?.dispose();
    _lifecycle = null;
    _userId = null;
    _registered = null;
    _config = null;
  }

  /// Android con l'app davanti: la notifica è già nell'elenco dell'app; sul telefono solo se l'app è in background.
  Future<void> _received(PushMessage message) async {
    if (_resumed || !ref.mounted) return;
    await DeviceNotifier(
      notifications: ref.read(localNotificationsProvider),
      store: ref.read(deviceNotificationsStoreProvider),
    ).showPushed(message);
  }

  Future<bool> _wanted() async => await ref.read(offlineStoreProvider).setting(_choiceKey) == 'on';

  Future<void> _setWanted(bool on) => ref.read(offlineStoreProvider).setSetting(_choiceKey, on ? 'on' : 'off');

  /// Registra questo dispositivo se la scelta è accesa (con [force] anche se lo era già con la stessa lingua).
  Future<void> _sync({bool force = false}) async {
    final userId = _userId;
    if (!ref.mounted || userId == null) return;
    try {
      final config = _config ??= await _api.config();
      if (!ref.mounted) return;
      final enabled = await _wanted();
      state = state.copyWith(supported: _device.supported(config), enabled: enabled, ready: true);
      if (!state.supported || !enabled) return;
      final language = currentLanguage;
      final key = '$userId/$language';
      if (!force && key == _registered) return;
      final registration = await _device.subscribe(config, language);
      if (registration == null) {
        if (ref.mounted) state = state.copyWith(refused: true);
        return;
      }
      await _api.register(registration.toJson(language));
      _registered = key;
      if (ref.mounted) state = state.copyWith(refused: false);
    } catch (e) {
      // Offline o server non raggiungibile: si riprova al prossimo ritorno nell'app. Intanto le notifiche restano
      // nell'elenco dell'app.
      debugPrint('Notifiche push non registrate: $e');
      if (ref.mounted && !state.ready) state = state.copyWith(ready: true);
    }
  }

  /// Interruttore nell'account.
  Future<void> setEnabled(bool on) async {
    await _setWanted(on);
    if (!ref.mounted) return;
    state = state.copyWith(enabled: on, refused: false);
    if (on) {
      await _sync(force: true);
    } else {
      await _remove();
    }
  }

  /// Toglie il dispositivo dal server (con la sua chiave, valida anche senza sessione) e l'iscrizione.
  Future<void> _remove() async {
    _registered = null;
    final device = _device;
    try {
      if (await device.current() case final registration?) await _addRemoval(registration.removal);
    } catch (e) {
      debugPrint('Dispositivo da togliere non letto: $e');
    }
    try {
      await device.unsubscribe();
    } catch (e) {
      debugPrint('Iscrizione push non tolta: $e');
    }
    await _sendRemovals();
  }

  Future<List<Map<String, dynamic>>> _removals() async => [
    for (final r in jsonDecode(await ref.read(offlineStoreProvider).setting(_removalsKey) ?? '[]') as List) (r as Map).cast<String, dynamic>(),
  ];

  Future<void> _addRemoval(Map<String, dynamic> removal) async =>
      ref.read(offlineStoreProvider).setSetting(_removalsKey, jsonEncode([...await _removals(), removal]));

  Future<void>? _removing;

  /// Toglie dal server i dispositivi di chi è uscito; senza rete ci riprova quando torna.
  Future<void> _sendRemovals() => _removing ??= _doSendRemovals().whenComplete(() => _removing = null);

  Future<void> _doSendRemovals() async {
    if (!ref.mounted) return;
    final store = ref.read(offlineStoreProvider);
    final left = await _removals();
    if (left.isEmpty) return;
    while (left.isNotEmpty) {
      try {
        await _api.remove(left.first);
      } on ApiException catch (e) {
        // Un rifiuto vero (già tolto) non si ripete; il resto sì.
        if (e.statusCode == null || e.statusCode == 429 || e.statusCode! >= 500) break;
      } catch (_) {
        break;
      }
      left.removeAt(0);
    }
    await store.setSetting(_removalsKey, jsonEncode(left));
  }

  /// Sessione scaduta: niente notifiche finché la persona non rientra, ma la sua scelta resta.
  Future<void> _suspend() async {
    _stop();
    if (await _device.current() != null) await _remove();
    if (ref.mounted) state = const PushView(available: true, ready: true);
  }

  Future<void>? _signingOut;

  /// Uscendo dall'account: niente più notifiche su questo dispositivo, scelta azzerata.
  Future<void> _signedOut() => _signingOut ??= _forget().whenComplete(() => _signingOut = null);

  /// Come all'uscita dall'account, aspettando che sia finita (cambio di server: il dispositivo va tolto da quello
  /// vecchio finché le chiamate vanno ancora lì).
  Future<void> signOut() async {
    if (_device.available) await _signedOut();
  }

  Future<void> _forget() async {
    _stop();
    if (await _device.current() != null) await _remove();
    if (await _wanted()) await _setWanted(false);
    if (ref.mounted) state = const PushView(available: true, ready: true);
  }
}
