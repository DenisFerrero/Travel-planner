import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/data/place_models.dart';
import '../../places/data/places_repository.dart';
import '../../places/presentation/place_visits.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';

Future<void> showAddStopSheet(BuildContext context, String tripId, TripDay day) => showAdaptiveSheet<void>(
      context,
      builder: (context) => PlacePickerSheet(
        title: l10n.addStopTitle,
        subtitle: Fmt.longDate(day.date) + (day.title == null ? '' : ', ${day.title}'),
        near: day.stops.isEmpty ? null : (day.stops.last.latitude, day.stops.last.longitude),
        usedPlaceIds: {for (final s in day.stops) ?s.placeId},
        usedNote: l10n.addStopUsed,
        onPick: (place) => ProviderScope.containerOf(context).read(tripControllerProvider(tripId).notifier).mutate((r) => r.addStopFromPlace(tripId, day.id, place.id)),
      ),
    );

/// Sceglie un luogo (salvato o nuovo da OpenStreetMap) e lo restituisce, senza aggiungerlo a nulla.
Future<Place?> showPlacePicker(BuildContext context, {required String title, String? subtitle, (double, double)? near}) =>
    showAdaptiveSheet<Place>(context, builder: (_) => PlacePickerSheet(title: title, subtitle: subtitle, near: near));

enum _Source { saved, osm }

/// Scelta di un luogo: dai luoghi salvati (filtrabili per collezione) o da una ricerca su OpenStreetMap,
/// che salva anche il luogo tra i propri. Con [onPick] il luogo si usa subito (errore = resta aperto),
/// altrimenti il foglio si chiude restituendolo.
class PlacePickerSheet extends ConsumerStatefulWidget {
  const PlacePickerSheet({super.key, required this.title, this.subtitle, this.near, this.usedPlaceIds = const {}, this.usedNote, this.onPick});

  final String title;
  final String? subtitle;

  /// Coordinate vicino a cui cercare su OpenStreetMap.
  final (double, double)? near;
  final Set<String> usedPlaceIds;
  final String? usedNote;
  final Future<String?> Function(Place place)? onPick;

  @override
  ConsumerState<PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends ConsumerState<PlacePickerSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  var _source = _Source.saved;
  var _query = '';
  String? _collectionId;
  String? _busyKey;
  String? _error;
  Future<List<GeocodingResult>>? _osmResults;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() {
        _query = value.trim();
        _refreshOsm();
      });
    });
  }

  void _refreshOsm() {
    if (_source != _Source.osm || _query.length < 2) {
      _osmResults = null;
      return;
    }
    // Risultati vicini al punto indicato (es. le tappe già presenti), se c'è.
    _osmResults = ref.read(placesRepositoryProvider).searchOsm(_query, lat: widget.near?.$1, lon: widget.near?.$2);
  }

  Future<void> _add(String key, Future<Place> Function() resolve) async {
    setState(() {
      _busyKey = key;
      _error = null;
    });
    try {
      final place = await resolve();
      final onPick = widget.onPick;
      if (onPick == null) {
        if (mounted) Navigator.of(context).pop(place);
        return;
      }
      final error = await onPick(place);
      if (!mounted) return;
      if (error == null) {
        Navigator.of(context).pop();
      } else {
        setState(() => _error = error);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: false,
        title: Text(widget.title),
        actions: [IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(widget.subtitle!, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: SegmentedButton<_Source>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: _Source.saved, label: Text(l10n.addStopMine), icon: const Icon(Icons.bookmark_border)),
                ButtonSegment(value: _Source.osm, label: Text(l10n.addStopSearchNew), icon: const Icon(Icons.travel_explore)),
              ],
              selected: {_source},
              onSelectionChanged: (value) => setState(() {
                _source = value.first;
                _refreshOsm();
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: TextField(
              key: const Key('stop-search-field'),
              controller: _search,
              autofocus: true,
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: _source == _Source.saved ? l10n.addStopFilterHint : l10n.addStopSearchHint,
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
            ),
          Expanded(child: _source == _Source.saved ? _savedList() : _osmList()),
        ],
      ),
    );
  }

  Widget _savedList() {
    final collections = ref.watch(collectionsProvider).value ?? const <PlaceCollection>[];
    final places = ref.watch(placesProvider((search: _query, collectionId: _collectionId)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (collections.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              children: [
                for (final c in collections)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      avatar: CircleAvatar(backgroundColor: c.color, radius: 6),
                      label: Text(c.name),
                      selected: _collectionId == c.id,
                      showCheckmark: false,
                      onSelected: (selected) => setState(() => _collectionId = selected ? c.id : null),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: places.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Padding(padding: const EdgeInsets.all(20), child: Text(error.toString())),
            data: (list) {
              if (list.isEmpty) {
                return _Hint(
                  text: _query.isEmpty && _collectionId == null
                      ? l10n.addStopNoSaved
                      : l10n.addStopNoMatch,
                );
              }
              final visits = ref.watch(placeVisitsProvider).value ?? const {};
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final place = list[index];
                  final notes = [if (widget.usedPlaceIds.contains(place.id)) ?widget.usedNote, ?placeVisitsLabel(visits[place.id])];
                  return _ResultTile(
                    icon: place.category.icon,
                    title: place.name,
                    subtitle: place.address ?? place.category.label,
                    note: notes.isEmpty ? null : notes.join('\n'),
                    busy: _busyKey == place.id,
                    enabled: _busyKey == null,
                    onTap: () => _add(place.id, () async => place),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _osmList() {
    if (_osmResults == null) {
      return _Hint(text: l10n.addStopTypeMore);
    }
    return FutureBuilder<List<GeocodingResult>>(
      future: _osmResults,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return _Hint(text: snapshot.error.toString());
        final results = snapshot.data!;
        if (results.isEmpty) return _Hint(text: l10n.addStopNoResults);
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: results.length,
          itemBuilder: (context, index) {
            final result = results[index];
            final key = 'osm-$index';
            return _ResultTile(
              icon: result.category.icon,
              title: result.name,
              subtitle: result.address ?? result.category.label,
              busy: _busyKey == key,
              enabled: _busyKey == null,
              onTap: () => _add(key, () => ref.read(placesRepositoryProvider).create(result)),
            );
          },
        );
      },
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.enabled,
    required this.onTap,
    this.note,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? note;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      enabled: enabled,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: AppColors.water),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(note == null ? subtitle : '$subtitle\n$note', maxLines: note == null ? 1 : 3, overflow: TextOverflow.ellipsis),
      trailing: busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(Icons.add_circle_outline, color: AppColors.ink),
      onTap: onTap,
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
      );
}
