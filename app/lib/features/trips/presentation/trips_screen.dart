import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/feedback.dart';
import '../application/offline_sync.dart';
import '../application/trip_today.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'trip_form_dialog.dart';

class TripsScreen extends ConsumerWidget {
  const TripsScreen({super.key});

  Future<void> _create(BuildContext context) async {
    final trip = await showTripFormDialog(context);
    if (trip != null && context.mounted) context.go('/trips/${trip.id}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(tripsProvider);
    ref.watch(offlinePrefetchProvider);
    final offlineIds = ref.watch(offlineTripIdsProvider).value ?? const {};
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final now = ref.watch(tripClockProvider)();
    final today = DateTime(now.year, now.month, now.day);

    return PageScaffold(
      title: l10n.tripsTitle,
      action: trips.value?.isNotEmpty == true
          ? (compact
              ? IconButton.filled(tooltip: l10n.tripsNew, onPressed: () => _create(context), icon: const Icon(Icons.add))
              : FilledButton.icon(onPressed: () => _create(context), icon: const Icon(Icons.add), label: Text(l10n.tripsNew)))
          : null,
      child: trips.when(
        loading: () => const Align(alignment: Alignment.topLeft, child: CircularProgressIndicator()),
        error: (error, _) => LoadError(message: error.toString(), onRetry: () => ref.invalidate(tripsProvider)),
        data: (list) => list.isEmpty
            ? EmptyState(
                icon: Icons.route,
                title: l10n.tripsEmptyTitle,
                message: l10n.tripsEmptyBody,
                action: FilledButton.icon(onPressed: () => _create(context), icon: const Icon(Icons.add), label: Text(l10n.tripsNew)),
              )
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: 32),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) => Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: _TripCard(trip: list[index], offline: offlineIds.contains(list[index].id), today: today),
                  ),
                ),
              ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip, required this.offline, required this.today});

  final TripSummary trip;

  /// Data del dispositivo, per riconoscere il viaggio in corso (il fuso del viaggio lo considera la sua schermata).
  final DateTime today;

  /// Salvato sul dispositivo: si apre anche senza rete.
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final inProgress = !today.isBefore(trip.startDate) && !today.isAfter(trip.endDate);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(side: const BorderSide(color: AppColors.contour), borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/trips/${trip.id}'),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DateStub(date: trip.startDate),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trip.name, style: textTheme.titleLarge, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 18,
                        runSpacing: 6,
                        children: [
                          if (inProgress) InfoChip(key: const Key('trip-in-progress'), icon: Icons.near_me, label: l10n.tripsInProgress, color: AppColors.attention),
                          InfoChip(icon: Icons.event_outlined, label: Fmt.dateRange(trip.startDate, trip.endDate)),
                          InfoChip(icon: Icons.wb_sunny_outlined, label: l10n.tripsDays(trip.dayCount)),
                          InfoChip(icon: Icons.place_outlined, label: l10n.tripsStops(trip.stopCount)),
                          if (trip.memberCount > 1) InfoChip(icon: Icons.group_outlined, label: l10n.tripsMembers(trip.memberCount)),
                          if (offline) InfoChip(icon: Icons.offline_pin_outlined, label: l10n.tripsAvailableOffline, color: AppColors.water),
                        ],
                      ),
                      if (!trip.role.isOwner) ...[
                        const SizedBox(height: 10),
                        Text(
                          trip.role.canEdit ? l10n.tripsSharedEdit : l10n.tripsSharedView,
                          style: textTheme.labelMedium?.copyWith(color: AppColors.water),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(Icons.chevron_right, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Talloncino con il giorno di partenza, come il tagliando di un biglietto.
class _DateStub extends StatelessWidget {
  const _DateStub({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      decoration: const BoxDecoration(
        color: AppColors.ink,
        border: Border(right: BorderSide(color: AppColors.trail, width: 4)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${date.day}', style: const TextStyle(color: Colors.white, fontSize: 28, height: 1, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(Fmt.monthShort(date.month), style: const TextStyle(color: AppColors.trail, fontSize: 15, fontWeight: FontWeight.w800)),
          Text('${date.year}', style: const TextStyle(color: Color(0xFFB9CBC4), fontSize: 12)),
        ],
      ),
    );
  }
}
