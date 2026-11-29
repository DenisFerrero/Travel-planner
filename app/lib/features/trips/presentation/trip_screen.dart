import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'day_map.dart';
import 'day_timeline.dart';
import 'lodgings_sheet.dart';
import 'members_dialog.dart';
import 'trip_form_dialog.dart';

/// Pianificazione di un viaggio: elenco delle giornate e percorso della giornata scelta.
class TripScreen extends ConsumerStatefulWidget {
  const TripScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends ConsumerState<TripScreen> {
  String? _selectedDayId;

  /// Su schermi stretti mostra la mappa al posto dell'elenco delle tappe.
  var _showMap = false;

  /// Da questa larghezza mappa e tappe stanno affiancate.
  static const _mapPaneWidth = 1200.0;

  TripDay _selectedDay(Trip trip) =>
      trip.days.firstWhere((d) => d.id == _selectedDayId, orElse: () => trip.days.first);

  Future<void> _delete(Trip trip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminare il viaggio?'),
        content: Text('“${trip.name}” verrà eliminato con tutte le giornate e le tappe, anche per gli altri partecipanti.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annulla')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Elimina viaggio'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(tripsRepositoryProvider).delete(trip.id);
    ref.invalidate(tripsProvider);
    if (mounted) context.go('/trips');
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId));
    return trip.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: LoadError(message: error.toString(), onRetry: () => ref.invalidate(tripControllerProvider(widget.tripId))),
      ),
      data: (trip) {
        final width = MediaQuery.sizeOf(context).width;
        final compact = width < Breakpoints.medium;
        final day = _selectedDay(trip);
        final header = _TripHeader(
          trip: trip,
          compact: compact,
          onEdit: () => showTripFormDialog(context, trip: trip),
          onMembers: () => showMembersDialog(context, trip.id),
          onLodgings: () => showLodgingsSheet(context, trip.id),
          onDelete: () => _delete(trip),
        );
        final timeline = DayTimeline(trip: trip, day: day, dayIndex: trip.days.indexOf(day));
        final hasMap = day.stops.isNotEmpty || day.start != null || day.end != null;
        final sideMap = width >= _mapPaneWidth;
        final dayView = hasMap && !sideMap
            ? Stack(
                children: [
                  Positioned.fill(child: _showMap ? DayMap(day: day) : timeline),
                  Positioned(
                    right: 16,
                    bottom: 16,
                    child: FloatingActionButton.extended(
                      heroTag: null,
                      onPressed: () => setState(() => _showMap = !_showMap),
                      icon: Icon(_showMap ? Icons.view_agenda_outlined : Icons.map_outlined),
                      label: Text(_showMap ? 'Tappe' : 'Mappa'),
                    ),
                  ),
                ],
              )
            : timeline;

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              _DayStrip(trip: trip, selected: day, onSelect: (d) => setState(() => _selectedDayId = d.id)),
              const Divider(),
              Expanded(child: dayView),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const Divider(),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: width >= Breakpoints.expanded ? 280 : 220,
                    child: _DayList(
                      trip: trip,
                      selected: day,
                      onSelect: (d) => setState(() => _selectedDayId = d.id),
                      onLodgings: () => showLodgingsSheet(context, trip.id),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  if (sideMap) ...[
                    SizedBox(width: 600, child: timeline),
                    const VerticalDivider(width: 1),
                    Expanded(child: hasMap ? DayMap(day: day) : const _MapPlaceholder()),
                  ] else
                    Expanded(child: dayView),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TripHeader extends StatelessWidget {
  const _TripHeader({
    required this.trip,
    required this.compact,
    required this.onEdit,
    required this.onMembers,
    required this.onLodgings,
    required this.onDelete,
  });

  final Trip trip;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onMembers;
  final VoidCallback onLodgings;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final menu = PopupMenuButton<String>(
      tooltip: 'Altre azioni',
      icon: const Icon(Icons.more_vert),
      onSelected: (value) => switch (value) {
        'edit' => onEdit(),
        'members' => onMembers(),
        'lodgings' => onLodgings(),
        'delete' => onDelete(),
        _ => null,
      },
      itemBuilder: (_) => [
        if (trip.role.canEdit) const PopupMenuItem(value: 'edit', child: Text('Modifica nome e date')),
        if (compact) const PopupMenuItem(value: 'members', child: Text('Partecipanti')),
        if (compact) const PopupMenuItem(value: 'lodgings', child: Text('Pernottamenti')),
        if (trip.role.isOwner) const PopupMenuItem(value: 'delete', child: Text('Elimina viaggio')),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 4 : 24, compact ? 8 : 20, compact ? 4 : 24, compact ? 8 : 16),
      child: Row(
        children: [
          IconButton(tooltip: 'Tutti i viaggi', onPressed: () => context.go('/trips'), icon: const Icon(Icons.arrow_back)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.name,
                  style: compact ? textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800) : textTheme.headlineSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    InfoChip(icon: Icons.event_outlined, label: Fmt.dateRange(trip.startDate, trip.endDate)),
                    if (!trip.role.canEdit) const InfoChip(icon: Icons.visibility_outlined, label: 'Sola lettura', color: AppColors.water),
                  ],
                ),
              ],
            ),
          ),
          if (!compact) ...[
            _MemberAvatars(members: trip.members),
            const SizedBox(width: 12),
            OutlinedButton.icon(onPressed: onMembers, icon: const Icon(Icons.group_outlined, size: 20), label: const Text('Partecipanti')),
          ],
          if (trip.role.canEdit || compact) menu,
        ],
      ),
    );
  }
}

class _MemberAvatars extends StatelessWidget {
  const _MemberAvatars({required this.members});

  final List<TripMember> members;

  @override
  Widget build(BuildContext context) {
    final shown = members.take(4).toList();
    return SizedBox(
      width: 30.0 * shown.length + 6,
      height: 36,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * 30.0,
              child: Tooltip(
                message: shown[i].displayName,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.paper,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: i.isEven ? AppColors.water : AppColors.inkSoft,
                    child: Text(shown[i].initials, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Elenco verticale delle giornate (tablet e desktop), con l'alloggio di ogni notte e i pernottamenti in fondo.
class _DayList extends StatelessWidget {
  const _DayList({required this.trip, required this.selected, required this.onSelect, required this.onLodgings});

  final Trip trip;
  final TripDay selected;
  final ValueChanged<TripDay> onSelect;
  final VoidCallback onLodgings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      itemCount: trip.days.length + 1,
      itemBuilder: (context, index) {
        if (index == trip.days.length) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Divider(),
                const SizedBox(height: 8),
                Text('Pernottamenti', style: textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final l in trip.lodgings) LodgingTile(lodging: l, dense: true, onTap: onLodgings),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: onLodgings,
                  icon: Icon(!trip.role.canEdit ? Icons.hotel_outlined : trip.lodgings.isEmpty ? Icons.add : Icons.edit_outlined, size: 20),
                  label: Text(trip.role.canEdit ? (trip.lodgings.isEmpty ? 'Indica dove dormi' : 'Gestisci') : 'Vedi tutti'),
                ),
              ],
            ),
          );
        }
        final day = trip.days[index];
        final night = trip.lodgingForNight(day.date);
        final isSelected = day.id == selected.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: isSelected ? const Color(0xFFFBE3B0) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onSelect(day),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 36,
                      child: Text('${index + 1}', style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: isSelected ? AppColors.ink : AppColors.contour)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Fmt.shortDate(day.date), style: textTheme.titleMedium),
                          Text(
                            day.title ?? (day.stops.isEmpty ? 'Nessuna tappa' : day.stops.length == 1 ? '1 tappa' : '${day.stops.length} tappe'),
                            style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (night != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                children: [
                                  const Icon(Icons.hotel_outlined, size: 14, color: AppColors.water),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(night.name, style: textTheme.bodySmall?.copyWith(color: AppColors.water), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Striscia orizzontale delle giornate (mobile).
class _DayStrip extends StatelessWidget {
  const _DayStrip({required this.trip, required this.selected, required this.onSelect});

  final Trip trip;
  final TripDay selected;
  final ValueChanged<TripDay> onSelect;

  static const _weekdays = ['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        itemCount: trip.days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final day = trip.days[index];
          final isSelected = day.id == selected.id;
          final foreground = isSelected ? Colors.white : AppColors.ink;
          return Material(
            color: isSelected ? AppColors.ink : AppColors.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: isSelected ? AppColors.ink : AppColors.contour),
              borderRadius: BorderRadius.circular(6),
            ),
            child: InkWell(
              onTap: () => onSelect(day),
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 54,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_weekdays[day.date.weekday - 1], style: TextStyle(fontSize: 12, color: isSelected ? AppColors.trail : AppColors.muted, fontWeight: FontWeight.w600)),
                    Text('${day.date.day}', style: TextStyle(fontSize: 20, height: 1.2, color: foreground, fontWeight: FontWeight.w800)),
                    if (day.stops.isNotEmpty)
                      Container(width: 5, height: 5, decoration: BoxDecoration(color: AppColors.trail, borderRadius: BorderRadius.circular(3)))
                    else
                      const SizedBox(height: 5),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MapPlaceholder extends StatelessWidget {
  const _MapPlaceholder();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.paper,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.map_outlined, size: 40, color: AppColors.contour),
              const SizedBox(height: 12),
              Text('Le tappe della giornata compariranno qui, con i percorsi tra l’una e l’altra.',
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}
