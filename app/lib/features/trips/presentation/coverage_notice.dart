import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/map/regions.dart';
import '../../../core/theme/app_theme.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Luoghi del viaggio fuori da tutte le zone coperte (tappe, partenze e arrivi, alloggi), una volta sola per nome.
List<String> placesOutside(Trip trip, List<CoverageRegion> regions) {
  if (regions.isEmpty) return const [];
  final names = <String>{};
  void check(String name, double lat, double lon) {
    if (!regions.any((r) => r.contains(lat, lon))) names.add(name);
  }

  for (final day in trip.days) {
    for (final s in day.stops) {
      check(s.name, s.latitude, s.longitude);
    }
    if (day.start case final a?) check(a.name, a.latitude, a.longitude);
    if (day.end case final a?) check(a.name, a.latitude, a.longitude);
  }
  for (final l in trip.lodgings) {
    check(l.name, l.latitude, l.longitude);
  }
  return names.toList();
}

/// Avviso sopra il programma quando il viaggio esce dalle zone con percorsi reali e mappa dettagliata.
/// Non compare se l'installazione non dichiara zone o se nelle zone non c'è nulla in più (servizi spenti).
class CoverageNotice extends ConsumerStatefulWidget {
  const CoverageNotice({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<CoverageNotice> createState() => _CoverageNoticeState();
}

class _CoverageNoticeState extends ConsumerState<CoverageNotice> {
  var _hidden = false;

  @override
  Widget build(BuildContext context) {
    final regions = ref.watch(regionsProvider).value ?? const [];
    final routing = regions.any((r) => r.routing);
    final basemap = regions.any((r) => r.basemap);
    final outside = placesOutside(widget.trip, regions);
    if (_hidden || outside.isEmpty || !(routing || basemap)) return const SizedBox.shrink();

    final consequence = routing && basemap ? l10n.coverageBoth : (routing ? l10n.coverageRouting : l10n.coverageMap);
    final shown = outside.take(3).toList();
    final names = outside.length > shown.length ? [...shown, l10n.coverageMore(outside.length - shown.length)] : shown;
    final theme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;

    return Material(
      key: const Key('coverage-notice'),
      color: AppColors.trail.withValues(alpha: 0.16),
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 8, 4, 8),
        child: Row(
          children: [
            const Icon(Icons.explore_off_outlined, size: 20, color: AppColors.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.coverageOutside(outside.length, regions.map((r) => r.name).join(', '))}: $consequence',
                    style: theme.bodyMedium,
                  ),
                  Text(
                    l10n.coveragePlaces(names.length < 2 ? names.join() : l10n.listAnd(names.sublist(0, names.length - 1).join(', '), names.last)),
                    style: theme.bodySmall?.copyWith(color: AppColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.coverageHide,
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() => _hidden = true),
            ),
          ],
        ),
      ),
    );
  }
}
