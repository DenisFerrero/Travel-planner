import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../places/data/place_models.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'add_stop_sheet.dart';

/// "2 notti, da sab 10 a lun 12 apr"
String lodgingNights(Lodging l) =>
    '${l.nights == 1 ? '1 notte' : '${l.nights} notti'}, da ${Fmt.shortDate(l.checkIn)} a ${Fmt.shortDate(l.checkOut)}';

/// Elenco dei pernottamenti del viaggio, da cui si aggiungono e modificano.
Future<void> showLodgingsSheet(BuildContext context, String tripId) =>
    showAdaptiveSheet<void>(context, maxWidth: 560, builder: (_) => _LodgingsSheet(tripId: tripId));

class _LodgingsSheet extends ConsumerWidget {
  const _LodgingsSheet({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider(tripId)).value;
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    if (trip == null) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    final canEdit = trip.role.canEdit;
    final uncovered = [for (final d in trip.days.take(trip.days.length - 1)) if (trip.lodgingForNight(d.date) == null) d.date];

    final list = ListView(
      shrinkWrap: !compact,
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 0, compact ? 16 : 24, 16),
      children: [
        Text(
          'L’alloggio diventa la partenza consigliata del mattino dopo e l’arrivo della sera, '
          'anche nell’ottimizzazione dell’ordine. In ogni giornata puoi scegliere un altro punto.',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        if (trip.lodgings.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: InfoChip(icon: Icons.hotel_outlined, label: 'Nessun pernottamento indicato.', wrap: true),
          ),
        for (final l in trip.lodgings)
          LodgingTile(lodging: l, onTap: canEdit ? () => showLodgingDialog(context, trip, lodging: l) : null),
        if (uncovered.isNotEmpty && trip.lodgings.isNotEmpty) ...[
          const SizedBox(height: 8),
          InfoChip(
            icon: Icons.nights_stay_outlined,
            label: 'Senza alloggio la notte di ${uncovered.map((d) => Fmt.shortDate(d)).join(', ')}',
            color: AppColors.muted,
            wrap: true,
          ),
        ],
      ],
    );

    final add = canEdit
        ? Padding(
            padding: EdgeInsets.fromLTRB(16, 8, compact ? 16 : 24, 16),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => showLodgingDialog(context, trip),
                icon: const Icon(Icons.add),
                label: const Text('Aggiungi pernottamento'),
              ),
            ),
          )
        : const SizedBox(height: 16);

    const title = Text('Pernottamenti');
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: Column(children: [Expanded(child: list), SafeArea(top: false, child: add)]),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
          child: Row(
            children: [
              Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: title)),
              IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: list),
        add,
      ],
    );
  }
}

class LodgingTile extends StatelessWidget {
  const LodgingTile({super.key, required this.lodging, this.onTap, this.dense = false});

  final Lodging lodging;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: dense ? 6 : 10, horizontal: dense ? 4 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LodgingMarker(size: dense ? 28 : 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lodging.name, style: dense ? textTheme.titleSmall : textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(lodgingNights(lodging), style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                    if (!dense && lodging.address != null)
                      Text(lodging.address!, style: textTheme.bodySmall?.copyWith(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              if (onTap != null && !dense) const Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.chevron_right, color: AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segnaposto degli alloggi, uguale in elenco, timeline e mappa.
class LodgingMarker extends StatelessWidget {
  const LodgingMarker({super.key, this.size = 28, this.custom = false});

  final double size;

  /// Punto personalizzato invece di un alloggio.
  final bool custom;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.water,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Icon(custom ? Icons.flag_outlined : Icons.hotel, size: size * 0.55, color: Colors.white),
      );
}

/// Aggiunge o modifica un pernottamento.
Future<void> showLodgingDialog(BuildContext context, Trip trip, {Lodging? lodging}) =>
    showDialog<void>(context: context, builder: (_) => _LodgingDialog(trip: trip, lodging: lodging));

class _LodgingDialog extends ConsumerStatefulWidget {
  const _LodgingDialog({required this.trip, this.lodging});

  final Trip trip;
  final Lodging? lodging;

  @override
  ConsumerState<_LodgingDialog> createState() => _LodgingDialogState();
}

class _LodgingDialogState extends ConsumerState<_LodgingDialog> {
  int? _baseVersion;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.trip.id).notifier).baseVersion;
  }
  late final _name = TextEditingController(text: widget.lodging?.name);
  late final _notes = TextEditingController(text: widget.lodging?.notes);
  Place? _place;
  late DateTime _checkIn = widget.lodging?.checkIn ?? _firstFreeNight();
  late int _nights = widget.lodging?.nights ?? 1;
  var _busy = false;
  String? _error;

  /// Notti possibili: dalla sera prima del viaggio all'ultimo giorno.
  List<DateTime> get _nightsOfTrip {
    final t = widget.trip;
    return [for (var d = DateTime(t.startDate.year, t.startDate.month, t.startDate.day - 1); !d.isAfter(t.endDate); d = DateTime(d.year, d.month, d.day + 1)) d];
  }

  DateTime _firstFreeNight() => widget.trip.days.map((d) => d.date).firstWhere((d) => widget.trip.lodgingForNight(d) == null, orElse: () => widget.trip.startDate);

  int get _maxNights => widget.trip.endDate.difference(_checkIn).inDays + 1;

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickPlace() async {
    final near = widget.trip.days.expand((d) => d.stops).firstOrNull;
    final place = await showPlacePicker(context, title: 'Dove dormi?', subtitle: 'Hotel, appartamento, campeggio…', near: near == null ? null : (near.latitude, near.longitude));
    if (place == null || !mounted) return;
    setState(() {
      _place = place;
      if (_name.text.trim().isEmpty || _name.text == widget.lodging?.name || _name.text == _previousPlaceName) _name.text = place.name;
      _previousPlaceName = place.name;
      _error = null;
    });
  }

  String? _previousPlaceName;

  Future<void> _save() async {
    if (widget.lodging == null && _place == null) {
      setState(() => _error = 'Scegli dove si trova l’alloggio.');
      return;
    }
    setState(() => _busy = true);
    final tripId = widget.trip.id;
    final name = _name.text.trim();
    final notes = _notes.text.trim();
    final error = await ref.read(tripControllerProvider(tripId).notifier).mutate((r) => widget.lodging == null
        ? r.createLodging(tripId, placeId: _place!.id, name: name.isEmpty ? null : name, checkIn: _checkIn, nights: _nights, notes: notes)
        : r.updateLodging(tripId, widget.lodging!.id, placeId: _place?.id, name: name.isEmpty ? widget.lodging!.name : name, checkIn: _checkIn, nights: _nights, notes: notes, baseVersion: _baseVersion));
    if (!mounted) return;
    _baseVersion = ref.read(tripControllerProvider(widget.trip.id).notifier).baseVersion;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.deleteLodging(widget.trip.id, widget.lodging!.id));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      showMessage(context, '“${widget.lodging!.name}” rimosso dai pernottamenti.');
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
    final placeName = _place?.name ?? widget.lodging?.name;
    final placeAddress = _place?.address ?? (_place == null ? widget.lodging?.address : null);
    final nights = [for (var n = 1; n <= _maxNights.clamp(1, 60); n++) n];
    final checkOut = DateTime(_checkIn.year, _checkIn.month, _checkIn.day + _nights);

    return AlertDialog(
      title: Text(widget.lodging == null ? 'Nuovo pernottamento' : 'Modifica pernottamento'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton(
                key: const Key('lodging-place'),
                style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.fromLTRB(12, 12, 12, 12)),
                onPressed: _busy ? null : _pickPlace,
                child: Row(
                  children: [
                    const LodgingMarker(size: 32),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(placeName ?? 'Scegli il luogo', style: textTheme.titleSmall),
                          Text(placeAddress ?? (placeName == null ? 'Dai tuoi luoghi o cercandolo su OpenStreetMap' : 'Tocca per cambiare'),
                              style: textTheme.bodySmall?.copyWith(color: AppColors.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const Icon(Icons.search, color: AppColors.muted),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nome'), textCapitalization: TextCapitalization.sentences),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<DateTime>(
                      key: const Key('lodging-check-in'),
                      initialValue: _checkIn,
                      decoration: const InputDecoration(labelText: 'Prima notte'),
                      items: [for (final d in _nightsOfTrip) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
                      onChanged: (d) => setState(() {
                        _checkIn = d!;
                        _nights = _nights.clamp(1, _maxNights);
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('lodging-nights-$_maxNights'),
                      initialValue: _nights.clamp(1, nights.last),
                      decoration: const InputDecoration(labelText: 'Notti'),
                      items: [for (final n in nights) DropdownMenuItem(value: n, child: Text('$n'))],
                      onChanged: (n) => setState(() => _nights = n!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Partenza ${Fmt.longDate(checkOut)}', style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 16),
              TextField(controller: _notes, decoration: const InputDecoration(labelText: 'Note (prenotazione, orari del check-in…)'), maxLines: 2),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.lodging != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: _busy ? null : _delete,
            child: const Text('Elimina'),
          ),
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Annulla')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Salva')),
      ],
    );
  }
}
