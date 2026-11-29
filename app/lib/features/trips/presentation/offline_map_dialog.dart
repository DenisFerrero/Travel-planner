import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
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
        Text(total == null ? l10n.omPreparing : l10n.omDownloading, style: textTheme.titleSmall),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: total == null || total == 0 ? null : state.downloaded! / total),
        const SizedBox(height: 8),
        if (total != null) Text(l10n.omProgress(Fmt.fileSize(state.downloaded!), Fmt.fileSize(total)), style: muted),
        const SizedBox(height: 12),
        Text(l10n.omCanClose, style: muted),
      ];
      actions = [
        TextButton(onPressed: _controller.cancel, child: Text(l10n.omCancelDownload)),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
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
                  Text(l10n.omDownloadedAt(Fmt.shortDate(at), Fmt.clock(at.hour * 60 + at.minute)), style: textTheme.titleSmall),
                  Text(l10n.omOnDevice(Fmt.fileSize(area.bytes)), style: muted),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (stale)
          note(Icons.update, l10n.omStale, AppColors.trail)
        else
          Text(l10n.omCoverage, style: muted),
      ];
      actions = [
        TextButton(onPressed: _controller.delete, child: Text(l10n.commonDelete)),
        if (stale)
          FilledButton(onPressed: offline ? null : () => _controller.download(_points), child: Text(l10n.omUpdate))
        else ...[
          OutlinedButton(onPressed: offline ? null : () => _controller.download(_points), child: Text(l10n.omUpdate)),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
        ],
      ];
    } else {
      final estimate = state.estimate;
      body = [
        Text(
          l10n.omIntro,
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (_points.isEmpty)
          Text(l10n.omNoPlaces, style: muted)
        else if (offline && estimate == null)
          Text(l10n.omNeedsConnection, style: muted)
        else if (estimate == null)
          Text(l10n.omComputing, style: muted)
        else
          Text(l10n.omSize(Fmt.fileSize(estimate)), style: muted),
      ];
      actions = [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose)),
        FilledButton.icon(
          onPressed: _points.isEmpty || offline ? null : () => _controller.download(_points),
          icon: const Icon(Icons.download, size: 20),
          label: Text(l10n.omDownload),
        ),
      ];
    }

    return AlertDialog(
      title: Text(l10n.tripMenuOfflineMap),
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
