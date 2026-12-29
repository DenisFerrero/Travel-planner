import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/device_platform.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import 'boarding_pass_sheet.dart';
import 'journey_widgets.dart';

/// File scelto dall'utente da caricare.
typedef PickedFile = ({String name, List<int> bytes});

/// Scelta del file e apertura dei link: sostituibili nei test.
class DocumentsPlatform {
  const DocumentsPlatform();

  static const extensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'txt', 'pkpass'];

  Future<PickedFile?> pick() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    final file = files.firstOrNull;
    return file == null ? null : (name: file.name, bytes: await file.readAsBytes());
  }

  /// Una carta d'imbarco: su Android qualunque file, perché chi la scarica spesso non le dà il tipo giusto e un filtro
  /// la nasconderebbe; il contenuto si controlla leggendola.
  Future<PickedFile?> pickPass() async {
    final files = isAndroidDevice
        ? await FilePicker.pickFiles()
        : await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pkpass']);
    final file = files.firstOrNull;
    return file == null ? null : (name: file.name, bytes: await file.readAsBytes());
  }

  Future<bool> open(Uri url) => launchUrl(url, mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication, webOnlyWindowName: '_blank');

  static const _share = MethodChannel('travel_planner/share');

  /// Menu "Condividi" di sistema: solo su Android (MainActivity, canale travel_planner/share).
  bool get canShare => isAndroidDevice;

  Future<bool> share(String text, {String? subject}) async =>
      await _share.invokeMethod<bool>('text', {'text': text, 'subject': subject}) ?? false;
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
      showMessage(context, l10n.docTooLarge(file.name));
      return;
    }
    // Da qui si è già scelto di caricare il file: la spunta che lo aggiunge ai documenti è accesa.
    if (file.name.toLowerCase().endsWith('.pkpass') && await showBoardingPassSheet(context, trip, file, attach: true) == null) return;
    if (context.mounted) await showAttachmentDialog(context, trip, file: file);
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
            label: Text(l10n.docUpload),
          )
        : null;

    if (trip.attachments.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        children: [
          EmptyState(
            icon: Icons.folder_open_outlined,
            title: l10n.docEmptyTitle,
            message: trip.role.canEdit
                ? l10n.docEmptyBodyEdit
                : l10n.docEmptyBody,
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
                  child: Text(l10n.docCount(attachments.length),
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
    if (e != null) return l10n.docLinkExpense(e.description);
  }
  if (a.lodgingId != null) {
    final l = trip.lodgings.where((l) => l.id == a.lodgingId).firstOrNull;
    if (l != null) return l10n.docLinkLodging(l.name);
  }
  if (trip.journeyLeg(a.journeyLegId) case (final j, final leg)?) return l10n.docLinkTransfer('${leg.title} (${JourneyTexts(trip, null).title(j)})');
  for (final (i, d) in trip.days.indexed) {
    if (a.stopId != null) {
      final s = d.stops.where((s) => s.id == a.stopId).firstOrNull;
      if (s != null) return l10n.docLinkDay(i + 1, s.name);
    }
    if (a.dayId == d.id && a.stopId == null) return l10n.docLinkDay(i + 1, Fmt.shortDate(d.date));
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
      if (!opened && mounted) showMessage(context, l10n.docOpenFailed(widget.attachment.fileName));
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
        title: Text(l10n.docDeleteTitle),
        content: Text(l10n.docDeleteBody(a.fileName)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorFill),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.commonDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await ref.read(tripControllerProvider(widget.trip.id).notifier).mutate((r) => r.deleteAttachment(widget.trip.id, a.id));
    if (mounted) showMessage(context, error ?? l10n.docDeleted(a.fileName));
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
                    l10n.docMeta(Fmt.fileSize(a.size), a.uploadedBy.firstName, Fmt.shortDate(a.createdAt)),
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
              tooltip: l10n.docActions,
              icon: const Icon(Icons.more_vert),
              onSelected: (value) => switch (value) {
                'open' => _open(),
                'download' => _open(download: true),
                'links' => showAttachmentDialog(context, widget.trip, attachment: a),
                'delete' => _delete(),
                _ => null,
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'open', child: Text(l10n.docOpen)),
                PopupMenuItem(value: 'download', child: Text(l10n.docDownload)),
                if (canEdit) PopupMenuItem(value: 'links', child: Text(l10n.docLinkTo)),
                if (canEdit) PopupMenuItem(value: 'delete', child: Text(l10n.commonDelete)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Caricamento di un nuovo file ([file]) o modifica dei collegamenti di uno esistente ([attachment]); vero se salvato.
Future<bool?> showAttachmentDialog(BuildContext context, Trip trip, {PickedFile? file, Attachment? attachment}) =>
    showDialog<bool>(context: context, builder: (_) => _AttachmentDialog(trip: trip, file: file, attachment: attachment));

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
              : a.journeyLegId != null
              ? 't:${a.journeyLegId}'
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
      't' => AttachmentLinks(journeyLegId: id),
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
      Navigator.of(context).pop(true);
      if (widget.file != null) showMessage(context, l10n.docUploaded(widget.file!.name));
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
      DropdownMenuItem(value: '', child: Text(l10n.docWholeTrip)),
      for (final (i, d) in trip.days.indexed) ...[
        DropdownMenuItem(value: 'd:${d.id}', child: Text(l10n.docLinkDay(i + 1, Fmt.shortDate(d.date)))),
        for (final s in d.stops)
          DropdownMenuItem(value: 's:${s.id}', child: Padding(padding: const EdgeInsets.only(left: 16), child: Text(s.name, overflow: TextOverflow.ellipsis))),
      ],
      for (final l in trip.lodgings) DropdownMenuItem(value: 'l:${l.id}', child: Text(l10n.docLinkLodging(l.name), overflow: TextOverflow.ellipsis)),
      for (final j in trip.journeys)
        for (final leg in j.legs)
          DropdownMenuItem(
            value: 't:${leg.id}',
            child: Text('${l10n.docLinkTransfer(leg.title)} (${JourneyTexts(trip, null).route(leg)})', overflow: TextOverflow.ellipsis),
          ),
      for (final e in trip.expenses) DropdownMenuItem(value: 'e:${e.id}', child: Text(l10n.docLinkExpense(e.description), overflow: TextOverflow.ellipsis)),
    ];
    if (!options.any((o) => o.value == _link)) _link = '';

    return AlertDialog(
      title: Text(widget.file != null ? l10n.docUpload : l10n.docLinkTitle),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.insert_drive_file_outlined, color: AppColors.water),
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
              decoration: InputDecoration(labelText: l10n.docLinkedTo, helperText: l10n.docLinkedToHelp),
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
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('save-attachment'),
          onPressed: _busy ? null : _save,
          child: Text(widget.file != null ? (_busy ? l10n.docUploading : l10n.docUploadShort) : l10n.commonSave),
        ),
      ],
    );
  }
}
