import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Proposta di ordine migliore per la giornata, da confrontare con quello attuale prima di applicarla.
Future<void> showOptimizeSheet(BuildContext context, {required String tripId, required String dayId}) =>
    showAdaptiveSheet<void>(context, maxWidth: 620, builder: (_) => _OptimizeSheet(tripId: tripId, dayId: dayId));

class _OptimizeSheet extends ConsumerStatefulWidget {
  const _OptimizeSheet({required this.tripId, required this.dayId});

  final String tripId;
  final String dayId;

  @override
  ConsumerState<_OptimizeSheet> createState() => _OptimizeSheetState();
}

class _OptimizeSheetState extends ConsumerState<_OptimizeSheet> {
  var _keepFirst = true;
  var _keepLast = false;
  var _busy = false;
  var _applying = false;
  OptimizationResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  Future<void> _compute() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(tripsRepositoryProvider).optimizeDay(widget.tripId, widget.dayId, keepFirst: _keepFirst, keepLast: _keepLast);
      if (mounted) setState(() => _result = result);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply(OptimizationResult result) async {
    setState(() => _applying = true);
    final error = await ref
        .read(tripControllerProvider(widget.tripId).notifier)
        .mutate((r) => r.reorderDay(widget.tripId, widget.dayId, [for (final s in result.proposed.stops) s.id]));
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _applying = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
    showMessage(context, 'Nuovo ordine applicato: orari e tratte sono stati ricalcolati.');
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.tripId)).value;
    final day = trip?.days.where((d) => d.id == widget.dayId).firstOrNull;
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final result = _result;
    if (day == null || day.stops.isEmpty) return const SizedBox(height: 200, child: Center(child: Text('Questa giornata non ha tappe.')));

    final content = ListView(
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 8 : 0, compact ? 16 : 24, 16),
      shrinkWrap: !compact,
      children: [
        Text(
          'L’ordine che riduce gli spostamenti ${day.defaultMode.phrase}, rispettando orari fissi e orari di apertura. '
          'Niente cambia finché non lo applichi.',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _keepFirst,
          title: Text('Parti da ${day.stops.first.name}'),
          onChanged: _busy ? null : (v) {
            setState(() => _keepFirst = v);
            _compute();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _keepLast,
          title: Text('Finisci a ${day.stops.last.name}'),
          onChanged: _busy ? null : (v) {
            setState(() => _keepLast = v);
            _compute();
          },
        ),
        const SizedBox(height: 8),
        if (_busy)
          const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error))
        else if (result != null) ...[
          _Verdict(result: result),
          const SizedBox(height: 16),
          Text(result.improved ? 'Ordine proposto' : 'Ordine attuale', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final (i, stop) in result.proposed.stops.indexed)
            _ProposedStopRow(index: i, stop: stop, previousIndex: result.current.stops.indexWhere((s) => s.id == stop.id)),
          if (result.source == 'estimate') ...[
            const SizedBox(height: 8),
            Text(
              'Tempi stimati sulla distanza in linea d’aria: il servizio dei percorsi non è disponibile.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
          ],
        ],
      ],
    );

    final actions = Padding(
      padding: EdgeInsets.fromLTRB(16, 8, compact ? 16 : 24, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(onPressed: _applying ? null : () => Navigator.of(context).pop(), child: Text(result?.improved ?? false ? 'Tieni l’ordine attuale' : 'Chiudi')),
          if (result?.improved ?? false) ...[
            const SizedBox(width: 8),
            FilledButton(onPressed: _busy || _applying ? null : () => _apply(result!), child: const Text('Applica')),
          ],
        ],
      ),
    );

    const title = Text('Ottimizza l’ordine');
    if (compact) {
      return Scaffold(
        appBar: AppBar(title: title, leading: IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close))),
        body: Column(children: [Expanded(child: content), SafeArea(top: false, child: actions)]),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 12, 4),
          child: Row(
            children: [
              Expanded(child: DefaultTextStyle(style: textTheme.titleLarge!, child: title)),
              IconButton(tooltip: 'Chiudi', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(child: content),
        actions,
      ],
    );
  }
}

/// Confronto tra ordine attuale e proposto sulle grandezze che contano.
class _Verdict extends StatelessWidget {
  const _Verdict({required this.result});

  final OptimizationResult result;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final c = result.current, p = result.proposed;
    if (!result.improved) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(6)),
        child: const InfoChip(icon: Icons.check_circle_outline, label: 'L’ordine attuale è già il migliore trovato.', color: AppColors.ink, wrap: true),
      );
    }
    final rows = <(String, String, String)>[
      ('In movimento', Fmt.duration(c.travelMinutes), Fmt.duration(p.travelMinutes)),
      ('Fine della giornata', Fmt.clock(c.endMinute), Fmt.clock(p.endMinute)),
      if (c.lateMinutes > 0 || p.lateMinutes > 0) ('Ritardo sugli orari fissi', Fmt.duration(c.lateMinutes), Fmt.duration(p.lateMinutes)),
      if (c.openingIssues > 0 || p.openingIssues > 0) ('Tappe fuori orario di apertura', '${c.openingIssues}', '${p.openingIssues}'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(color: const Color(0xFFFBE3B0), borderRadius: BorderRadius.circular(6)),
      child: Column(
        children: [
          for (final (label, before, after) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: textTheme.bodyMedium)),
                  Text(before, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted, decoration: TextDecoration.lineThrough)),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward, size: 16, color: AppColors.muted)),
                  Text(after, style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ProposedStopRow extends StatelessWidget {
  const _ProposedStopRow({required this.index, required this.stop, required this.previousIndex});

  final int index;
  final OptimizedStop stop;
  final int previousIndex;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final moved = previousIndex != index;
    final notes = [
      if (moved) 'prima era la ${previousIndex + 1}ª',
      if (stop.lateMinutes > 0) '${Fmt.duration(stop.lateMinutes)} di ritardo',
      if (stop.opening != null) 'fuori orario di apertura',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 48, child: Text(Fmt.clock(stop.arrivalMinute), style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: moved ? AppColors.trail : AppColors.ink, shape: BoxShape.circle),
            child: Text('${index + 1}', style: TextStyle(color: moved ? AppColors.ink : Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stop.name, style: textTheme.titleSmall),
                if (notes.isNotEmpty)
                  Text(notes.join(', '),
                      style: textTheme.bodySmall?.copyWith(color: stop.lateMinutes > 0 || stop.opening != null ? AppColors.error : AppColors.muted)),
              ],
            ),
          ),
          if (index > 0) Text('+${Fmt.duration(stop.travelMinutes)}', style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
        ],
      ),
    );
  }
}
