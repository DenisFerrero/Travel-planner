import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/l10n.dart';
import '../../places/data/place_models.dart';
import 'budget_models.dart';
import 'checklist_models.dart';
import 'diary_models.dart';
import 'proposal_models.dart';
import 'journey_models.dart';

export 'budget_models.dart';
export 'checklist_models.dart';
export 'diary_models.dart';
export 'proposal_models.dart';
export 'journey_models.dart';

/// Mezzo di una tratta, allineato all'enum TravelMode dell'API.
enum TravelMode {
  walk('Walk', Icons.directions_walk),
  bike('Bike', Icons.directions_bike),
  car('Car', Icons.directions_car_outlined),
  transit('Transit', Icons.directions_transit_outlined);

  const TravelMode(this.apiName, this.icon);

  final String apiName;
  final IconData icon;

  String get label => switch (this) {
        walk => l10n.modeWalk,
        bike => l10n.modeBike,
        car => l10n.modeCar,
        transit => l10n.modeTransit,
      };

  /// Per le frasi: "12 min a piedi".
  String get phrase => switch (this) {
        walk => l10n.modeWalkPhrase,
        bike => l10n.modeBikePhrase,
        car => l10n.modeCarPhrase,
        transit => l10n.modeTransitPhrase,
      };

  static TravelMode fromApi(String? value) => TravelMode.values.firstWhere((m) => m.apiName == value, orElse: () => TravelMode.walk);
}

enum TripRole {
  viewer('Viewer'),
  editor('Editor'),
  owner('Owner');

  const TripRole(this.apiName);

  final String apiName;

  String get label => switch (this) {
        viewer => l10n.roleViewer,
        editor => l10n.roleEditor,
        owner => l10n.roleOwner,
      };

  bool get canEdit => this != TripRole.viewer;

  bool get isOwner => this == TripRole.owner;

  static TripRole fromApi(String? value) => TripRole.values.firstWhere((r) => r.apiName == value, orElse: () => TripRole.viewer);
}

DateTime _date(Object? value) {
  final parts = (value as String).split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}

class TripSummary {
  const TripSummary({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.role,
    required this.memberCount,
    required this.stopCount,
  });

  final String id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final TripRole role;
  final int memberCount;
  final int stopCount;

  int get dayCount => daysBetween(startDate, endDate) + 1;

  factory TripSummary.fromJson(Map<String, dynamic> json) => TripSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        startDate: _date(json['startDate']),
        endDate: _date(json['endDate']),
        role: TripRole.fromApi(json['role'] as String?),
        memberCount: json['memberCount'] as int,
        stopCount: json['stopCount'] as int,
      );
}

class Trip {
  const Trip({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.timeZone,
    required this.currency,
    required this.role,
    required this.version,
    required this.members,
    required this.days,
    this.lodgings = const [],
    this.expenses = const [],
    this.attachments = const [],
    this.checklist = const [],
    this.budget,
    this.proposals = const [],
    this.journeys = const [],
    this.journeyDefaults = const JourneyDefaults(),
    this.countries = const [],
    this.reviews = const [],
    this.diary = const [],
    this.photosByPerson = false,
    this.debtReminderDays,
    this.description,
  });

  final String id;
  final String name;
  final String? description;
  final DateTime startDate;
  final DateTime endDate;
  final String timeZone;
  final String currency;
  final TripRole role;
  final int version;
  final List<TripMember> members;
  final List<TripDay> days;

  /// Pernottamenti in ordine di arrivo.
  final List<Lodging> lodgings;
  final List<Expense> expenses;
  final List<Attachment> attachments;

  /// Voci delle liste, già in ordine.
  final List<ChecklistItem> checklist;

  /// Budget previsto; null se il gruppo non l'ha fissato.
  final TripBudget? budget;

  /// Proposte da votare, dalla più vecchia.
  final List<Proposal> proposals;

  /// Spostamenti porta a porta, in ordine di partenza.
  final List<Journey> journeys;

  /// Anticipi degli spostamenti scelti per il viaggio (o predefiniti).
  final JourneyDefaults journeyDefaults;

  /// Paesi del viaggio (dai fusi di spostamenti, alloggi e tappe), per gli avvisi sui documenti.
  final List<TripCountry> countries;

  /// Voti personali alle tappe.
  final List<StopReview> reviews;

  /// Voci del diario delle giornate, dalla più vecchia.
  final List<DiaryEntry> diary;

  /// Galleria delle foto divisa per chi le ha caricate invece che per giornata (scelta del gruppo).
  final bool photosByPerson;

  /// Ogni quanti giorni ricordare a chi usa l'app i suoi conti aperti a viaggio finito (0 = mai): scelta personale,
  /// null se il server non l'ha mandata.
  final int? debtReminderDays;

  /// Voti di una tappa, dal più vecchio.
  List<StopReview> reviewsOf(String stopId) => [for (final r in reviews) if (r.stopId == stopId) r];

  RatingSummary? ratingOf(String stopId) => RatingSummary.of([for (final r in reviews) if (r.stopId == stopId) r.rating]);

  /// Diario di una giornata, dalla voce più vecchia.
  List<DiaryEntry> diaryOf(String dayId) => [for (final e in diary) if (e.dayId == dayId) e]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  Journey? journey(String? id) => id == null ? null : journeys.where((j) => j.id == id).firstOrNull;

  /// Tratta di uno spostamento con lo spostamento a cui appartiene.
  (Journey, JourneyLeg)? journeyLeg(String? legId) {
    if (legId == null) return null;
    for (final j in journeys) {
      if (j.leg(legId) case final leg?) return (j, leg);
    }
    return null;
  }

  /// Tratte di un tipo in tutti gli spostamenti (es. i parcheggi a cui può rimandare il ritiro dell'auto).
  List<(Journey, JourneyLeg)> legsOfKind(JourneyLegKind kind) => [for (final j in journeys) for (final l in j.legs) if (l.kind == kind) (j, l)];

  /// Spese segnate da una tratta ("Aggiungi come spesa").
  List<Expense> expensesOfLeg(String legId) => [for (final e in expenses) if (e.journeyLegId == legId) e];

  /// Allegati collegati a una tratta (biglietti, foto di dove è rimasta l'auto).
  List<Attachment> attachmentsOfLeg(String legId) => [for (final a in attachments) if (a.journeyLegId == legId) a];

  /// Nome di un partecipante, se c'è.
  String? memberName(String userId) => members.where((m) => m.userId == userId).firstOrNull?.displayName;

  /// Fuso degli orari di [day]: quello del luogo in cui si è (dopo un volo per Lisbona, Lisbona), altrimenti del viaggio.
  String zoneOf(TripDay day) => day.timeZone ?? timeZone;

  /// Fuso degli orari di una tappa: il suo, dopo uno spostamento a metà giornata verso un altro fuso.
  String zoneOfStop(TripDay day, TripStop stop) => stop.timeZone ?? zoneOf(day);

  /// Voci di una lista, nell'ordine scelto.
  List<ChecklistItem> checklistOf(ChecklistKind kind) => [for (final i in checklist) if (i.kind == kind) i]..sort((a, b) => a.position.compareTo(b.position));

  /// Alloggio in cui si dorme la notte di [date], se c'è.
  Lodging? lodgingForNight(DateTime date) => lodgings.where((l) => l.coversNight(date)).firstOrNull;

  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        startDate: _date(json['startDate']),
        endDate: _date(json['endDate']),
        timeZone: json['timeZone'] as String,
        currency: json['currency'] as String,
        role: TripRole.fromApi(json['role'] as String?),
        version: json['version'] as int,
        members: [for (final m in json['members'] as List) TripMember.fromJson(m as Map<String, dynamic>)],
        days: [for (final d in json['days'] as List) TripDay.fromJson(d as Map<String, dynamic>)],
        lodgings: [for (final l in json['lodgings'] as List? ?? const []) Lodging.fromJson(l as Map<String, dynamic>)],
        expenses: [for (final e in json['expenses'] as List? ?? const []) Expense.fromJson(e as Map<String, dynamic>)],
        attachments: [for (final a in json['attachments'] as List? ?? const []) Attachment.fromJson(a as Map<String, dynamic>)],
        checklist: [for (final i in json['checklist'] as List? ?? const []) ChecklistItem.fromJson(i as Map<String, dynamic>)],
        budget: json['budget'] == null ? null : TripBudget.fromJson(json['budget'] as Map<String, dynamic>),
        proposals: [for (final p in json['proposals'] as List? ?? const []) Proposal.fromJson(p as Map<String, dynamic>)],
        journeys: [for (final j in json['journeys'] as List? ?? const []) Journey.fromJson(j as Map<String, dynamic>)],
        journeyDefaults: JourneyDefaults.fromJson(json['journeyDefaults'] as Map<String, dynamic>?),
        countries: [for (final c in json['countries'] as List? ?? const []) TripCountry.fromJson(c as Map<String, dynamic>)],
        reviews: [for (final r in json['reviews'] as List? ?? const []) StopReview.fromJson(r as Map<String, dynamic>)],
        diary: [for (final e in json['diary'] as List? ?? const []) DiaryEntry.fromJson(e as Map<String, dynamic>)],
        photosByPerson: json['photosByPerson'] as bool? ?? false,
        debtReminderDays: json['debtReminderDays'] as int?,
      );
}

/// Pernottamento: notti da [checkIn] a [checkOut] escluso.
class Lodging {
  const Lodging({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.checkIn,
    required this.nights,
    this.placeId,
    this.address,
    this.notes,
  });

  final String id;
  final String? placeId;
  final String name;
  final double latitude;
  final double longitude;
  final String? address;
  final DateTime checkIn;
  final int nights;
  final String? notes;

  DateTime get checkOut => DateTime(checkIn.year, checkIn.month, checkIn.day + nights);

  bool coversNight(DateTime date) {
    final night = DateTime(date.year, date.month, date.day);
    return !night.isBefore(checkIn) && night.isBefore(checkOut);
  }

  factory Lodging.fromJson(Map<String, dynamic> json) => Lodging(
        id: json['id'] as String,
        placeId: json['placeId'] as String?,
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        address: json['address'] as String?,
        checkIn: _date(json['checkIn']),
        nights: json['nights'] as int,
        notes: json['notes'] as String?,
      );
}

/// Come si sceglie la partenza o l'arrivo di una giornata, allineato all'enum AnchorKind dell'API.
enum AnchorKind {
  auto('Auto'),
  none('None'),
  lodging('Lodging'),
  custom('Custom');

  const AnchorKind(this.apiName);

  final String apiName;

  static AnchorKind fromApi(String? value) => AnchorKind.values.firstWhere((k) => k.apiName == value, orElse: () => AnchorKind.auto);
}

/// Impostazione della partenza o dell'arrivo; si usa anche per modificarla.
class AnchorSetting {
  const AnchorSetting(this.kind, {this.lodgingId, this.placeId, this.name, this.latitude, this.longitude});

  static const auto = AnchorSetting(AnchorKind.auto);

  final AnchorKind kind;
  final String? lodgingId;

  /// Solo in modifica: luogo salvato da usare come punto personalizzato.
  final String? placeId;
  final String? name;
  final double? latitude;
  final double? longitude;

  factory AnchorSetting.fromJson(Map<String, dynamic>? json) => json == null
      ? auto
      : AnchorSetting(
          AnchorKind.fromApi(json['kind'] as String?),
          lodgingId: json['lodgingId'] as String?,
          name: json['name'] as String?,
          latitude: (json['latitude'] as num?)?.toDouble(),
          longitude: (json['longitude'] as num?)?.toDouble(),
        );

  Map<String, dynamic> toJson() => {
        'kind': kind.apiName,
        'lodgingId': ?lodgingId,
        'placeId': ?placeId,
        'name': ?name,
        'latitude': ?latitude,
        'longitude': ?longitude,
      };
}

/// Partenza o arrivo effettivo della giornata. [suggested] = scelto in automatico da pernottamenti e spostamenti;
/// [minute] = ora di partenza oppure di arrivo; [leg] (solo per l'arrivo) = tratta dall'ultima tappa.
/// [journeyId]: è il luogo d'arrivo di uno spostamento arrivato nella notte o il giorno prima.
class DayAnchor {
  const DayAnchor({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.suggested,
    required this.minute,
    this.lodgingId,
    this.journeyId,
    this.leg,
  });

  final String name;
  final double latitude;
  final double longitude;
  final String? lodgingId;
  final String? journeyId;
  final bool suggested;
  final int minute;
  final Leg? leg;

  bool get isLodging => lodgingId != null;

  bool get isJourney => journeyId != null;

  factory DayAnchor.fromJson(Map<String, dynamic> json) => DayAnchor(
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        lodgingId: json['lodgingId'] as String?,
        journeyId: json['journeyId'] as String?,
        suggested: json['suggested'] as bool? ?? false,
        minute: json['minute'] as int,
        leg: json['leg'] == null ? null : Leg.fromJson(json['leg'] as Map<String, dynamic>),
      );
}

class TripMember {
  const TripMember({required this.userId, required this.email, required this.displayName, required this.role});

  final String userId;
  final String email;
  final String displayName;
  final TripRole role;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  factory TripMember.fromJson(Map<String, dynamic> json) => TripMember(
        userId: json['userId'] as String,
        email: json['email'] as String,
        displayName: json['displayName'] as String,
        role: TripRole.fromApi(json['role'] as String?),
      );
}

class TripDay {
  const TripDay({
    required this.id,
    required this.date,
    required this.startTime,
    required this.stops,
    this.title,
    this.notes,
    this.defaultMode = TravelMode.walk,
    this.start,
    this.end,
    this.startSetting = AnchorSetting.auto,
    this.endSetting = AnchorSetting.auto,
    this.delay,
    this.journeys = const [],
    this.earliestStartMinute,
    this.timeZone,
  });

  final String id;
  final DateTime date;

  /// Fuso IANA del luogo in cui si è nella giornata, dato dal server: gli orari (minuti dalla mezzanotte) sono
  /// nell'ora di quel luogo. Null se manca: vale il fuso del viaggio ([Trip.zoneOf]).
  final String? timeZone;
  final String? title;
  final String? notes;

  /// "HH:mm"
  final String startTime;

  /// Mezzo usato per le tratte senza un mezzo scelto.
  final TravelMode defaultMode;
  final List<TripStop> stops;

  /// Da dove si parte (es. l'hotel) e dove si arriva la sera, se ci sono.
  final DayAnchor? start;
  final DayAnchor? end;
  final AnchorSetting startSetting;
  final AnchorSetting endSetting;

  /// Ritardo del gruppo indicato durante il viaggio: gli orari delle tappe sono già spostati.
  final DayDelay? delay;

  /// Spostamenti che partono o arrivano in questa giornata, con la posizione tra le tappe.
  final List<DayJourney> journeys;

  /// Si parte dall'arrivo di uno spostamento: gli orari non cominciano prima di questo minuto.
  final int? earliestStartMinute;

  /// Ora d'inizio scelta, in minuti.
  int get startMinuteChosen {
    final parts = startTime.split(':').map(int.parse).toList();
    return parts[0] * 60 + parts[1];
  }

  /// Ora da cui partono gli orari: quella scelta, o più tardi se prima non si è ancora arrivati.
  int get startMinute {
    final earliest = earliestStartMinute;
    return earliest != null && earliest > startMinuteChosen ? earliest.clamp(0, 23 * 60 + 59) : startMinuteChosen;
  }

  /// Minuti di ritardo all'appuntamento con uno spostamento in partenza (0 = in tempo).
  int get lateForJourney => journeys.fold(0, (late, j) => j.lateMinutes > late ? j.lateMinutes : late);

  /// Spostamenti da mostrare prima della tappa [index] ([index] = numero di tappe: dopo l'ultima).
  List<DayJourney> journeysAt(int index) => [for (final j in journeys) if (!j.inbound && j.position == index) j];

  /// Spostamenti partiti un giorno prima, in cima alla giornata.
  List<DayJourney> get inboundJourneys => [for (final j in journeys) if (j.inbound) j];

  /// Posizione della tappa da cui vale il ritardo; null senza ritardo.
  int? get delayIndex {
    final from = delay?.fromStopId;
    if (from == null) return null;
    final index = stops.indexWhere((s) => s.id == from);
    return index < 0 ? null : index;
  }

  /// Tratte della giornata, compresa quella finale verso il punto di arrivo.
  List<Leg> get legs => [for (final s in stops) ?s.leg, ?end?.leg];

  /// Minuti totali dalla partenza alla fine dell'ultima tappa.
  int get plannedMinutes => stops.isEmpty ? 0 : stops.last.departureMinute - startMinute;

  /// La stessa giornata con altre tappe o un altro fuso.
  TripDay copyWith({List<TripStop>? stops, String? timeZone}) => TripDay(
        id: id,
        date: date,
        title: title,
        notes: notes,
        startTime: startTime,
        defaultMode: defaultMode,
        stops: stops ?? this.stops,
        start: start,
        end: end,
        startSetting: startSetting,
        endSetting: endSetting,
        delay: delay,
        journeys: journeys,
        earliestStartMinute: earliestStartMinute,
        timeZone: timeZone ?? this.timeZone,
      );

  factory TripDay.fromJson(Map<String, dynamic> json) => TripDay(
        id: json['id'] as String,
        date: _date(json['date']),
        title: json['title'] as String?,
        notes: json['notes'] as String?,
        startTime: json['startTime'] as String,
        defaultMode: TravelMode.fromApi(json['defaultMode'] as String?),
        stops: [for (final s in json['stops'] as List) TripStop.fromJson(s as Map<String, dynamic>)],
        start: json['start'] == null ? null : DayAnchor.fromJson(json['start'] as Map<String, dynamic>),
        end: json['end'] == null ? null : DayAnchor.fromJson(json['end'] as Map<String, dynamic>),
        startSetting: AnchorSetting.fromJson(json['startSetting'] as Map<String, dynamic>?),
        endSetting: AnchorSetting.fromJson(json['endSetting'] as Map<String, dynamic>?),
        delay: json['delay'] == null ? null : DayDelay.fromJson(json['delay'] as Map<String, dynamic>),
        journeys: [for (final j in json['journeys'] as List? ?? const []) DayJourney.fromJson(j as Map<String, dynamic>)],
        earliestStartMinute: json['earliestStartMinute'] as int?,
        timeZone: json['timeZone'] as String?,
      );
}

/// Ritardo del gruppo: dalla tappa [fromStopId] in poi si arriva [minutes] dopo il previsto (negativo = in anticipo).
class DayDelay {
  const DayDelay({required this.fromStopId, required this.minutes});

  final String fromStopId;
  final int minutes;

  factory DayDelay.fromJson(Map<String, dynamic> json) => DayDelay(fromStopId: json['fromStopId'] as String, minutes: json['minutes'] as int);
}

class TripStop {
  const TripStop({
    required this.id,
    required this.dayId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.category,
    required this.durationMinutes,
    required this.arrivalMinute,
    required this.departureMinute,
    required this.waitMinutes,
    required this.lateMinutes,
    this.placeId,
    this.address,
    this.openingHours,
    this.fixedTime,
    this.notes,
    this.leg,
    this.opening,
    this.visit,
    this.outdoor = false,
    this.timeZone,
  });

  final String id;
  final String dayId;
  final String? placeId;
  final String name;
  final double latitude;
  final double longitude;
  final String? address;
  final PlaceCategory category;
  final String? openingHours;
  final int durationMinutes;

  /// "HH:mm" se l'orario di arrivo è vincolato.
  final String? fixedTime;
  final String? notes;
  final int arrivalMinute;
  final int departureMinute;
  final int waitMinutes;
  final int lateMinutes;

  /// Tratta per arrivare qui dalla tappa precedente (assente per la prima).
  final Leg? leg;

  /// Confronto con gli orari di apertura, se noti.
  final OpeningInfo? opening;

  /// "Ci siamo stati", se il gruppo l'ha segnato.
  final StopVisit? visit;

  /// All'aperto (la pioggia la rovina): scelto sulla tappa o ricavato dalla categoria (parchi e panorami).
  final bool outdoor;

  /// Fuso della tappa se diverso da quello della giornata (dopo uno spostamento verso un altro fuso).
  final String? timeZone;

  TripStop withoutLeg() => TripStop(
        id: id, dayId: dayId, placeId: placeId, name: name, latitude: latitude, longitude: longitude, address: address, category: category,
        openingHours: openingHours, durationMinutes: durationMinutes, fixedTime: fixedTime, notes: notes, arrivalMinute: arrivalMinute,
        departureMinute: departureMinute, waitMinutes: waitMinutes, lateMinutes: lateMinutes, opening: opening, visit: visit,
        outdoor: outdoor, timeZone: timeZone,
      );

  factory TripStop.fromJson(Map<String, dynamic> json) => TripStop(
        id: json['id'] as String,
        dayId: json['dayId'] as String,
        placeId: json['placeId'] as String?,
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        address: json['address'] as String?,
        category: PlaceCategory.fromApi(json['category'] as String?),
        openingHours: json['openingHours'] as String?,
        durationMinutes: json['durationMinutes'] as int,
        fixedTime: json['fixedTime'] as String?,
        notes: json['notes'] as String?,
        arrivalMinute: json['arrivalMinute'] as int,
        departureMinute: json['departureMinute'] as int,
        waitMinutes: json['waitMinutes'] as int,
        lateMinutes: json['lateMinutes'] as int,
        leg: json['leg'] == null ? null : Leg.fromJson(json['leg'] as Map<String, dynamic>),
        opening: json['opening'] == null ? null : OpeningInfo.fromJson(json['opening'] as Map<String, dynamic>),
        visit: json['visit'] == null ? null : StopVisit.fromJson(json['visit'] as Map<String, dynamic>),
        outdoor: json['outdoor'] as bool? ?? false,
        timeZone: json['timeZone'] as String?,
      );
}

List<List<double>> _path(Object? value) => [
      for (final p in value as List? ?? const []) [for (final c in p as List) (c as num).toDouble()],
    ];

/// Tratta calcolata da Valhalla/OpenTripPlanner oppure stimata in linea d'aria.
class Leg {
  const Leg({
    required this.mode,
    required this.isDefaultMode,
    required this.source,
    required this.durationMinutes,
    required this.distanceMeters,
    required this.optionIndex,
    required this.options,
    required this.path,
    this.estimateReason,
    this.steps,
    this.indicative = false,
    this.via = const [],
  });

  final TravelMode mode;
  final bool isDefaultMode;

  /// valhalla, otp oppure estimate.
  final String source;

  /// disabled, unavailable, noRoute, pending.
  final String? estimateReason;
  final int durationMinutes;
  final int distanceMeters;
  final int optionIndex;
  final List<RouteOptionInfo> options;

  /// Punti [lat, lon].
  final List<List<double>> path;
  final List<TransitStep>? steps;

  /// Orari dei mezzi presi da un giorno simile: la data è fuori dal calendario dell'azienda.
  final bool indicative;

  /// Punti di passaggio scelti sulla mappa [lat, lon].
  final List<List<double>> via;

  bool get isEstimate => source == 'estimate';

  /// Oltre queste distanze a piedi o in bici la tratta non ha senso (tappe in città lontane, centinaia di ore di
  /// cammino): l'app avvisa e propone un altro mezzo o uno spostamento.
  static const walkLimitMeters = 30000, bikeLimitMeters = 150000;

  bool get tooFar => switch (mode) {
        TravelMode.walk => distanceMeters > walkLimitMeters,
        TravelMode.bike => distanceMeters > bikeLimitMeters,
        _ => false,
      };

  factory Leg.fromJson(Map<String, dynamic> json) => Leg(
        mode: TravelMode.fromApi(json['mode'] as String?),
        isDefaultMode: json['isDefaultMode'] as bool,
        source: json['source'] as String,
        estimateReason: json['estimateReason'] as String?,
        durationMinutes: json['durationMinutes'] as int,
        distanceMeters: json['distanceMeters'] as int,
        optionIndex: json['optionIndex'] as int,
        options: [for (final o in json['options'] as List) RouteOptionInfo.fromJson(o as Map<String, dynamic>)],
        path: _path(json['path']),
        steps: json['steps'] == null ? null : [for (final s in json['steps'] as List) TransitStep.fromJson(s as Map<String, dynamic>)],
        indicative: json['indicative'] as bool? ?? false,
        via: _path(json['via']),
      );
}

class RouteOptionInfo {
  const RouteOptionInfo({required this.durationMinutes, required this.distanceMeters, this.summary, this.startMinute, this.endMinute, this.transfers = 0});

  final int durationMinutes;
  final int distanceMeters;
  final String? summary;
  final int? startMinute;
  final int? endMinute;
  final int transfers;

  factory RouteOptionInfo.fromJson(Map<String, dynamic> json) => RouteOptionInfo(
        durationMinutes: json['durationMinutes'] as int,
        distanceMeters: json['distanceMeters'] as int,
        summary: json['summary'] as String?,
        startMinute: json['startMinute'] as int?,
        endMinute: json['endMinute'] as int?,
        transfers: json['transfers'] as int? ?? 0,
      );
}

/// Tratto di un itinerario con i mezzi: a piedi (line nulla) o su una linea.
class TransitStep {
  const TransitStep({
    required this.mode,
    required this.startMinute,
    required this.endMinute,
    required this.distanceMeters,
    required this.path,
    this.line,
    this.headsign,
    this.from,
    this.to,
  });

  /// WALK, BUS, TRAM, SUBWAY, RAIL...
  final String mode;
  final String? line;
  final String? headsign;
  final String? from;
  final String? to;
  final int startMinute;
  final int endMinute;
  final int distanceMeters;
  final List<List<double>> path;

  bool get isWalk => line == null;

  String get modeName => switch (mode) {
        'BUS' => l10n.transitBus,
        'TRAM' => l10n.transitTram,
        'SUBWAY' => l10n.transitSubway,
        'RAIL' => l10n.transitRail,
        'FUNICULAR' => l10n.transitFunicular,
        'FERRY' => l10n.transitFerry,
        _ => isWalk ? l10n.transitWalk : mode,
      };

  IconData get icon => switch (mode) {
        'BUS' => Icons.directions_bus_outlined,
        'TRAM' => Icons.tram_outlined,
        'SUBWAY' => Icons.subway_outlined,
        'RAIL' => Icons.train_outlined,
        'FERRY' => Icons.directions_boat_outlined,
        _ => isWalk ? Icons.directions_walk : Icons.directions_transit_outlined,
      };

  factory TransitStep.fromJson(Map<String, dynamic> json) => TransitStep(
        mode: json['mode'] as String,
        line: json['line'] as String?,
        headsign: json['headsign'] as String?,
        from: json['from'] as String?,
        to: json['to'] as String?,
        startMinute: json['startMinute'] as int,
        endMinute: json['endMinute'] as int,
        distanceMeters: json['distanceMeters'] as int,
        path: _path(json['path']),
      );
}

/// Stato di Valhalla e OpenTripPlanner lato server.
class RoutingStatus {
  const RoutingStatus({required this.streetEnabled, required this.streetAvailable, required this.transitEnabled, required this.transitAvailable, this.transitAttribution});

  final bool streetEnabled;
  final bool streetAvailable;
  final bool transitEnabled;
  final bool transitAvailable;

  /// Crediti del feed GTFS da mostrare con gli orari dei mezzi.
  final String? transitAttribution;

  bool get allUsable => streetEnabled && streetAvailable && transitEnabled && transitAvailable;

  factory RoutingStatus.fromJson(Map<String, dynamic> json) {
    final street = json['street'] as Map<String, dynamic>;
    final transit = json['transit'] as Map<String, dynamic>;
    return RoutingStatus(
      streetEnabled: street['enabled'] as bool,
      streetAvailable: street['available'] as bool,
      transitEnabled: transit['enabled'] as bool,
      transitAvailable: transit['available'] as bool,
      transitAttribution: transit['attribution'] as String?,
    );
  }
}

/// Visita confrontata con gli orari di apertura.
class OpeningInfo {
  const OpeningInfo({required this.status, this.hours, this.opensAt, this.closesAt});

  /// open, closed, beforeOpening, closesDuringVisit, afterClosing.
  final String status;

  /// Orari del giorno, es. "09:00–19:00".
  final String? hours;
  final int? opensAt;
  final int? closesAt;

  bool get isProblem => status != 'open';

  factory OpeningInfo.fromJson(Map<String, dynamic> json) => OpeningInfo(
        status: json['status'] as String,
        hours: json['hours'] as String?,
        opensAt: json['opensAt'] as int?,
        closesAt: json['closesAt'] as int?,
      );
}

/// Tappa nell'ordine valutato dall'ottimizzazione.
class OptimizedStop {
  const OptimizedStop({required this.id, required this.name, required this.arrivalMinute, required this.departureMinute, required this.travelMinutes, required this.lateMinutes, this.opening});

  final String id;
  final String name;
  final int arrivalMinute;
  final int departureMinute;
  final int travelMinutes;
  final int lateMinutes;

  /// Problema con gli orari di apertura (closed, beforeOpening, ...), oppure null.
  final String? opening;

  factory OptimizedStop.fromJson(Map<String, dynamic> json) => OptimizedStop(
        id: json['id'] as String,
        name: json['name'] as String,
        arrivalMinute: json['arrivalMinute'] as int,
        departureMinute: json['departureMinute'] as int,
        travelMinutes: json['travelMinutes'] as int,
        lateMinutes: json['lateMinutes'] as int,
        opening: json['opening'] as String?,
      );
}

class TourSummary {
  const TourSummary({required this.stops, required this.travelMinutes, required this.endMinute, required this.lateMinutes, required this.openingIssues, this.endTravelMinutes = 0});

  final List<OptimizedStop> stops;
  final int travelMinutes;
  final int endMinute;
  final int lateMinutes;
  final int openingIssues;

  /// Tratta verso il punto di arrivo (0 se non c'è).
  final int endTravelMinutes;

  factory TourSummary.fromJson(Map<String, dynamic> json) => TourSummary(
        stops: [for (final s in json['stops'] as List) OptimizedStop.fromJson(s as Map<String, dynamic>)],
        travelMinutes: json['travelMinutes'] as int,
        endMinute: json['endMinute'] as int,
        lateMinutes: json['lateMinutes'] as int,
        openingIssues: json['openingIssues'] as int,
        endTravelMinutes: json['endTravelMinutes'] as int? ?? 0,
      );
}

/// Proposta di riordino: [improved] falso = l'ordine attuale è già il migliore trovato.
class OptimizationResult {
  const OptimizationResult({required this.mode, required this.source, required this.improved, required this.current, required this.proposed, this.start, this.end});

  final TravelMode mode;

  /// valhalla, otp oppure estimate.
  final String source;
  final bool improved;
  final TourSummary current;
  final TourSummary proposed;

  /// Punti di partenza e arrivo fissi della giornata (es. l'hotel).
  final String? start;
  final String? end;

  factory OptimizationResult.fromJson(Map<String, dynamic> json) => OptimizationResult(
        mode: TravelMode.fromApi(json['mode'] as String?),
        source: json['source'] as String,
        improved: json['improved'] as bool,
        current: TourSummary.fromJson(json['current'] as Map<String, dynamic>),
        proposed: TourSummary.fromJson(json['proposed'] as Map<String, dynamic>),
        start: json['start'] as String?,
        end: json['end'] as String?,
      );
}
