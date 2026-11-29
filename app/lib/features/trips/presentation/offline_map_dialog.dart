import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/formatting.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../application/offline_map.dart';
import '../data/trip_models.dart';

Future<void> showOfflineMapDialog(BuildContext context, Trip trip) =>
    showDialog<void>(context: context, builder: (_) => _OfflineMapDialog(trip: trip));

class _OfflineMapDialog extends ConsumerStatefulWidget {
  const _OfflineMapDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_OfflineMapDialog> createState() => _OfflineMapDialogState();
}

class _OfflineMapDialogState extends ConsumerState<_OfflineMapDialog> {
  late final _points = tripMapPoints(widget.trip);

  OfflineMapController get _controller => ref.read(offlineMapProvider(widget.trip.id).notifier);

  @override
  void initState() {
    super.initState();
    if (_points.isNotEmpty) _controller.estimate(_points);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(offlineMapProvider(widget.trip.id));
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);
    final area = state.area;
    final stale = area != null && !area.covers(_points);

    Widget note(IconData icon, String text, Color color) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: textTheme.bodyMedium)),
            ],
          ),
        );

    final List<Widget> body;
    final List<Widget> actions;
    if (state.loading) {
      body = [const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))];
      actions = [];
    } else if (state.downloading) {
      final total = state.total;
      body = [
        Text(total == null ? 'Preparazione dello scaricamento…' : 'Scaricamento della mappa', style: textTheme.titleSmall),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: total == null || total == 0 ? null : state.downloaded! / total),
        const SizedBox(height: 8),
        if (total != null) Text('${Fmt.fileSize(state.downloaded!)} di ${Fmt.fileSize(total)}', style: muted),
        const SizedBox(height: 12),
        Text('Puoi chiudere questa finestra: lo scaricamento continua.', style: muted),
      ];
      actions = [
        TextButton(onPressed: _controller.cancel, child: const Text('Annulla scaricamento')),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Chiudi')),
      ];
    } else if (area != null) {
      final at = area.downloadedAt;
      body = [
        Row(
          children: [
            const Icon(Icons.offline_pin_outlined, color: AppColors.water),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Scaricata ${Fmt.shortDate(at)} alle ${Fmt.clock(at.hour * 60 + at.minute)}', style: textTheme.titleSmall),
                  Text('${Fmt.fileSize(area.bytes)} sul dispositivo', style: muted),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (stale)
          note(Icons.update, 'Hai aggiunto luoghi dopo lo scaricamento: aggiorna la mappa per vederli anche senza rete.', AppColors.trail)
        else
          Text('Tappe, alloggi e le vie intorno si vedono anche senza rete; il resto della zona con meno dettagli.', style: muted),
      ];
      actions = [
        TextButton(onPressed: _controller.delete, child: const Text('Elimina')),
        if (stale)
          FilledButton(onPressed: offline ? null : () => _controller.download(_points), child: const Text('Aggiorna'))
        else ...[
          OutlinedButton(onPressed: offline ? null : () => _controller.download(_points), child: const Text('Aggiorna')),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Chiudi')),
        ],
      ];
    } else {
      final estimate = state.estimate;
      body = [
        Text(
          'Scarica sul telefono la mappa dei luoghi del viaggio, per consultarla anche senza rete: le vie intorno a '
          'tappe e alloggi e, con meno dettagli, il resto della zona.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (_points.isEmpty)
          Text('Aggiungi tappe o alloggi per scaricare la mappa della loro zona.', style: muted)
        else if (offline && estimate == null)
          Text('Serve la connessione per scaricare la mappa.', style: muted)
        else if (estimate == null)
          Text('Calcolo della dimensione…', style: muted)
        else
          Text('Occupa circa ${Fmt.fileSize(estimate)}.', style: muted),
      ];
      actions = [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Chiudi')),
        FilledButton.icon(
          onPressed: _points.isEmpty || offline ? null : () => _controller.download(_points),
          icon: const Icon(Icons.download, size: 20),
          label: const Text('Scarica'),
        ),
      ];
    }

    return AlertDialog(
      title: const Text('Mappa offline'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...body,
            if (state.error case final error?) ...[
              const SizedBox(height: 12),
              note(Icons.error_outline, error, Theme.of(context).colorScheme.error),
            ],
          ],
        ),
      ),
      actions: actions,
    );
  }
}
