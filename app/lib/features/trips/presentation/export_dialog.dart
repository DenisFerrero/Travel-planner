import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../home/calendar_feed_dialog.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'documents_view.dart';

Future<void> showExportDialog(BuildContext context, Trip trip) =>
    showDialog<void>(context: context, builder: (_) => _ExportDialog(trip: trip));

/// Esportazione del viaggio: il server prepara il file e l'app apre il link temporaneo nel browser
/// (o nell'app che gestisce quel tipo di file, es. il calendario su Android).
class _ExportDialog extends ConsumerStatefulWidget {
  const _ExportDialog({required this.trip});

  final Trip trip;

  @override
  ConsumerState<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<_ExportDialog> {
  String? _opening;

  Future<void> _export(String format) async {
    setState(() => _opening = format);
    try {
      final url = await ref.read(tripsRepositoryProvider).exportUrl(widget.trip.id, format);
      final opened = await ref.read(documentsPlatformProvider).open(url);
      if (!mounted) return;
      if (opened) {
        Navigator.of(context).pop();
      } else {
        showMessage(context, l10n.exportFailed);
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted);

    Widget option(String format, IconData icon, String title, String subtitle) => ListTile(
          contentPadding: EdgeInsets.zero,
          enabled: !offline && _opening == null,
          leading: Icon(icon, color: AppColors.water),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: _opening == format
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.open_in_new, size: 20),
          onTap: () => _export(format),
        );

    return AlertDialog(
      title: Text(l10n.exportTitle),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              option('pdf', Icons.picture_as_pdf_outlined, l10n.exportPdf, l10n.exportPdfHint),
              option('ics', Icons.event_outlined, l10n.exportCalendar, l10n.exportCalendarHint),
              option('gpx', Icons.route_outlined, l10n.exportGpx, l10n.exportGpxHint),
              // Tutti i viaggi, sempre aggiornati: si gestisce in una finestra a parte (anche dalla pagina Account).
              ListTile(
                contentPadding: EdgeInsets.zero,
                enabled: !offline && _opening == null,
                leading: Icon(Icons.event_repeat_outlined, color: AppColors.water),
                title: Text(l10n.calendarFeedTitle),
                subtitle: Text(l10n.calendarFeedExportHint),
                trailing: const Icon(Icons.chevron_right, size: 20),
                onTap: () {
                  // Il contesto di questa finestra sparisce con la chiusura: la nuova si apre da quello del Navigator.
                  final navigator = Navigator.of(context)..pop();
                  showCalendarFeedDialog(navigator.context);
                },
              ),
              const SizedBox(height: 8),
              Text(offline ? l10n.exportOffline : l10n.exportNote, style: muted),
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonClose))],
    );
  }
}
