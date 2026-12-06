import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/formatting.dart';
import '../../../core/l10n.dart';
import '../../../core/offline/offline_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../home/home_place.dart';
import '../data/trip_models.dart';
import 'add_stop_sheet.dart';
import 'diary_widgets.dart';
import 'journey_widgets.dart';
import 'plan_dialogs.dart';

/// Mezzo principale dello spostamento: un biglietto o tutto in auto.
enum WizardMain {
  flight(JourneyLegKind.flight),
  train(JourneyLegKind.train),
  bus(JourneyLegKind.bus),
  ferry(JourneyLegKind.ferry),
  car(JourneyLegKind.car);

  const WizardMain(this.kind);

  final JourneyLegKind kind;

  String get label => kind.label;
}

/// Come si arriva alla partenza del biglietto.
enum WizardApproach {
  carParking(Icons.local_parking),
  lift(Icons.emoji_people_outlined),
  taxi(Icons.local_taxi_outlined),
  transit(Icons.directions_transit_outlined),
  walk(Icons.directions_walk),
  train(Icons.train_outlined),
  none(Icons.place_outlined);

  const WizardApproach(this.icon);

  final IconData icon;

  String get label => switch (this) {
        carParking => l10n.wizardCarParking,
        lift => l10n.legKindLift,
        taxi => l10n.legKindTaxi,
        transit => l10n.legKindTransit,
        walk => l10n.legKindWalk,
        train => l10n.legKindTrain,
        none => l10n.wizardAlreadyThere,
      };
}

/// Come si prosegue dall'arrivo del biglietto.
enum WizardOnward {
  taxi(Icons.local_taxi_outlined),
  transit(Icons.directions_transit_outlined),
  shuttle(Icons.airport_shuttle_outlined),
  rental(Icons.car_rental),
  walk(Icons.directions_walk),
  lift(Icons.emoji_people_outlined),
  none(Icons.flag_outlined);

  const WizardOnward(this.icon);

  final IconData icon;

  String get label => switch (this) {
        taxi => l10n.legKindTaxi,
        transit => l10n.legKindTransit,
        shuttle => l10n.wizardShuttle,
        rental => l10n.wizardRental,
        walk => l10n.legKindWalk,
        lift => l10n.wizardPickedUp,
        none => l10n.wizardNothingAfter,
      };
}

/// Risposte della procedura: un modello rapido ne fissa alcune, le altre restano quelle dell'ultima volta.
class WizardChoice {
  const WizardChoice({this.main = WizardMain.flight, this.approach = WizardApproach.taxi, this.onward = WizardOnward.taxi});

  final WizardMain main;
  final WizardApproach approach;
  final WizardOnward onward;

  WizardChoice copyWith({WizardMain? main, WizardApproach? approach, WizardOnward? onward}) =>
      WizardChoice(main: main ?? this.main, approach: approach ?? this.approach, onward: onward ?? this.onward);

  Map<String, String> toJson() => {'main': main.name, 'approach': approach.name, 'onward': onward.name};

  factory WizardChoice.fromJson(Map<String, dynamic> json) => WizardChoice(
        main: WizardMain.values.asNameMap()[json['main']] ?? WizardMain.flight,
        approach: WizardApproach.values.asNameMap()[json['approach']] ?? WizardApproach.taxi,
        onward: WizardOnward.values.asNameMap()[json['onward']] ?? WizardOnward.taxi,
      );
}

/// Modelli rapidi: "Auto + parcheggio + volo", "Treno + volo", "Volo + navetta".
enum JourneyTemplate {
  carParkingFlight(Icons.local_parking),
  trainFlight(Icons.train_outlined),
  flightShuttle(Icons.airport_shuttle_outlined);

  const JourneyTemplate(this.icon);

  final IconData icon;

  String get label => switch (this) {
        carParkingFlight => l10n.templateCarParkingFlight,
        trainFlight => l10n.templateTrainFlight,
        flightShuttle => l10n.templateFlightShuttle,
      };

  WizardChoice apply(WizardChoice last) => switch (this) {
        carParkingFlight => last.copyWith(main: WizardMain.flight, approach: WizardApproach.carParking),
        trainFlight => last.copyWith(main: WizardMain.flight, approach: WizardApproach.train),
        flightShuttle => last.copyWith(main: WizardMain.flight, onward: WizardOnward.shuttle),
      };
}

/// Chiave delle impostazioni del dispositivo con l'ultima scelta della procedura.
const wizardSettingKey = 'journeyWizard';

/// Ultima scelta fatta con la procedura su questo dispositivo.
Future<WizardChoice> lastWizardChoice(OfflineStore store) async {
  try {
    final json = await store.setting(wizardSettingKey);
    return json == null ? const WizardChoice() : WizardChoice.fromJson(jsonDecode(json) as Map<String, dynamic>);
  } catch (_) {
    return const WizardChoice();
  }
}

/// Giorni e ore del biglietto (locali di ciascun luogo), se già noti nella procedura.
typedef WizardTimes = ({DateTime departureDate, String departureTime, DateTime arrivalDate, String arrivalTime});

/// Tratte che nascono dalle risposte: avvicinamento da [origin] a [from], il biglietto fino a [to] (con [times] e
/// [number] se noti, altrimenti senza orari, da completare), il proseguimento fino a [destination]. Con l'auto per tutto
/// il viaggio un'unica tratta da [from] a [to]. Le tratte che partono dalla Casa di [me] sono solo sue: il ritrovo è al
/// biglietto.
List<JourneyLegDraft> wizardLegs(
  WizardChoice choice, {
  required JourneyPoint from,
  required JourneyPoint to,
  JourneyPoint? origin,
  JourneyPoint? destination,
  String? me,
  WizardTimes? times,
  String? number,
}) {
  if (choice.main == WizardMain.car) return [JourneyLegDraft(kind: JourneyLegKind.car, from: from, to: to, driverId: me)];
  final personal = origin?.isHome == true && me != null ? [me] : const <String>[];
  final legs = <JourneyLegDraft>[
    if (origin != null)
      ...switch (choice.approach) {
        WizardApproach.carParking => [
            JourneyLegDraft(kind: JourneyLegKind.car, from: origin, to: from, driverId: me, passengerIds: personal),
            JourneyLegDraft(kind: JourneyLegKind.parkingDrop, from: from, to: from, shuttle: true, passengerIds: personal),
          ],
        WizardApproach.lift => [JourneyLegDraft(kind: JourneyLegKind.lift, from: origin, to: from, passengerIds: personal)],
        WizardApproach.taxi => [JourneyLegDraft(kind: JourneyLegKind.taxi, from: origin, to: from, passengerIds: personal)],
        WizardApproach.transit => [JourneyLegDraft(kind: JourneyLegKind.transit, from: origin, to: from, passengerIds: personal)],
        WizardApproach.walk => [JourneyLegDraft(kind: JourneyLegKind.walk, from: origin, to: from, passengerIds: personal)],
        WizardApproach.train => [JourneyLegDraft(kind: JourneyLegKind.train, from: origin, to: from)],
        WizardApproach.none => const <JourneyLegDraft>[],
      },
    JourneyLegDraft(
      kind: choice.main.kind,
      from: from,
      to: to,
      departureDate: times?.departureDate,
      departureTime: times?.departureTime,
      arrivalDate: times?.arrivalDate,
      arrivalTime: times?.arrivalTime,
      number: number,
    ),
    if (destination != null)
      ...switch (choice.onward) {
        WizardOnward.taxi => [JourneyLegDraft(kind: JourneyLegKind.taxi, from: to, to: destination)],
        WizardOnward.transit => [JourneyLegDraft(kind: JourneyLegKind.transit, from: to, to: destination)],
        WizardOnward.shuttle => [JourneyLegDraft(kind: JourneyLegKind.transit, from: to, to: destination, notes: l10n.wizardShuttle)],
        WizardOnward.rental => [
            JourneyLegDraft(kind: JourneyLegKind.rentalPickup, from: to, to: to),
            JourneyLegDraft(kind: JourneyLegKind.car, from: to, to: destination, driverId: me),
          ],
        WizardOnward.walk => [JourneyLegDraft(kind: JourneyLegKind.walk, from: to, to: destination)],
        WizardOnward.lift => [JourneyLegDraft(kind: JourneyLegKind.lift, from: to, to: destination)],
        WizardOnward.none => const <JourneyLegDraft>[],
      },
  ];
  return legs;
}

/// Procedura in tre domande per un nuovo spostamento (con cosa, con orari e numero del biglietto facoltativi; come si
/// arriva alla partenza; come si prosegue), che propone le tratte da completare nell'editor. [template]: risposte già date da un modello rapido. [onCreate] crea lo
/// spostamento e restituisce l'errore da mostrare (null = creato).
Future<bool?> showJourneyWizard(
  BuildContext context, {
  required Trip trip,
  required DateTime date,
  required Future<String?> Function(List<JourneyLegDraft> legs) onCreate,
  JourneyTemplate? template,
}) =>
    showDialog<bool>(context: context, builder: (_) => _JourneyWizard(trip: trip, date: date, onCreate: onCreate, template: template));

class _JourneyWizard extends ConsumerStatefulWidget {
  const _JourneyWizard({required this.trip, required this.date, required this.onCreate, this.template});

  final Trip trip;
  final DateTime date;
  final Future<String?> Function(List<JourneyLegDraft> legs) onCreate;
  final JourneyTemplate? template;

  @override
  ConsumerState<_JourneyWizard> createState() => _JourneyWizardState();
}

class _JourneyWizardState extends ConsumerState<_JourneyWizard> {
  WizardChoice _choice = const WizardChoice();
  var _step = 0;
  JourneyPoint? _from;
  JourneyPoint? _to;
  JourneyPoint? _origin;
  JourneyPoint? _destination;
  var _originDefault = false;
  var _busy = false;
  String? _error;
  late DateTime _departureDate = widget.date;
  String? _departureTime;
  late DateTime _arrivalDate = widget.date;
  String? _arrivalTime;
  final _number = TextEditingController();

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _choice = widget.template?.apply(_choice) ?? _choice;
    lastWizardChoice(ref.read(offlineStoreProvider)).then((last) {
      if (mounted) setState(() => _choice = widget.template?.apply(last) ?? last);
    });
    final trip = widget.trip;
    if (trip.lodgingForNight(widget.date) case final l?) _destination = _lodging(l);
  }

  static JourneyPoint _lodging(Lodging l) => JourneyPoint(name: l.name, latitude: l.latitude, longitude: l.longitude, address: l.address);

  bool get _car => _choice.main == WizardMain.car;

  /// Le tre domande; con l'auto per tutto il viaggio basta la prima.
  int get _steps => _car ? 1 : 3;

  /// Partenza di base, appena si sa se c'è una Casa: la Casa per il primo spostamento del viaggio, altrimenti l'alloggio
  /// della notte prima.
  void _defaultOrigin(String? me, AsyncValue<HomePlace?> homeValue) {
    if (_originDefault || homeValue.isLoading) return;
    _originDefault = true;
    final home = homeValue.value;
    final first = widget.trip.journeys.isEmpty;
    if (first && home != null && me != null) {
      _origin = JourneyPoint(name: home.name, homeUserId: me);
    } else if (widget.trip.lodgingForNight(addDays(widget.date, -1)) case final l?) {
      _origin = _lodging(l);
    }
  }

  String _mainFrom() => switch (_choice.main) {
        WizardMain.flight => l10n.wizardAirportFrom,
        WizardMain.ferry => l10n.wizardPortFrom,
        WizardMain.car => l10n.transferFrom,
        _ => l10n.wizardStationFrom,
      };

  String _mainTo() => switch (_choice.main) {
        WizardMain.flight => l10n.wizardAirportTo,
        WizardMain.ferry => l10n.wizardPortTo,
        WizardMain.car => l10n.transferTo,
        _ => l10n.wizardStationTo,
      };

  String? _validate() {
    if (_step == 0 && (_from == null || _to == null)) return l10n.transferPlacesRequired;
    if (_step == 0 && !_car && (_departureTime == null) != (_arrivalTime == null)) return l10n.legTimesRequired;
    if (_step == 1 && _choice.approach != WizardApproach.none && _origin == null) return l10n.wizardOriginRequired;
    if (_step == 2 && _choice.onward != WizardOnward.none && _destination == null) return l10n.wizardDestinationRequired;
    return null;
  }

  Future<void> _next() async {
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    if (_step + 1 < _steps) {
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    final me = currentUserId(ref);
    final legs = wizardLegs(
      _choice,
      from: _from!,
      to: _to!,
      origin: _choice.approach == WizardApproach.none ? null : _origin,
      destination: _choice.onward == WizardOnward.none ? null : _destination,
      me: me,
      times: _car || _departureTime == null || _arrivalTime == null
          ? null
          : (departureDate: _departureDate, departureTime: _departureTime!, arrivalDate: _arrivalDate, arrivalTime: _arrivalTime!),
      number: _car || _number.text.trim().isEmpty ? null : _number.text.trim(),
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(offlineStoreProvider).setSetting(wizardSettingKey, jsonEncode(_choice.toJson()));
    } catch (_) {
      // L'ultima scelta è solo una comodità.
    }
    final failure = await widget.onCreate(legs);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = failure;
      });
    }
  }

  Future<void> _pick(String label, JourneyPoint? near, ValueChanged<JourneyPoint> onPicked) async {
    final stop = widget.trip.days.expand((d) => d.stops).firstOrNull;
    final place = await showPlacePicker(
      context,
      title: label,
      near: near?.latitude != null ? (near!.latitude!, near.longitude!) : stop == null ? null : (stop.latitude, stop.longitude),
    );
    if (place == null || !mounted) return;
    setState(() {
      onPicked(JourneyPoint(name: place.name, latitude: place.latitude, longitude: place.longitude, address: place.address));
      _error = null;
    });
  }

  Widget _place(String key, String label, JourneyPoint? value, JourneyPoint? near, ValueChanged<JourneyPoint?> onChanged, {List<(String, JourneyPoint)> suggestions = const []}) {
    final textTheme = Theme.of(context).textTheme;
    final texts = JourneyTexts(widget.trip, currentUserId(ref));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          key: Key(key),
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
          onPressed: _busy ? null : () => _pick(label, near, onChanged),
          child: Row(
            children: [
              Icon(value?.isHome == true ? Icons.home_outlined : Icons.place_outlined, color: AppColors.water),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: textTheme.labelMedium?.copyWith(color: AppColors.muted)),
                    Text(value == null ? l10n.transferPickPlace : texts.place(value), style: textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Icon(Icons.search, color: AppColors.muted),
            ],
          ),
        ),
        if (suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final (name, p) in suggestions)
                  if (value == null || p.homeUserId != value.homeUserId || p.name != value.name)
                    ActionChip(
                      key: ValueKey('$key-suggest-$name'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(p.isHome ? Icons.home_outlined : Icons.place_outlined, size: 16),
                      label: Text(name),
                      onPressed: _busy ? null : () => setState(() => onChanged(p)),
                    ),
              ],
            ),
          ),
      ],
    );
  }

  /// Giorno tra la vigilia del viaggio e il giorno dopo la fine, come nell'editor della tratta.
  Widget _dateField(String key, String label, DateTime value, ValueChanged<DateTime> onChanged) {
    final t = widget.trip;
    final days = [for (var d = addDays(t.startDate, -1); !d.isAfter(addDays(t.endDate, 1)); d = addDays(d, 1)) d];
    final options = days.contains(value) ? days : [value, ...days];
    return DropdownButtonFormField<DateTime>(
      key: Key(key),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final d in options) DropdownMenuItem(value: d, child: Text(Fmt.shortDate(d)))],
      onChanged: _busy ? null : (d) => setState(() => onChanged(d!)),
    );
  }

  Widget _timeField(String key, String label, String? value, ValueChanged<String?> onChanged) => TimeField(
        key: Key(key),
        label: label,
        value: value,
        onPick: () async {
          if (_busy) return;
          final picked = await pickTime(context, value ?? '09:00', label);
          if (picked != null && mounted) {
            setState(() {
              onChanged(formatTime(picked));
              _error = null;
            });
          }
        },
        onClear: _busy ? null : () => setState(() => onChanged(null)),
      );

  /// Orari e numero del biglietto, facoltativi: se mancano il biglietto resta da completare.
  List<Widget> _ticketFields(TextTheme textTheme) {
    final narrow = MediaQuery.sizeOf(context).width < 480;
    Widget pair(Widget a, Widget b) => narrow
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 12), b])
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: a), const SizedBox(width: 12), Expanded(flex: 2, child: b)]);
    return [
      Text(l10n.wizardTicketTimes, style: textTheme.titleSmall),
      const SizedBox(height: 8),
      pair(
        _dateField('wizard-departure-date', l10n.transferDepartureDay, _departureDate, (d) {
          _departureDate = d;
          if (_arrivalDate.isBefore(d) || daysBetween(d, _arrivalDate) > 3) _arrivalDate = d;
        }),
        _timeField('wizard-departure-time', l10n.transferDepartureTime, _departureTime, (t) => _departureTime = t),
      ),
      const SizedBox(height: 12),
      pair(
        _dateField('wizard-arrival-date-${isoDate(_departureDate)}', l10n.transferArrivalDay, _arrivalDate, (d) => _arrivalDate = d),
        _timeField('wizard-arrival-time', l10n.transferArrivalTime, _arrivalTime, (t) => _arrivalTime = t),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('wizard-number'),
        controller: _number,
        enabled: !_busy,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(labelText: l10n.transferNumber),
      ),
      const SizedBox(height: 8),
      Text(l10n.wizardTimesLater, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
    ];
  }

  Widget _chips<T>(String prefix, List<T> values, T selected, String Function(T) label, IconData Function(T) icon, String Function(T) name, ValueChanged<T> onSelected) =>
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final v in values)
            ChoiceChip(
              key: ValueKey('$prefix-${name(v)}'),
              avatar: Icon(icon(v), size: 18),
              label: Text(label(v)),
              selected: v == selected,
              onSelected: _busy ? null : (_) => setState(() => onSelected(v)),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final me = currentUserId(ref);
    final homeValue = ref.watch(homePlaceProvider);
    final home = homeValue.value;
    _defaultOrigin(me, homeValue);
    // Il treno parte da una stazione, non da casa.
    if (_choice.approach == WizardApproach.train && _origin?.isHome == true) _origin = null;
    final trip = widget.trip;
    final lodgings = <(String, JourneyPoint)>[
      for (final night in [addDays(widget.date, -1), widget.date])
        if (trip.lodgingForNight(night) case final l?) (l.name, _lodging(l)),
    ];
    final texts = JourneyTexts(trip, me);

    final List<Widget> body = switch (_step) {
      0 => [
          Text(l10n.wizardMainQuestion, style: textTheme.titleMedium),
          const SizedBox(height: 8),
          _chips('wizard-main', WizardMain.values, _choice.main, (v) => v.label, (v) => v.kind.icon, (v) => v.name, (v) => _choice = _choice.copyWith(main: v)),
          const SizedBox(height: 16),
          _place('wizard-from', _mainFrom(), _from, _to, (p) => _from = p, suggestions: _car ? [if (home != null && me != null) (l10n.journeyHomeMine, JourneyPoint(name: home.name, homeUserId: me)), ...lodgings] : const []),
          const SizedBox(height: 12),
          _place('wizard-to', _mainTo(), _to, _from, (p) => _to = p, suggestions: _car ? lodgings : const []),
          if (!_car) ...[
            const SizedBox(height: 16),
            ..._ticketFields(textTheme),
          ],
        ],
      1 => [
          Text(l10n.wizardApproachQuestion(texts.place(_from!)), style: textTheme.titleMedium),
          const SizedBox(height: 8),
          _chips('wizard-approach', WizardApproach.values, _choice.approach, (v) => v.label, (v) => v.icon, (v) => v.name, (v) => _choice = _choice.copyWith(approach: v)),
          if (_choice.approach != WizardApproach.none) ...[
            const SizedBox(height: 16),
            _place(
              'wizard-origin',
              _choice.approach == WizardApproach.train ? l10n.wizardStationFrom : l10n.wizardOrigin,
              _origin,
              _from,
              (p) => _origin = p,
              suggestions: [
                if (home != null && me != null && _choice.approach != WizardApproach.train) (l10n.journeyHomeMine, JourneyPoint(name: home.name, homeUserId: me)),
                ...lodgings,
              ],
            ),
            if (_choice.approach == WizardApproach.carParking) ...[
              const SizedBox(height: 8),
              Text(l10n.wizardParkingHint, style: textTheme.bodySmall?.copyWith(color: AppColors.muted)),
            ],
          ],
        ],
      _ => [
          Text(l10n.wizardOnwardQuestion(texts.place(_to!)), style: textTheme.titleMedium),
          const SizedBox(height: 8),
          _chips('wizard-onward', WizardOnward.values, _choice.onward, (v) => v.label, (v) => v.icon, (v) => v.name, (v) => _choice = _choice.copyWith(onward: v)),
          if (_choice.onward != WizardOnward.none) ...[
            const SizedBox(height: 16),
            _place('wizard-destination', l10n.wizardDestination, _destination, _to, (p) => _destination = p, suggestions: lodgings),
          ],
        ],
    };

    return AlertDialog(
      key: const Key('journey-wizard'),
      title: Text(l10n.wizardTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.wizardStep(_step + 1, _steps), style: textTheme.labelMedium?.copyWith(color: AppColors.water)),
              const SizedBox(height: 4),
              LinearProgressIndicator(value: (_step + 1) / _steps, minHeight: 3),
              const SizedBox(height: 16),
              ...body,
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: textTheme.bodyMedium?.copyWith(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_step > 0)
          TextButton(key: const Key('wizard-back'), onPressed: _busy ? null : () => setState(() => _step--), child: Text(l10n.wizardBack))
        else
          TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(l10n.commonCancel)),
        FilledButton(
          key: const Key('wizard-next'),
          onPressed: _busy ? null : _next,
          child: Text(_step + 1 < _steps ? l10n.wizardNext : l10n.wizardCreate),
        ),
      ],
    );
  }
}
