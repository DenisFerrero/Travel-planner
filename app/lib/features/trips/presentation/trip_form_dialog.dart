import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/l10n.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/formatting.dart';
import '../../../core/theme/app_theme.dart';
import '../application/trip_controller.dart';
import '../data/trip_models.dart';
import '../data/trips_repository.dart';

/// Crea un viaggio (se [trip] è null) o ne modifica nome e date. Restituisce il viaggio salvato.
Future<Trip?> showTripFormDialog(BuildContext context, {Trip? trip}) =>
    showDialog<Trip>(context: context, builder: (_) => TripFormDialog(trip: trip));

class TripFormDialog extends ConsumerStatefulWidget {
  const TripFormDialog({super.key, this.trip});

  final Trip? trip;

  @override
  ConsumerState<TripFormDialog> createState() => _TripFormDialogState();
}

class _TripFormDialogState extends ConsumerState<TripFormDialog> {
  late final _name = TextEditingController(text: widget.trip?.name);
  late DateTimeRange? _dates = widget.trip == null ? null : DateTimeRange(start: widget.trip!.startDate, end: widget.trip!.endDate);
  var _busy = false;
  String? _nameError;
  String? _datesError;

  bool get _isEdit => widget.trip != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _dates,
      helpText: l10n.tripFormDatesHelp,
      saveText: l10n.tripFormConfirm,
    );
    if (picked != null) setState(() => _dates = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    setState(() {
      _nameError = name.isEmpty ? l10n.tripFormNameRequired : null;
      _datesError = _dates == null ? l10n.tripFormDatesRequired : null;
    });
    if (_nameError != null || _datesError != null) return;

    setState(() => _busy = true);
    try {
      final repository = ref.read(tripsRepositoryProvider);
      final Trip saved;
      if (_isEdit) {
        saved = await repository.update(widget.trip!, name: name, startDate: _dates!.start, endDate: _dates!.end);
        ref.invalidate(tripControllerProvider(saved.id));
      } else {
        saved = await repository.create(name: name, startDate: _dates!.start, endDate: _dates!.end);
      }
      ref.invalidate(tripsProvider);
      if (mounted) Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      setState(() {
        _nameError = e.fieldErrors['name']?.first;
        _datesError = e.fieldErrors['enddate']?.first ?? e.fieldErrors['startdate']?.first ?? (_nameError == null ? e.message : null);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dayCount = _dates == null ? 0 : daysBetween(_dates!.start, _dates!.end) + 1;
    return AlertDialog(
      title: Text(_isEdit ? l10n.tripFormEditTitle : l10n.tripsNew),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('trip-name-field'),
              controller: _name,
              autofocus: !_isEdit,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.fieldName, hintText: l10n.tripFormNameHint, errorText: _nameError),
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('trip-dates-field'),
              onTap: _busy ? null : _pickDates,
              borderRadius: BorderRadius.circular(6),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.tripFormDates,
                  errorText: _datesError,
                  errorMaxLines: 3,
                  suffixIcon: const Icon(Icons.event_outlined),
                ),
                isEmpty: _dates == null,
                child: _dates == null ? null : Text(Fmt.dateRange(_dates!.start, _dates!.end), style: textTheme.bodyLarge),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _dates == null
                  ? l10n.tripFormDaysHint
                  : _isEdit
                      ? l10n.tripFormEditDays(dayCount)
                      : l10n.tripFormNewDays(dayCount),
              style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_isEdit ? l10n.commonSave : l10n.tripFormCreate)),
      ],
    );
  }
}
