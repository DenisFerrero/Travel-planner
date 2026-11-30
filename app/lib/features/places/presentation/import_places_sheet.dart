import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/device_platform.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../data/place_models.dart';
import '../data/places_repository.dart';

typedef PlaceFile = ({String name, Uint8List bytes});

/// Scelta del file da importare (sostituita nei test).
class PlaceFilePicker {
  const PlaceFilePicker();

  static const extensions = ['json', 'csv', 'kml', 'kmz', 'gpx'];

  Future<PlaceFile?> pick() async {
    // Su Android i filtri per estensione passano dai tipi MIME, che per kml/kmz/gpx spesso mancano: si accetta
    // qualsiasi file e il server dice se non lo riconosce.
    final files = isAndroidDevice
        ? await FilePicker.pickFiles()
        : await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    final file = files.firstOrNull;
    return file == null ? null : (name: file.name, bytes: await file.readAsBytes());
  }
}

final placeFilePickerProvider = Provider<PlaceFilePicker>((ref) => const PlaceFilePicker());

/// Sceglie un file e apre l'anteprima; restituisce la collezione in cui sono finiti i luoghi importati.
Future<String?> importPlaces(BuildContext context, WidgetRef ref) async {
  if (ref.read(connectivityProvider) == NetworkStatus.offline) {
    showMessage(context, l10n.placesImportOffline);
    return null;
  }
  final file = await ref.read(placeFilePickerProvider).pick();
  if (file == null || !context.mounted) return null;
  final result = await showAdaptiveSheet<({int imported, String? collectionId})>(context, maxWidth: 640, builder: (_) => ImportPlacesSheet(file: file));
  if (result == null || !context.mounted) return null;
  showMessage(context, l10n.placesImportDone(result.imported));
  return result.collectionId;
}

/// Anteprima dei luoghi del file: si scelgono quali importare, la collezione e i tag.
class ImportPlacesSheet extends ConsumerStatefulWidget {
  const ImportPlacesSheet({super.key, required this.file});

  final PlaceFile file;

  @override
  ConsumerState<ImportPlacesSheet> createState() => _ImportPlacesSheetState();
}

/// Valore del menu per "nuova collezione" (gli altri sono gli id, "" = nessuna).
const _newCollection = '__new__';

class _ImportPlacesSheetState extends ConsumerState<ImportPlacesSheet> {
  PlaceImportPreview? _preview;
  String? _loadError;
  final _selected = <int>{};
  var _collection = _newCollection;
  final _collectionName = TextEditingController();
  final _tags = TextEditingController();
  var _busy = false;
  String? _error;

  PlacesRepository get _repository => ref.read(placesRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _collectionName.dispose();
    _tags.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final preview = await _repository.previewImport(widget.file.name, widget.file.bytes);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        _collectionName.text = preview.suggestedCollection;
        // Di partenza si importano i nuovi e quelli trovati per nome; i doppioni restano fuori.
        _selected.addAll([
          for (final (i, p) in preview.places.indexed)
            if (p.status == PlaceImportStatus.newPlace || p.status == PlaceImportStatus.toCheck) i,
        ]);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  Future<void> _import() async {
    final preview = _preview!;
    final newName = _collectionName.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _repository.importPlaces(
        [for (final (i, p) in preview.places.indexed) if (_selected.contains(i)) p],
        collectionId: _collection == _newCollection || _collection.isEmpty ? null : _collection,
        newCollectionName: _collection == _newCollection && newName.isNotEmpty ? newName : null,
        tags: [for (final t in _tags.text.split(',')) if (t.trim().isNotEmpty) t.trim()],
      );
      ref.invalidate(placesProvider);
      ref.invalidate(collectionsProvider);
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final preview = _preview;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: false,
        title: Text(l10n.placesImport),
        actions: [IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: preview == null
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: _loadError != null
                  ? Text(_loadError!, style: textTheme.bodyLarge?.copyWith(color: AppColors.error))
                  : Row(children: [
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 12),
                      Text(l10n.placesImportReading, style: textTheme.bodyLarge),
                    ]),
            )
          : _body(preview, textTheme),
      bottomNavigationBar: preview == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
                      ),
                    FilledButton(
                      key: const Key('import-places'),
                      onPressed: _selected.isEmpty || _busy ? null : _import,
                      child: Text(l10n.placesImportButton(_selected.length)),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _body(PlaceImportPreview preview, TextTheme textTheme) {
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final collections = ref.watch(collectionsProvider).value ?? const <PlaceCollection>[];
    final importable = [for (final (i, p) in preview.places.indexed) if (p.hasPosition) i];
    final notes = [
      if (preview.skipped > 0) l10n.placesImportSkipped(preview.skipped),
      if (preview.geocodingUnavailable) l10n.placesImportGeocodingUnavailable,
      if (preview.geocodingLimitReached) l10n.placesImportGeocodingLimit,
      if (preview.places.any((p) => p.status == PlaceImportStatus.toCheck)) l10n.placesImportToCheckHint,
      if (preview.places.any((p) => p.group != null)) l10n.placesImportGroupsHint,
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.file.name, style: textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(l10n.placesImportFound(preview.places.length), style: muted),
              for (final note in notes) Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: muted)),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: const Key('import-collection'),
                initialValue: _collection,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.placesImportCollection),
                items: [
                  DropdownMenuItem(value: _newCollection, child: Text(l10n.placesImportNewCollection)),
                  for (final c in collections) DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '', child: Text(l10n.placesNoCollection)),
                ],
                onChanged: _busy ? null : (value) => setState(() => _collection = value ?? _newCollection),
              ),
              if (_collection == _newCollection) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const Key('import-collection-name'),
                  controller: _collectionName,
                  enabled: !_busy,
                  maxLength: 100,
                  decoration: InputDecoration(labelText: l10n.placesImportCollectionName, counterText: ''),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const Key('import-tags'),
                controller: _tags,
                enabled: !_busy,
                decoration: InputDecoration(labelText: l10n.placesImportTags),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _selected.addAll(importable)),
                    child: Text(l10n.placesImportAll),
                  ),
                  TextButton(
                    onPressed: _busy ? null : () => setState(_selected.clear),
                    child: Text(l10n.placesImportNone),
                  ),
                ],
              ),
            ],
          ),
        ),
        for (final (i, place) in preview.places.indexed)
          CheckboxListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            value: _selected.contains(i),
            onChanged: !place.hasPosition || _busy
                ? null
                : (value) => setState(() => value == true ? _selected.add(i) : _selected.remove(i)),
            secondary: _StatusLabel(item: place),
            title: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textTheme.bodyLarge),
            subtitle: _subtitle(place),
          ),
      ],
    );
  }

  static Widget? _subtitle(PlaceImportItem place) {
    final parts = [?place.group, ?place.address];
    return parts.isEmpty ? null : Text(parts.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.item});

  final PlaceImportItem item;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (item.status) {
      PlaceImportStatus.newPlace => (l10n.placesImportStatusNew, AppColors.water),
      PlaceImportStatus.duplicate => (item.existingPlaceId != null ? l10n.placesImportStatusSaved : l10n.placesImportStatusRepeated, AppColors.muted),
      PlaceImportStatus.toCheck => (l10n.placesImportStatusToCheck, AppColors.attention),
      PlaceImportStatus.noLocation => (l10n.placesImportStatusNoLocation, AppColors.error),
    };
    return Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600));
  }
}
