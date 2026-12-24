import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/application/auth_controller.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Utente collegato (null se la sessione non c'è più).
String? currentUserId(WidgetRef ref) => switch (ref.watch(authControllerProvider)) {
      Authenticated(:final user) => user.id,
      _ => null,
    };

/// Stelle piene, mezze e vuote per una media da 0 a 5.
class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.value, this.size = 16});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Arrotondata alla mezza stella.
    final halves = (value * 2).round();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            halves >= i * 2 ? Icons.star_rounded : (halves == i * 2 - 1 ? Icons.star_half_rounded : Icons.star_outline_rounded),
            size: size,
            color: AppColors.trail,
          ),
      ],
    );
  }
}

/// Spunta "ci siamo stati" e media dei voti nelle righe delle tappe (niente se non ci sono).
List<Widget> stopMemoriesChips(Trip trip, TripStop stop) {
  final rating = trip.ratingOf(stop.id);
  return [
    if (stop.visit != null) InfoChip(icon: Icons.check_circle, label: l10n.stopVisited, color: AppColors.water),
    if (rating != null)
      Tooltip(
        message: l10n.ratingSummary(Fmt.rating(rating.average), rating.count),
        child: InfoChip(icon: Icons.star_rounded, label: '${Fmt.rating(rating.average)} (${rating.count})', color: AppColors.attention),
      ),
  ];
}

Future<String?> _mutate(WidgetRef ref, String tripId, Future<Trip> Function(TripsRepository r) action) =>
    ref.read(tripControllerProvider(tripId).notifier).mutate(action);

/// "Ci siamo stati" (spunta del gruppo, per chi modifica) e voti personali di una tappa con quelli degli altri.
Future<void> showStopMemoriesSheet(BuildContext context, String tripId, String stopId) =>
    showAdaptiveSheet<void>(context, builder: (_) => _StopMemoriesSheet(tripId: tripId, stopId: stopId));

class _StopMemoriesSheet extends ConsumerStatefulWidget {
  const _StopMemoriesSheet({required this.tripId, required this.stopId});

  final String tripId;
  final String stopId;

  @override
  ConsumerState<_StopMemoriesSheet> createState() => _StopMemoriesSheetState();
}

class _StopMemoriesSheetState extends ConsumerState<_StopMemoriesSheet> {
  final _comment = TextEditingController();
  int? _rating;
  var _loaded = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _run(Future<Trip> Function(TripsRepository r) action, {String? done}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await _mutate(ref, widget.tripId, action);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null && done != null) showMessage(context, done);
  }

  Future<void> _save(String me) async {
    final rating = _rating;
    if (rating == null) {
      setState(() => _error = l10n.reviewErrRating);
      return;
    }
    final comment = _comment.text.trim();
    await _run((r) => r.setStopReview(widget.tripId, widget.stopId, me, rating: rating, comment: comment.isEmpty ? null : comment), done: l10n.reviewSaved);
  }

  Future<void> _remove(String me) async {
    await _run((r) => r.deleteStopReview(widget.tripId, widget.stopId, me));
    if (!mounted || _error != null) return;
    setState(() {
      _rating = null;
      _comment.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId)).value;
    final stop = trip?.days.expand((d) => d.stops).where((s) => s.id == widget.stopId).firstOrNull;
    final me = currentUserId(ref);
    final textTheme = Theme.of(context).textTheme;
    final close = IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close));
    if (trip == null || stop == null) {
      return Scaffold(appBar: AppBar(automaticallyImplyLeading: false, leading: close), body: Center(child: Text(l10n.routeGone)));
    }

    final reviews = trip.reviewsOf(stop.id);
    final mine = reviews.where((r) => r.user.userId == me).firstOrNull;
    if (!_loaded) {
      _loaded = true;
      _rating = mine?.rating;
      _comment.text = mine?.comment ?? '';
    }
    final rating = trip.ratingOf(stop.id);
    final visit = stop.visit;
    final visitor = visit?.userId == null ? null : trip.members.where((m) => m.userId == visit!.userId).firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(stop.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        automaticallyImplyLeading: false,
        leading: close,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          if (trip.role.canEdit)
            SwitchListTile(
              key: const Key('stop-visited'),
              contentPadding: EdgeInsets.zero,
              secondary: Icon(visit == null ? Icons.check_circle_outline : Icons.check_circle, color: AppColors.water),
              value: visit != null,
              onChanged: _busy ? null : (on) => _run((r) => r.setStopVisited(trip.id, stop.id, on)),
              title: Text(l10n.stopVisited),
              subtitle: Text(visit != null && visitor != null
                  ? l10n.stopVisitedBy(visitor.displayName.split(' ').first, '${Fmt.shortDate(visit.at)}, ${Fmt.clock(visit.at.hour * 60 + visit.at.minute)}')
                  : l10n.stopVisitedHint),
            )
          else if (visit != null)
            InfoChip(icon: Icons.check_circle, label: l10n.stopVisited, color: AppColors.water)
          else
            Text(l10n.stopVisitedViewer, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
          const Divider(height: 32),
          Text(l10n.reviewYours, style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: Key('review-star-$i'),
                  tooltip: l10n.reviewStars(i),
                  onPressed: me == null || _busy ? null : () => setState(() => _rating = i),
                  icon: Icon((_rating ?? 0) >= i ? Icons.star_rounded : Icons.star_outline_rounded, color: AppColors.trail, size: 32),
                ),
            ],
          ),
          TextField(
            key: const Key('review-comment'),
            controller: _comment,
            maxLength: StopReview.maxCommentLength,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.reviewComment),
          ),
          if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(key: const Key('review-save'), onPressed: me == null || _busy ? null : () => _save(me), child: Text(l10n.commonSave)),
              if (mine != null) TextButton(key: const Key('review-remove'), onPressed: _busy ? null : () => _remove(me!), child: Text(l10n.reviewRemove)),
            ],
          ),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(child: Text(l10n.reviewGroup, style: textTheme.titleMedium)),
              if (rating != null) ...[
                RatingStars(value: rating.average),
                const SizedBox(width: 6),
                Text(l10n.ratingSummary(Fmt.rating(rating.average), rating.count), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (reviews.isEmpty)
            Text(l10n.reviewNone, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted))
          else
            for (final review in reviews) _ReviewTile(review: review),
        ],
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});

  final StopReview review;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(child: Text(review.user.displayName, style: textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              RatingStars(value: review.rating.toDouble(), size: 14),
            ],
          ),
          if (review.comment != null) Text(review.comment!, style: textTheme.bodyMedium),
        ],
      ),
    );
  }
}

/// Diario della giornata, compatto sotto le tappe: voci di tutti con autore e ora; ognuno cambia solo le proprie.
class DayDiary extends ConsumerWidget {
  const DayDiary({super.key, required this.trip, required this.day});

  final Trip trip;
  final TripDay day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = currentUserId(ref);
    final entries = trip.diaryOf(day.id);
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: const Key('day-diary'),
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
      decoration: BoxDecoration(color: AppColors.surface, border: Border.all(color: AppColors.contour), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_outlined, size: 20, color: AppColors.water),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.diaryTitle, style: textTheme.titleMedium)),
              if (me != null)
                TextButton.icon(
                  key: const Key('diary-write'),
                  onPressed: () => showDiaryEntryDialog(context, trip.id, day.id),
                  icon: const Icon(Icons.edit_note, size: 20),
                  label: Text(l10n.diaryWrite),
                ),
            ],
          ),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 12),
              child: Text(l10n.diaryEmpty, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            ),
          for (final entry in entries) _DiaryEntryRow(tripId: trip.id, entry: entry, mine: entry.author.userId == me, removable: trip.role.isOwner && !entry.author.isMember),
        ],
      ),
    );
  }
}

class _DiaryEntryRow extends ConsumerWidget {
  const _DiaryEntryRow({required this.tripId, required this.entry, required this.mine, required this.removable});

  final String tripId;
  final DiaryEntry entry;
  final bool mine;

  /// Scritta da chi non partecipa più: il proprietario può toglierla, non cambiarla.
  final bool removable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final at = entry.createdAt;
    final edited = entry.updatedAt.difference(entry.createdAt).inMinutes >= 1;
    final by = '${entry.author.firstName} · ${Fmt.clock(at.hour * 60 + at.minute)}${edited ? ' · ${l10n.diaryEdited}' : ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: mine || removable ? 0 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.text, style: textTheme.bodyMedium),
                  const SizedBox(height: 2),
                  Text(by, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                ],
              ),
            ),
          ),
          if (mine || removable)
            PopupMenuButton<bool>(
              tooltip: l10n.diaryEntryActions,
              icon: Icon(Icons.more_vert, size: 20, color: AppColors.muted),
              onSelected: (delete) async {
                if (!delete) return showDiaryEntryDialog(context, tripId, entry.dayId, entry: entry);
                final error = await _mutate(ref, tripId, (r) => r.deleteDiaryEntry(tripId, entry.id));
                if (context.mounted) showMessage(context, error ?? l10n.diaryDeleted);
              },
              itemBuilder: (_) => [
                if (mine) PopupMenuItem(value: false, child: Text(l10n.diaryEdit)),
                PopupMenuItem(value: true, child: Text(l10n.diaryDelete)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Voce nuova del diario di [dayId] o da modificare (solo le proprie).
Future<void> showDiaryEntryDialog(BuildContext context, String tripId, String dayId, {DiaryEntry? entry}) =>
    showAdaptiveSheet<void>(context, builder: (_) => _DiaryEntryDialog(tripId: tripId, dayId: dayId, entry: entry));

class _DiaryEntryDialog extends ConsumerStatefulWidget {
  const _DiaryEntryDialog({required this.tripId, required this.dayId, required this.entry});

  final String tripId;
  final String dayId;
  final DiaryEntry? entry;

  @override
  ConsumerState<_DiaryEntryDialog> createState() => _DiaryEntryDialogState();
}

class _DiaryEntryDialogState extends ConsumerState<_DiaryEntryDialog> {
  late final _text = TextEditingController(text: widget.entry?.text ?? '');
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    final me = currentUserId(ref);
    if (text.isEmpty || me == null) {
      setState(() => _error = l10n.diaryErrText);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final entry = widget.entry;
    final error = await _mutate(ref, widget.tripId,
        (r) => entry == null ? r.createDiaryEntry(widget.tripId, widget.dayId, me, text) : r.updateDiaryEntry(widget.tripId, entry.id, text));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry == null ? l10n.diaryNew : l10n.diaryEdit),
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(key: const Key('diary-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          TextField(
            key: const Key('diary-text'),
            controller: _text,
            autofocus: true,
            maxLength: DiaryEntry.maxTextLength,
            minLines: 4,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.diaryText, alignLabelWithHint: true),
          ),
          if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))],
        ],
      ),
    );
  }
}
