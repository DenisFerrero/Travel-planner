import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../data/trip_models.dart';
import 'plan_dialogs.dart';

/// Giorni di arrivo possibili dopo la partenza: un biglietto arriva al più tre giorni dopo.
const maxArrivalDays = 3;

/// Giorni da proporre per un biglietto: dalla vigilia del viaggio al giorno dopo la fine; per l'arrivo ([departure])
/// solo dal giorno prima della partenza (volando verso est si può attraversare la linea del cambio di data) a [maxArrivalDays] dopo. [value] resta tra le scelte anche se fuori.
List<DateTime> ticketDays(Trip trip, DateTime value, {DateTime? departure}) {
  final days = [
    for (var d = addDays(trip.startDate, -1); !d.isAfter(addDays(trip.endDate, 1)); d = addDays(d, 1))
      if (departure == null || (!d.isBefore(addDays(departure, -1)) && daysBetween(departure, d) <= maxArrivalDays)) d,
  ];
  return days.contains(value) ? days : [value, ...days];
}

/// Orari e numero facoltativi di un biglietto ancora da creare (procedura, ritorno). Il giorno di arrivo segue quello
/// di partenza, come nell'editor della tratta.
class TicketTimesController extends ChangeNotifier {
  TicketTimesController(DateTime day)
      : _departureDate = day,
        _arrivalDate = day;

  DateTime _departureDate;
  DateTime _arrivalDate;
  String? _departureTime;
  String? _arrivalTime;
  final number = TextEditingController();

  DateTime get departureDate => _departureDate;

  set departureDate(DateTime d) {
    // Restano gli stessi giorni di viaggio.
    _arrivalDate = addDays(d, daysBetween(_departureDate, _arrivalDate));
    _departureDate = d;
    notifyListeners();
  }

  DateTime get arrivalDate => _arrivalDate;

  set arrivalDate(DateTime d) {
    _arrivalDate = d;
    notifyListeners();
  }

  String? get departureTime => _departureTime;

  set departureTime(String? t) {
    _departureTime = t;
    notifyListeners();
  }

  String? get arrivalTime => _arrivalTime;

  set arrivalTime(String? t) {
    _arrivalTime = t;
    notifyListeners();
  }

  /// Una sola delle due ore: manca l'altra.
  bool get partial => (_departureTime == null) != (_arrivalTime == null);

  /// Orari completi, altrimenti null (il biglietto resta da completare).
  TicketTimes? get times => _departureTime == null || _arrivalTime == null
      ? null
      : (departureDate: _departureDate, departureTime: _departureTime!, arrivalDate: _arrivalDate, arrivalTime: _arrivalTime!);

  String? get numberText => number.text.trim().isEmpty ? null : number.text.trim();

  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }
}

/// Campi di [controller]: giorno (se [departureDay]) e ora di partenza, giorno e ora di arrivo, numero. Le chiavi
/// cominciano con [keyPrefix] (es. `wizard-departure-time`).
class TicketTimesFields extends StatelessWidget {
  const TicketTimesFields({super.key, required this.trip, required this.controller, required this.keyPrefix, this.departureDay = true, this.enabled = true, this.hint});

  final Trip trip;
  final TicketTimesController controller;
  final String keyPrefix;
  final bool departureDay;
  final bool enabled;

  /// Al posto della spiegazione della procedura; null = quella.
  final String? hint;

  /// Giorno del biglietto ([ticketDays]), come nell'editor della tratta.
  Widget _dateField(String key, String label, DateTime value, ValueChanged<DateTime> onChanged, {DateTime? departure}) {
    final options = ticketDays(trip, value, departure: departure);
    return DropdownButtonFormField<DateTime>(
      key: Key(key),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final d in options) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
      onChanged: enabled ? (d) => onChanged(d!) : null,
    );
  }

  Widget _timeField(BuildContext context, String key, String label, String? value, ValueChanged<String?> onChanged) => TimeField(
        key: Key(key),
        label: label,
        value: value,
        onPick: () async {
          if (!enabled) return;
          final picked = await pickTime(context, value ?? '09:00', label);
          if (picked != null) onChanged(formatTime(picked));
        },
        onClear: enabled ? () => onChanged(null) : null,
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final narrow = MediaQuery.sizeOf(context).width < 480;
    Widget pair(Widget a, Widget b) => narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 12), b])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: a), const SizedBox(width: 12), Expanded(flex: 2, child: b)]);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final departureTime = _timeField(context, '$keyPrefix-departure-time', l10n.transferDepartureTime, c.departureTime, (t) => c.departureTime = t);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.wizardTicketTimes, style: textTheme.titleSmall),
            const SizedBox(height: 8),
            if (departureDay)
              pair(_dateField('$keyPrefix-departure-date', l10n.transferDepartureDay, c.departureDate, (d) => c.departureDate = d), departureTime)
            else
              departureTime,
            const SizedBox(height: 12),
            pair(
              _dateField('$keyPrefix-arrival-date-${isoDate(c.departureDate)}', l10n.transferArrivalDay, c.arrivalDate, (d) => c.arrivalDate = d, departure: c.departureDate),
              _timeField(context, '$keyPrefix-arrival-time', l10n.transferArrivalTime, c.arrivalTime, (t) => c.arrivalTime = t),
            ),
            const SizedBox(height: 12),
            TextField(
              key: Key('$keyPrefix-number'),
              controller: c.number,
              enabled: enabled,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: l10n.transferNumber),
            ),
            const SizedBox(height: 8),
            Text(hint ?? l10n.wizardTimesLater, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        );
      },
    );
  }
}
