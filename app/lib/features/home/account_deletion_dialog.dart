import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatting.dart';
import '../../core/l10n.dart';
import '../../core/offline/connectivity.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/feedback.dart';
import '../trips/presentation/documents_view.dart';
import 'account_data_repository.dart';

/// "Esporta i miei dati": spiega cosa c'è nell'archivio e lo apre nel browser con un link temporaneo.
Future<void> showAccountExportDialog(BuildContext context, WidgetRef ref) async {
  final download = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.accountExportTitle),
      content: SizedBox(width: 480, child: Text(l10n.accountExportBody)),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(true),
          icon: const Icon(Icons.download_outlined, size: 18),
          label: Text(l10n.accountExportDownload),
        ),
      ],
    ),
  );
  if (download != true || !context.mounted) return;
  try {
    final url = await ref.read(accountDataRepositoryProvider).exportLink();
    final opened = await ref.read(documentsPlatformProvider).open(url);
    if (!opened && context.mounted) showMessage(context, l10n.exportFailed);
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.message);
  }
}

/// Eliminazione dell'account: il proprio ([userId] nullo) o, per l'amministratore, quello di un altro. Restituisce
/// true se l'account è stato eliminato.
Future<bool> showAccountDeletionDialog(BuildContext context, {String? userId}) async =>
    await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => _AccountDeletionDialog(userId: userId)) == true;

class _AccountDeletionDialog extends ConsumerStatefulWidget {
  const _AccountDeletionDialog({this.userId});

  final String? userId;

  @override
  ConsumerState<_AccountDeletionDialog> createState() => _AccountDeletionDialogState();
}

class _AccountDeletionDialogState extends ConsumerState<_AccountDeletionDialog> {
  AccountDeletionPreview? _preview;
  String? _error;
  bool _busy = false;
  bool _deletePhotos = false;
  final _owners = <String, String>{};
  final _confirmation = TextEditingController();

  bool get _self => widget.userId == null;

  AccountDataRepository get _repository => ref.read(accountDataRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final preview = await _repository.preview(userId: widget.userId);
      if (!mounted) return;
      setState(() {
        _preview = preview;
        for (final trip in preview.tripsToHandOver) {
          _owners[trip.id] = trip.suggestedOwnerId;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  bool _confirmed(AccountDeletionPreview preview) =>
      _confirmation.text.trim().toLowerCase() == preview.displayName.trim().toLowerCase();

  Future<void> _delete(AccountDeletionPreview preview) async {
    setState(() => _busy = true);
    try {
      await _repository.delete(userId: widget.userId, confirmation: _confirmation.text.trim(), newOwners: _owners, deletePhotos: _deletePhotos);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final offline = ref.watch(connectivityProvider) == NetworkStatus.offline;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodyMedium?.copyWith(color: AppColors.muted);

    final Widget content;
    if (preview == null) {
      content = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: _error != null || offline
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(offline ? l10n.accountDeleteOffline : _error!, style: muted, textAlign: TextAlign.center),
                    if (!offline) TextButton(onPressed: _load, child: Text(l10n.commonRetry)),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    } else {
      Widget section(String title, List<Widget> children) => Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(title, style: textTheme.titleSmall), const SizedBox(height: 6), ...children],
            ),
          );
      Widget bullet(String text, {Color? color}) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('•  $text', style: textTheme.bodyMedium?.copyWith(color: color)),
          );

      content = SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_self ? l10n.accountDeleteIntroSelf : l10n.accountDeleteIntroAdmin(preview.displayName, preview.email), style: textTheme.bodyMedium),
            if (preview.tripsToDelete.isNotEmpty)
              section(l10n.accountDeleteTripsDeleted, [for (final trip in preview.tripsToDelete) bullet(trip.name)]),
            if (preview.tripsToHandOver.isNotEmpty)
              section(l10n.accountDeleteTripsHandOver, [
                for (final trip in preview.tripsToHandOver)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text('•  ${trip.name}', style: textTheme.bodyMedium),
                        DropdownButton<String>(
                          key: Key('new-owner-${trip.id}'),
                          value: _owners[trip.id],
                          isDense: true,
                          onChanged: _busy ? null : (value) => setState(() => _owners[trip.id] = value!),
                          items: [
                            for (final c in trip.candidates)
                              DropdownMenuItem(value: c.userId, child: Text(l10n.accountDeleteNewOwner(c.displayName))),
                          ],
                        ),
                      ],
                    ),
                  ),
              ]),
            if (preview.tripsToLeave.isNotEmpty)
              section(l10n.accountDeleteTripsLeft, [for (final trip in preview.tripsToLeave) bullet(trip.name)]),
            if (preview.tripsToHandOver.isNotEmpty || preview.tripsToLeave.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(l10n.accountDeleteSharedData, style: muted),
            ],
            if (preview.openBalances.isNotEmpty)
              section(l10n.accountDeleteBalances, [
                for (final b in preview.openBalances) bullet('${b.tripName}: ${Fmt.money(b.balanceCents, b.currency)}', color: AppColors.error),
              ]),
            if (preview.photosEnabled && preview.sharedPhotos > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: CheckboxListTile(
                  key: const Key('delete-photos'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _deletePhotos,
                  onChanged: _busy ? null : (value) => setState(() => _deletePhotos = value ?? false),
                  title: Text(l10n.accountDeletePhotos(preview.sharedPhotos), style: textTheme.bodyMedium),
                  subtitle: Text(_deletePhotos ? l10n.accountDeletePhotosTrash : l10n.accountDeletePhotosKept, style: muted),
                ),
              ),
            section(l10n.accountDeleteAlsoTitle, [Text(l10n.accountDeleteAlso(preview.places), style: textTheme.bodyMedium)]),
            const SizedBox(height: 12),
            Text(
              _self
                  ? l10n.accountDeleteLldapSelf
                  : preview.blocked
                      ? l10n.accountDeleteLldapBlocked
                      : l10n.accountDeleteLldapAdmin(preview.accessGroup),
              style: muted,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('delete-confirmation'),
              controller: _confirmation,
              enabled: !_busy,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l10n.accountDeleteConfirm(preview.displayName)),
            ),
          ],
        ),
      );
    }

    return AlertDialog(
      title: Text(_self || preview == null ? l10n.accountDeleteTitle : l10n.accountDeleteTitleOf(preview.displayName)),
      content: SizedBox(width: 520, child: content),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('delete-account'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.errorFill),
          onPressed: preview != null && !offline && !_busy && _confirmed(preview) ? () => _delete(preview) : null,
          child: Text(l10n.accountDeleteButton),
        ),
      ],
    );
  }
}
