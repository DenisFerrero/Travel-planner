import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// File scelto dall'utente da caricare.
typedef PickedFile = ({String name, List<int> bytes});

/// Scelta del file e apertura dei link: sostituibili nei test.
class DocumentsPlatform {
  const DocumentsPlatform();

  static const extensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'txt'];

  Future<PickedFile?> pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    final file = files.firstOrNull;
    return file == null ? null : (name: file.name, bytes: await file.readAsBytes());
  }

  Future<bool> open(Uri url) => launchUrl(url, mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication, webOnlyWindowName: '_blank');
}

final documentsPlatformProvider = Provider<DocumentsPlatform>((ref) => const DocumentsPlatform());

/// Limite di dimensione, uguale a quello predefinito del server.
const maxAttachmentBytes = 20 * 1024 * 1024;

/// Documenti del viaggio: biglietti, prenotazioni, foto. Si aprono nel browser con un link temporaneo.
class DocumentsView extends ConsumerWidget {
  const DocumentsView({super.key, required this.trip});

  final Trip trip;

  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final file = await ref.read(documentsPlatformProvider).pick();
    if (file == null || !context.mounted) return;
    if (file.bytes.length > maxAttachmentBytes) {
      showMessage(context, '“${file.name}” supera 20 MB: caricane una versione più leggera.');
      return;
    }
    await showAttachmentDialog(context, trip, file: file);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < Breakpoints.medium;
    final textTheme = Theme.of(context).textTheme;
    final upload = trip.role.canEdit
        ? FilledButton.icon(
            key: const Key('upload-attachment'),
            onPressed: () => _upload(context, ref),
            icon: const Icon(Icons.upload_file),
            label: const Text('Carica documento'),
          )
        : null;

    if (trip.attachments.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        children: [
          EmptyState(
            icon: Icons.folder_open_outlined,
            title: 'Nessun documento',
            message: trip.role.canEdit
                ? 'Carica biglietti, prenotazioni e mappe (PDF, immagini o testo, fino a 20 MB): tutti i partecipanti li avranno a portata di mano.'
                : 'Biglietti e prenotazioni caricati dai partecipanti compariranno qui.',
            action: upload,
          ),
        ],
      );
    }

    final attachments = [...trip.attachments]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: ListView(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 24, compact ? 12 : 24, compact ? 16 : 24, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(attachments.length == 1 ? '1 documento' : '${attachments.length} documenti',
                      style: textTheme.titleMedium),
                ),
                ?upload,
              ],
            ),
            const SizedBox(height: 8),
            const Divider(),
            for (final a in attachments) _AttachmentTile(trip: trip, attachment: a),
          ],
        ),
      ),
    );
  }
}

/// A cosa è collegato un allegato, in parole: "Giorno 1, Colosseo", "Spesa: Hotel…".
String? attachmentLinkLabel(Trip trip, Attachment a) {
  if (a.expenseId != null) {
    final e = trip.expenses.where((e) => e.id == a.expenseId).firstOrNull;
    if (e != null) return 'Spesa: ${e.description}';
  }
  if (a.lodgingId != null) {
    final l = trip.lodgings.where((l) => l.id == a.lodgingId).firstOrNull;
    if (l != null) return 'Pernottamento: ${l.name}';
  }
  for (final (i, d) in trip.days.indexed) {
    if (a.stopId != null) {
      final s = d.stops.where((s) => s.id == a.stopId).firstOrNull;
      if (s != null) return 'Giorno ${i + 1}, ${s.name}';
    }
    if (a.dayId == d.id && a.stopId == null) return 'Giorno ${i + 1}, ${Fmt.shortDate(d.date)}';
  }
  return null;
}

class _AttachmentTile extends ConsumerStatefulWidget {
  const _AttachmentTile({required this.trip, required this.attachment});

  final Trip trip;
  final Attachment attachment;

  @override
  ConsumerState<_AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends ConsumerState<_AttachmentTile> {
  var _opening = false;

  Future<void> _open({bool download = false}) async {
    setState(() => _opening = true);
    try {
      final url = await ref.read(tripsRepositoryProvider).attachmentUrl(widget.trip.id, widget.attachment.id, download: download);
      final opened = await ref.read(documentsPlatformProvider).open(url);
      if (!opened && mounted) showMessage(context, 'Non è stato possibile aprire “${widget.attachment.fileName}”.');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _delete() async {
    final a = widget.attachment;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminare il documento?'),
        content: Text('“${a.fileName}” verrà eliminato anche per gli altri partecipanti.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annulla')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.deleteAttachment(widget.trip.id, a.id));
    if (mounted) showMessage(context, error ?? '“${a.fileName}” eliminato.');
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final a = widget.attachment;
    final link = attachmentLinkLabel(widget.trip, a);
    final canEdit = widget.trip.role.canEdit;
    return InkWell(
      onTap: _opening ? null : _open,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: a.kind.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
              child: _opening
                  ? const Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(a.kind.icon, color: a.kind.color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.fileName, style: textTheme.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    '${Fmt.fileSize(a.size)}, caricato da ${a.uploadedBy.firstName} ${Fmt.shortDate(a.createdAt)}',
                    style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (link != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: InfoChip(icon: Icons.link, label: link, color: AppColors.water),
                    ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Azioni sul documento',
              icon: const Icon(Icons.more_vert),
              onSelected: (value) => switch (value) {
                'open' => _open(),
                'download' => _open(download: true),
                'links' => showAttachmentDialog(context, widget.trip, attachment: a),
                'delete' => _delete(),
                _ => null,
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'open', child: Text('Apri')),
                const PopupMenuItem(value: 'download', child: Text('Scarica')),
                if (canEdit) const PopupMenuItem(value: 'links', child: Text('Collega a…')),
                if (canEdit) const PopupMenuItem(value: 'delete', child: Text('Elimina')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Caricamento di un nuovo file ([file]) o modifica dei collegamenti di uno esistente ([attachment]).
Future<void> showAttachmentDialog(BuildContext context, Trip trip, {PickedFile? file, Attachment? attachment}) =>
    showDialog<void>(context: context, builder: (_) => _AttachmentDialog(trip: trip, file: file, attachment: attachment));

class _AttachmentDialog extends ConsumerStatefulWidget {
  const _AttachmentDialog({required this.trip, this.file, this.attachment});

  final Trip trip;
  final PickedFile? file;
  final Attachment? attachment;

  @override
  ConsumerState<_AttachmentDialog> createState() => _AttachmentDialogState();
}

class _AttachmentDialogState extends ConsumerState<_AttachmentDialog> {
  late String _link = _keyOf(widget.attachment);
  var _busy = false;
  String? _error;

  static String _keyOf(Attachment? a) => a == null
      ? ''
      : a.expenseId != null
          ? 'e:${a.expenseId}'
          : a.lodgingId != null
              ? 'l:${a.lodgingId}'
              : a.stopId != null
                  ? 's:${a.stopId}'
                  : a.dayId != null
                      ? 'd:${a.dayId}'
                      : '';

  AttachmentLinks get _links {
    final [kind, id] = _link.isEmpty ? ['', ''] : _link.split(':');
    final day = kind == 's' ? widget.trip.days.firstWhere((d) => d.stops.any((s) => s.id == id)).id : null;
    return switch (kind) {
      'e' => AttachmentLinks(expenseId: id),
      'l' => AttachmentLinks(lodgingId: id),
      's' => AttachmentLinks(dayId: day, stopId: id),
      'd' => AttachmentLinks(dayId: id),
      _ => AttachmentLinks.none,
    };
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final tripId = widget.trip.id;
    final error = await ref.read(tripControllerProvider(tripId).notifier).mutate((r) => widget.file != null
        ? r.uploadAttachment(tripId, bytes: widget.file!.bytes, fileName: widget.file!.name, links: _links)
        : r.updateAttachmentLinks(tripId, widget.attachment!.id, _links));
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      if (widget.file != null) showMessage(context, '“${widget.file!.name}” caricato.');
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trip = widget.trip;
    final name = widget.file?.name ?? widget.attachment!.fileName;
    final size = widget.file?.bytes.length ?? widget.attachment!.size;
    final options = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: '', child: Text('Tutto il viaggio')),
      for (final (i, d) in trip.days.indexed) ...[
        DropdownMenuItem(value: 'd:${d.id}', child: Text('Giorno ${i + 1}, ${Fmt.shortDate(d.date)}')),
        for (final s in d.stops)
          DropdownMenuItem(value: 's:${s.id}', child: Padding(padding: const EdgeInsets.only(left: 16), child: Text(s.name, overflow: TextOverflow.ellipsis))),
      ],
      for (final l in trip.lodgings) DropdownMenuItem(value: 'l:${l.id}', child: Text('Pernottamento: ${l.name}', overflow: TextOverflow.ellipsis)),
      for (final e in trip.expenses) DropdownMenuItem(value: 'e:${e.id}', child: Text('Spesa: ${e.description}', overflow: TextOverflow.ellipsis)),
    ];
    if (!options.any((o) => o.value == _link)) _link = '';

    return AlertDialog(
      title: Text(widget.file != null ? 'Carica documento' : 'Collega il documento'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.insert_drive_file_outlined, color: AppColors.water),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                      Text(Fmt.fileSize(size), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              key: const Key('attachment-link'),
              initialValue: _link,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Collegato a', helperText: 'Lo ritrovi accanto alla giornata, alla tappa o alla spesa'),
              items: options,
              onChanged: (v) => setState(() => _link = v ?? ''),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Annulla')),
        FilledButton(
          key: const Key('save-attachment'),
          onPressed: _busy ? null : _save,
          child: Text(widget.file != null ? (_busy ? 'Caricamento…' : 'Carica') : 'Salva'),
        ),
      ],
    );
  }
}
