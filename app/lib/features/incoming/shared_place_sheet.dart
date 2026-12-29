import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatting.dart';
import '../../core/l10n.dart';
import '../../core/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../places/data/place_models.dart';
import '../places/data/places_repository.dart';
import '../trips/application/trip_controller.dart';
import '../trips/data/trips_repository.dart';
import 'incoming_sheets.dart';

/// Luogo da un link o da un testo condiviso [text]: lo riconosce il server, la persona conferma quale salvare e dove.
Future<void> showSharedPlaceSheet(BuildContext context, String text) =>
    showAdaptiveSheet<void>(context, builder: (_) => _SharedPlaceSheet(text: text));

class _SharedPlaceSheet extends ConsumerStatefulWidget {
  const _SharedPlaceSheet({required this.text});

  final String text;

  @override
  ConsumerState<_SharedPlaceSheet> createState() => _SharedPlaceSheetState();
}

class _SharedPlaceSheetState extends ConsumerState<_SharedPlaceSheet> {
  static const _point = -1;

  final _name = TextEditingController();
  final _search = TextEditingController();
  Timer? _debounce;
  var _resolving = true;
  SharedPlace? _shared;
  List<GeocodingResult>? _results;
  var _searching = false;

  /// Indice in [_results], [_point] per il punto del link, null finché non si sceglie.
  int? _choice;
  String? _tripId;
  String? _dayId;

  /// Già salvato tra i luoghi: riprovando ad aggiungerlo al viaggio non se ne crea un altro.
  Place? _saved;
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _name.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _resolve() async {
    SharedPlace? shared;
    String? error;
    try {
      shared = await ref.read(placesRepositoryProvider).resolveLink(widget.text);
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _resolving = false;
      _shared = shared;
      _error = error;
      if (shared == null) return;
      _name.text = shared.name ?? '';
      _search.text = shared.query ?? '';
      if (shared.hasPosition) _choice = _point;
    });
    if (_search.text.isNotEmpty) await _find();
  }

  Future<void> _find() async {
    final query = _search.text.trim();
    if (query.length < 2) return setState(() => _results = null);
    setState(() => _searching = true);
    final s = _shared;
    List<GeocodingResult> results = const [];
    String? error;
    try {
      final repository = ref.read(placesRepositoryProvider);
      final lat = s?.latitude ?? s?.nearLatitude, lon = s?.longitude ?? s?.nearLongitude;
      results = await repository.searchOsm(query, lat: lat, lon: lon);
      // Nome e indirizzo insieme a volte non danno niente: allora basta il nome.
      if (results.isEmpty && query == s?.query && s?.name != null && s!.name != query) results = await repository.searchOsm(s.name!, lat: lat, lon: lon);
    } on ApiException catch (e) {
      error = e.message;
    }
    // Una ricerca più nuova è già partita: conta quella.
    if (!mounted || query != _search.text.trim()) return;
    setState(() {
      _searching = false;
      _results = results;
      if (error != null) _error = error;
      if (_choice != _point) _choice = null;
    });
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _find();
    });
  }

  Future<void> _save() async {
    final choice = _choice, shared = _shared;
    final name = _name.text.trim();
    if (choice == null) return setState(() => _error = l10n.incomingPlacePick);
    if (choice == _point && name.isEmpty) return setState(() => _error = l10n.incomingPlaceNameRequired);
    final result = choice == _point
        ? GeocodingResult(name: name, latitude: shared!.latitude!, longitude: shared.longitude!, category: PlaceCategory.other)
        : _results![choice];
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    Place? place;
    try {
      place = _saved ??= await ref.read(placesRepositoryProvider).create(result);
      ref.invalidate(placesProvider);
      if (_tripId case final trip? when _dayId != null) {
        error = await ref.read(tripControllerProvider(trip).notifier).mutate((r) => r.addStopFromPlace(trip, _dayId!, place!.id));
      }
    } on ApiException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    if (error != null) {
      return setState(() {
        _busy = false;
        _error = error;
      });
    }
    final trip = _tripId;
    final day = trip == null ? null : ref.read(tripControllerProvider(trip)).value?.days.where((d) => d.id == _dayId).firstOrNull;
    final router = ref.read(routerProvider);
    showMessage(context, trip == null ? l10n.incomingPlaceSaved(place!.name) : l10n.incomingPlaceAdded(place!.name));
    Navigator.of(context).pop();
    router.go(trip == null ? '/places' : '/trips/$trip${day == null ? '' : '?date=${Fmt.isoDate(day.date)}'}');
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    // Salvato il luogo, cambia solo dove aggiungerlo.
    final locked = _busy || _saved != null;
    final results = _results;
    return Scaffold(
      key: const Key('shared-place-sheet'),
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: false,
        title: Text(l10n.incomingPlaceTitle),
        actions: [IconButton(tooltip: l10n.commonClose, onPressed: _busy ? null : () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: _resolving
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(l10n.incomingPlaceLooking, style: muted)),
                ],
              ),
            )
          : RadioGroup<int>(
              groupValue: _choice,
              onChanged: (v) {
                if (!locked) setState(() => _choice = v);
              },
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (_shared?.hasPosition ?? false) ...[
                    RadioListTile<int>(key: const Key('shared-point'), value: _point, enabled: !locked, title: Text(l10n.incomingPlacePoint)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: TextField(
                        key: const Key('shared-name'),
                        controller: _name,
                        enabled: !locked,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        onTap: () => setState(() => _choice = _point),
                        decoration: InputDecoration(labelText: l10n.incomingPlaceName, counterText: ''),
                      ),
                    ),
                    Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(l10n.incomingPlaceResults, style: muted)),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                    child: TextField(
                      key: const Key('shared-search'),
                      controller: _search,
                      enabled: !locked,
                      onChanged: _onSearch,
                      decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.addStopSearchHint),
                    ),
                  ),
                  if (_searching)
                    const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 8), child: LinearProgressIndicator(minHeight: 2))
                  else if (results != null && results.isEmpty)
                    Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Text(l10n.addStopNoResults, style: muted))
                  else if (results != null)
                    for (final (i, r) in results.take(6).indexed)
                      RadioListTile<int>(
                        key: ValueKey('shared-result-$i'),
                        value: i,
                        enabled: !locked,
                        title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(r.address ?? r.category.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                ],
              ),
            ),
      bottomNavigationBar: _resolving ? null : _footer(),
    );
  }

  /// Destinazione, errore e pulsanti restano in vista mentre si scorre tra i risultati.
  Widget _footer() {
    final trips = editableTrips(ref.watch(tripsProvider).value ?? const [], incomingToday(ref));
    final trip = _tripId == null ? null : ref.watch(tripControllerProvider(_tripId!)).value;
    final days = trip?.days ?? const [];
    final day = days.any((d) => d.id == _dayId) ? _dayId : null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (trips.isNotEmpty)
              DropdownButtonFormField<String?>(
                key: const Key('shared-trip'),
                initialValue: _tripId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.incomingPlaceTrip),
                items: [
                  DropdownMenuItem(child: Text(l10n.incomingPlaceNoTrip)),
                  for (final t in trips) DropdownMenuItem(value: t.id, child: Text(t.name, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: _busy ? null : (id) => setState(() {
                          _tripId = id;
                          _dayId = null;
                        }),
              ),
            if (_tripId != null) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('shared-day-$_tripId-${days.length}'),
                initialValue: day,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.incomingPlaceDay),
                items: [
                  for (final (i, d) in days.indexed) DropdownMenuItem(value: d.id, child: Text(l10n.docLinkDay(i + 1, Fmt.shortDate(d.date)), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: _busy ? null : (id) => setState(() => _dayId = id),
              ),
            ],
            if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.error))],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
                const SizedBox(width: 12),
                // Con un viaggio scelto serve anche la giornata.
                FilledButton(key: const Key('shared-save'), onPressed: _busy || (_tripId != null && day == null) ? null : _save, child: Text(l10n.commonSave)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
