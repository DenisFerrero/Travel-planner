import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/data/place_models.dart';
import '../../places/data/places_repository.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';

Future<void> showAddStopSheet(BuildContext context, String tripId, TripDay day) =>
    showAdaptiveSheet<void>(context, builder: (_) => AddStopSheet(tripId: tripId, day: day));

enum _Source { saved, osm }

/// Scelta della tappa: dai luoghi salvati (filtrabili per collezione) o da una ricerca su OpenStreetMap,
/// che salva anche il luogo tra i propri.
class AddStopSheet extends ConsumerStatefulWidget {
  const AddStopSheet({super.key, required this.tripId, required this.day});

  final String tripId;
  final TripDay day;

  @override
  ConsumerState<AddStopSheet> createState() => _AddStopSheetState();
}

class _AddStopSheetState extends ConsumerState<AddStopSheet> {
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
    // Risultati vicini alle tappe già presenti, se ci sono.
    final anchor = widget.day.stops.isEmpty ? null : widget.day.stops.last;
    _osmResults = ref.read(placesRepositoryProvider).searchOsm(_query, lat: anchor?.latitude, lon: anchor?.longitude);
  }

  Future<void> _add(String key, Future<String> Function() placeId) async {
    setState(() {
      _busyKey = key;
      _error = null;
    });
    try {
      final id = await placeId();
      final error = await ref.read(tripControllerProvider(widget.tripId).notifier).mutate((r) => r.addStopFromPlace(widget.tripId, widget.day.id, id));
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
        title: const Text('Aggiungi tappa'),
        actions: [IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(Fmt.longDate(widget.day.date) + (widget.day.title == null ? '' : ', ${widget.day.title}'),
                style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: SegmentedButton<_Source>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Source.saved, label: Text('I miei luoghi'), icon: Icon(Icons.bookmark_border)),
                ButtonSegment(value: _Source.osm, label: Text('Cerca nuovi'), icon: Icon(Icons.travel_explore)),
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
                hintText: _source == _Source.saved ? 'Filtra per nome o indirizzo' : 'Es. Colosseo, Trastevere, Via del Corso',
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
                      ? 'Non hai ancora luoghi salvati. Passa a “Cerca nuovi” per trovarne uno su OpenStreetMap.'
                      : 'Nessun luogo salvato corrisponde. Prova con “Cerca nuovi”.',
                );
              }
              final inDay = widget.day.stops.map((s) => s.placeId).toSet();
              return ListView.builder(
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final place = list[index];
                  return _ResultTile(
                    icon: place.category.icon,
                    title: place.name,
                    subtitle: place.address ?? place.category.label,
                    note: inDay.contains(place.id) ? 'Già in questa giornata' : null,
                    busy: _busyKey == place.id,
                    enabled: _busyKey == null,
                    onTap: () => _add(place.id, () async => place.id),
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
      return const _Hint(text: 'Scrivi almeno due lettere: il luogo scelto viene salvato anche tra i tuoi luoghi.');
    }
    return FutureBuilder<List<GeocodingResult>>(
      future: _osmResults,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return _Hint(text: snapshot.error.toString());
        final results = snapshot.data!;
        if (results.isEmpty) return const _Hint(text: 'Nessun risultato. Prova con un altro nome o aggiungi la città.');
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
              onTap: () => _add(key, () async => (await ref.read(placesRepositoryProvider).create(result)).id),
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
      subtitle: Text(note == null ? subtitle : '$subtitle\n$note', maxLines: note == null ? 1 : 2, overflow: TextOverflow.ellipsis),
      trailing: busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.add_circle_outline, color: AppColors.ink),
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
