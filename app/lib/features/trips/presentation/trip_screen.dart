import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/formatting.dart';
import '../../../core/map/offline_maps.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/application/auth_controller.dart';
import '../application/trip_controller.dart';
import '../application/offline_map.dart';
import '../application/offline_sync.dart';
import '../application/trip_live.dart';
import '../application/trip_today.dart';
import '../data/trip_models.dart';
import '../data/trip_realtime.dart';
import '../data/trips_repository.dart';
import 'budget_view.dart';
import 'day_map.dart';
import 'day_timeline.dart';
import 'checklist_view.dart';
import 'documents_view.dart';
import 'coverage_notice.dart';
import 'live_widgets.dart';
import 'lodgings_sheet.dart';
import 'diary_widgets.dart';
import 'history_sheet.dart';
import 'journeys_sheet.dart';
import 'members_dialog.dart';
import '../../notifications/application/unread_notifications.dart';
import 'copy_dialogs.dart';
import 'export_dialog.dart';
import 'photos_view.dart';
import 'offline_map_dialog.dart';
import 'proposals_view.dart';
import 'today_view.dart';
import 'trip_form_dialog.dart';

/// Sezioni della schermata del viaggio. [today] c'è solo mentre il viaggio è in corso.
enum TripSection { today, plan, budget, lists, proposals, documents, photos }

/// Pianificazione di un viaggio: elenco delle giornate e percorso della giornata scelta, spese e documenti.
class TripScreen extends ConsumerStatefulWidget {
  const TripScreen({super.key, required this.tripId, this.initialSection, this.initialDate});

  final String tripId;

  /// Sezione da aprire; null = "Oggi" se il viaggio è in corso, altrimenti il programma.
  final TripSection? initialSection;

  /// Giornata da mostrare (yyyy-MM-dd), es. quella di un avviso di pioggia; null = la prima.
  final String? initialDate;

  @override
  ConsumerState<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends ConsumerState<TripScreen> {
  String? _selectedDayId;

  /// Sezione scelta; null finché il viaggio non è caricato (vedi [TripScreen.initialSection]).
  late TripSection? _section = widget.initialSection;

  /// Su schermi stretti mostra la mappa al posto dell'elenco delle tappe.
  var _showMap = false;

  /// Da questa larghezza mappa e tappe stanno affiancate.
  static const _mapPaneWidth = 1200.0;

  TripDay _selectedDay(Trip trip) => trip.days.firstWhere((d) => d.id == _selectedDayId,
      orElse: () => trip.days.firstWhere((d) => Fmt.isoDate(d.date) == widget.initialDate, orElse: () => trip.days.first));

  var _joined = false;

  @override
  void initState() {
    super.initState();
    // Appena il viaggio è caricato si entra nel canale in tempo reale, dicendo quale giornata si guarda.
    ref.listenManual(tripControllerProvider(widget.tripId), (_, next) {
      final trip = next.value;
      if (_joined || trip == null) return;
      _joined = true;
      ref.read(tripLiveProvider(widget.tripId).notifier).join(_selectedDay(trip).id);
      ref.read(unreadNotificationsProvider.notifier).markTripRead(widget.tripId);
    }, fireImmediately: true);
  }

  void _select(TripDay day) {
    setState(() => _selectedDayId = day.id);
    ref.read(tripLiveProvider(widget.tripId).notifier).viewDay(day.id);
  }

  void _onLive(TripLive? previous, TripLive next) {
    final trip = ref.read(tripControllerProvider(widget.tripId)).value;
    if (next.notice != null && next.notice != previous?.notice && trip != null) {
      final userId = next.notice!.$2;
      final name = trip.members.where((m) => m.userId == userId).map((m) => m.displayName).firstOrNull ?? l10n.tripSomeoneElse;
      showMessage(context, l10n.tripUpdatedBy(name));
    }
    if (next.closed != null && previous?.closed == null) _closed(next.closed!);
  }

  /// Il viaggio è stato eliminato o l'utente non ne fa più parte: si torna all'elenco.
  Future<void> _closed(String reason) async {
    ref.invalidate(tripsProvider);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(reason == 'deleted' ? l10n.tripDeletedTitle : l10n.tripRevokedTitle),
        content: Text(reason == 'deleted'
            ? l10n.tripDeletedBody
            : l10n.tripRevokedBody),
        actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.tripBackToTrips))],
      ),
    );
    if (mounted) context.go('/trips');
  }

  Future<void> _delete(Trip trip) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tripDeleteTitle),
        content: Text(l10n.tripDeleteBody(trip.name)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorFill),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.tripDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(tripsRepositoryProvider).delete(trip.id);
    await ref.read(offlineMapStoreProvider).delete(trip.id);
    ref.invalidate(tripsProvider);
    if (mounted) context.go('/trips');
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId));
    final live = ref.watch(tripLiveProvider(widget.tripId));
    ref.listen(tripLiveProvider(widget.tripId), _onLive);
    final me = switch (ref.watch(authControllerProvider)) {
      Authenticated(:final user) => user.id,
      _ => null,
    };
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
        final inProgress = isTripInProgress(trip, ref.watch(tripClockProvider)());
        var current = _section ?? (inProgress ? TripSection.today : TripSection.plan);
        // Finito il viaggio (o cambiate le date) "Oggi" sparisce: si torna al programma.
        if (current == TripSection.today && !inProgress) current = TripSection.plan;
        final tabs = _SectionTabs(
          trip: trip,
          compact: compact,
          today: inProgress,
          selected: current,
          onSelect: (section) => setState(() => _section = section),
        );
        final header = _TripHeader(
          trip: trip,
          live: live,
          me: me,
          compact: compact,
          onEdit: () => showTripFormDialog(context, trip: trip),
          onMembers: () => showMembersDialog(context, trip.id),
          onLodgings: () => showLodgingsSheet(context, trip.id),
          onDelete: () => _delete(trip),
        );
        final section = switch (current) {
          TripSection.today => TodayView(
              trip: trip,
              onOpenPlan: (day) => setState(() {
                _section = TripSection.plan;
                _selectedDayId = day.id;
              }),
            ),
          TripSection.budget => BudgetView(trip: trip),
          TripSection.lists => ChecklistView(trip: trip, me: me),
          TripSection.proposals => ProposalsView(trip: trip, me: me),
          TripSection.documents => DocumentsView(trip: trip),
          TripSection.photos => PhotosView(trip: trip),
          TripSection.plan => null,
        };
        if (section != null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, tabs, const Divider(), Expanded(child: section)],
          );
        }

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
                      label: Text(_showMap ? l10n.tripShowStops : l10n.tripShowMap),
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
              tabs,
              CoverageNotice(key: ValueKey(trip.id), trip: trip),
              _DayStrip(trip: trip, viewers: live.viewers, selected: day, onSelect: _select),
              ProposalsBanner(trip: trip, day: day, onOpen: () => setState(() => _section = TripSection.proposals)),
              const Divider(),
              Expanded(child: dayView),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            tabs,
            CoverageNotice(key: ValueKey(trip.id), trip: trip),
            ProposalsBanner(trip: trip, day: day, onOpen: () => setState(() => _section = TripSection.proposals)),
            const Divider(),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: width >= Breakpoints.expanded ? 280 : 220,
                    child: _DayList(
                      trip: trip,
                      viewers: live.viewers,
                      selected: day,
                      onSelect: _select,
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

/// Programma, spese, liste, proposte, documenti e foto del viaggio, in una riga sotto l'intestazione: lì ci stanno
/// con icona e nome in tutte le lingue (nell'intestazione, accanto al nome del viaggio, non ci starebbero).
class _SectionTabs extends ConsumerWidget {
  const _SectionTabs({required this.trip, required this.compact, required this.today, required this.selected, required this.onSelect});

  final Trip trip;
  final bool compact;

  /// Il viaggio è in corso: c'è anche "Oggi", per primo.
  final bool today;
  final TripSection selected;
  final ValueChanged<TripSection> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documents = trip.attachments.length;
    // Foto solo se il server ha Immich (o se non si sa perché manca la rete: la scheda spiega).
    final album = ref.watch(tripPhotosProvider(trip.id));
    final photos = album.value?.available ?? album.hasError;
    // Proposte ancora aperte: il numero accanto al nome.
    final open = trip.proposals.where((p) => p.isOpen).length;
    final sections = [
      if (today) (value: TripSection.today, icon: Icons.near_me_outlined, name: l10n.tripSectionToday, label: l10n.tripSectionToday),
      (value: TripSection.plan, icon: Icons.route_outlined, name: l10n.tripSectionPlan, label: l10n.tripSectionPlan),
      (value: TripSection.budget, icon: Icons.account_balance_wallet_outlined, name: l10n.tripSectionBudget, label: l10n.tripSectionBudget),
      (value: TripSection.lists, icon: Icons.checklist, name: l10n.tripSectionLists, label: l10n.tripSectionLists),
      (
        value: TripSection.proposals,
        icon: Icons.how_to_vote_outlined,
        name: l10n.tripSectionProposals,
        label: open == 0 ? l10n.tripSectionProposals : '${l10n.tripSectionProposals} ($open)',
      ),
      (
        value: TripSection.documents,
        icon: Icons.folder_outlined,
        name: l10n.tripSectionDocuments,
        label: documents == 0 ? l10n.tripSectionDocuments : l10n.tripSectionDocumentsCount(documents),
      ),
      if (photos) (value: TripSection.photos, icon: Icons.photo_library_outlined, name: l10n.tripSectionPhotos, label: l10n.tripSectionPhotos),
    ];
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: _CompactSections(
          key: const Key('trip-sections'),
          sections: [for (final s in sections) (value: s.value, icon: s.icon, name: s.name, count: s.value == TripSection.proposals ? open : 0)],
          selected: selected,
          onSelect: onSelect,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      // Su tablet, o con caratteri ingranditi, le sezioni scorrono invece di uscire dalla riga.
      child: Align(
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<TripSection>(
            key: const Key('trip-sections'),
            showSelectedIcon: false,
            segments: [for (final s in sections) ButtonSegment(value: s.value, icon: Icon(s.icon, size: 18), label: Text(s.label))],
            selected: {selected},
            onSelectionChanged: (s) => onSelect(s.single),
          ),
        ),
      ),
    );
  }
}

/// Sezioni del viaggio sul telefono: tutti i nomi non ci stanno, quindi solo quella aperta ha il nome accanto
/// all'icona; le altre hanno l'icona, con il nome come suggerimento e per i lettori di schermo. SegmentedButton non
/// va bene: fa tutti i segmenti larghi uguali. Se lo spazio non basta la barra scorre fino alla sezione aperta.
class _CompactSections extends StatefulWidget {
  const _CompactSections({super.key, required this.sections, required this.selected, required this.onSelect});

  /// `count`: numero sull'icona (0 = nessuno).
  final List<({TripSection value, IconData icon, String name, int count})> sections;
  final TripSection selected;
  final ValueChanged<TripSection> onSelect;

  @override
  State<_CompactSections> createState() => _CompactSectionsState();
}

class _CompactSectionsState extends State<_CompactSections> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_CompactSections old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected || old.sections.length != widget.sections.length) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _selectedKey.currentContext;
        if (mounted && target != null) Scrollable.ensureVisible(target, alignment: 0.5);
      });

  Widget _segment(({TripSection value, IconData icon, String name, int count}) s) {
    final selected = s.value == widget.selected;
    final icon = Icon(s.icon, size: 20, color: AppColors.ink);
    return Semantics(
      key: selected ? _selectedKey : null,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Tooltip(
        message: s.name,
        // Con il nome già scritto il lettore di schermo lo direbbe due volte.
        excludeFromSemantics: selected,
        child: InkWell(
          key: ValueKey('trip-section-${s.value.name}'),
          onTap: () => widget.onSelect(s.value),
          child: Ink(
            color: selected ? AppColors.highlight : null,
            padding: EdgeInsets.symmetric(horizontal: selected ? 10 : 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                s.count == 0 ? icon : Badge(label: Text('${s.count}'), child: icon),
                if (selected) ...[
                  SizedBox(width: s.count == 0 ? 6 : 10),
                  Text(s.name, maxLines: 1, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.ink)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(side: BorderSide(color: AppColors.contour), borderRadius: BorderRadius.circular(6)),
        child: SizedBox(
          height: 48,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: IntrinsicWidth(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, s) in widget.sections.indexed) ...[
                        if (i > 0) VerticalDivider(width: 1, color: AppColors.contour),
                        if (s.value == widget.selected)
                          _segment(s)
                        else
                          Expanded(child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 40), child: _segment(s))),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _TripHeader extends ConsumerWidget {
  const _TripHeader({
    required this.trip,
    required this.live,
    required this.me,
    required this.compact,
    required this.onEdit,
    required this.onMembers,
    required this.onLodgings,
    required this.onDelete,
  });

  final Trip trip;
  final TripLive live;
  final String? me;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onMembers;
  final VoidCallback onLodgings;
  final VoidCallback onDelete;

  /// "Dati delle 14:32" (oggi) oppure "Dati di sab 28 nov, 21:40".
  static String _savedAt(DateTime at) {
    final now = DateTime.now();
    final time = Fmt.clock(at.hour * 60 + at.minute);
    final today = at.year == now.year && at.month == now.month && at.day == now.day;
    return today ? l10n.tripSavedToday(time) : l10n.tripSavedOn(Fmt.shortDate(at), time);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final savedAt = offline ? ref.watch(tripSavedAtProvider(trip.id)).value : null;
    final offlineMaps = ref.watch(offlineMapsAvailableProvider);
    final menu = PopupMenuButton<String>(
      tooltip: l10n.tripMoreActions,
      icon: const Icon(Icons.more_vert),
      onSelected: (value) => switch (value) {
        'edit' => onEdit(),
        'members' => onMembers(),
        'lodgings' => onLodgings(),
        'transfers' => showJourneysSheet(context, trip.id),
        'delete' => onDelete(),
        'offline-map' => showOfflineMapDialog(context, trip),
        'export' => showExportDialog(context, trip),
        'history' => showHistorySheet(context, trip.id),
        'copy' => showCopyTripDialog(context, trip),
        _ => null,
      },
      itemBuilder: (_) => [
        if (trip.role.canEdit) PopupMenuItem(value: 'edit', child: Text(l10n.tripMenuEdit)),
        if (compact) PopupMenuItem(value: 'members', child: Text(l10n.membersTitle)),
        if (compact) PopupMenuItem(value: 'lodgings', child: Text(l10n.tripMenuLodgings)),
        PopupMenuItem(value: 'transfers', child: Text(l10n.tripMenuTransfers)),
        if (offlineMaps) PopupMenuItem(value: 'offline-map', child: Text(l10n.tripMenuOfflineMap)),
        PopupMenuItem(value: 'history', child: Text(l10n.historyTitle)),
        PopupMenuItem(value: 'export', child: Text(l10n.tripMenuExport)),
        PopupMenuItem(value: 'copy', child: Text(l10n.tripMenuCopy)),
        if (trip.role.isOwner) PopupMenuItem(value: 'delete', child: Text(l10n.tripDelete)),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 4 : 24, compact ? 8 : 20, compact ? 4 : 24, compact ? 8 : 16),
      child: Row(
        children: [
          IconButton(tooltip: l10n.tripAllTrips, onPressed: () => context.go('/trips'), icon: const Icon(Icons.arrow_back)),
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
                    if (!trip.role.canEdit) InfoChip(icon: Icons.visibility_outlined, label: l10n.tripReadOnly, color: AppColors.water),
                    if (savedAt != null)
                      Tooltip(
                        message: l10n.tripSavedCopyHint,
                        child: InfoChip(icon: Icons.offline_pin_outlined, label: _savedAt(savedAt), color: AppColors.water),
                      )
                    else
                      LiveStatusChip(status: live.status),
                  ],
                ),
              ],
            ),
          ),
          if (compact && live.viewers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: DayViewers(trip: trip, viewers: live.viewers, radius: 13, message: live.viewers.map((v) => viewerWhere(trip, v)).join('\n')),
            ),
          if (!compact) ...[
            PresenceAvatars(trip: trip, viewers: live.viewers, me: me),
            const SizedBox(width: 12),
            OutlinedButton.icon(onPressed: onMembers, icon: const Icon(Icons.group_outlined, size: 20), label: Text(l10n.membersTitle)),
          ],
          menu,
        ],
      ),
    );
  }
}

/// Elenco verticale delle giornate (tablet e desktop), con l'alloggio di ogni notte e i pernottamenti in fondo.
class _DayList extends ConsumerWidget {
  const _DayList({required this.trip, required this.viewers, required this.selected, required this.onSelect, required this.onLodgings});

  final Trip trip;
  final List<Viewer> viewers;
  final TripDay selected;
  final ValueChanged<TripDay> onSelect;
  final VoidCallback onLodgings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final me = currentUserId(ref);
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
                Text(l10n.tripMenuLodgings, style: textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final l in trip.lodgings) LodgingTile(lodging: l, dense: true, onTap: onLodgings),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: onLodgings,
                  icon: Icon(!trip.role.canEdit ? Icons.hotel_outlined : trip.lodgings.isEmpty ? Icons.add : Icons.edit_outlined, size: 20),
                  label: Text(trip.role.canEdit ? (trip.lodgings.isEmpty ? l10n.tripLodgingsSet : l10n.tripLodgingsManage) : l10n.tripLodgingsSeeAll),
                ),
                // Gli spostamenti compaiono qui solo se ci sono; si aggiungono dal menu del viaggio.
                if (trip.journeys.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(l10n.tripMenuTransfers, style: textTheme.titleSmall),
                  const SizedBox(height: 4),
                  for (final j in trip.journeys) JourneyTile(journey: j, trip: trip, me: me, dense: true, onTap: () => showJourneysSheet(context, trip.id)),
                ],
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
            color: isSelected ? AppColors.highlight : Colors.transparent,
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
                      child: Text('${index + 1}', style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: isSelected ? AppColors.ink : AppColors.muted)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Fmt.shortDate(day.date), style: textTheme.titleMedium),
                          Text(
                            day.title ?? (day.stops.isEmpty ? l10n.tripNoStops : l10n.tripsStops(day.stops.length)),
                            style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (night != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                children: [
                                  Icon(Icons.hotel_outlined, size: 14, color: AppColors.water),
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
                    DayViewers(trip: trip, viewers: [for (final v in viewers) if (v.dayId == day.id) v]),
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
  const _DayStrip({required this.trip, required this.viewers, required this.selected, required this.onSelect});

  final Trip trip;
  final List<Viewer> viewers;
  final TripDay selected;
  final ValueChanged<TripDay> onSelect;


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
          final here = [for (final v in viewers) if (v.dayId == day.id) v];
          final chip = Material(
            color: isSelected ? AppColors.inkFill : AppColors.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: isSelected ? AppColors.inkFill : AppColors.contour),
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
                    Text(Fmt.weekdayShort(day.date), style: TextStyle(fontSize: 12, color: isSelected ? AppColors.trail : AppColors.muted, fontWeight: FontWeight.w600)),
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
          if (here.isEmpty) return chip;
          // Chi guarda questa giornata: iniziali sull'angolo.
          return Stack(
            clipBehavior: Clip.none,
            children: [
              chip,
              Positioned(right: -6, top: -6, child: DayViewers(trip: trip, viewers: here, radius: 8)),
            ],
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
              Icon(Icons.map_outlined, size: 40, color: AppColors.contour),
              const SizedBox(height: 12),
              Text(l10n.tripMapEmpty,
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}
