import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import 'add_stop_sheet.dart';
import 'plan_dialogs.dart';

/// "sab 10 apr, 18:00 → 19:35 (giorno dopo)"
String transferWhen(Transfer t) => l10n.transferWhen(
      Fmt.shortDate(t.departureDate),
      t.departureTime,
      t.extraDays > 0 ? '${t.arrivalTime}${l10n.nextDaySuffix(t.extraDays)}' : t.arrivalTime,
    );

/// "TAP · Prenotazione X7K2PQ · Posti 12A"
String transferDetails(Transfer t) => [
      ?t.carrier,
      if (t.bookingCode != null) l10n.transferBooking(t.bookingCode!),
      if (t.seats != null) l10n.transferSeatsValue(t.seats!),
    ].join(' · ');

/// Elenco degli spostamenti del viaggio, da cui si aggiungono e modificano.
Future<void> showTransfersSheet(BuildContext context, String tripId) =>
    showAdaptiveSheet<void>(context, maxWidth: 560, builder: (_) => _TransfersSheet(tripId: tripId));

class _TransfersSheet extends ConsumerWidget {
  const _TransfersSheet({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider(tripId)).value;
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    if (trip == null) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    final canEdit = trip.role.canEdit;

    final list = ListView(
      shrinkWrap: !compact,
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 0, compact ? 16 : 24, 16),
      children: [
        Text(l10n.transfersIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
        const SizedBox(height: 12),
        if (trip.transfers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: InfoChip(icon: Icons.flight_outlined, label: l10n.transfersNone, wrap: true),
          ),
        for (final t in trip.transfers) TransferTile(transfer: t, trip: trip, onTap: canEdit ? () => showTransferDialog(context, trip, transfer: t) : null),
      ],
    );

    final add = canEdit
        ? Padding(
            padding: EdgeInsets.fromLTRB(16, 8, compact ? 16 : 24, 16),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('transfer-add'),
                onPressed: () => showTransferDialog(context, trip),
                icon: const Icon(Icons.add),
                label: Text(l10n.transfersAdd),
              ),
            ),
          )
        : const SizedBox(height: 16);

    final title = Text(l10n.tripMenuTransfers);
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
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
              IconButton(tooltip: l10n.commonClose, onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: list),
        add,
      ],
    );
  }
}

class TransferTile extends StatelessWidget {
  const TransferTile({super.key, required this.transfer, required this.trip, this.onTap, this.dense = false});

  final Transfer transfer;
  final Trip trip;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final details = transferDetails(transfer);
    final travellers = [for (final m in trip.members) if (transfer.passengerIds.contains(m.userId)) m.displayName];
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
              TransferMarker(kind: transfer.kind, size: dense ? 28 : 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(transfer.title, style: dense ? textTheme.titleSmall : textTheme.titleMedium),
                    Text(l10n.transferRoute(transfer.from.name, transfer.to.name), style: dense ? muted : textTheme.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(transferWhen(transfer), style: muted),
                    if (!dense && details.isNotEmpty) Text(details, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                    if (!dense && travellers.isNotEmpty) Text(l10n.transferTravellers(travellers.join(', ')), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                  ],
                ),
              ),
              if (onTap != null && !dense) Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.chevron_right, color: AppColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Segnaposto degli spostamenti, con il mezzo: uguale in elenco, programma e "Oggi".
class TransferMarker extends StatelessWidget {
  const TransferMarker({super.key, required this.kind, this.size = 28});

  final TransferKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.inkFill,
          borderRadius: BorderRadius.circular(size / 2),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Icon(kind.icon, size: size * 0.55, color: Colors.white),
      );
}

/// Aggiunge o modifica uno spostamento.
Future<void> showTransferDialog(BuildContext context, Trip trip, {Transfer? transfer}) =>
    showDialog<void>(context: context, builder: (_) => _TransferDialog(trip: trip, transfer: transfer));

class _TransferDialog extends ConsumerStatefulWidget {
  const _TransferDialog({required this.trip, this.transfer});

  final Trip trip;
  final Transfer? transfer;

  @override
  ConsumerState<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends ConsumerState<_TransferDialog> {
  int? _baseVersion;
  late TransferKind _kind = widget.transfer?.kind ?? TransferKind.flight;
  late TransferPoint? _from = widget.transfer?.from;
  late TransferPoint? _to = widget.transfer?.to;
  late DateTime _departureDate = widget.transfer?.departureDate ?? widget.trip.startDate;
  late String _departureTime = widget.transfer?.departureTime ?? '09:00';
  late DateTime _arrivalDate = widget.transfer?.arrivalDate ?? widget.trip.startDate;
  late String _arrivalTime = widget.transfer?.arrivalTime ?? '11:00';
  late final _carrier = TextEditingController(text: widget.transfer?.carrier);
  late final _number = TextEditingController(text: widget.transfer?.number);
  late final _bookingCode = TextEditingController(text: widget.transfer?.bookingCode);
  late final _seats = TextEditingController(text: widget.transfer?.seats);
  late final _notes = TextEditingController(text: widget.transfer?.notes);
  late final Set<String> _passengers = {...?widget.transfer?.passengerIds};
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _baseVersion = ref.read(tripControllerProvider(widget.trip.id).notifier).baseVersion;
  }

  @override
  void dispose() {
    for (final c in [_carrier, _number, _bookingCode, _seats, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Giorni possibili: dalla vigilia del viaggio al giorno dopo l'ultimo (es. il volo notturno di ritorno).
  List<DateTime> _days(int before, int after) {
    final t = widget.trip;
    return [
      for (var d = DateTime(t.startDate.year, t.startDate.month, t.startDate.day - before);
          !d.isAfter(DateTime(t.endDate.year, t.endDate.month, t.endDate.day + after));
          d = DateTime(d.year, d.month, d.day + 1))
        d,
    ];
  }

  Future<void> _pickPlace(bool from) async {
    final other = from ? _to : _from;
    final near = other ?? (() {
      final stop = widget.trip.days.expand((d) => d.stops).firstOrNull;
      return stop == null ? null : TransferPoint(name: stop.name, latitude: stop.latitude, longitude: stop.longitude);
    })();
    final place = await showPlacePicker(
      context,
      title: from ? l10n.transferWhereFrom : l10n.transferWhereTo,
      subtitle: l10n.transferPickPlaceHint,
      near: near == null ? null : (near.latitude, near.longitude),
    );
    if (place == null || !mounted) return;
    final point = TransferPoint(name: place.name, latitude: place.latitude, longitude: place.longitude, address: place.address);
    setState(() {
      if (from) {
        _from = point;
      } else {
        _to = point;
      }
      _error = null;
    });
  }

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (_from == null || _to == null) {
      setState(() => _error = l10n.transferPlacesRequired);
      return;
    }
    setState(() => _busy = true);
    final tripId = widget.trip.id;
    final draft = TransferDraft(
      kind: _kind,
      from: _from!,
      to: _to!,
      departureDate: _departureDate,
      departureTime: _departureTime,
      arrivalDate: _arrivalDate,
      arrivalTime: _arrivalTime,
      carrier: _text(_carrier),
      number: _text(_number),
      bookingCode: _text(_bookingCode),
      seats: _text(_seats),
      notes: _text(_notes),
      passengerIds: [for (final m in widget.trip.members) if (_passengers.contains(m.userId)) m.userId],
    );
    final controller = ref.read(tripControllerProvider(tripId).notifier);
    final error = await controller.mutate((r) => widget.transfer == null
        ? r.createTransfer(tripId, draft)
        : r.updateTransfer(tripId, widget.transfer!.id, draft, baseVersion: _baseVersion));
    if (!mounted) return;
    _baseVersion = controller.baseVersion;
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
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.deleteTransfer(widget.trip.id, widget.transfer!.id));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      showMessage(context, l10n.transferRemoved(widget.transfer!.title));
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  Widget _placeButton(bool from) {
    final textTheme = Theme.of(context).textTheme;
    final point = from ? _from : _to;
    return OutlinedButton(
      key: Key(from ? 'transfer-from' : 'transfer-to'),
      style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
      onPressed: _busy ? null : () => _pickPlace(from),
      child: Row(
        children: [
          Icon(from ? Icons.trip_origin : Icons.place_outlined, color: AppColors.water),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(from ? l10n.transferFrom : l10n.transferTo, style: textTheme.labelMedium?.copyWith(color: AppColors.muted)),
                Text(point?.name ?? l10n.transferPickPlace, style: textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                if (point?.address != null) Text(point!.address!, style: textTheme.bodySmall?.copyWith(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          Icon(Icons.search, color: AppColors.muted),
        ],
      ),
    );
  }

  Widget _dateField(String key, String label, DateTime value, List<DateTime> days, ValueChanged<DateTime> onChanged) {
    final options = days.contains(value) ? days : [value, ...days];
    return DropdownButtonFormField<DateTime>(
      key: Key(key),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final d in options) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
      onChanged: (d) => setState(() => onChanged(d!)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final arrivalDays = [for (final d in _days(1, 1)) if (!d.isBefore(_departureDate) && daysBetween(_departureDate, d) <= 3) d];
    // Sul telefono i campi a coppie vanno uno sotto l'altro: affiancati, orari e nomi si spezzano.
    final narrow = MediaQuery.sizeOf(context).width < 480;
    Widget pair(Widget a, Widget b, {int flexA = 1, int flexB = 1}) => narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 12), b])
        : Row(children: [Expanded(flex: flexA, child: a), const SizedBox(width: 12), Expanded(flex: flexB, child: b)]);

    return AlertDialog(
      title: Text(widget.transfer == null ? l10n.transferNew : l10n.transferEdit),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<TransferKind>(
                key: const Key('transfer-kind'),
                showSelectedIcon: false,
                segments: [
                  for (final k in TransferKind.values) ButtonSegment(value: k, icon: Icon(k.icon), tooltip: k.label),
                ],
                selected: {_kind},
                onSelectionChanged: _busy ? null : (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 4),
              Text(_kind.label, textAlign: TextAlign.center, style: textTheme.labelLarge?.copyWith(color: AppColors.water)),
              const SizedBox(height: 12),
              _placeButton(true),
              const SizedBox(height: 8),
              _placeButton(false),
              const SizedBox(height: 16),
              pair(
                _dateField('transfer-departure-date', l10n.transferDepartureDay, _departureDate, _days(1, 0), (d) {
                  _departureDate = d;
                  // L'arrivo segue la partenza.
                  if (_arrivalDate.isBefore(d) || daysBetween(d, _arrivalDate) > 3) _arrivalDate = d;
                }),
                TimeField(
                  key: const Key('transfer-departure-time'),
                  label: l10n.transferDepartureTime,
                  value: _departureTime,
                  onPick: () async {
                    final picked = await pickTime(context, _departureTime, l10n.transferDepartureTime);
                    if (picked != null) setState(() => _departureTime = formatTime(picked));
                  },
                ),
                flexA: 3,
                flexB: 2,
              ),
              const SizedBox(height: 12),
              pair(
                _dateField('transfer-arrival-date-${Fmt.isoDate(_departureDate)}', l10n.transferArrivalDay, _arrivalDate, arrivalDays, (d) => _arrivalDate = d),
                TimeField(
                  key: const Key('transfer-arrival-time'),
                  label: l10n.transferArrivalTime,
                  value: _arrivalTime,
                  onPick: () async {
                    final picked = await pickTime(context, _arrivalTime, l10n.transferArrivalTime);
                    if (picked != null) setState(() => _arrivalTime = formatTime(picked));
                  },
                ),
                flexA: 3,
                flexB: 2,
              ),
              const SizedBox(height: 6),
              Text(l10n.transferLocalTimes, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 16),
              pair(
                TextField(controller: _carrier, decoration: InputDecoration(labelText: l10n.transferCarrier)),
                TextField(key: const Key('transfer-number'), controller: _number, decoration: InputDecoration(labelText: l10n.transferNumber)),
              ),
              const SizedBox(height: 12),
              pair(
                TextField(
                  key: const Key('transfer-booking'),
                  controller: _bookingCode,
                  decoration: InputDecoration(labelText: l10n.transferBookingCode),
                  textCapitalization: TextCapitalization.characters,
                ),
                TextField(controller: _seats, decoration: InputDecoration(labelText: l10n.transferSeats)),
              ),
              if (widget.trip.members.length > 1) ...[
                const SizedBox(height: 16),
                Text(l10n.transferPassengers, style: textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final m in widget.trip.members)
                      FilterChip(
                        label: Text(m.displayName),
                        selected: _passengers.contains(m.userId),
                        onSelected: _busy ? null : (on) => setState(() => on ? _passengers.add(m.userId) : _passengers.remove(m.userId)),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(l10n.transferPassengersHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
              ],
              const SizedBox(height: 16),
              TextField(controller: _notes, decoration: InputDecoration(labelText: l10n.transferNotes), maxLines: 2),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (widget.transfer != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: _busy ? null : _delete,
            child: Text(l10n.commonDelete),
          ),
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('transfer-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
