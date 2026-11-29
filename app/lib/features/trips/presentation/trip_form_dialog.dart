import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
      helpText: 'Date del viaggio',
      saveText: 'Conferma',
    );
    if (picked != null) setState(() => _dates = picked);
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    setState(() {
      _nameError = name.isEmpty ? 'Dai un nome al viaggio.' : null;
      _datesError = _dates == null ? 'Scegli le date di inizio e fine.' : null;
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
    final dayCount = _dates == null ? 0 : _dates!.end.difference(_dates!.start).inDays + 1;
    return AlertDialog(
      title: Text(_isEdit ? 'Modifica viaggio' : 'Nuovo viaggio'),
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
              decoration: InputDecoration(labelText: 'Nome', hintText: 'Es. Roma in primavera', errorText: _nameError),
            ),
            const SizedBox(height: 16),
            InkWell(
              key: const Key('trip-dates-field'),
              onTap: _busy ? null : _pickDates,
              borderRadius: BorderRadius.circular(6),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Date',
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
                  ? 'Si crea una giornata per ogni data.'
                  : _isEdit
                      ? '$dayCount giornate. Se sposti l’inizio, le giornate si spostano insieme alle loro tappe.'
                      : 'Verranno create $dayCount giornate.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Annulla')),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_isEdit ? 'Salva' : 'Crea viaggio')),
      ],
    );
  }
}
