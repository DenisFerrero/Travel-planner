import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../../core/offline/connectivity.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../server/pending_changes_dialog.dart';
import '../application/offline_sync.dart';

/// Che cosa aspetta di partire e perché, con la possibilità di rinunciare a una voce sola: senza, una modifica che il
/// server non riesce a salvare resterebbe in coda per sempre.
class PendingQueueDialog extends ConsumerWidget {
  const PendingQueueDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingChangesProvider).value ?? const [];
    final uploads = ref.watch(pendingUploadsProvider).value ?? const [];
    final problems = ref.watch(queueProblemsProvider);
    final sync = ref.read(offlineSyncProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    Widget row(Key key, IconData icon, String label, String? problem, Future<void> Function() discard) => ListTile(
          key: key,
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, color: AppColors.water),
          title: Text(label, style: textTheme.bodyLarge),
          subtitle: problem == null ? null : Text(problem, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
          trailing: IconButton(
            tooltip: l10n.offlineDiscard,
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirmLoss(context, title: l10n.offlineDiscardTitle, message: l10n.offlineDiscardMessage(label), action: l10n.offlineDiscard)) await discard();
            },
          ),
        );

    return AlertDialog(
      title: Text(l10n.offlineQueueTitle),
      content: SizedBox(
        width: 480,
        child: pending.isEmpty && uploads.isEmpty
            ? Text(l10n.offlineQueueEmpty)
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in pending)
                      row(ValueKey('queue-change-${c.id}'), Icons.edit_outlined, c.label, problems.changes[c.id], () => sync.discard(c)),
                    for (final u in uploads)
                      row(ValueKey('queue-upload-${u.id}'), Icons.attach_file, OfflineBar.uploadLabel(u), problems.uploads[u.id], () => sync.discardUpload(u)),
                  ],
                ),
              ),
      ),
      actions: [
        if (ref.watch(connectivityProvider) == NetworkStatus.online && (pending.isNotEmpty || uploads.isNotEmpty))
          TextButton(onPressed: sync.flush, child: Text(l10n.photosSendNow)),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonGotIt)),
      ],
    );
  }
}

/// Barra in cima all'app quando si è offline o ci sono modifiche fatte offline da inviare.
/// Mostra anche l'esito dell'invio al ritorno della rete.
class OfflineBar extends ConsumerWidget {
  const OfflineBar({super.key});

  static String changes(int n, {bool compact = false}) =>
      compact ? l10n.offlineToSendShort(n) : l10n.offlineToSend(n);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(connectivityProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? const [];
    final uploads = ref.watch(pendingUploadsProvider).value ?? const [];
    final problems = ref.watch(queueProblemsProvider);
    ref.watch(offlineSyncProvider);
    ref.listen(offlineSyncProvider, (_, report) {
      if (report != null) _showReport(context, report);
    });

    final offline = status == NetworkStatus.offline;
    // Un file che parte subito non merita la barra: solo se il server lo ha fatto aspettare.
    final stuck = pending.any((c) => problems.changes.containsKey(c.id)) || uploads.any((u) => problems.uploads.containsKey(u.id));
    if (!offline && pending.isEmpty && !stuck) return const SizedBox.shrink();
    final waiting = pending.length + (offline || stuck ? uploads.length : 0);

    final compact = MediaQuery.sizeOf(context).width < Breakpoints.medium;
    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white);
    final message = offline
        ? (compact ? l10n.offlineBarShort : l10n.offlineBar)
        : stuck
            ? (compact ? l10n.offlineStuckShort : l10n.offlineStuck)
            : (compact ? l10n.offlineSendingShort : l10n.offlineSending);
    return Material(
      color: AppColors.inkFill,
      child: Padding(
        padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 8, compact ? 8 : 16, 8),
        child: Row(
          children: [
            Icon(offline ? Icons.cloud_off_outlined : Icons.cloud_upload_outlined, size: 20, color: AppColors.trail),
            const SizedBox(width: 12),
            Expanded(child: Text(message, style: textStyle, maxLines: 2, overflow: TextOverflow.ellipsis)),
            if (waiting > 0)
              Tooltip(
                message: [for (final c in pending) c.label, for (final u in uploads) uploadLabel(u)].join('\n'),
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.trail, padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const PendingQueueDialog()),
                  child: Text(changes(waiting, compact: compact),
                      key: const Key('pending-changes'), style: textStyle?.copyWith(color: AppColors.trail, fontWeight: FontWeight.w700)),
                ),
              ),
            if (offline)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: () async {
                  if (!await ref.read(connectivityProvider.notifier).checkNow() && context.mounted) {
                    showMessage(context, l10n.offlineServerUnreachable);
                  }
                },
                child: Text(l10n.commonRetry),
              ),
          ],
        ),
      ),
    );
  }

  static String uploadLabel(PendingUpload u) =>
      u.kind == PendingUpload.photo ? l10n.photoUploadLabel(u.fileName) : l10n.receiptUploadLabel(u.fileName);

  static void _showReport(BuildContext context, SyncReport report) {
    if (report.rejected.isEmpty) {
      showMessage(context, l10n.offlineSent(report.sent));
      return;
    }
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.offlineRejectedTitle(report.rejected.length)),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.sent > 0) ...[
                Text(l10n.offlineOthersSent(report.sent)),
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
              Text(l10n.offlineRejectedHint),
            ],
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonGotIt))],
      ),
    );
  }
}
