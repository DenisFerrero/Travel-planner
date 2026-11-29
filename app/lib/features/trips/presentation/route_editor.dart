import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'day_map.dart';
import 'leg_widgets.dart';
import 'lodgings_sheet.dart';

/// Massimo di punti di passaggio per tratta, come sul server.
const maxWaypoints = 5;

/// Scelta delle strade di una tratta: si tocca la mappa per aggiungere punti di passaggio, si tocca un punto per toglierlo.
Future<void> showRouteEditor(BuildContext context, {required String tripId, required String stopId}) {
  final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
  final editor = _RouteEditor(tripId: tripId, stopId: stopId);
  if (compact) {
    return Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => editor));
  }
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: SizedBox(height: 640, child: editor)),
    ),
  );
}

/// Posizione in cui inserire [point] tra i punti di passaggio per allungare il meno possibile il percorso.
int insertionIndex(List<double> from, List<List<double>> via, List<double> to, List<double> point) {
  double d(List<double> a, List<double> b) {
    final x = (b[1] - a[1]) * math.cos((a[0] + b[0]) / 2 * math.pi / 180);
    final y = b[0] - a[0];
    return math.sqrt(x * x + y * y);
  }

  final sequence = [from, ...via, to];
  var best = 0;
  var bestCost = double.infinity;
  for (var i = 0; i < sequence.length - 1; i++) {
    final cost = d(sequence[i], point) + d(point, sequence[i + 1]) - d(sequence[i], sequence[i + 1]);
    if (cost < bestCost) {
      bestCost = cost;
      best = i;
    }
  }
  return best;
}

class _RouteEditor extends ConsumerStatefulWidget {
  const _RouteEditor({required this.tripId, required this.stopId});

  final String tripId;
  final String stopId;

  @override
  ConsumerState<_RouteEditor> createState() => _RouteEditorState();
}

class _RouteEditorState extends ConsumerState<_RouteEditor> {
  var _busy = false;
  int? _baseVersion;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
  }

  Future<void> _save(List<List<double>> via) async {
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.tripId).notifier).mutate((r) => r.updateLeg(widget.tripId, widget.stopId, mode: _explicitMode(), via: via, baseVersion: _baseVersion));
    if (!mounted) return;
    _baseVersion = ref.read(tripControllerProvider(widget.tripId).notifier).baseVersion;
    setState(() => _busy = false);
    if (error != null) showMessage(context, error);
  }

  /// Il mezzo resta quello della tratta: null se segue la giornata.
  TravelMode? _explicitMode() {
    final leg = _current()?.$3.leg;
    return leg == null || leg.isDefaultMode ? null : leg.mode;
  }

  /// Punto di partenza della tratta ([lat, lon]), posizione della tappa e tappa.
  (List<double>, int, TripStop)? _current() {
    final trip = ref.read(tripControllerProvider(widget.tripId)).value;
    for (final day in trip?.days ?? const <TripDay>[]) {
      final i = day.stops.indexWhere((s) => s.id == widget.stopId);
      if (i > 0) return ([day.stops[i - 1].latitude, day.stops[i - 1].longitude], i, day.stops[i]);
      final start = day.start;
      if (i == 0 && start != null) return ([start.latitude, start.longitude], 0, day.stops[0]);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(tripControllerProvider(widget.tripId));
    final current = _current();
    final leg = current?.$3.leg;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final textTheme = Theme.of(context).textTheme;
    if (current == null || leg == null) {
      return const Material(child: Center(child: Text('Questa tratta non esiste più.')));
    }
    final (a, index, to) = current;
    final b = [to.latitude, to.longitude];
    final via = leg.via;
    final tileUrl = ref.watch(mapTileUrlProvider);
    final color = leg.isEstimate ? AppColors.muted : modeColor(leg.mode);

    void add(LatLng p) {
      if (_busy) return;
      if (via.length >= maxWaypoints) {
        showMessage(context, 'Al massimo $maxWaypoints punti di passaggio per tratta.');
        return;
      }
      final point = [p.latitude, p.longitude];
      final at = insertionIndex(a, via, b, point);
      _save([...via.take(at), point, ...via.skip(at)]);
    }

    Widget stopMarker(int number) => Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle, border: Border.all(color: AppColors.trail, width: 3)),
          child: Text('$number', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
        );

    final map = FlutterMap(
      key: ValueKey('route-${widget.stopId}'),
      options: MapOptions(
        backgroundColor: AppColors.paper,
        initialCameraFit: CameraFit.coordinates(
          coordinates: [for (final p in [a, b, ...leg.path]) LatLng(p[0], p[1])],
          padding: const EdgeInsets.all(48),
          maxZoom: 17,
        ),
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onTap: (_, point) => add(point),
      ),
      children: [
        if (tileUrl != null) TileLayer(urlTemplate: tileUrl, userAgentPackageName: 'travel_planner', maxZoom: 19),
        PolylineLayer(
          polylines: [
            Polyline(
              points: [for (final p in leg.path) LatLng(p[0], p[1])],
              color: color,
              strokeWidth: 6,
              borderColor: Colors.white,
              borderStrokeWidth: 2,
              pattern: leg.isEstimate ? const StrokePattern.dotted() : const StrokePattern.solid(),
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(point: LatLng(a[0], a[1]), width: 30, height: 30, child: index == 0 ? const LodgingMarker(size: 30) : stopMarker(index)),
            Marker(point: LatLng(b[0], b[1]), width: 30, height: 30, child: stopMarker(index + 1)),
            for (var i = 0; i < via.length; i++)
              Marker(
                point: LatLng(via[i][0], via[i][1]),
                width: 36,
                height: 36,
                child: Tooltip(
                  message: 'Togli questo punto',
                  child: GestureDetector(
                    key: ValueKey('waypoint-$i'),
                    onTap: _busy ? null : () => _save([...via]..removeAt(i)),
                    child: Center(
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: color, width: 4),
                          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${Fmt.duration(leg.durationMinutes)} ${leg.mode.phrase}, ${Fmt.distance(leg.distanceMeters)}${leg.isEstimate ? ' (stima)' : ''}',
          style: textTheme.titleMedium,
        ),
        const SizedBox(height: 2),
        Text(
          via.isEmpty
              ? 'Tocca la mappa nei punti da cui vuoi passare: il percorso si ricalcola.'
              : 'Tocca un punto bianco per toglierlo, o la mappa per aggiungerne un altro (al massimo $maxWaypoints).',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        ),
      ],
    );

    final actions = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (via.isNotEmpty)
          TextButton.icon(
            onPressed: _busy ? null : () => _save(const []),
            icon: const Icon(Icons.layers_clear_outlined, size: 18),
            label: const Text('Togli tutti i punti'),
          ),
        const SizedBox(width: 8),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fatto')),
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 12, compact ? 16 : 24, 12), child: summary),
        if (_busy) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        Expanded(child: map),
        Padding(padding: EdgeInsets.fromLTRB(16, 10, compact ? 16 : 24, compact ? 16 : 16), child: actions),
      ],
    );

    final title = Text('Strade per ${to.name}', maxLines: 1, overflow: TextOverflow.ellipsis);
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: SafeArea(top: false, child: body),
      );
    }
    return Material(
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
            child: Row(
              children: [
                Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: title)),
                IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
