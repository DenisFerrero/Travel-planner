import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import 'place_visits.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/feedback.dart';
import '../data/place_models.dart';
import '../data/places_repository.dart';
import 'import_places_sheet.dart';
import 'nearby_sheet.dart';

/// Luoghi salvati, indipendenti dai viaggi: da qui si scelgono le tappe.
class PlacesScreen extends ConsumerStatefulWidget {
  const PlacesScreen({super.key});

  @override
  ConsumerState<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends ConsumerState<PlacesScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  var _query = '';
  String? _collectionId;

  PlaceFilter get _filter => (search: _query, collectionId: _collectionId);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _delete(Place place) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.placesDeleteTitle),
        content: Text(l10n.placesDeleteBody(place.name)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(l10n.commonDelete)),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(placesRepositoryProvider).delete(place.id);
      ref.invalidate(placesProvider);
      ref.invalidate(collectionsProvider);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  Future<void> _import() async {
    final collectionId = await importPlaces(context, ref);
    // Si mostrano subito i luoghi importati.
    if (collectionId != null && mounted) setState(() => _collectionId = collectionId);
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final collections = ref.watch(collectionsProvider).value ?? const <PlaceCollection>[];
    final places = ref.watch(placesProvider(_filter));
    final colors = {for (final c in collections) c.id: c};

    return PageScaffold(
      title: l10n.navPlaces,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Intorno alla posizione del dispositivo, all'ora del dispositivo.
          compact
              ? IconButton(tooltip: l10n.nearbyTitle, onPressed: () => showNearbySheet(context), icon: const Icon(Icons.travel_explore))
              : OutlinedButton.icon(onPressed: () => showNearbySheet(context), icon: const Icon(Icons.travel_explore), label: Text(l10n.nearbyTitle)),
          const SizedBox(width: 8),
          compact
              ? IconButton(tooltip: l10n.placesImport, onPressed: _import, icon: const Icon(Icons.file_upload_outlined))
              : OutlinedButton.icon(onPressed: _import, icon: const Icon(Icons.file_upload_outlined), label: Text(l10n.placesImport)),
          const SizedBox(width: 8),
          compact
              ? IconButton.filled(tooltip: l10n.placesAdd, onPressed: () => showAddPlaceSheet(context), icon: const Icon(Icons.add_location_alt_outlined))
              : FilledButton.icon(onPressed: () => showAddPlaceSheet(context), icon: const Icon(Icons.add_location_alt_outlined), label: Text(l10n.placesAdd)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: TextField(
              controller: _search,
              onChanged: (value) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), () => setState(() => _query = value.trim()));
              },
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.placesSearchHint),
            ),
          ),
          if (collections.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in collections)
                  FilterChip(
                    avatar: CircleAvatar(backgroundColor: c.color, radius: 6),
                    label: Text('${c.name} (${c.placeCount})'),
                    selected: _collectionId == c.id,
                    showCheckmark: false,
                    onSelected: (selected) => setState(() => _collectionId = selected ? c.id : null),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Expanded(
            child: places.when(
              loading: () => const Align(alignment: Alignment.topLeft, child: CircularProgressIndicator()),
              error: (error, _) => LoadError(message: error.toString(), onRetry: () => ref.invalidate(placesProvider)),
              data: (list) {
                if (list.isEmpty) {
                  return _query.isEmpty && _collectionId == null
                      ? EmptyState(
                          icon: Icons.bookmark_border,
                          title: l10n.placesEmptyTitle,
                          message: l10n.placesEmptyBody,
                          action: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => showAddPlaceSheet(context),
                                icon: const Icon(Icons.add_location_alt_outlined),
                                label: Text(l10n.placesAdd),
                              ),
                              OutlinedButton.icon(onPressed: _import, icon: const Icon(Icons.file_upload_outlined), label: Text(l10n.placesImportFromFile)),
                            ],
                          ),
                        )
                      : Text(l10n.placesNoMatch, style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.muted));
                }
                final visits = ref.watch(placeVisitsProvider).value ?? const {};
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 32),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) => _PlaceRow(
                    place: list[index],
                    visits: visits[list[index].id],
                    collections: [for (final id in list[index].collectionIds) ?colors[id]],
                    onDelete: () => _delete(list[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.place, required this.visits, required this.collections, required this.onDelete});

  final Place place;
  final PlaceVisits? visits;
  final List<PlaceCollection> collections;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: AppColors.tint, borderRadius: BorderRadius.circular(6)),
            child: Icon(place.category.icon, color: AppColors.ink, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(place.name, style: textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                Text(place.address ?? place.category.label, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                PlaceVisitsLine(visits: visits),
                if (collections.isNotEmpty || place.tags.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      for (final c in collections)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          CircleAvatar(backgroundColor: c.color, radius: 5),
                          const SizedBox(width: 5),
                          Text(c.name, style: textTheme.labelMedium),
                        ]),
                      for (final t in place.tags) Text('#$t', style: textTheme.labelMedium?.copyWith(color: AppColors.water)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          IconButton(tooltip: l10n.deleteNamed(place.name), onPressed: onDelete, icon: Icon(Icons.delete_outline, color: AppColors.muted)),
        ],
      ),
    );
  }
}

Future<void> showAddPlaceSheet(BuildContext context) => showAdaptiveSheet<void>(context, builder: (_) => const AddPlaceSheet());

/// Ricerca su OpenStreetMap e salvataggio del luogo, con collezione facoltativa.
class AddPlaceSheet extends ConsumerStatefulWidget {
  const AddPlaceSheet({super.key});

  @override
  ConsumerState<AddPlaceSheet> createState() => _AddPlaceSheetState();
}

class _AddPlaceSheetState extends ConsumerState<AddPlaceSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  Future<List<GeocodingResult>>? _results;
  String? _collectionId;
  int? _busyIndex;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final query = value.trim();
      setState(() => _results = query.length < 2 ? null : ref.read(placesRepositoryProvider).searchOsm(query));
    });
  }

  Future<void> _save(int index, GeocodingResult result) async {
    setState(() {
      _busyIndex = index;
      _error = null;
    });
    try {
      await ref.read(placesRepositoryProvider).create(result, collectionIds: [?_collectionId]);
      ref.invalidate(placesProvider);
      ref.invalidate(collectionsProvider);
      if (mounted) {
        Navigator.of(context).pop();
        showMessage(context, l10n.placesSaved(result.name));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busyIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final collections = ref.watch(collectionsProvider).value ?? const <PlaceCollection>[];
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: false,
        title: Text(l10n.placesAdd),
        actions: [IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              key: const Key('place-search-field'),
              controller: _search,
              autofocus: true,
              onChanged: _onChanged,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.travel_explore), hintText: l10n.placesSearchOsm),
            ),
          ),
          if (collections.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: DropdownButtonFormField<String?>(
                initialValue: _collectionId,
                decoration: InputDecoration(labelText: l10n.placesCollectionOptional),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(l10n.placesNoCollection)),
                  for (final c in collections) DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
                ],
                onChanged: (value) => setState(() => _collectionId = value),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
            ),
          Expanded(
            child: _results == null
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Text(l10n.placesSearchPrompt, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                  )
                : FutureBuilder<List<GeocodingResult>>(
                    future: _results,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                      if (snapshot.hasError) {
                        return Padding(padding: const EdgeInsets.all(20), child: Text(snapshot.error.toString(), style: textTheme.bodyMedium?.copyWith(color: AppColors.error)));
                      }
                      final results = snapshot.data!;
                      if (results.isEmpty) {
                        return Padding(padding: const EdgeInsets.all(20), child: Text(l10n.placesNoResults, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)));
                      }
                      return ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final r = results[index];
                          return ListTile(
                            enabled: _busyIndex == null,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                            leading: Icon(r.category.icon, color: AppColors.water),
                            title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(r.address ?? r.category.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: _busyIndex == index
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                : Icon(Icons.bookmark_add_outlined, color: AppColors.ink),
                            onTap: () => _save(index, r),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
