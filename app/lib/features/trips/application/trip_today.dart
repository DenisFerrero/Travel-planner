import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/dates.dart';
import '../data/trip_models.dart';

/// Ora attuale per la modalità "In viaggio" (fissa nei test).
final tripClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Data e minuto del giorno nel fuso del viaggio: un viaggio a Lisbona segue l'ora di Lisbona anche con il telefono
/// ancora sull'ora italiana. Con un fuso sconosciuto si usa l'ora del dispositivo.
({DateTime date, int minute}) tripLocalNow(String timeZone, DateTime now) {
  if (tz.timeZoneDatabase.locations.isEmpty) tzdata.initializeTimeZones();
  DateTime local;
  try {
    local = tz.TZDateTime.from(now, tz.getLocation(timeZone));
  } catch (_) {
    local = now.toLocal();
  }
  return (date: DateTime(local.year, local.month, local.day), minute: local.hour * 60 + local.minute);
}

/// Fuso IANA come [tz.Location]; UTC se sconosciuto.
tz.Location zoneLocation(String timeZone) {
  if (tz.timeZoneDatabase.locations.isEmpty) tzdata.initializeTimeZones();
  try {
    return tz.getLocation(timeZone);
  } catch (_) {
    return tz.UTC;
  }
}

/// Istante dell'orario [minute] della giornata [date] (minuti dell'orologio dalla mezzanotte, negativi = giorno prima,
/// oltre 1440 = giorno dopo) nel fuso [location]. Si costruisce la data e ora locale, non si sommano minuti alla
/// mezzanotte: nei giorni del cambio dell'ora tra mezzanotte e le 9:00 passano 8 o 10 ore, ma le 9:00 restano le 9:00.
tz.TZDateTime clockTime(tz.Location location, DateTime date, int minute) => tz.TZDateTime(location, date.year, date.month, date.day, 0, minute);

/// Minuto dell'orologio di [now] contato dalla mezzanotte della giornata [date], nel fuso [timeZone] (quello della
/// giornata): negativo se lì è ancora il giorno prima, oltre 1440 se è già il giorno dopo.
int minuteOfDay(String timeZone, DateTime date, DateTime now) {
  final local = tz.TZDateTime.from(now, zoneLocation(timeZone));
  return daysBetween(date, local) * 1440 + local.hour * 60 + local.minute;
}

/// Minuto attuale nella giornata [day] del viaggio, nell'ora del luogo in cui si è quel giorno.
int tripDayMinute(Trip trip, TripDay day, DateTime now) => minuteOfDay(trip.zoneOf(day), day.date, now);

/// Di quanto cambia l'ora nella giornata rispetto a quella prima (la prima rispetto a [homeZone], il fuso della Casa),
/// in minuti a mezzogiorno: positivo verso est. Null se è uguale o non si sa.
int? zoneShiftMinutes(Trip trip, TripDay day, {String? homeZone}) {
  final index = trip.days.indexOf(day);
  final before = index > 0 ? trip.zoneOf(trip.days[index - 1]) : homeZone;
  if (before == null || before == trip.zoneOf(day)) return null;
  final noon = tz.TZDateTime(zoneLocation(trip.zoneOf(day)), day.date.year, day.date.month, day.date.day, 12);
  final shift = noon.timeZoneOffset.inMinutes - tz.TZDateTime.from(noon, zoneLocation(before)).timeZoneOffset.inMinutes;
  return shift == 0 ? null : shift;
}

/// Il viaggio è in corso: oggi, nell'ora dei luoghi in cui si è, è tra la prima e l'ultima giornata.
bool isTripInProgress(Trip trip, DateTime now) => todayOf(trip, now) != null;

/// La giornata di oggi, se il viaggio è in corso. Ogni giornata va da mezzanotte a mezzanotte nel suo fuso, quello del
/// luogo in cui si è quel giorno: a New York la sera del 10 è ancora il 10, anche se a Roma è già l'11. Dopo un volo i
/// fusi di due giornate non combaciano: verso est si sovrappongono (vale la prima, finché non finisce), verso ovest
/// resta un vuoto (si è ancora nella giornata del volo).
TripDay? todayOf(Trip trip, DateTime now) {
  final minutes = [for (final day in trip.days) tripDayMinute(trip, day, now)];
  final index = minutes.indexWhere((m) => m >= 0 && m < 1440);
  if (index >= 0) return trip.days[index];
  for (var i = 0; i + 1 < minutes.length; i++) {
    if (minutes[i] >= 1440 && minutes[i + 1] < 0 && daysBetween(trip.days[i].date, trip.days[i + 1].date) == 1) return trip.days[i];
  }
  return null;
}

/// A che punto è la giornata.
enum TodayPhase {
  /// Nessuna tappa in programma.
  free,

  /// Non si è ancora partiti verso la prima tappa.
  beforeStart,

  /// Si è in una tappa ([TodayPlan.current]).
  atStop,

  /// Si va verso la prossima tappa (o si aspetta il suo orario fisso).
  onTheWay,

  /// Tutte le tappe sono passate.
  finished,
}

/// Situazione della giornata in corso, calcolata dagli orari (già spostati dal ritardo del gruppo).
class TodayPlan {
  const TodayPlan({required this.day, required this.minute, required this.phase, this.current, this.next});

  final TripDay day;

  /// Minuto attuale dalla mezzanotte della giornata.
  final int minute;
  final TodayPhase phase;

  /// Indice della tappa in cui si è.
  final int? current;

  /// Indice della prossima tappa.
  final int? next;

  TripStop? get currentStop => current == null ? null : day.stops[current!];
  TripStop? get nextStop => next == null ? null : day.stops[next!];

  /// Quando partire verso la prossima tappa per arrivarci all'orario previsto (per quelle a orario fisso: l'ultimo
  /// momento utile, attese comprese).
  int? get leaveAt => next == null ? null : leaveMinute(day, next!);

  /// Minuti mancanti alla partenza (negativi = si è già in ritardo).
  int? get minutesToLeave => leaveAt == null ? null : leaveAt! - minute;
}

/// Ora di partenza consigliata verso la tappa [index]: l'arrivo meno la tratta. Senza tratta (prima tappa senza punto
/// di partenza) coincide con l'arrivo.
int leaveMinute(TripDay day, int index) {
  final stop = day.stops[index];
  return stop.arrivalMinute - (stop.leg?.durationMinutes ?? 0);
}

TodayPlan todayPlan(TripDay day, int minute) {
  final stops = day.stops;
  if (stops.isEmpty) return TodayPlan(day: day, minute: minute, phase: TodayPhase.free);
  if (minute < leaveMinute(day, 0)) return TodayPlan(day: day, minute: minute, phase: TodayPhase.beforeStart, next: 0);
  for (var i = 0; i < stops.length; i++) {
    final stop = stops[i];
    if (minute < stop.arrivalMinute) return TodayPlan(day: day, minute: minute, phase: TodayPhase.onTheWay, next: i, current: i > 0 ? i - 1 : null);
    if (minute < stop.departureMinute) {
      return TodayPlan(day: day, minute: minute, phase: TodayPhase.atStop, current: i, next: i + 1 < stops.length ? i + 1 : null);
    }
  }
  return TodayPlan(day: day, minute: minute, phase: TodayPhase.finished, current: stops.length - 1);
}

/// Momento in cui si arriva alla tappa [index] prima dell'eventuale attesa per l'orario fisso: è il punto in cui
/// agisce il ritardo del gruppo.
int _readyMinute(TripStop stop) => stop.arrivalMinute - stop.waitMinutes;

/// Orari della giornata come da programma, cioè quelli del server senza il ritardo salvato. Si parte dagli orari ricevuti
/// (che contano anche gli spostamenti tra le tappe) e si toglie il ritardo dalla tappa in cui comincia in poi: si riduce
/// con le attese per gli orari fissi e finisce dove parte uno spostamento con un biglietto, che non aspetta.
List<int> plannedReadyMinutes(Trip trip, TripDay day) {
  final stops = day.stops;
  final result = [for (final stop in stops) _readyMinute(stop)];
  final from = day.delayIndex;
  if (from == null) return result;
  final anchored = {
    for (final j in day.journeys)
      if (!j.inbound && (trip.journey(j.journeyId)?.anchored ?? false)) j.position,
  };
  result[from] -= day.delay!.minutes;
  for (var i = from + 1; i < stops.length; i++) {
    if (anchored.contains(i)) return result;
    final before = stops[i - 1];
    var leaves = result[i - 1];
    if (before.fixedTime case final fixed?) {
      final f = fixed.split(':').map(int.parse).toList();
      final fixedMinute = leaves ~/ 1440 * 1440 + f[0] * 60 + f[1];
      if (leaves < fixedMinute) leaves = fixedMinute;
    }
    result[i] = leaves + before.durationMinutes + (_readyMinute(stops[i]) - before.departureMinute);
  }
  return result;
}

/// Ritardo da salvare perché alla tappa [index] si arrivi [extra] minuti dopo quanto previsto adesso.
int delayAdding(Trip trip, TripDay day, int index, int extra) => _readyMinute(day.stops[index]) + extra - plannedReadyMinutes(trip, day)[index];

/// Ritardo da salvare "partendo adesso" verso la tappa [index]: si arriva dopo la sua tratta.
int delayLeavingNow(Trip trip, TripDay day, int index, int minute) =>
    minute + (day.stops[index].leg?.durationMinutes ?? 0) - plannedReadyMinutes(trip, day)[index];
