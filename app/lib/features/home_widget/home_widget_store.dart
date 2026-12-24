import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../trips/data/trip_models.dart';
import '../trips/data/trips_repository.dart';
import 'home_widget_data.dart';

/// Dove si scrivono i dati del widget: un file JSON nella cartella privata dell'app (`files/home_widget.json`), che
/// il widget di Android (TripWidgetProvider) legge da solo. Si scrive con un file temporaneo e una rinomina, così
/// il widget non legge mai un file a metà; lo usano sia l'app sia il controllo in background.
abstract interface class HomeWidgetStore {
  Future<void> save(HomeWidgetSnapshot snapshot);
}

class FileHomeWidgetStore implements HomeWidgetStore {
  static const fileName = 'home_widget.json';

  @override
  Future<void> save(HomeWidgetSnapshot snapshot) async {
    // getApplicationSupportDirectory su Android è la cartella `files` dell'app (Context.getFilesDir).
    final file = File(p.join((await getApplicationSupportDirectory()).path, fileName));
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
    await temp.rename(file.path);
  }
}

class MemoryHomeWidgetStore implements HomeWidgetStore {
  final saved = <HomeWidgetSnapshot>[];

  HomeWidgetSnapshot? get last => saved.lastOrNull;

  @override
  Future<void> save(HomeWidgetSnapshot snapshot) async => saved.add(snapshot);
}

/// Il widget sul telefono (MainActivity, canale travel_planner/widget): ridisegno, quanti ce ne sono e tocchi.
abstract interface class HomeWidgetPlatform {
  /// Ridisegna i widget con i dati appena scritti.
  Future<void> refresh();

  /// Widget presenti sulla schermata principale.
  Future<int> installed();

  /// Rotta del widget toccato che ha avviato l'app, se è andata così.
  Future<String?> launchRoute();

  /// Tocchi con l'app già aperta.
  void onOpen(void Function(String route) handler);
}

class ChannelHomeWidgetPlatform implements HomeWidgetPlatform {
  static const _channel = MethodChannel('travel_planner/widget');

  @override
  Future<void> refresh() => _channel.invokeMethod<void>('refresh');

  @override
  Future<int> installed() async => await _channel.invokeMethod<int>('installed') ?? 0;

  @override
  Future<String?> launchRoute() => _channel.invokeMethod<String>('launchRoute');

  @override
  void onOpen(void Function(String route) handler) => _channel.setMethodCallHandler((call) async {
        if (call.method == 'open' && call.arguments is String) handler(call.arguments as String);
      });
}

/// Calcola e scrive i dati del widget dai viaggi (anche da quelli salvati per l'offline, se [trips] passa dalla
/// cache dell'app). Un viaggio che non si riesce a leggere non blocca gli altri. [me]: chi usa il telefono.
/// [stillIn] falso: nel frattempo la persona è uscita, e i suoi viaggi non si scrivono più.
Future<HomeWidgetSnapshot> writeHomeWidget(TripsRepository trips, HomeWidgetStore store, DateTime now, {String? me, bool Function()? stillIn}) async {
  final summaries = await trips.list();
  final full = <Trip>[];
  for (final summary in summaries.where((s) => mayBeInProgress(s, now))) {
    try {
      full.add(await trips.get(summary.id));
    } catch (_) {
      // Senza i dettagli quel viaggio conta solo come "prossimo viaggio".
    }
  }
  final snapshot = computeHomeWidget(summaries, full, now, me: me);
  if (stillIn?.call() ?? true) await store.save(snapshot);
  return snapshot;
}
