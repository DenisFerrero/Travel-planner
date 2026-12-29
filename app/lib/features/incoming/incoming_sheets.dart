import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/formatting.dart';
import '../../core/l10n.dart';
import '../../core/router.dart';
import '../../core/widgets/feedback.dart';
import '../trips/application/trip_controller.dart';
import '../trips/application/trip_today.dart';
import '../trips/data/trip_models.dart';
import '../trips/data/trips_repository.dart';
import '../trips/presentation/boarding_pass_sheet.dart';
import '../trips/presentation/documents_view.dart';
import 'incoming_platform.dart';
import 'shared_place_sheet.dart';

/// Mostra quello che un'altra app ha condiviso: carta d'imbarco, documento o luogo.
Future<void> showIncoming(BuildContext context, IncomingShare share) async {
  if (share.error case final error?) {
    return showMessage(context, error == IncomingError.tooLarge ? l10n.docTooLarge(share.name ?? '') : l10n.incomingUnreadable);
  }
  if (share.file case final file?) return _file(context, file);
  final text = share.text?.trim() ?? '';
  if (text.isEmpty) return showMessage(context, l10n.incomingUnsupported);
  await showSharedPlaceSheet(context, text);
}

/// Un `.pkpass` arriva spesso senza tipo né estensione giusti: si riconosce anche dal contenuto (è un file ZIP).
bool _maybePass(PickedFile file) =>
    file.name.toLowerCase().endsWith('.pkpass') || (file.bytes.length > 4 && file.bytes[0] == 0x50 && file.bytes[1] == 0x4B && file.bytes[2] == 3 && file.bytes[3] == 4);

Future<void> _file(BuildContext context, PickedFile file) async {
  final pass = _maybePass(file);
  final named = DocumentsPlatform.extensions.any((e) => file.name.toLowerCase().endsWith('.$e'));
  if (!pass && !named) return showMessage(context, l10n.incomingUnsupported);

  final container = ProviderScope.containerOf(context, listen: false);
  final id = await showIncomingTripDialog(context);
  if (id == null || !context.mounted) return;
  // La schermata del viaggio può non essere aperta: il viaggio resta in memoria finché serve ai fogli.
  final keep = container.listen(tripControllerProvider(id), (_, _) {});
  try {
    final trip = await container.read(tripControllerProvider(id).future);
    if (!context.mounted) return;
    var saved = false;
    if (pass) {
      final error = await showBoardingPassSheet(context, trip, file, onSaved: (_) => saved = true);
      if (error != null && context.mounted) {
        // Un altro tipo di biglietto del Wallet si può comunque tenere tra i documenti.
        if (!named) return showMessage(context, error);
        saved = await showAttachmentDialog(context, trip, file: file) ?? false;
      }
      if (saved) container.read(routerProvider).go('/trips/$id');
    } else if (await showAttachmentDialog(context, trip, file: file) ?? false) {
      container.read(routerProvider).go('/trips/$id?section=documents');
    }
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.message);
  } finally {
    keep.close();
  }
}

/// Viaggi in cui si può scrivere, prima quello in corso o il prossimo.
List<TripSummary> editableTrips(List<TripSummary> trips, DateTime today) {
  final list = [for (final t in trips) if (t.role.canEdit) t];
  bool over(TripSummary t) => t.endDate.isBefore(today);
  list.sort((a, b) => over(a) != over(b) ? (over(a) ? 1 : -1) : over(a) ? b.startDate.compareTo(a.startDate) : a.startDate.compareTo(b.startDate));
  return list;
}

DateTime incomingToday(WidgetRef ref) {
  final now = ref.read(tripClockProvider)();
  return DateTime(now.year, now.month, now.day);
}

/// Sceglie il viaggio in cui mettere quello che è stato condiviso; null se si annulla.
Future<String?> showIncomingTripDialog(BuildContext context) => showDialog<String>(context: context, builder: (_) => const _TripDialog());

class _TripDialog extends ConsumerStatefulWidget {
  const _TripDialog();

  @override
  ConsumerState<_TripDialog> createState() => _TripDialogState();
}

class _TripDialogState extends ConsumerState<_TripDialog> {
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(tripsProvider);
    final list = editableTrips(trips.value ?? const [], incomingToday(ref));
    final selected = _picked ?? list.firstOrNull?.id;
    return AlertDialog(
      key: const Key('incoming-trip'),
      title: Text(l10n.incomingTripTitle),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 440,
        child: trips.when(
          loading: () => const SizedBox(height: 96, child: Center(child: CircularProgressIndicator())),
          error: (error, _) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LoadError(message: error.toString(), onRetry: () => ref.invalidate(tripsProvider)),
          ),
          data: (_) => list.isEmpty
              ? Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(l10n.incomingNoTrips))
              : SingleChildScrollView(
                  child: RadioGroup<String>(
                    groupValue: selected,
                    onChanged: (id) => setState(() => _picked = id),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final t in list)
                          RadioListTile<String>(
                            key: ValueKey('incoming-trip-${t.id}'),
                            value: t.id,
                            title: Text(t.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                            subtitle: Text(Fmt.dateRange(t.startDate, t.endDate)),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('incoming-continue'),
          onPressed: selected == null ? null : () => Navigator.of(context).pop(selected),
          child: Text(l10n.incomingContinue),
        ),
      ],
    );
  }
}
