import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config.dart';
import '../../../core/theme/app_theme.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'leg_widgets.dart';
import 'lodgings_sheet.dart';

/// URL dei tile di sfondo; nullo = solo percorso su fondo neutro (test, sviluppo offline).
final mapTileUrlProvider = Provider<String?>((ref) => mapTileUrl.isEmpty ? null : mapTileUrl);

/// Mappa della giornata: tappe numerate, alloggi o punti di partenza e arrivo, tratte colorate per mezzo
/// (tratteggiate se stimate).
class DayMap extends ConsumerWidget {
  const DayMap({super.key, required this.day, this.onStopTap});

  final TripDay day;
  final ValueChanged<TripStop>? onStopTap;

  static LatLng _point(List<double> p) => LatLng(p[0], p[1]);

  /// Tratte con i loro estremi: dalla partenza alla prima tappa, tra le tappe, dall'ultima all'arrivo.
  List<(LatLng, LatLng, Leg)> _segments() {
    final start = day.start, end = day.end;
    final segments = <(LatLng, LatLng, Leg)>[];
    LatLng? previous = start == null ? null : LatLng(start.latitude, start.longitude);
    for (final stop in day.stops) {
      final here = LatLng(stop.latitude, stop.longitude);
      if (previous != null && stop.leg != null) segments.add((previous, here, stop.leg!));
      previous = here;
    }
    if (end != null && end.leg != null && previous != null) segments.add((previous, LatLng(end.latitude, end.longitude), end.leg!));
    return segments;
  }

  List<Polyline> _polylines() {
    final lines = <Polyline>[];
    for (final (from, to, leg) in _segments()) {
      if (leg.isEstimate || leg.path.length < 2) {
        lines.add(Polyline(
          points: [from, to],
          color: AppColors.muted,
          strokeWidth: 3,
          pattern: const StrokePattern.dotted(spacingFactor: 2),
        ));
        continue;
      }
      final steps = leg.steps;
      if (steps != null && steps.isNotEmpty) {
        for (final step in steps.where((s) => s.path.length >= 2)) {
          lines.add(Polyline(
            points: [for (final p in step.path) _point(p)],
            color: step.isWalk ? AppColors.water : modeColor(TravelMode.transit),
            strokeWidth: step.isWalk ? 3 : 5,
            borderColor: Colors.white,
            borderStrokeWidth: step.isWalk ? 0 : 1.5,
            pattern: step.isWalk ? const StrokePattern.dotted() : const StrokePattern.solid(),
          ));
        }
        continue;
      }
      lines.add(Polyline(
        points: [for (final p in leg.path) _point(p)],
        color: modeColor(leg.mode),
        strokeWidth: 5,
        borderColor: Colors.white,
        borderStrokeWidth: 1.5,
      ));
    }
    return lines;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tileUrl = ref.watch(mapTileUrlProvider);
    final hasTransit = day.legs.any((l) => l.source == 'otp');
    final transitAttribution = hasTransit ? ref.watch(routingStatusProvider).value?.transitAttribution : null;
    final points = [for (final s in day.stops) LatLng(s.latitude, s.longitude)];
    final anchors = [
      if (day.start case final a?) (a, LatLng(a.latitude, a.longitude)),
      // Stesso alloggio la mattina e la sera: un solo segnaposto.
      if (day.end case final a? when a.latitude != day.start?.latitude || a.longitude != day.start?.longitude) (a, LatLng(a.latitude, a.longitude)),
    ];
    final allPoints = [...points, for (final (_, p) in anchors) p];
    final credits = [if (tileUrl != null) mapAttribution, ?transitAttribution];

    return FlutterMap(
      // Cambiando giornata o tappe la mappa si ricentra.
      key: ValueKey('${day.id}-${allPoints.map((p) => '${p.latitude},${p.longitude}').join(';')}'),
      options: MapOptions(
        backgroundColor: AppColors.paper,
        initialCameraFit: allPoints.length == 1
            ? null
            : CameraFit.coordinates(coordinates: allPoints, padding: const EdgeInsets.all(56), maxZoom: 16),
        initialCenter: allPoints.first,
        initialZoom: 15,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        if (tileUrl != null) TileLayer(urlTemplate: tileUrl, userAgentPackageName: 'travel_planner', maxZoom: 19),
        PolylineLayer(polylines: _polylines()),
        MarkerLayer(
          markers: [
            for (final (anchor, point) in anchors)
              Marker(
                point: point,
                width: 30,
                height: 30,
                child: Tooltip(message: anchor.name, child: LodgingMarker(size: 30, custom: !anchor.isLodging)),
              ),
            for (var i = 0; i < day.stops.length; i++)
              Marker(
                point: points[i],
                width: 30,
                height: 30,
                child: Tooltip(
                  message: day.stops[i].name,
                  child: GestureDetector(
                    onTap: onStopTap == null ? null : () => onStopTap!(day.stops[i]),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.ink,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.trail, width: 3),
                        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1))],
                      ),
                      child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (credits.isNotEmpty)
          Align(
            alignment: Alignment.topLeft,
            child: Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AppColors.surface.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(4)),
              child: Text(credits.join(' · '), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ),
          ),
      ],
    );
  }
}
