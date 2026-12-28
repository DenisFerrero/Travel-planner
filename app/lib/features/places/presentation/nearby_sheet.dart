import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../trips/application/navigation.dart';
import '../../trips/application/trip_controller.dart';
import '../../trips/application/trip_today.dart';
import '../../trips/data/trip_models.dart';
import '../application/current_location.dart';
import '../data/nearby_models.dart';
import '../data/places_repository.dart';

/// Punto intorno a cui cercare (una tappa, la partenza della giornata, un pernottamento), con il giorno e il minuto
/// in cui ci si sarà: servono per dire se i luoghi trovati saranno aperti.
class NearbyReference {
  const NearbyReference({required this.name, required this.latitude, required this.longitude, this.date, this.minute});

  final String name;
  final double latitude;
  final double longitude;
  final DateTime? date;
  final int? minute;
}

/// Dove finisce un risultato aggiunto come tappa: nella giornata [dayId], alla posizione [position].
class NearbyStopTarget {
  const NearbyStopTarget({required this.tripId, required this.dayId, required this.position, this.afterName});

  final String tripId;
  final String dayId;
  final int position;

  /// Tappa dopo cui si aggiunge, per l'etichetta dell'azione.
  final String? afterName;
}

/// Una ricerca: punto, categoria e ora per l'apertura (record, quindi confrontabile come chiave del provider).
typedef NearbyQuery = ({double latitude, double longitude, NearbyCategory category, DateTime? date, int? minute});

final nearbyProvider = FutureProvider.autoDispose.family<List<NearbyPlace>, NearbyQuery>(
  (ref, q) => ref.watch(placesRepositoryProvider).nearby(q.latitude, q.longitude, q.category, date: q.date, minute: q.minute),
);

/// "Cosa c'è qui vicino". Senza [reference] si cerca intorno alla posizione del dispositivo; con [target] i risultati
/// si possono aggiungere come tappe; con [timeZone] "adesso" è l'ora del viaggio, altrimenti quella del dispositivo.
Future<void> showNearbySheet(BuildContext context, {NearbyReference? reference, NearbyStopTarget? target, String? timeZone}) =>
    showAdaptiveSheet<void>(context, builder: (_) => NearbySheet(reference: reference, target: target, timeZone: timeZone));

class NearbySheet extends ConsumerStatefulWidget {
  const NearbySheet({super.key, this.reference, this.target, this.timeZone});

  final NearbyReference? reference;
  final NearbyStopTarget? target;
  final String? timeZone;

  @override
  ConsumerState<NearbySheet> createState() => _NearbySheetState();
}

class _NearbySheetState extends ConsumerState<NearbySheet> {
  var _category = NearbyCategory.restaurants;
  var _onlyOpen = false;
  late var _useMyPosition = widget.reference == null;
  ({double latitude, double longitude, DateTime date, int minute})? _here;
  var _locating = false;
  String? _locationError;
  int? _busy;

  @override
  void initState() {
    super.initState();
    if (_useMyPosition) _locate();
  }

  /// Una sola lettura della posizione, quando la si sceglie; l'ora è "adesso".
  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final position = await ref.read(currentLocationProvider)();
      final clock = ref.read(tripClockProvider)();
      final now = widget.timeZone != null
          ? tripLocalNow(widget.timeZone!, clock)
          : (date: DateTime(clock.year, clock.month, clock.day), minute: clock.hour * 60 + clock.minute);
      if (mounted) setState(() => _here = (latitude: position.latitude, longitude: position.longitude, date: now.date, minute: now.minute));
    } on LocationUnavailable catch (e) {
      if (mounted) setState(() => _locationError = e.message);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  NearbyQuery? get _query {
    if (_useMyPosition) {
      final here = _here;
      return here == null ? null : (latitude: here.latitude, longitude: here.longitude, category: _category, date: here.date, minute: here.minute);
    }
    final r = widget.reference!;
    return (latitude: r.latitude, longitude: r.longitude, category: _category, date: r.date, minute: r.minute);
  }

  Future<void> _navigate(NearbyPlace place) async {
    final opened = await ref
        .read(navigationLauncherProvider)
        .navigate(latitude: place.latitude, longitude: place.longitude, name: place.name ?? _category.unnamed, mode: TravelMode.walk)
        .catchError((Object _) => false);
    if (!opened && mounted) showMessage(context, l10n.navigateFailed);
  }

  Future<void> _save(int index, NearbyPlace place) async {
    setState(() => _busy = index);
    try {
      final saved = await ref.read(placesRepositoryProvider).create(place.toGeocodingResult(_category));
      ref.invalidate(placesProvider);
      ref.invalidate(collectionsProvider);
      if (mounted) showMessage(context, l10n.nearbySaved(saved.name));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Il luogo si salva (come dalla ricerca delle tappe) e si mette nella giornata subito dopo il punto di riferimento.
  Future<void> _addStop(int index, NearbyPlace place) async {
    final target = widget.target!;
    setState(() => _busy = index);
    try {
      final saved = await ref.read(placesRepositoryProvider).create(place.toGeocodingResult(_category));
      ref.invalidate(placesProvider);
      final error = await ref
          .read(tripControllerProvider(target.tripId).notifier)
          .mutate((r) => r.addStopFromPlace(target.tripId, target.dayId, saved.id, position: target.position));
      if (!mounted) return;
      showMessage(context, error ?? l10n.nearbyStopAdded(saved.name));
      if (error == null) Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final reference = widget.reference;
    final query = _query;
    final String subtitle;
    if (_useMyPosition) {
      subtitle = l10n.nearbyMyPositionNow;
    } else if (reference!.date != null && reference.minute != null) {
      subtitle = l10n.nearbyAroundAt(reference.name, Fmt.longDate(reference.date!), Fmt.clock(reference.minute!));
    } else {
      subtitle = l10n.nearbyAround(reference.name);
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: false,
        title: Text(l10n.nearbyTitle),
        actions: [IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Text(subtitle, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          ),
          if (reference != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.place_outlined),
                    label: Text(reference.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ButtonSegment(value: true, icon: const Icon(Icons.my_location), label: Text(l10n.nearbyMyPosition)),
                ],
                selected: {_useMyPosition},
                onSelectionChanged: (value) {
                  setState(() => _useMyPosition = value.first);
                  if (_useMyPosition && _here == null && !_locating) _locate();
                },
              ),
            ),
          if (_useMyPosition)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: InfoChip(icon: Icons.lock_outline, label: l10n.nearbyLocationNote, color: AppColors.muted, wrap: true),
            ),
          SizedBox(
            height: 56,
            child: ListView(
              key: const Key('nearby-categories'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              children: [
                for (final c in NearbyCategory.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: ValueKey('nearby-${c.name}'),
                      avatar: Icon(c.icon, size: 18),
                      label: Text(c.label),
                      selected: _category == c,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                  ),
              ],
            ),
          ),
          if (query?.minute != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  key: const Key('nearby-only-open'),
                  avatar: const Icon(Icons.door_front_door_outlined, size: 18),
                  label: Text(l10n.nearbyOnlyOpen),
                  selected: _onlyOpen,
                  showCheckmark: false,
                  onSelected: (value) => setState(() => _onlyOpen = value),
                ),
              ),
            ),
          Expanded(child: _results(query)),
        ],
      ),
    );
  }

  Widget _results(NearbyQuery? query) {
    if (_useMyPosition && query == null) {
      if (_locating) {
        return _Hint(text: l10n.nearbyLocating, busy: true);
      }
      return _Hint(text: _locationError ?? l10n.nearbyLocationFailed);
    }
    // Da offline non si cerca: i risultati vengono sempre dal server.
    if (ref.watch(connectivityProvider) == NetworkStatus.offline) {
      return _Hint(text: l10n.nearbyOffline, icon: Icons.cloud_off_outlined);
    }
    return ref.watch(nearbyProvider(query!)).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _Hint(text: error is ApiException ? error.message : error.toString()),
          data: (places) {
            final shown = _onlyOpen ? places.where((p) => const {'open', 'closesDuringVisit'}.contains(p.opening?.status)).toList() : places;
            if (shown.isEmpty) {
              return _Hint(text: places.isEmpty ? l10n.nearbyNone(Fmt.distance(800)) : l10n.nearbyNoneOpen);
            }
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: shown.length,
              separatorBuilder: (_, _) => Divider(height: 1, indent: 64, color: AppColors.contour),
              itemBuilder: (context, index) {
                final place = shown[index];
                return _NearbyTile(
                  key: ValueKey('nearby-result-$index'),
                  place: place,
                  name: place.name ?? _category.unnamed,
                  hasTime: query.minute != null,
                  busy: _busy == index,
                  enabled: _busy == null,
                  addLabel: widget.target == null
                      ? null
                      : widget.target!.afterName == null
                          ? l10n.nearbyAddStop
                          : l10n.nearbyAddStopAfter(widget.target!.afterName!),
                  onAdd: () => _addStop(index, place),
                  onSave: () => _save(index, place),
                  onNavigate: () => _navigate(place),
                );
              },
            );
          },
        );
  }
}

enum _NearbyAction { add, save }

class _NearbyTile extends StatelessWidget {
  const _NearbyTile({
    super.key,
    required this.place,
    required this.name,
    required this.hasTime,
    required this.busy,
    required this.enabled,
    required this.onSave,
    required this.onAdd,
    required this.onNavigate,
    this.addLabel,
  });

  final NearbyPlace place;
  final String name;
  final bool hasTime;
  final bool busy;
  final bool enabled;
  final String? addLabel;
  final VoidCallback onSave;
  final VoidCallback onAdd;
  final VoidCallback onNavigate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final opening = hasTime ? nearbyOpeningLabel(place.opening) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(place.category.icon, color: AppColors.water)),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(l10n.nearbyWalk(Fmt.distance(place.distanceMeters), '${place.walkMinutes}'), style: textTheme.bodyMedium),
                if (place.address != null)
                  Text(place.address!, style: textTheme.bodySmall?.copyWith(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (opening != null) ...[
                  const SizedBox(height: 4),
                  InfoChip(icon: Icons.schedule, label: opening.$1, color: opening.$2, wrap: true),
                ],
              ],
            ),
          ),
          if (busy)
            const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          else ...[
            IconButton(tooltip: l10n.todayNavigate, onPressed: enabled ? onNavigate : null, icon: Icon(Icons.directions_outlined, color: AppColors.ink)),
            PopupMenuButton<_NearbyAction>(
              tooltip: l10n.nearbyMore,
              enabled: enabled,
              icon: Icon(Icons.more_vert, color: AppColors.muted),
              onSelected: (action) => action == _NearbyAction.add ? onAdd() : onSave(),
              itemBuilder: (_) => [
                if (addLabel != null)
                  PopupMenuItem(value: _NearbyAction.add, child: ListTile(leading: const Icon(Icons.add_location_alt_outlined), title: Text(addLabel!))),
                PopupMenuItem(value: _NearbyAction.save, child: ListTile(leading: const Icon(Icons.bookmark_border), title: Text(l10n.nearbySave))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Apertura all'ora della ricerca: testo e colore; "orari non noti" se il luogo non li ha.
(String, Color) nearbyOpeningLabel(OpeningInfo? opening) {
  if (opening == null) return (l10n.nearbyHoursUnknown, AppColors.muted);
  return switch (opening.status) {
    'open' => (opening.closesAt == null ? l10n.nearbyOpen : l10n.nearbyOpenUntil(Fmt.clock(opening.closesAt!)), AppColors.water),
    'closesDuringVisit' => (l10n.nearbyOpenUntil(Fmt.clock(opening.closesAt!)), AppColors.attention),
    'beforeOpening' => (l10n.nearbyOpensAt(Fmt.clock(opening.opensAt!)), AppColors.attention),
    'closed' => (l10n.nearbyClosedToday, AppColors.error),
    _ => (l10n.nearbyClosed, AppColors.error),
  };
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text, this.icon, this.busy = false});

  final String text;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (busy)
              const Padding(padding: EdgeInsets.only(right: 12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
            else if (icon != null)
              Padding(padding: const EdgeInsets.only(right: 12), child: Icon(icon, size: 20, color: AppColors.muted)),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted))),
          ],
        ),
      );
}
