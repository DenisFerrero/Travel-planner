import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../trips/presentation/add_stop_sheet.dart';
import 'travel_documents.dart';

/// Colonna delle etichette nella pagina Account e spazio prima dei valori: uguali in tutte le righe, che restano
/// allineate.
const accountLabelWidth = 110.0;
const accountLabelGap = 16.0;

/// Casa della persona: da dove parte per il primo spostamento di un viaggio. La posizione la vede solo lei.
class HomePlace {
  const HomePlace({required this.name, required this.latitude, required this.longitude, this.address, this.timeZone = 'Europe/Rome'});

  final String name;
  final double latitude;
  final double longitude;
  final String? address;
  final String timeZone;

  factory HomePlace.fromJson(Map<String, dynamic> json) => HomePlace(
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        address: json['address'] as String?,
        timeZone: json['timeZone'] as String? ?? 'Europe/Rome',
      );
}

/// Legge e cambia la Casa e i documenti per viaggiare (profilo /api/me).
class HomeRepository {
  HomeRepository(this._dio);

  final Dio _dio;

  Future<HomePlace?> load() async => _home((await callApi(() => _dio.get('/api/me'))).data);

  Future<HomePlace?> save({required String name, required double latitude, required double longitude, String? address}) async =>
      _home((await callApi(() => _dio.put('/api/me/home', data: {'name': name, 'latitude': latitude, 'longitude': longitude, 'address': address}))).data);

  Future<void> clear() async => callApi(() => _dio.delete('/api/me/home'));

  Future<List<TravelDocument>> loadDocuments() async => _documents((await callApi(() => _dio.get('/api/me'))).data);

  /// Sostituisce l'elenco intero.
  Future<List<TravelDocument>> saveDocuments(List<TravelDocument> documents) async =>
      _documents((await callApi(() => _dio.put('/api/me/documents', data: [for (final d in documents) d.toJson()]))).data);

  static List<TravelDocument> _documents(Object? user) => switch (user) {
        {'documents': final List<dynamic> list} => [for (final d in list) TravelDocument.fromJson(d as Map<String, dynamic>)],
        _ => const [],
      };

  static HomePlace? _home(Object? user) => switch (user) {
        {'home': final Map<String, dynamic> home} => HomePlace.fromJson(home),
        _ => null,
      };
}

final homeRepositoryProvider = Provider<HomeRepository>((ref) => HomeRepository(ref.watch(apiClientProvider)));

/// Casa salvata (null se non c'è o non si riesce a leggere, es. offline senza dati salvati).
final homePlaceProvider = FutureProvider<HomePlace?>((ref) async {
  try {
    return await ref.watch(homeRepositoryProvider).load();
  } on ApiException {
    return null;
  }
});

/// Riga dell'account: Casa impostata o no, con Imposta/Cambia e Togli.
class HomePlaceSection extends ConsumerWidget {
  const HomePlaceSection({super.key, this.labelWidth = accountLabelWidth + accountLabelGap});

  final double labelWidth;

  Future<void> _pick(BuildContext context, WidgetRef ref, HomePlace? current) async {
    final place = await showPlacePicker(context, title: l10n.homePick, subtitle: l10n.homePickHint, near: current == null ? null : (current.latitude, current.longitude));
    if (place == null || !context.mounted) return;
    try {
      await ref.read(homeRepositoryProvider).save(name: place.name, latitude: place.latitude, longitude: place.longitude, address: place.address);
      ref.invalidate(homePlaceProvider);
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(homeRepositoryProvider).clear();
      ref.invalidate(homePlaceProvider);
    } on ApiException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final home = ref.watch(homePlaceProvider).value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: labelWidth, child: Text(l10n.homeLabel, style: textTheme.bodyLarge?.copyWith(color: AppColors.muted))),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(home == null ? l10n.homeNone : home.name, key: const Key('home-name'), style: textTheme.bodyLarge?.copyWith(color: home == null ? AppColors.muted : null)),
                if (home?.address case final address?) Text(address, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                const SizedBox(height: 4),
                Text(l10n.homeHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('home-set'),
                      onPressed: () => _pick(context, ref, home),
                      icon: const Icon(Icons.home_outlined, size: 18),
                      label: Text(home == null ? l10n.homeSet : l10n.homeChange),
                    ),
                    if (home != null)
                      TextButton(key: const Key('home-clear'), onPressed: () => _clear(context, ref), child: Text(l10n.homeClear)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
