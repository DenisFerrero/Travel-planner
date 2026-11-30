import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../data/place_models.dart';

/// "4,5 su 5 · 3 voti · Ci siete stati: apr 2027, Roma in primavera" (null se non ci sono voti né viaggi).
String? placeVisitsLabel(PlaceVisits? visits) {
  if (visits == null) return null;
  final parts = [
    if (visits.rating case final rating? when visits.ratingCount > 0) l10n.ratingSummary(Fmt.rating(rating), visits.ratingCount),
    if (visits.trips.firstOrNull case final last?)
      l10n.placeVisitedIn(Fmt.monthYear(last.date), last.tripName) + (visits.trips.length > 1 ? l10n.placeVisitedMore(visits.trips.length - 1) : ''),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Riga sotto il luogo salvato con i voti e l'ultimo viaggio in cui ci si è stati.
class PlaceVisitsLine extends StatelessWidget {
  const PlaceVisitsLine({super.key, required this.visits});

  final PlaceVisits? visits;

  @override
  Widget build(BuildContext context) {
    final label = placeVisitsLabel(visits);
    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1, right: 4),
            child: Icon(visits!.ratingCount > 0 ? Icons.star_rounded : Icons.check_circle_outline, size: 14, color: AppColors.attention),
          ),
          Flexible(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.attention), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
