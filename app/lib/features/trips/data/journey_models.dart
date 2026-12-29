import 'package:material_ui/material_ui.dart';

import '../../../core/dates.dart';
import '../../../core/l10n.dart';

/// Giorni e ore di un biglietto da creare (locali di ciascun luogo), se già noti (procedura, ritorno).
typedef TicketTimes = ({DateTime departureDate, String departureTime, DateTime arrivalDate, String arrivalTime});

/// Famiglia di una tratta: con biglietto (orari fissi), libera (durata calcolata) o sosta (una durata in un posto).
enum JourneyLegFamily {
  ticketed('Ticketed'),
  free('Free'),
  stop('Stop');

  const JourneyLegFamily(this.apiName);

  final String apiName;

  static JourneyLegFamily fromApi(String? value) => JourneyLegFamily.values.firstWhere((f) => f.apiName == value, orElse: () => JourneyLegFamily.free);
}

/// Tipo di una tratta, allineato all'enum JourneyLegKind dell'API.
enum JourneyLegKind {
  flight('Flight', Icons.flight, JourneyLegFamily.ticketed),
  train('Train', Icons.train_outlined, JourneyLegFamily.ticketed),
  bus('Bus', Icons.directions_bus_outlined, JourneyLegFamily.ticketed),
  ferry('Ferry', Icons.directions_boat_outlined, JourneyLegFamily.ticketed),
  walk('Walk', Icons.directions_walk, JourneyLegFamily.free),
  car('Car', Icons.directions_car_outlined, JourneyLegFamily.free),
  taxi('Taxi', Icons.local_taxi_outlined, JourneyLegFamily.free),
  transit('Transit', Icons.directions_transit_outlined, JourneyLegFamily.free),
  bike('Bike', Icons.directions_bike, JourneyLegFamily.free),
  lift('Lift', Icons.emoji_people_outlined, JourneyLegFamily.free),
  parkingDrop('ParkingDrop', Icons.local_parking, JourneyLegFamily.stop),
  parkingPickup('ParkingPickup', Icons.local_parking, JourneyLegFamily.stop),
  rentalPickup('RentalPickup', Icons.car_rental, JourneyLegFamily.stop),
  rentalReturn('RentalReturn', Icons.car_rental, JourneyLegFamily.stop),
  security('Security', Icons.security_outlined, JourneyLegFamily.stop),
  baggageClaim('BaggageClaim', Icons.luggage_outlined, JourneyLegFamily.stop),
  other('Other', Icons.more_horiz, JourneyLegFamily.stop);

  const JourneyLegKind(this.apiName, this.icon, this.family);

  final String apiName;
  final IconData icon;
  final JourneyLegFamily family;

  bool get isTicketed => family == JourneyLegFamily.ticketed;

  bool get isParking => this == parkingDrop || this == parkingPickup;

  bool get isRental => this == rentalPickup || this == rentalReturn;

  /// Parcheggio o noleggio: tariffa e orari dello sportello come testo.
  bool get hasDesk => isParking || isRental;

  /// Sosta a cui rimanda una sosta di ritorno: riprendere l'auto → dove la si è lasciata, riconsegnare il noleggio →
  /// dove la si è ritirata.
  JourneyLegKind? get pairedKind => switch (this) {
        parkingPickup => parkingDrop,
        rentalReturn => rentalPickup,
        _ => null,
      };

  /// Si può segnare come spesa: biglietti, parcheggi, noleggi, taxi.
  bool get canBeExpense => isTicketed || hasDesk || this == taxi;

  String get label => switch (this) {
        flight => l10n.legKindFlight,
        train => l10n.legKindTrain,
        bus => l10n.legKindBus,
        ferry => l10n.legKindFerry,
        walk => l10n.legKindWalk,
        car => l10n.legKindCar,
        taxi => l10n.legKindTaxi,
        transit => l10n.legKindTransit,
        bike => l10n.legKindBike,
        lift => l10n.legKindLift,
        parkingDrop => l10n.legKindParkingDrop,
        parkingPickup => l10n.legKindParkingPickup,
        rentalPickup => l10n.legKindRentalPickup,
        rentalReturn => l10n.legKindRentalReturn,
        security => l10n.legKindSecurity,
        baggageClaim => l10n.legKindBaggageClaim,
        other => l10n.legKindOther,
      };

  static JourneyLegKind fromApi(String? value) => JourneyLegKind.values.firstWhere((k) => k.apiName == value, orElse: () => JourneyLegKind.other);
}

/// Partenza o arrivo di una tratta. La Casa di un partecipante ([homeUserId]) arriva senza posizione: la conoscono solo
/// la persona e il server.
class JourneyPoint {
  const JourneyPoint({required this.name, this.latitude, this.longitude, this.address, this.timeZone = 'Europe/Rome', this.homeUserId});

  final String name;
  final double? latitude;
  final double? longitude;
  final String? address;
  final String timeZone;
  final String? homeUserId;

  bool get isHome => homeUserId != null;

  factory JourneyPoint.fromJson(Map<String, dynamic> json) => JourneyPoint(
        name: json['name'] as String,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        address: json['address'] as String?,
        timeZone: json['timeZone'] as String? ?? 'Europe/Rome',
        homeUserId: json['homeUserId'] as String?,
      );

  /// Come lo vuole l'API per salvarlo: la Casa solo con l'id della persona.
  Map<String, dynamic> toInput() => homeUserId != null
      ? {'homeUserId': homeUserId}
      : {'name': name, 'latitude': latitude, 'longitude': longitude, 'address': address};
}

/// Ora calcolata: data e ora "HH:mm" locali del luogo e lo stesso istante in UTC.
class JourneyTime {
  const JourneyTime({required this.date, required this.time, required this.timeZone, required this.at});

  final DateTime date;
  final String time;
  final String timeZone;
  final DateTime at;

  /// Minuti dalla mezzanotte di [day] (negativi = giorno prima, oltre 1440 = dopo).
  int minuteOf(DateTime day) {
    final parts = time.split(':').map(int.parse).toList();
    return daysBetween(day, date) * 1440 + parts[0] * 60 + parts[1];
  }

  factory JourneyTime.fromJson(Map<String, dynamic> json) => JourneyTime(
        date: parseDate(json['date'] as String),
        time: json['time'] as String,
        timeZone: json['timeZone'] as String,
        at: DateTime.parse(json['at'] as String).toUtc(),
      );
}

/// Tratta di uno spostamento: dati inseriti e orari calcolati ([departure], [arrival]).
class JourneyLeg {
  const JourneyLeg({
    required this.id,
    required this.position,
    required this.kind,
    required this.from,
    required this.to,
    this.passengerIds = const [],
    this.driverId,
    this.departureDate,
    this.departureTime,
    this.arrivalDate,
    this.arrivalTime,
    this.carrier,
    this.number,
    this.bookingCode,
    this.seats,
    this.terminal,
    this.notes,
    this.advanceMinutes,
    this.exitMinutes,
    this.minConnectionMinutes,
    this.checkedBaggage = false,
    this.delayMinutes = 0,
    this.durationMinutes,
    this.shuttle = false,
    this.shuttleMinutes,
    this.departure,
    this.arrival,
    this.scheduledMinutes = 0,
    this.direction = 'Forward',
    this.advance = 0,
    this.exit = 0,
    this.minConnection = 0,
    this.lateMinutes = 0,
    this.waitMinutes = 0,
    this.connectionMinutes,
    this.shortConnection = false,
    this.routeSource,
    this.routeEstimated = false,
    this.rate,
    this.openingHours,
    this.parkingLevel,
    this.parkingSpot,
    this.parkingTicket,
    this.parkingNote,
    this.pairedLegId,
    this.needsTimes = false,
    this.checkInHours,
    this.checkInUrl,
    this.baggageAllowance,
    this.doneBy = const {},
  });

  final String id;
  final int position;
  final JourneyLegKind kind;
  final JourneyPoint from;
  final JourneyPoint to;
  final List<String> passengerIds;
  final String? driverId;
  final DateTime? departureDate;
  final String? departureTime;
  final DateTime? arrivalDate;
  final String? arrivalTime;
  final String? carrier;
  final String? number;
  final String? bookingCode;
  final String? seats;
  final String? terminal;
  final String? notes;
  final int? advanceMinutes;
  final int? exitMinutes;
  final int? minConnectionMinutes;
  final bool checkedBaggage;
  final int delayMinutes;
  final int? durationMinutes;
  final bool shuttle;
  final int? shuttleMinutes;
  final JourneyTime? departure;
  final JourneyTime? arrival;
  final int scheduledMinutes;

  /// Fixed (biglietto o partenza fissa), Backward (all'indietro da un biglietto) o Forward.
  final String direction;

  /// Margini effettivi (scelti sulla tratta o predefiniti del viaggio).
  final int advance;
  final int exit;
  final int minConnection;
  final int lateMinutes;
  final int waitMinutes;
  final int? connectionMinutes;
  final bool shortConnection;

  /// Percorso delle tratte libere: valhalla, otp o estimate.
  final String? routeSource;
  final bool routeEstimated;

  /// Parcheggio o noleggio: tariffa e orari come testo (nessun costo calcolato).
  final String? rate;
  final String? openingHours;

  /// "Dove ho lasciato l'auto" (lasciando l'auto al parcheggio); le foto sono allegati collegati alla tratta.
  final String? parkingLevel;
  final String? parkingSpot;
  final String? parkingTicket;
  final String? parkingNote;

  /// Sosta dell'andata a cui rimanda questa (vedi [JourneyLegKind.pairedKind]), anche in un altro spostamento.
  final String? pairedLegId;

  /// Biglietto ancora senza orari (es. il ritorno appena creato): durata stimata.
  final bool needsTimes;

  /// Biglietto: quante ore prima della partenza apre il check-in online, e dove farlo.
  final int? checkInHours;
  final String? checkInUrl;

  /// Biglietto: franchigia bagagli come testo.
  final String? baggageAllowance;

  /// Chi ha segnato il passo come fatto in Oggi, e quando.
  final Map<String, DateTime> doneBy;

  bool isDoneBy(String? userId) => userId != null && doneBy.containsKey(userId);

  /// Quando apre il check-in online (null senza ore indicate o senza orari).
  DateTime? get checkInOpens => checkInHours == null || departure == null ? null : departure!.at.subtract(Duration(hours: checkInHours!));

  JourneyLegFamily get family => kind.family;

  bool get isTicketed => kind.isTicketed;

  bool get isCommon => passengerIds.isEmpty;

  bool travels(String? userId) => passengerIds.isEmpty || passengerIds.contains(userId);

  /// C'è qualcosa su dove è rimasta l'auto.
  bool get hasParkedCar => parkingLevel != null || parkingSpot != null || parkingTicket != null || parkingNote != null;

  /// "Volo IB 1234", "Taxi".
  String get title => number == null ? kind.label : '${kind.label} $number';

  /// Si cambia ora durante la tratta: gli orari vanno letti come locali.
  bool get crossesTimeZones => departure != null && arrival != null && departure!.timeZone != arrival!.timeZone;

  factory JourneyLeg.fromJson(Map<String, dynamic> json) {
    final route = json['route'] as Map<String, dynamic>?;
    return JourneyLeg(
      id: json['id'] as String,
      position: json['position'] as int? ?? 0,
      kind: JourneyLegKind.fromApi(json['kind'] as String?),
      from: JourneyPoint.fromJson(json['from'] as Map<String, dynamic>),
      to: JourneyPoint.fromJson(json['to'] as Map<String, dynamic>),
      passengerIds: [for (final id in json['passengerIds'] as List? ?? const []) id as String],
      driverId: json['driverId'] as String?,
      departureDate: json['departureDate'] == null ? null : parseDate(json['departureDate'] as String),
      departureTime: json['departureTime'] as String?,
      arrivalDate: json['arrivalDate'] == null ? null : parseDate(json['arrivalDate'] as String),
      arrivalTime: json['arrivalTime'] as String?,
      carrier: json['carrier'] as String?,
      number: json['number'] as String?,
      bookingCode: json['bookingCode'] as String?,
      seats: json['seats'] as String?,
      terminal: json['terminal'] as String?,
      notes: json['notes'] as String?,
      advanceMinutes: json['advanceMinutes'] as int?,
      exitMinutes: json['exitMinutes'] as int?,
      minConnectionMinutes: json['minConnectionMinutes'] as int?,
      checkedBaggage: json['checkedBaggage'] as bool? ?? false,
      delayMinutes: json['delayMinutes'] as int? ?? 0,
      durationMinutes: json['durationMinutes'] as int?,
      shuttle: json['shuttle'] as bool? ?? false,
      shuttleMinutes: json['shuttleMinutes'] as int?,
      departure: json['departure'] == null ? null : JourneyTime.fromJson(json['departure'] as Map<String, dynamic>),
      arrival: json['arrival'] == null ? null : JourneyTime.fromJson(json['arrival'] as Map<String, dynamic>),
      scheduledMinutes: json['scheduledMinutes'] as int? ?? 0,
      direction: json['direction'] as String? ?? 'Forward',
      advance: json['advance'] as int? ?? 0,
      exit: json['exit'] as int? ?? 0,
      minConnection: json['minConnection'] as int? ?? 0,
      lateMinutes: json['lateMinutes'] as int? ?? 0,
      waitMinutes: json['waitMinutes'] as int? ?? 0,
      connectionMinutes: json['connectionMinutes'] as int?,
      shortConnection: json['shortConnection'] as bool? ?? false,
      routeSource: route?['source'] as String?,
      routeEstimated: route?['source'] == 'estimate' || route?['indicative'] == true,
      rate: json['rate'] as String?,
      openingHours: json['openingHours'] as String?,
      parkingLevel: json['parkingLevel'] as String?,
      parkingSpot: json['parkingSpot'] as String?,
      parkingTicket: json['parkingTicket'] as String?,
      parkingNote: json['parkingNote'] as String?,
      pairedLegId: json['pairedLegId'] as String?,
      needsTimes: json['needsTimes'] as bool? ?? false,
      checkInHours: json['checkInHours'] as int?,
      checkInUrl: json['checkInUrl'] as String?,
      baggageAllowance: json['baggageAllowance'] as String?,
      doneBy: {
        for (final e in (json['doneBy'] as Map<String, dynamic>? ?? const {}).entries) e.key: DateTime.parse(e.value as String).toUtc(),
      },
    );
  }

  /// Dati da salvare (stessa forma dell'input dell'API).
  JourneyLegDraft toDraft() => JourneyLegDraft(
        kind: kind,
        from: from,
        to: to,
        passengerIds: passengerIds,
        driverId: driverId,
        departureDate: departureDate,
        departureTime: departureTime,
        arrivalDate: arrivalDate,
        arrivalTime: arrivalTime,
        carrier: carrier,
        number: number,
        bookingCode: bookingCode,
        seats: seats,
        terminal: terminal,
        notes: notes,
        advanceMinutes: advanceMinutes,
        exitMinutes: exitMinutes,
        minConnectionMinutes: minConnectionMinutes,
        checkedBaggage: checkedBaggage,
        delayMinutes: delayMinutes,
        durationMinutes: durationMinutes,
        shuttle: shuttle,
        shuttleMinutes: shuttleMinutes,
        rate: rate,
        openingHours: openingHours,
        parkingLevel: parkingLevel,
        parkingSpot: parkingSpot,
        parkingTicket: parkingTicket,
        parkingNote: parkingNote,
        pairedLegId: pairedLegId,
        checkInHours: checkInHours,
        checkInUrl: checkInUrl,
        baggageAllowance: baggageAllowance,
      );
}

/// Spostamento di una persona ([userId] null = chi fa solo le tratte di tutti).
class JourneyPerson {
  const JourneyPerson({required this.userId, required this.firstLegId, required this.lastLegId, required this.leaveBy, required this.departure, required this.arrival, required this.ready});

  final String? userId;
  final String firstLegId;
  final String lastLegId;
  final JourneyTime leaveBy;
  final JourneyTime departure;
  final JourneyTime arrival;
  final JourneyTime ready;

  factory JourneyPerson.fromJson(Map<String, dynamic> json) => JourneyPerson(
        userId: json['userId'] as String?,
        firstLegId: json['firstLegId'] as String,
        lastLegId: json['lastLegId'] as String,
        leaveBy: JourneyTime.fromJson(json['leaveBy'] as Map<String, dynamic>),
        departure: JourneyTime.fromJson(json['departure'] as Map<String, dynamic>),
        arrival: JourneyTime.fromJson(json['arrival'] as Map<String, dynamic>),
        ready: JourneyTime.fromJson(json['ready'] as Map<String, dynamic>),
      );
}

/// Spostamento porta a porta, con le tratte in ordine e gli orari calcolati (null senza tratte).
class Journey {
  const Journey({
    required this.id,
    required this.date,
    required this.legs,
    this.title,
    this.notes,
    this.meetingNote,
    this.meetingTime,
    this.origin,
    this.destination,
    this.leaveBy,
    this.departure,
    this.arrival,
    this.ready,
    this.meetingLegId,
    this.meetingAt,
    this.people = const [],
    this.anchored = false,
  });

  final String id;
  final String? title;
  final String? notes;
  final DateTime date;
  final String? meetingNote;
  final String? meetingTime;
  final List<JourneyLeg> legs;
  final JourneyPoint? origin;
  final JourneyPoint? destination;
  final JourneyTime? leaveBy;
  final JourneyTime? departure;
  final JourneyTime? arrival;
  final JourneyTime? ready;
  final String? meetingLegId;
  final JourneyTime? meetingAt;
  final List<JourneyPerson> people;
  final bool anchored;

  /// Nome di un luogo: "Casa" (o "Casa di Anna") per la Casa di qualcuno.
  static String placeName(JourneyPoint point, {String? Function(String userId)? nameOf, String? me}) {
    final home = point.homeUserId;
    if (home == null) return point.name;
    if (home == me) return l10n.journeyHomeMine;
    final name = nameOf?.call(home);
    return name == null ? l10n.journeyHome : l10n.journeyHomeOf(name);
  }

  /// Titolo, oppure "Barcellona → Madrid".
  String displayTitle({String? Function(String userId)? nameOf, String? me}) {
    if (title != null) return title!;
    final o = origin, d = destination;
    if (o == null || d == null) return l10n.journeyUntitled;
    return l10n.transferRoute(placeName(o, nameOf: nameOf, me: me), placeName(d, nameOf: nameOf, me: me));
  }

  List<JourneyLeg> get tickets => [for (final l in legs) if (l.isTicketed) l];

  /// Tratte di una persona (quelle di tutti più le sue).
  List<JourneyLeg> legsOf(String? userId) => [for (final l in legs) if (l.travels(userId)) l];

  /// Orari della persona; quelli del gruppo se non ha tratte sue.
  JourneyPerson? personOf(String? userId) =>
      people.where((p) => p.userId == userId).firstOrNull ?? people.where((p) => p.userId == null).firstOrNull;

  /// La persona fa questo spostamento (almeno una tratta).
  bool travels(String? userId) => legs.any((l) => l.travels(userId));

  JourneyLeg? leg(String id) => legs.where((l) => l.id == id).firstOrNull;

  bool get hasWarnings => legs.any((l) => l.lateMinutes > 0 || l.shortConnection);

  factory Journey.fromJson(Map<String, dynamic> json) => Journey(
        id: json['id'] as String,
        title: json['title'] as String?,
        notes: json['notes'] as String?,
        date: parseDate(json['date'] as String),
        meetingNote: json['meetingNote'] as String?,
        meetingTime: json['meetingTime'] as String?,
        legs: [for (final l in json['legs'] as List? ?? const []) JourneyLeg.fromJson(l as Map<String, dynamic>)],
        origin: json['origin'] == null ? null : JourneyPoint.fromJson(json['origin'] as Map<String, dynamic>),
        destination: json['destination'] == null ? null : JourneyPoint.fromJson(json['destination'] as Map<String, dynamic>),
        leaveBy: json['leaveBy'] == null ? null : JourneyTime.fromJson(json['leaveBy'] as Map<String, dynamic>),
        departure: json['departure'] == null ? null : JourneyTime.fromJson(json['departure'] as Map<String, dynamic>),
        arrival: json['arrival'] == null ? null : JourneyTime.fromJson(json['arrival'] as Map<String, dynamic>),
        ready: json['ready'] == null ? null : JourneyTime.fromJson(json['ready'] as Map<String, dynamic>),
        meetingLegId: json['meetingLegId'] as String?,
        meetingAt: json['meetingAt'] == null ? null : JourneyTime.fromJson(json['meetingAt'] as Map<String, dynamic>),
        people: [for (final p in json['people'] as List? ?? const []) JourneyPerson.fromJson(p as Map<String, dynamic>)],
        anchored: json['anchored'] as bool? ?? false,
      );
}

/// Paese toccato dal viaggio (ISO 3166-1 alpha-2) con un luogo del viaggio lì.
class TripCountry {
  const TripCountry({required this.code, required this.place});

  final String code;
  final String place;

  factory TripCountry.fromJson(Map<String, dynamic> json) => TripCountry(code: json['code'] as String, place: json['place'] as String);
}

/// Spostamento visto da una giornata: minuti dalla mezzanotte della giornata nell'ora locale di ciascun luogo.
/// [position]: quante tappe vengono prima; [inbound]: partito un giorno prima; [continues]: arriva un giorno dopo.
class DayJourney {
  const DayJourney({
    required this.journeyId,
    required this.position,
    required this.leaveByMinute,
    required this.departureMinute,
    required this.arrivalMinute,
    required this.readyMinute,
    this.inbound = false,
    this.continues = false,
    this.placed = false,
    this.approachLegJson,
    this.approachArrivalMinute,
    this.lateMinutes = 0,
  });

  final String journeyId;
  final int position;
  final bool inbound;
  final bool continues;
  final bool placed;
  final int leaveByMinute;
  final int departureMinute;
  final int arrivalMinute;
  final int readyMinute;

  /// Tratta della giornata dall'ultima tappa (o dalla partenza) all'origine, come JSON di una tratta.
  final Map<String, dynamic>? approachLegJson;
  final int? approachArrivalMinute;
  final int lateMinutes;

  factory DayJourney.fromJson(Map<String, dynamic> json) => DayJourney(
        journeyId: json['journeyId'] as String,
        position: json['position'] as int? ?? 0,
        inbound: json['inbound'] as bool? ?? false,
        continues: json['continues'] as bool? ?? false,
        placed: json['placed'] as bool? ?? false,
        leaveByMinute: json['leaveByMinute'] as int,
        departureMinute: json['departureMinute'] as int,
        arrivalMinute: json['arrivalMinute'] as int,
        readyMinute: json['readyMinute'] as int,
        approachLegJson: json['approachLeg'] as Map<String, dynamic>?,
        approachArrivalMinute: json['approachArrivalMinute'] as int?,
        lateMinutes: json['lateMinutes'] as int? ?? 0,
      );
}

/// Tratta da salvare.
class JourneyLegDraft {
  const JourneyLegDraft({
    required this.kind,
    required this.from,
    required this.to,
    this.passengerIds = const [],
    this.driverId,
    this.departureDate,
    this.departureTime,
    this.arrivalDate,
    this.arrivalTime,
    this.carrier,
    this.number,
    this.bookingCode,
    this.seats,
    this.terminal,
    this.notes,
    this.advanceMinutes,
    this.exitMinutes,
    this.minConnectionMinutes,
    this.checkedBaggage = false,
    this.delayMinutes = 0,
    this.durationMinutes,
    this.shuttle = false,
    this.shuttleMinutes,
    this.rate,
    this.openingHours,
    this.parkingLevel,
    this.parkingSpot,
    this.parkingTicket,
    this.parkingNote,
    this.pairedLegId,
    this.checkInHours,
    this.checkInUrl,
    this.baggageAllowance,
  });

  final JourneyLegKind kind;
  final JourneyPoint from;
  final JourneyPoint to;
  final List<String> passengerIds;
  final String? driverId;
  final DateTime? departureDate;
  final String? departureTime;
  final DateTime? arrivalDate;
  final String? arrivalTime;
  final String? carrier;
  final String? number;
  final String? bookingCode;
  final String? seats;
  final String? terminal;
  final String? notes;
  final int? advanceMinutes;
  final int? exitMinutes;
  final int? minConnectionMinutes;
  final bool checkedBaggage;
  final int delayMinutes;
  final int? durationMinutes;
  final bool shuttle;
  final int? shuttleMinutes;
  final String? rate;
  final String? openingHours;
  final String? parkingLevel;
  final String? parkingSpot;
  final String? parkingTicket;
  final String? parkingNote;
  final String? pairedLegId;
  final int? checkInHours;
  final String? checkInUrl;
  final String? baggageAllowance;

  /// La stessa tratta con altri dati del biglietto.
  JourneyLegDraft withTicket({
    required DateTime? departureDate,
    required String? departureTime,
    required DateTime? arrivalDate,
    required String? arrivalTime,
    required String? carrier,
    required String? number,
    required String? bookingCode,
    required String? seats,
    required String? terminal,
    required String? notes,
  }) =>
      JourneyLegDraft(
        kind: kind,
        from: from,
        to: to,
        passengerIds: passengerIds,
        driverId: driverId,
        departureDate: departureDate,
        departureTime: departureTime,
        arrivalDate: arrivalDate,
        arrivalTime: arrivalTime,
        carrier: carrier,
        number: number,
        bookingCode: bookingCode,
        seats: seats,
        terminal: terminal,
        notes: notes,
        advanceMinutes: advanceMinutes,
        exitMinutes: exitMinutes,
        minConnectionMinutes: minConnectionMinutes,
        checkedBaggage: checkedBaggage,
        delayMinutes: delayMinutes,
        durationMinutes: durationMinutes,
        shuttle: shuttle,
        shuttleMinutes: shuttleMinutes,
        rate: rate,
        openingHours: openingHours,
        parkingLevel: parkingLevel,
        parkingSpot: parkingSpot,
        parkingTicket: parkingTicket,
        parkingNote: parkingNote,
        pairedLegId: pairedLegId,
        checkInHours: checkInHours,
        checkInUrl: checkInUrl,
        baggageAllowance: baggageAllowance,
      );

  /// Biglietto ancora senza orari: si salva così, da completare.
  bool get needsTimes => kind.isTicketed && departureTime == null;

  Map<String, dynamic> toJson() => {
        'kind': kind.apiName,
        'from': from.toInput(),
        'to': to.toInput(),
        'passengerIds': passengerIds,
        'driverId': driverId,
        'departureDate': departureDate == null ? null : isoDate(departureDate!),
        'departureTime': departureTime,
        'arrivalDate': arrivalDate == null ? null : isoDate(arrivalDate!),
        'arrivalTime': arrivalTime,
        'carrier': carrier,
        'number': number,
        'bookingCode': bookingCode,
        'seats': seats,
        'terminal': terminal,
        'notes': notes,
        'advanceMinutes': advanceMinutes,
        'exitMinutes': exitMinutes,
        'minConnectionMinutes': minConnectionMinutes,
        'checkedBaggage': checkedBaggage,
        'delayMinutes': delayMinutes,
        'durationMinutes': durationMinutes,
        'shuttle': shuttle,
        'shuttleMinutes': shuttleMinutes,
        'rate': rate,
        'openingHours': openingHours,
        'parkingLevel': parkingLevel,
        'parkingSpot': parkingSpot,
        'parkingTicket': parkingTicket,
        'parkingNote': parkingNote,
        'pairedLegId': pairedLegId,
        'checkInHours': checkInHours,
        'checkInUrl': checkInUrl,
        'baggageAllowance': baggageAllowance,
      };
}

/// Anticipi degli spostamenti del viaggio, in minuti.
class JourneyDefaults {
  const JourneyDefaults({
    this.flightAdvance = 120,
    this.longHaulAdvance = 180,
    this.trainAdvance = 10,
    this.ferryAdvance = 45,
    this.flightExit = 30,
    this.baggageExit = 15,
    this.ferryExit = 20,
    this.shuttle = 15,
    this.flightConnection = 60,
    this.trainConnection = 10,
  });

  final int flightAdvance;
  final int longHaulAdvance;
  final int trainAdvance;
  final int ferryAdvance;
  final int flightExit;
  final int baggageExit;
  final int ferryExit;
  final int shuttle;
  final int flightConnection;
  final int trainConnection;

  static const keys = ['flightAdvance', 'longHaulAdvance', 'trainAdvance', 'ferryAdvance', 'flightExit', 'baggageExit', 'ferryExit', 'shuttle', 'flightConnection', 'trainConnection'];

  Map<String, int> toJson() => {
        'flightAdvance': flightAdvance,
        'longHaulAdvance': longHaulAdvance,
        'trainAdvance': trainAdvance,
        'ferryAdvance': ferryAdvance,
        'flightExit': flightExit,
        'baggageExit': baggageExit,
        'ferryExit': ferryExit,
        'shuttle': shuttle,
        'flightConnection': flightConnection,
        'trainConnection': trainConnection,
      };

  factory JourneyDefaults.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const JourneyDefaults();
    int v(String key, int fallback) => json[key] as int? ?? fallback;
    const d = JourneyDefaults();
    return JourneyDefaults(
      flightAdvance: v('flightAdvance', d.flightAdvance),
      longHaulAdvance: v('longHaulAdvance', d.longHaulAdvance),
      trainAdvance: v('trainAdvance', d.trainAdvance),
      ferryAdvance: v('ferryAdvance', d.ferryAdvance),
      flightExit: v('flightExit', d.flightExit),
      baggageExit: v('baggageExit', d.baggageExit),
      ferryExit: v('ferryExit', d.ferryExit),
      shuttle: v('shuttle', d.shuttle),
      flightConnection: v('flightConnection', d.flightConnection),
      trainConnection: v('trainConnection', d.trainConnection),
    );
  }
}
