import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../core/offline/offline_store.dart';
import '../../core/theme/app_theme.dart';

/// Uscendo o cambiando server si cancellano i dati sul dispositivo: se ci sono modifiche fatte offline o foto
/// (scontrini, album) non ancora inviate, si chiede conferma. Con [ofAnyone] contano anche quelle di chi non è dentro
/// (sessione scaduta). Vero se si può procedere.
Future<bool> confirmLosingPending(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String Function(int count) message,
  required String action,
  bool ofAnyone = false,
}) async {
  final store = ref.read(offlineStoreProvider);
  final owner = store.owner;
  final waiting = ofAnyone ? await store.waitingOfAnyone() : (owner == null ? 0 : await store.waitingOf(owner));
  if (waiting == 0) return true;
  if (!context.mounted) return false;
  return confirmLoss(context, title: title, message: message(waiting), action: action);
}

Future<bool> confirmLoss(BuildContext context, {required String title, required String message, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorFill),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
