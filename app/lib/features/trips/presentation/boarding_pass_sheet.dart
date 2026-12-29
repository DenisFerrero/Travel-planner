import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/ids.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/offline_sync.dart';
import '../application/trip_controller.dart';
import '../data/airports.dart';
import '../data/boarding_pass.dart';
import '../data/trip_models.dart';
import 'add_stop_sheet.dart';
import 'diary_widgets.dart';
import 'documents_view.dart';
import 'journey_widgets.dart';
import 'ticket_times_fields.dart';

/// Legge la carta d'imbarco [file] e apre il foglio con i dati da controllare. Restituisce il messaggio da mostrare se
/// il file non è una carta d'imbarco leggibile, altrimenti null (anche se poi la persona annulla). [attach]: spunta che
/// aggiunge il file ai documenti già accesa. [onSaved]: spostamento in cui è finita la tratta.
Future<String?> showBoardingPassSheet(BuildContext context, Trip trip, PickedFile file, {bool attach = false, ValueChanged<String>? onSaved}) async {
  final airports = await ProviderScope.containerOf(context, listen: false).read(airportsProvider.future);
  final List<BoardingPassLeg> legs;
  try {
    legs = readBoardingPass(file.bytes, airports, near: trip.startDate);
  } on BoardingPassException catch (e) {
    return switch (e.error) { BoardingPassError.unreadable => l10n.passUnreadable, BoardingPassError.notBoardingPass => l10n.passNotBoarding };
  }
  if (!context.mounted) return null;
  final saved = await showAdaptiveSheet<({String journeyId, bool attached})>(context, builder: (_) => _BoardingPassSheet(trip: trip, file: file, legs: legs, attach: attach));
  if (saved != null) {
    if (context.mounted) showMessage(context, saved.attached ? l10n.passSavedAttached : l10n.passSaved);
    onSaved?.call(saved.journeyId);
  }
  return null;
}

class _BoardingPassSheet extends ConsumerStatefulWidget {
  const _BoardingPassSheet({required this.trip, required this.file, required this.legs, required this.attach});

  final Trip trip;
  final PickedFile file;
  final List<BoardingPassLeg> legs;
  final bool attach;

  @override
  ConsumerState<_BoardingPassSheet> createState() => _BoardingPassSheetState();
}

class _BoardingPassSheetState extends ConsumerState<_BoardingPassSheet> {
  static const _new = 'new';

  late final List<TicketTimesController> _times = [
    for (final leg in widget.legs)
      TicketTimesController(leg.departureDate ?? widget.trip.startDate)
        ..departureTime = leg.departureTime
        ..arrivalDate = leg.arrivalDate ?? leg.departureDate ?? widget.trip.startDate
        ..arrivalTime = leg.arrivalTime
        ..number.text = leg.number ?? ''
        ..addListener(_changed),
  ];
  late final List<JourneyPoint?> _from = [for (final leg in widget.legs) leg.from];
  late final List<JourneyPoint?> _to = [for (final leg in widget.legs) leg.to];

  /// `new`, `leg:<id>` (biglietto da completare) o `journey:<id>` (spostamento a cui aggiungere le tratte).
  late String _target = _new;
  late bool _attach = widget.attach;
  late final _base = EditBase(ref, widget.trip.id, version: widget.trip.version);
  final _journeyId = newId();
  var _replace = false;
  var _busy = false;

  /// Tratte già aggiunte a uno spostamento: riprovando dopo un errore si riparte dalla seguente.
  var _added = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.legs.length == 1) {
      final match = matchingTicket(widget.trip.journeys.expand((j) => j.legs), widget.legs.single);
      if (match != null) _target = 'leg:${match.id}';
    }
  }

  void _changed() {
    if (mounted) setState(() => _error = null);
  }

  @override
  void dispose() {
    for (final t in _times) {
      t.dispose();
    }
    super.dispose();
  }

  JourneyLeg? get _existing => _target.startsWith('leg:') ? widget.trip.journeyLeg(_target.substring(4))?.$2 : null;

  JourneyLegDraft _draft(int i, {JourneyPoint? from, JourneyPoint? to}) {
    final leg = widget.legs[i], c = _times[i], times = c.times;
    return JourneyLegDraft(
      kind: leg.kind,
      from: from ?? _from[i]!,
      to: to ?? _to[i]!,
      departureDate: times?.departureDate,
      departureTime: times?.departureTime,
      arrivalDate: times?.arrivalDate,
      arrivalTime: times?.arrivalTime,
      carrier: leg.carrier,
      number: c.numberText,
      bookingCode: leg.bookingCode,
      seats: leg.seats,
      terminal: leg.terminal,
      // Se il biglietto nel viaggio ha già gli orari restano quelli: la nota non serve.
      notes: times == null && c.departureTime != null && _existing?.departureTime == null ? l10n.passDepartureNote(Fmt.shortDate(c.departureDate), c.departureTime!) : null,
    );
  }

  /// Dove inserire la tratta tra quelle dello spostamento: prima del primo biglietto che parte dopo; null = in fondo.
  int? _position(Journey journey, JourneyLegDraft draft) {
    if (draft.departureDate == null) return null;
    final at = (draft.departureDate!, draft.departureTime ?? '');
    final i = journey.legs.indexWhere((l) =>
        l.isTicketed && l.departureDate != null && (l.departureDate!.isAfter(at.$1) || (l.departureDate == at.$1 && (l.departureTime ?? '').compareTo(at.$2) > 0)));
    return i < 0 ? null : i;
  }

  Future<void> _save() async {
    final existing = _existing;
    final problem = existing == null && (_from.contains(null) || _to.contains(null))
        ? l10n.transferPlacesRequired
        : _times.any((t) => t.departureTime == null && t.arrivalTime != null)
            ? l10n.passDepartureRequired
            : null;
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _busy = true;
      _error = null;
    });

    final trip = widget.trip;
    final controller = ref.read(tripControllerProvider(trip.id).notifier);
    Journey? journeyNow(String id) => ref.read(tripControllerProvider(trip.id)).value?.journey(id);
    String? error;
    String journeyId;
    String? legId;
    if (existing != null) {
      journeyId = trip.journeyLeg(existing.id)!.$1.id;
      legId = existing.id;
      final draft = completeTicket(existing, _draft(0, from: existing.from, to: existing.to), replace: _replace).draft;
      error = await _base.mutate((r, baseVersion) => r.updateJourneyLeg(trip.id, journeyId, existing.id, draft, baseVersion: baseVersion));
    } else if (_target == _new) {
      journeyId = _journeyId;
      final date = _times.first.departureDate;
      error = await controller.mutate((r) => r.createJourney(trip.id, id: journeyId, date: date, legs: [for (var i = 0; i < widget.legs.length; i++) _draft(i)]));
      legId = journeyNow(journeyId)?.legs.firstOrNull?.id;
    } else {
      journeyId = _target.substring('journey:'.length);
      final before = {...?trip.journey(journeyId)?.legs.map((l) => l.id)};
      while (error == null && _added < widget.legs.length) {
        final draft = _draft(_added);
        final current = journeyNow(journeyId) ?? trip.journey(journeyId)!;
        error = await controller.mutate((r) => r.addJourneyLeg(trip.id, journeyId, draft, position: _position(current, draft)));
        if (error == null) _added++;
      }
      legId = journeyNow(journeyId)?.legs.where((l) => !before.contains(l.id)).firstOrNull?.id;
    }
    if (!mounted) return;
    if (error != null) {
      return setState(() {
        _busy = false;
        _error = error;
      });
    }
    if (_attach) {
      // Dalla coda, come le altre foto e i file: parte subito, o al ritorno della rete.
      await ref.read(offlineStoreProvider).enqueueUpload(tripId: trip.id, fileName: _fileName, bytes: widget.file.bytes, links: {'journeyLegId': ?legId});
      unawaited(ref.read(offlineSyncProvider.notifier).flush());
    }
    if (mounted) Navigator.of(context).pop((journeyId: journeyId, attached: _attach));
  }

  /// Alcune app la condividono senza estensione, o con una sbagliata: il server guarda quella.
  String get _fileName => widget.file.name.toLowerCase().endsWith('.pkpass') ? widget.file.name : '${widget.file.name}.pkpass';

  Future<void> _pick(int i, bool from) async {
    final other = from ? _to[i] : _from[i];
    final place = await showPlacePicker(
      context,
      title: from ? l10n.transferWhereFrom : l10n.transferWhereTo,
      near: other?.latitude == null ? null : (other!.latitude!, other.longitude!),
    );
    if (place == null || !mounted) return;
    setState(() {
      (from ? _from : _to)[i] = JourneyPoint(name: place.name, latitude: place.latitude, longitude: place.longitude, address: place.address);
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Tiene vivo il viaggio finché il foglio è aperto (anche arrivando da un'altra app, senza la sua schermata).
    ref.watch(tripControllerProvider(widget.trip.id));
    final trip = widget.trip;
    final texts = JourneyTexts(trip, currentUserId(ref));
    final existing = _existing;
    final conflicts = existing == null ? 0 : completeTicket(existing, _draft(0, from: existing.from, to: existing.to)).conflicts;

    return Scaffold(
      key: const Key('boarding-pass-sheet'),
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        automaticallyImplyLeading: false,
        title: Text(l10n.passTitle),
        actions: [IconButton(tooltip: l10n.commonClose, onPressed: _busy ? null : () => Navigator.of(context).pop(), icon: const Icon(Icons.close))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          for (final (i, leg) in widget.legs.indexed) ...[
            if (i > 0) const SizedBox(height: 28),
            _PassHeader(leg: leg, from: _from[i], to: _to[i]),
            if (existing == null)
              for (final from in [true, false])
                if ((from ? leg.from : leg.to) == null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: Key('pass-${from ? 'from' : 'to'}-$i'),
                    style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
                    onPressed: _busy ? null : () => _pick(i, from),
                    icon: Icon(from ? Icons.trip_origin : Icons.place_outlined),
                    label: Text('${from ? l10n.transferFrom : l10n.transferTo}: ${(from ? _from : _to)[i]?.name ?? l10n.transferPickPlace}'),
                  ),
                ],
            const SizedBox(height: 20),
            TicketTimesFields(trip: trip, controller: _times[i], keyPrefix: 'pass-$i', enabled: !_busy, hint: _hint(i)),
            if (_outside(_times[i].departureDate)) ...[
              const SizedBox(height: 8),
              InfoChip(icon: Icons.event_busy_outlined, label: l10n.passOutsideTrip(Fmt.shortDate(_times[i].departureDate)), color: AppColors.attention, wrap: true),
            ],
            if (leg.departureUncertain && _times[i].departureTime == leg.departureTime) ...[
              const SizedBox(height: 8),
              InfoChip(icon: Icons.schedule, label: l10n.passDepartureUncertain, color: AppColors.attention, wrap: true),
            ],
          ],
          const SizedBox(height: 24),
          DropdownButtonFormField<String>(
            key: const Key('pass-target'),
            initialValue: _target,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.passDestination),
            items: [
              DropdownMenuItem(value: _new, child: Text(l10n.passNewJourney)),
              if (widget.legs.length == 1)
                for (final j in trip.journeys)
                  for (final l in j.legs)
                    if (l.kind == widget.legs.single.kind)
                      DropdownMenuItem(value: 'leg:${l.id}', child: Text(l10n.passComplete('${l.title}, ${texts.route(l)}'), overflow: TextOverflow.ellipsis)),
              for (final j in trip.journeys)
                DropdownMenuItem(value: 'journey:${j.id}', child: Text(l10n.passAddTo(texts.title(j)), overflow: TextOverflow.ellipsis)),
            ],
            // Dopo un salvataggio riuscito solo in parte la destinazione non cambia più.
            onChanged: _busy || _added > 0 ? null : (v) => setState(() => _target = v ?? _new),
          ),
          if (conflicts > 0) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('pass-replace'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.passReplace),
              subtitle: Text(l10n.passReplaceHint(conflicts)),
              value: _replace,
              onChanged: _busy ? null : (v) => setState(() => _replace = v),
            ),
          ],
          const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('pass-attach'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.passAttach),
            subtitle: Text(l10n.passAttachHint),
            value: _attach,
            onChanged: _busy ? null : (v) => setState(() => _attach = v),
          ),
          if (_error != null) ...[const SizedBox(height: 12), VisibleError(_error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
              const SizedBox(width: 12),
              FilledButton(key: const Key('pass-save'), onPressed: _busy ? null : _save, child: Text(l10n.commonSave)),
            ],
          ),
        ),
      ),
    );
  }

  bool _outside(DateTime date) => daysBetween(widget.trip.startDate, date) < -1 || date.isAfter(widget.trip.endDate);

  /// Cosa manca, in parole; con gli orari completi basta ricordare che sono locali.
  String _hint(int i) {
    final c = _times[i];
    if (c.times != null) return l10n.transferLocalTimes;
    if (c.departureTime == null) return l10n.passTimesMissing;
    return _existing?.departureTime == null ? l10n.passArrivalMissing : l10n.passArrivalKept;
  }
}

/// Dati letti dalla carta: codici degli aeroporti, luoghi, volo, prenotazione, posto e terminal.
class _PassHeader extends StatelessWidget {
  const _PassHeader({required this.leg, required this.from, required this.to});

  final BoardingPassLeg leg;
  final JourneyPoint? from;
  final JourneyPoint? to;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: AppColors.muted);
    Widget end(String? code, JourneyPoint? point, CrossAxisAlignment alignment) => Expanded(
          child: Column(
            crossAxisAlignment: alignment,
            children: [
              if (code != null) Text(code, style: textTheme.headlineMedium),
              if (point != null)
                Text(
                  // Il codice è già scritto sopra.
                  code == null ? point.name : point.name.replaceFirst(' ($code)', ''),
                  style: code == null ? textTheme.titleMedium : muted,
                  textAlign: alignment == CrossAxisAlignment.end ? TextAlign.end : null,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        );
    final details = [
      ?leg.carrier,
      if (leg.bookingCode != null) l10n.transferBooking(leg.bookingCode!),
      if (leg.seats != null) l10n.transferSeatsValue(leg.seats!),
      if (leg.terminal != null) l10n.legTerminalValue(leg.terminal!),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              end(leg.fromCode, from, CrossAxisAlignment.start),
              Padding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 0), child: Icon(leg.kind.icon, color: AppColors.water, semanticLabel: leg.kind.label)),
              end(leg.toCode, to, CrossAxisAlignment.end),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 16, runSpacing: 4, children: [for (final d in details) Text(d, style: textTheme.bodyMedium)]),
          ],
        ],
      ),
    );
  }
}
