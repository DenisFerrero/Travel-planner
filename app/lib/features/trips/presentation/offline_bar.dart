import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/offline_sync.dart';

/// Barra in cima all'app quando si è offline o ci sono modifiche fatte offline da inviare.
/// Mostra anche l'esito dell'invio al ritorno della rete.
class OfflineBar extends ConsumerWidget {
  const OfflineBar({super.key});

  static String changes(int n, {bool compact = false}) =>
      compact ? '$n da inviare' : (n == 1 ? '1 modifica da inviare' : '$n modifiche da inviare');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectivityProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? const [];
    ref.watch(offlineSyncProvider);
    ref.listen(offlineSyncProvider, (_, report) {
      if (report != null) _showReport(context, report);
    });

    final offline = status == NetworkStatus.offline;
    if (!offline && pending.isEmpty) return const SizedBox.shrink();

    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white);
    final message = offline
        ? (compact ? 'Sei offline' : 'Sei offline. Stai usando i dati salvati sul dispositivo; le modifiche ai dettagli di tappe e giornate partono al ritorno della rete.')
        : (compact ? 'Invio delle modifiche…' : 'Invio delle modifiche fatte offline…');
    return Material(
      color: AppColors.ink,
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 8, compact ? 8 : 16, 8),
        child: Row(
          children: [
            Icon(offline ? Icons.cloud_off_outlined : Icons.cloud_upload_outlined, size: 20, color: AppColors.trail),
            const SizedBox(width: 12),
            Expanded(child: Text(message, style: textStyle, maxLines: 2, overflow: TextOverflow.ellipsis)),
            if (pending.isNotEmpty)
              Tooltip(
                message: pending.map((c) => c.label).join('\n'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(changes(pending.length, compact: compact),
                      key: const Key('pending-changes'), style: textStyle?.copyWith(color: AppColors.trail, fontWeight: FontWeight.w700)),
                ),
              ),
            if (offline)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () async {
                  if (!await ref.read(connectivityProvider.notifier).checkNow() && context.mounted) {
                    showMessage(context, 'Il server non è ancora raggiungibile.');
                  }
                },
                child: const Text('Riprova'),
              ),
          ],
        ),
      ),
    );
  }

  static void _showReport(BuildContext context, SyncReport report) {
    if (report.rejected.isEmpty) {
      showMessage(context, report.sent == 1 ? 'Inviata la modifica fatta offline' : 'Inviate ${report.sent} modifiche fatte offline');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(report.rejected.length == 1 ? 'Una modifica fatta offline non è stata applicata' : '${report.rejected.length} modifiche fatte offline non sono state applicate'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.sent > 0) ...[
                Text(report.sent == 1 ? 'Un’altra è stata inviata.' : 'Le altre ${report.sent} sono state inviate.'),
                const SizedBox(height: 12),
              ],
              for (final (label, reason) in report.rejected)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: Theme.of(context).textTheme.titleSmall),
                      Text(reason, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
              const Text('Il viaggio mostra ora i dati aggiornati: puoi rifare le modifiche se servono ancora.'),
            ],
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ho capito'))],
      ),
    );
  }
}
