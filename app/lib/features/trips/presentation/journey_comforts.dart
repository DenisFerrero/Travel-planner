import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../application/offline_sync.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';
import '../receipts/receipt_camera.dart';
import 'documents_view.dart';
import 'journey_widgets.dart';

/// Dove è rimasta l'auto (la sosta dell'andata [drop]), da leggere riprendendola: piano, posto, ticket, indicazioni e
/// le foto collegate alla sosta.
class ParkedCarPanel extends StatelessWidget {
  const ParkedCarPanel({super.key, required this.trip, required this.drop});

  final Trip trip;
  final JourneyLeg drop;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final summary = parkedCarSummary(drop);
    final photos = [for (final a in trip.attachmentsOfLeg(drop.id)) if (a.kind == AttachmentKind.image) a];
    final rental = drop.kind == JourneyLegKind.rentalPickup;
    return Container(
      key: ValueKey('parked-car-${drop.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.contour)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(rental ? Icons.car_rental : Icons.directions_car_outlined, size: 18, color: AppColors.water),
              const SizedBox(width: 8),
              Expanded(
                child: Text(rental ? l10n.rentalPickedUpAt(JourneyTexts(trip, null).place(drop.from)) : l10n.parkedCarAt(JourneyTexts(trip, null).place(drop.from)),
                    style: textTheme.titleSmall),
              ),
            ],
          ),
          if (summary.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(summary, style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700))),
          if (drop.parkingNote != null) Text(drop.parkingNote!, style: textTheme.bodyMedium),
          if (rental && drop.bookingCode != null) Text(l10n.transferBooking(drop.bookingCode!), style: textTheme.bodyMedium),
          if (drop.openingHours != null) Text(l10n.legOpeningHoursValue(drop.openingHours!), style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          if (!rental && summary.isEmpty && drop.parkingNote == null && photos.isEmpty)
            Text(l10n.parkedCarUnknown, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          if (photos.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [for (final a in photos) _PhotoChip(trip: trip, attachment: a)]),
          ],
        ],
      ),
    );
  }
}

/// Foto di dove è rimasta l'auto: quelle già caricate (si aprono con un link temporaneo) e il pulsante per farne una.
/// Sul telefono si scatta con la fotocamera; nel browser si sceglie un file. Passano dalla coda dei file, quindi
/// funzionano anche senza rete.
class ParkedCarPhotos extends ConsumerStatefulWidget {
  const ParkedCarPhotos({super.key, required this.trip, required this.legId});

  final Trip trip;
  final String legId;

  @override
  ConsumerState<ParkedCarPhotos> createState() => _ParkedCarPhotosState();
}

class _ParkedCarPhotosState extends ConsumerState<ParkedCarPhotos> {
  var _busy = false;

  Future<void> _add() async {
    final camera = ref.read(receiptCameraProvider);
    setState(() => _busy = true);
    try {
      final ({List<int> bytes, String name})? file;
      if (camera.supported) {
        final photo = await camera.take(name: 'auto');
        file = photo == null ? null : (bytes: photo.bytes, name: photo.fileName);
      } else {
        file = await ref.read(documentsPlatformProvider).pick();
      }
      if (file == null || !mounted) return;
      if (file.bytes.length > maxAttachmentBytes) {
        showMessage(context, l10n.docTooLarge(file.name));
        return;
      }
      await ref.read(offlineStoreProvider).enqueueUpload(tripId: widget.trip.id, fileName: file.name, bytes: file.bytes, links: {'journeyLegId': widget.legId});
      unawaited(ref.read(offlineSyncProvider.notifier).flush());
      if (mounted) showMessage(context, l10n.parkedCarPhotoQueued);
    } catch (_) {
      if (mounted) showMessage(context, l10n.receiptTakeFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider(widget.trip.id)).value ?? widget.trip;
    final photos = [for (final a in trip.attachmentsOfLeg(widget.legId)) if (a.kind == AttachmentKind.image) a];
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final a in photos) _PhotoChip(trip: trip, attachment: a),
        TextButton.icon(
          key: const Key('parked-car-photo'),
          onPressed: _busy || !trip.role.canEdit ? null : _add,
          icon: const Icon(Icons.add_a_photo_outlined),
          label: Text(l10n.parkedCarAddPhoto),
        ),
      ],
    );
  }
}

class _PhotoChip extends ConsumerWidget {
  const _PhotoChip({required this.trip, required this.attachment});

  final Trip trip;
  final Attachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ActionChip(
        key: ValueKey('parked-photo-${attachment.id}'),
        visualDensity: VisualDensity.compact,
        avatar: const Icon(Icons.image_outlined, size: 16),
        label: Text(attachment.fileName, overflow: TextOverflow.ellipsis),
        onPressed: () async {
          try {
            final url = await ref.read(tripsRepositoryProvider).attachmentUrl(trip.id, attachment.id);
            final opened = await ref.read(documentsPlatformProvider).open(url);
            if (!opened && context.mounted) showMessage(context, l10n.docOpenFailed(attachment.fileName));
          } on ApiException catch (e) {
            if (context.mounted) showMessage(context, e.message);
          }
        },
      );
}

/// Ritardo annunciato di una tratta con biglietto: +15, +30, +60 o un valore a scelta (negativo = in anticipo); 0 = in
/// orario. Restituisce i minuti scelti, null se si annulla.
Future<int?> showLegDelayDialog(BuildContext context, JourneyLeg leg) => showDialog<int>(context: context, builder: (_) => _LegDelayDialog(leg: leg));

class _LegDelayDialog extends StatefulWidget {
  const _LegDelayDialog({required this.leg});

  final JourneyLeg leg;

  @override
  State<_LegDelayDialog> createState() => _LegDelayDialogState();
}

class _LegDelayDialogState extends State<_LegDelayDialog> {
  late final _minutes = TextEditingController(text: widget.leg.delayMinutes == 0 ? '' : '${widget.leg.delayMinutes}');

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final leg = widget.leg;
    final value = int.tryParse(_minutes.text.trim());
    final valid = value != null && value >= -120 && value <= 1440;
    return AlertDialog(
      title: Text(l10n.legDelayTitle(leg.title)),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.legDelayIntro, style: textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final m in const [15, 30, 60])
                  ActionChip(
                    key: ValueKey('leg-delay-$m'),
                    label: Text('+${Fmt.duration(m)}'),
                    onPressed: () => Navigator.of(context).pop(leg.delayMinutes + m),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('leg-delay-minutes'),
              controller: _minutes,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))],
              decoration: InputDecoration(labelText: l10n.legDelay, helperText: l10n.legDelayHint, helperMaxLines: 2, suffixText: l10n.minutesShort),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        if (leg.delayMinutes != 0) TextButton(key: const Key('leg-delay-clear'), onPressed: () => Navigator.of(context).pop(0), child: Text(l10n.legDelayOnTime)),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('leg-delay-save'), onPressed: valid ? () => Navigator.of(context).pop(value) : null, child: Text(l10n.commonSave)),
      ],
    );
  }
}

/// Giorno del ritorno da creare rovesciando uno spostamento: di base l'ultimo del viaggio.
Future<DateTime?> showReturnDayDialog(BuildContext context, Trip trip) => showDialog<DateTime>(context: context, builder: (_) => _ReturnDayDialog(trip: trip));

class _ReturnDayDialog extends StatefulWidget {
  const _ReturnDayDialog({required this.trip});

  final Trip trip;

  @override
  State<_ReturnDayDialog> createState() => _ReturnDayDialogState();
}

class _ReturnDayDialogState extends State<_ReturnDayDialog> {
  late DateTime _day = widget.trip.endDate;

  @override
  Widget build(BuildContext context) {
    final t = widget.trip;
    final days = [for (var d = addDays(t.startDate, -1); !d.isAfter(t.endDate); d = addDays(d, 1)) d];
    return AlertDialog(
      title: Text(l10n.journeyReverse),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.journeyReverseIntro, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 12),
            DropdownButtonFormField<DateTime>(
              key: const Key('journey-reverse-day'),
              initialValue: _day,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.journeyDateField),
              items: [for (final d in days) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
              onChanged: (d) => setState(() => _day = d!),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(key: const Key('journey-reverse-create'), onPressed: () => Navigator.of(context).pop(_day), child: Text(l10n.journeyReverseCreate)),
      ],
    );
  }
}
