import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/map/basemap.dart';
import 'package:travel_planner/core/map/regions.dart';
import 'package:travel_planner/core/api/api_exception.dart';
import 'package:travel_planner/features/places/data/nearby_models.dart';
import 'package:travel_planner/features/places/data/place_models.dart';
import 'package:travel_planner/features/places/data/places_repository.dart';
import 'package:travel_planner/features/trips/data/exchange_rate_models.dart';
import 'package:travel_planner/features/trips/data/photo_models.dart';
import 'package:travel_planner/features/trips/data/history_models.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';
import 'package:travel_planner/features/trips/data/trips_repository.dart';
import 'package:travel_planner/features/trips/data/weather_models.dart';

import 'fakes_notifications.dart';

/// Luoghi salvati di esempio (Roma).
final samplePlaces = [
  const Place(id: 'p-colosseo', name: 'Colosseo', latitude: 41.8902, longitude: 12.4922, category: PlaceCategory.sight, address: 'Piazza del Colosseo, Roma', defaultVisitMinutes: 90, tags: ['antica roma'], collectionIds: ['c-roma']),
  const Place(id: 'p-pantheon', name: 'Pantheon', latitude: 41.8986, longitude: 12.4769, category: PlaceCategory.sight, address: 'Piazza della Rotonda, Roma', defaultVisitMinutes: 45, collectionIds: ['c-roma']),
  const Place(id: 'p-vaticani', name: 'Musei Vaticani', latitude: 41.9065, longitude: 12.4536, category: PlaceCategory.museum, address: 'Viale Vaticano, Roma', defaultVisitMinutes: 180, tags: ['prenotare'], collectionIds: ['c-roma']),
  const Place(id: 'p-enzo', name: 'Trattoria da Enzo', latitude: 41.8885, longitude: 12.4768, category: PlaceCategory.restaurant, address: 'Via dei Vascellari 29, Roma', collectionIds: ['c-mangiare']),
  const Place(id: 'p-pincio', name: 'Terrazza del Pincio', latitude: 41.9115, longitude: 12.4792, category: PlaceCategory.viewpoint, address: 'Piazzale Napoleone I, Roma'),
];

/// Anteprima finta di un file di Google My Maps su Roma: un luogo per ogni stato.
const sampleImportPreview = PlaceImportPreview(
  suggestedCollection: 'Roma con gli amici',
  skipped: 1,
  places: [
    PlaceImportItem(name: 'Fontana di Trevi', latitude: 41.9009, longitude: 12.4833, category: PlaceCategory.sight, status: PlaceImportStatus.newPlace,
        group: 'Da vedere', address: 'Piazza di Trevi, Roma', notes: 'Monetina'),
    PlaceImportItem(name: 'Trattoria da Enzo', latitude: 41.8885, longitude: 12.4768, category: PlaceCategory.restaurant, status: PlaceImportStatus.newPlace,
        group: 'Ristoranti'),
    PlaceImportItem(name: 'Pantheon', latitude: 41.8986, longitude: 12.4769, category: PlaceCategory.sight, status: PlaceImportStatus.duplicate,
        group: 'Da vedere', existingPlaceId: 'p-2'),
    PlaceImportItem(name: 'Gelateria del Teatro', latitude: 41.9003, longitude: 12.4707, category: PlaceCategory.cafe, status: PlaceImportStatus.toCheck,
        address: 'Via dei Coronari 65, Roma'),
    PlaceImportItem(name: 'Mercato senza indirizzo', category: PlaceCategory.shop, status: PlaceImportStatus.noLocation),
  ],
);

/// Voti e viaggi dei luoghi salvati: al Colosseo ci si è stati in due viaggi, al Pantheon c'è solo la visita.
final samplePlaceVisits = {
  'p-colosseo': PlaceVisits(placeId: 'p-colosseo', rating: 4.5, ratingCount: 2, trips: [
    PlaceTripVisit(tripId: 't-roma', tripName: 'Roma in primavera', date: DateTime(2027, 4, 10)),
    PlaceTripVisit(tripId: 't-scuola', tripName: 'Gita di quinta', date: DateTime(2019, 3, 22)),
  ]),
  'p-pantheon': PlaceVisits(placeId: 'p-pantheon', trips: [PlaceTripVisit(tripId: 't-roma', tripName: 'Roma in primavera', date: DateTime(2027, 4, 10))]),
};

/// Ristoranti intorno al Colosseo, uno per stato di apertura (all'ora chiesta) più uno senza orari.
const sampleNearby = [
  NearbyPlace(
    name: 'Trattoria del Celio',
    latitude: 41.8893,
    longitude: 12.4935,
    category: PlaceCategory.restaurant,
    address: 'Via Capo d’Africa 12',
    openingHours: 'Mo-Su 12:00-15:00,19:00-23:00',
    distanceMeters: 140,
    walkMinutes: 2,
    opening: OpeningInfo(status: 'open', hours: '12:00–15:00, 19:00–23:00', opensAt: 720, closesAt: 900),
  ),
  NearbyPlace(
    name: 'Pizzeria Colosseo',
    latitude: 41.8915,
    longitude: 12.4950,
    category: PlaceCategory.restaurant,
    openingHours: 'Mo-Su 18:30-23:30',
    distanceMeters: 320,
    walkMinutes: 5,
    opening: OpeningInfo(status: 'beforeOpening', hours: '18:30–23:30', opensAt: 1110, closesAt: 1410),
  ),
  NearbyPlace(
    name: 'Osteria della Suburra',
    latitude: 41.8940,
    longitude: 12.4900,
    category: PlaceCategory.restaurant,
    address: 'Via della Madonna dei Monti 40',
    openingHours: 'Mo-Sa 12:00-14:30',
    distanceMeters: 560,
    walkMinutes: 8,
    opening: OpeningInfo(status: 'afterClosing', hours: '12:00–14:30', opensAt: 720, closesAt: 870),
  ),
  NearbyPlace(name: 'Ristorante Monti', latitude: 41.8955, longitude: 12.4880, category: PlaceCategory.restaurant, distanceMeters: 710, walkMinutes: 10),
];

/// Bagno senza nome: l'app mostra il nome della categoria.
const sampleNearbyToilets = [
  NearbyPlace(name: null, latitude: 41.8899, longitude: 12.4915, category: PlaceCategory.other, osmRef: 'N:42', distanceMeters: 90, walkMinutes: 1),
];

class FakePlacesRepository implements PlacesRepository {
  FakePlacesRepository({this.placeVisits = const {}});

  /// Ricerche "qui vicino" fatte: punto, categoria e ora.
  final nearbyQueries = <({double lat, double lon, NearbyCategory category, DateTime? date, int? minute})>[];
  List<NearbyPlace> nearbyPlaces = sampleNearby;
  String? nearbyError;

  @override
  Future<List<NearbyPlace>> nearby(double lat, double lon, NearbyCategory category, {int? radius, DateTime? date, int? minute}) async {
    nearbyQueries.add((lat: lat, lon: lon, category: category, date: date, minute: minute));
    if (nearbyError != null) throw ApiException(nearbyError!, statusCode: 503);
    return category == NearbyCategory.toilets ? sampleNearbyToilets : nearbyPlaces;
  }

  final places = [...samplePlaces];

  /// Voti e viaggi dei luoghi (come `GET /api/places/visits`).
  final Map<String, PlaceVisits> placeVisits;

  /// Testi condivisi mandati al server e luogo che risponde (o errore).
  final sharedTexts = <String>[];
  SharedPlace shared = const SharedPlace(name: 'Trattoria da Enzo', latitude: 41.888, longitude: 12.477, query: 'Trattoria da Enzo');
  ApiException? sharedError;

  @override
  Future<SharedPlace> resolveLink(String text) async {
    sharedTexts.add(text);
    if (sharedError case final e?) throw e;
    return shared;
  }

  @override
  Future<Map<String, PlaceVisits>> visits() async => placeVisits;

  @override
  Future<List<Place>> list({String? search, String? collectionId}) async => places
      .where((p) => search == null || search.isEmpty || p.name.toLowerCase().contains(search.toLowerCase()))
      .where((p) => collectionId == null || p.collectionIds.contains(collectionId))
      .toList();

  @override
  Future<Place> create(GeocodingResult result, {List<String> collectionIds = const []}) async {
    final place = Place(id: 'p-${places.length + 1}', name: result.name, latitude: result.latitude, longitude: result.longitude, category: result.category, address: result.address, collectionIds: collectionIds);
    places.add(place);
    return place;
  }

  @override
  Future<void> delete(String id) async => places.removeWhere((p) => p.id == id);

  @override
  Future<List<PlaceCollection>> collections() async => [
        PlaceCollection(id: 'c-roma', name: 'Roma', color: const Color(0xFF2F7F8A), placeCount: places.where((p) => p.collectionIds.contains('c-roma')).length),
        PlaceCollection(id: 'c-mangiare', name: 'Dove mangiare', color: const Color(0xFFC0532D), placeCount: places.where((p) => p.collectionIds.contains('c-mangiare')).length),
      ];

  @override
  Future<PlaceCollection> createCollection(String name) async => PlaceCollection(id: 'c-new', name: name, color: const Color(0xFF2F7F8A), placeCount: 0);

  /// Anteprima restituita per qualsiasi file; [importPreviewError] simula un file non riconosciuto.
  PlaceImportPreview importPreview = sampleImportPreview;
  String? importPreviewError;
  final imports = <({List<PlaceImportItem> places, String? collectionId, String? newCollectionName, List<String> tags})>[];

  @override
  Future<PlaceImportPreview> previewImport(String fileName, Uint8List bytes) async {
    if (importPreviewError case final message?) throw ApiException(message);
    return importPreview;
  }

  @override
  Future<({int imported, String? collectionId})> importPlaces(List<PlaceImportItem> places,
      {String? collectionId, String? newCollectionName, List<String> tags = const []}) async {
    imports.add((places: places, collectionId: collectionId, newCollectionName: newCollectionName, tags: tags));
    final target = collectionId ?? (newCollectionName == null ? null : 'c-roma');
    for (final p in places) {
      this.places.add(Place(id: 'p-${this.places.length + 1}', name: p.name, latitude: p.latitude!, longitude: p.longitude!, category: p.category,
          address: p.address, collectionIds: [?target]));
    }
    return (imported: places.length, collectionId: target);
  }

  @override
  Future<List<GeocodingResult>> searchOsm(String query, {double? lat, double? lon}) async => [
        const GeocodingResult(name: 'Fontana di Trevi', latitude: 41.9009, longitude: 12.4833, category: PlaceCategory.sight, address: 'Piazza di Trevi, 00187 Roma, Italia', osmRef: 'way/1'),
        const GeocodingResult(name: 'Piazza Navona', latitude: 41.8992, longitude: 12.4731, category: PlaceCategory.sight, address: '00186 Roma, Italia', osmRef: 'way/2'),
      ];
}

/// Tappa modificabile del finto server: gli orari si ricalcolano come fa l'API.
class _Stop {
  _Stop(this.id, this.place, this.duration, {this.fixedTime, this.notes, this.openingHours}) : name = place.name;

  final String id;
  final Place place;
  String name;
  int duration;
  String? fixedTime;
  String? notes;
  TravelMode? mode;
  int option = 0;
  List<List<double>> via = [];
  String? openingHours;

  /// All'aperto scelto a mano; null = dalla categoria (parchi e panorami).
  bool? outdoor;
}

const _termini = JourneyPoint(name: 'Roma Termini', latitude: 41.9010, longitude: 12.5016, address: 'Piazza dei Cinquecento');
const _fiumicino = JourneyPoint(name: 'Roma Fiumicino', latitude: 41.8003, longitude: 12.2389);
const _hotelMonti = JourneyPoint(name: 'Hotel Monti', latitude: 41.8955, longitude: 12.4935, address: 'Via Panisperna 42, Roma');

/// Frecciarossa Milano → Roma e i mezzi fino all'hotel: si arriva il primo giorno, che comincia dall'hotel.
final sampleTrain = JourneyLegDraft(
  kind: JourneyLegKind.train,
  number: 'FR 9515',
  carrier: 'Trenitalia',
  bookingCode: 'PNR4X2',
  seats: 'Carrozza 7, posti 12A–12B',
  from: const JourneyPoint(name: 'Milano Centrale', latitude: 45.4864, longitude: 9.2041),
  to: _termini,
  departureDate: DateTime(2027, 4, 10),
  departureTime: '06:20',
  arrivalDate: DateTime(2027, 4, 10),
  arrivalTime: '09:20',
);

const sampleTransitToHotel = JourneyLegDraft(kind: JourneyLegKind.transit, from: _termini, to: _hotelMonti, durationMinutes: 20);

/// Volo Roma → Lisbona l'ultimo giorno: 2 h 35 min anche se gli orari locali dicono 1 h 35 min.
final sampleFlight = JourneyLegDraft(
  kind: JourneyLegKind.flight,
  number: 'TP 841',
  carrier: 'TAP Air Portugal',
  bookingCode: 'X7K2PQ',
  terminal: '1',
  checkedBaggage: true,
  from: _fiumicino,
  to: const JourneyPoint(name: 'Lisbona Humberto Delgado', latitude: 38.7742, longitude: -9.1342),
  departureDate: DateTime(2027, 4, 12),
  departureTime: '18:00',
  arrivalDate: DateTime(2027, 4, 12),
  arrivalTime: '19:35',
);

/// Giulia e Marco in taxi dall'hotel, Anna da casa sua: il ritrovo è il volo.
const sampleTaxiToAirport = JourneyLegDraft(kind: JourneyLegKind.taxi, from: _hotelMonti, to: _fiumicino, durationMinutes: 45, passengerIds: ['u-admin', 'u-2']);
const sampleAnnaFromHome = JourneyLegDraft(kind: JourneyLegKind.car, from: JourneyPoint(name: 'Casa', homeUserId: 'u-3'), to: _fiumicino, durationMinutes: 50,
    passengerIds: ['u-3']);

/// Spostamento del server finto: tratte come bozze, con l'id.
class FakeJourney {
  FakeJourney(this.id, {required this.date, this.title, this.notes, this.meetingNote, this.meetingTime});

  final String id;
  DateTime date;
  String? title;
  String? notes;
  String? meetingNote;
  String? meetingTime;
  String? placedDayId;
  String? placedAfterStopId;
  bool placed = false;
  final legs = <(String, JourneyLegDraft)>[];
}

class _Day {
  _Day(this.id, this.date, {this.title, this.startTime = '09:00', this.defaultMode = TravelMode.walk});

  final String id;
  DateTime date;
  String? title;
  String? notes;
  String startTime;
  TravelMode defaultMode;
  AnchorSetting startSetting = AnchorSetting.auto;
  AnchorSetting endSetting = AnchorSetting.auto;
  String? delayFrom;
  int delayMinutes = 0;
  final stops = <_Stop>[];
}

class _Lodging {
  _Lodging(this.id, this.place, this.checkIn, this.nights, {String? name, this.notes}) : name = name ?? place.name;

  final String id;
  Place place;
  String name;
  DateTime checkIn;
  int nights;
  String? notes;

  Lodging toModel() => Lodging(
        id: id, placeId: place.id, name: name, latitude: place.latitude, longitude: place.longitude, address: place.address,
        checkIn: checkIn, nights: nights, notes: notes,
      );
}

/// Hotel di esempio a Monti, per le tre notti del viaggio a Roma.
final sampleHotel = const Place(id: 'p-hotel', name: 'Hotel Monti', latitude: 41.8955, longitude: 12.4935, category: PlaceCategory.other, address: 'Via Panisperna 42, Roma');

int _minutes(String hhmm) {
  final p = hhmm.split(':').map(int.parse).toList();
  return p[0] * 60 + p[1];
}

double _meters(Place a, Place b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude), dLon = rad(b.longitude - a.longitude);
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// Percorso finto un po' curvo tra due luoghi, come una strada vera.
List<List<double>> _curve(Place a, Place b, double bend) => [
      for (var t = 0.0; t <= 1.0001; t += 0.25)
        [
          a.latitude + (b.latitude - a.latitude) * t + math.sin(t * math.pi) * bend * (b.longitude - a.longitude),
          a.longitude + (b.longitude - a.longitude) * t - math.sin(t * math.pi) * bend * (b.latitude - a.latitude),
        ],
    ];

const _streets = [
  ['Via dei Fori Imperiali', 'Via Cavour'],
  ['Via di San Teodoro, Lungotevere Aventino', 'Via Petroselli'],
  ['Via della Lungaretta, Ponte Garibaldi', 'Ponte Sisto, Via dei Giubbonari'],
  ['Lungotevere in Sassia, Via di Ripetta', 'Via Cola di Rienzo, Piazza del Popolo'],
];

/// Tratta come la calcolerebbe il server: Valhalla/OTP finti, oppure stima se [estimateReason] è impostato.
/// Orari nel formato "Mo-Sa 09:00-18:00" (una sola regola, abbastanza per i test).
OpeningInfo? _opening(String? hours, DateTime date, int arrival, int departure) {
  final m = RegExp(r'^(Mo|Tu|We|Th|Fr|Sa|Su)-(Mo|Tu|We|Th|Fr|Sa|Su) (\d\d):(\d\d)-(\d\d):(\d\d)$').firstMatch(hours ?? '');
  if (m == null) return null;
  const codes = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
  final from = codes.indexOf(m[1]!), to = codes.indexOf(m[2]!), day = date.weekday - 1;
  final open = int.parse(m[3]!) * 60 + int.parse(m[4]!), close = int.parse(m[5]!) * 60 + int.parse(m[6]!);
  final text = '${m[3]}:${m[4]}–${m[5]}:${m[6]}';
  if (day < from || day > to) return const OpeningInfo(status: 'closed');
  if (arrival < open) return OpeningInfo(status: 'beforeOpening', hours: text, opensAt: open);
  if (arrival >= close) return OpeningInfo(status: 'afterClosing', hours: text);
  if (departure > close) return OpeningInfo(status: 'closesDuringVisit', hours: text, closesAt: close);
  return OpeningInfo(status: 'open', hours: text);
}

Leg _leg(Place a, Place b, TravelMode mode, bool isDefault, int option, int seed, String? estimateReason, int departure, {List<List<double>> via = const []}) {
  final straight = _meters(a, b);
  final distance = (straight * 1.3).round();
  final speeds = {TravelMode.walk: 4.5, TravelMode.bike: 14.0, TravelMode.car: 25.0, TravelMode.transit: 18.0};
  int minutesFor(double meters, TravelMode m) => math.max(1, (meters / 1000 / speeds[m]! * 60).round() + (m == TravelMode.car ? 5 : m == TravelMode.transit ? 10 : 0));
  if (estimateReason != null) {
    final minutes = mode == TravelMode.transit ? math.min(minutesFor(distance.toDouble(), TravelMode.walk), minutesFor(distance.toDouble(), TravelMode.transit)) : minutesFor(distance.toDouble(), mode);
    return Leg(
      mode: mode, isDefaultMode: isDefault, source: 'estimate', estimateReason: estimateReason, durationMinutes: minutes, distanceMeters: distance,
      optionIndex: 0, options: const [], path: [[a.latitude, a.longitude], [b.latitude, b.longitude]],
    );
  }
  if (mode == TravelMode.transit) {
    final walk1 = 4, ride = math.max(6, (distance / 1000 / 18 * 60).round()), walk2 = 3;
    final options = [
      RouteOptionInfo(durationMinutes: walk1 + 5 + ride + walk2, distanceMeters: distance, summary: 'Tram 8', startMinute: departure, endMinute: departure + walk1 + 5 + ride + walk2),
      RouteOptionInfo(durationMinutes: walk1 + 9 + ride + 6 + walk2, distanceMeters: distance + 400, summary: 'Bus 40, poi Bus 64', startMinute: departure + 2, endMinute: departure + 2 + walk1 + 9 + ride + 6 + walk2, transfers: 1),
    ];
    final selected = options[option.clamp(0, 1)];
    final path = _curve(a, b, 0.12);
    final board = departure + walk1 + 5;
    return Leg(
      mode: mode, isDefaultMode: isDefault, source: 'otp', durationMinutes: selected.durationMinutes, distanceMeters: selected.distanceMeters,
      optionIndex: option.clamp(0, 1), options: options, path: path,
      steps: [
        TransitStep(mode: 'WALK', to: 'Belli', startMinute: departure, endMinute: departure + walk1, distanceMeters: 300, path: path.sublist(0, 2)),
        TransitStep(mode: 'TRAM', line: '8', headsign: 'Piazza Venezia', from: 'Belli', to: 'Arenula/Cairoli', startMinute: board, endMinute: board + ride, distanceMeters: distance - 500, path: path.sublist(1, 4)),
        TransitStep(mode: 'WALK', startMinute: board + ride, endMinute: board + ride + walk2, distanceMeters: 200, path: path.sublist(3)),
      ],
    );
  }
  if (via.isNotEmpty) {
    final points = [[a.latitude, a.longitude], ...via, [b.latitude, b.longitude]];
    var meters = 0.0;
    for (var i = 1; i < points.length; i++) {
      meters += _meters(Place(id: '', name: '', latitude: points[i - 1][0], longitude: points[i - 1][1], category: PlaceCategory.other),
          Place(id: '', name: '', latitude: points[i][0], longitude: points[i][1], category: PlaceCategory.other));
    }
    final length = (meters * 1.3).round();
    final minutes = minutesFor(length.toDouble(), mode);
    return Leg(
      mode: mode, isDefaultMode: isDefault, source: 'valhalla', durationMinutes: minutes, distanceMeters: length, optionIndex: 0,
      options: [RouteOptionInfo(durationMinutes: minutes, distanceMeters: length, summary: 'Via del Corso')], path: points, via: via,
    );
  }
  final streets = _streets[seed % _streets.length];
  final base = minutesFor(distance.toDouble(), mode);
  final options = [
    RouteOptionInfo(durationMinutes: base, distanceMeters: distance, summary: streets[0]),
    RouteOptionInfo(durationMinutes: (base * 1.15).round() + 1, distanceMeters: (distance * 1.1).round(), summary: streets[1]),
  ];
  final selected = options[option.clamp(0, 1)];
  return Leg(
    mode: mode, isDefaultMode: isDefault, source: mode == TravelMode.walk || mode == TravelMode.bike || mode == TravelMode.car ? 'valhalla' : 'otp',
    durationMinutes: selected.durationMinutes, distanceMeters: selected.distanceMeters, optionIndex: option.clamp(0, 1), options: options,
    path: _curve(a, b, option == 0 ? 0.08 : -0.1),
  );
}

/// Voce delle liste nel server finto.
class FakeChecklistItem {
  FakeChecklistItem(this.id, this.kind, this.text);

  final String id;
  ChecklistKind kind;
  String text;
  String? notes;
  String? assignee;
  DateTime? due;
  bool perPerson = false;
  int position = 0;
  String? doneBy;
  final checkedBy = <String>[];

  ChecklistItem toModel(PersonRef Function(String) person) => ChecklistItem(
        id: id, kind: kind, text: text, notes: notes, assignee: assignee == null ? null : person(assignee!), dueDate: due,
        perPerson: perPerson, position: position, doneBy: doneBy == null ? null : person(doneBy!),
        doneAt: doneBy == null ? null : DateTime(2027, 3, 1), checkedBy: [for (final u in checkedBy) person(u)],
      );
}

class FakeTripsRepository implements TripsRepository {
  /// Tappe aggiunte: ne fa identificativi sempre diversi (l'orologio può dare due volte lo stesso istante).
  int _added = 0;

  /// Basemap pubblicato dal server finto (nullo = solo tile raster, come nei test che non riguardano le mappe).
  final BasemapConfig? basemapConfig;

  /// Zone coperte dichiarate dal server finto (vuoto = nessuna, come in un'installazione senza REGIONS).
  final List<CoverageRegion> coverage;

  FakeTripsRepository({this.role = TripRole.owner, bool empty = false, this.estimateReason, bool withHotel = false, bool withBudget = false, bool withChecklist = false, bool withProposals = false, bool withJourneys = false, bool withDiary = false, this.budget, this.basemapConfig, this.coverage = const [], this.forecast = const TripWeather(available: false), this.album = const TripPhotos(available: false)}) {
    if (empty) return;
    if (withBudget) _sampleBudget();
    if (withChecklist) _sampleChecklist();
    if (withProposals) _sampleProposals();
    if (withDiary) _sampleDiary();
    // Con gli spostamenti l'ultima sera si vola a Lisbona: l'hotel di Roma è per due notti.
    if (withHotel) _lodgings.add(_Lodging('l-1', sampleHotel, DateTime(2027, 4, 10), withJourneys ? 2 : 3, notes: 'Check-in dalle 14'));
    if (withJourneys) {
      journeys.addAll([
        FakeJourney('j-1', date: DateTime(2027, 4, 10))..legs.addAll([('jl-1', sampleTrain), ('jl-2', sampleTransitToHotel)]),
        FakeJourney('j-2', date: DateTime(2027, 4, 12), meetingNote: 'Al banco TAP del terminal 1')
          ..legs.addAll([('jl-3', sampleTaxiToAirport), ('jl-4', sampleAnnaFromHome), ('jl-5', sampleFlight)]),
      ]);
    }
    final place = {for (final p in samplePlaces) p.id: p};
    final d1 = _Day('d-1', DateTime(2027, 4, 10), title: 'Roma antica');
    d1.stops.addAll([
      _Stop('s-1', place['p-colosseo']!, 90, notes: 'Biglietti già acquistati, ingresso dal varco Stern.'),
      _Stop('s-2', const Place(id: 'p-fori', name: 'Fori Imperiali', latitude: 41.8925, longitude: 12.4853, category: PlaceCategory.sight), 60),
      _Stop('s-3', place['p-enzo']!, 75, fixedTime: '13:00'),
      _Stop('s-4', place['p-pantheon']!, 45, openingHours: 'Mo-Su 09:00-19:00')..mode = TravelMode.transit,
    ]);
    final d2 = _Day('d-2', DateTime(2027, 4, 11), title: 'Vaticano e Prati', startTime: '08:30', defaultMode: TravelMode.bike);
    d2.stops.addAll([
      _Stop('s-5', place['p-vaticani']!, 240, fixedTime: '10:00', openingHours: 'Mo-Sa 09:00-18:00'),
      _Stop('s-6', place['p-pincio']!, 45, fixedTime: '13:30'),
    ]);
    _days.addAll([d1, d2, _Day('d-3', DateTime(2027, 4, 12))]);
  }

  TripRole role;

  /// Previsioni restituite dal server finto (spento per impostazione predefinita).
  TripWeather forecast;

  @override
  Future<TripWeather> weather(String tripId) async => forecast;

  /// Cambi BCE finti: 1 CHF = 1,06383 EUR, del giorno prima della data chiesta; [exchangeRateFails] = senza rete.
  final exchangeRateRequests = <(String, String, DateTime)>[];
  bool exchangeRateFails = false;

  /// Data fissa del cambio (per i golden); null = il giorno prima di quello chiesto.
  DateTime? exchangeRateDate;

  @override
  Future<ExchangeRateSuggestion?> exchangeRate(String from, String to, DateTime date) async {
    exchangeRateRequests.add((from, to, date));
    if (exchangeRateFails) throw ApiException('offline');
    if (from != 'CHF' || to != 'EUR') return null;
    return ExchangeRateSuggestion(from: from, to: to, rate: 1.06383, date: exchangeRateDate ?? date.subtract(const Duration(days: 1)));
  }

  /// Album restituito dal server finto (foto spente per impostazione predefinita).
  TripPhotos album;

  /// Foto caricate: (viaggio, nome del file, byte).
  final photoUploads = <(String, String, int)>[];

  @override
  Future<TripPhotos> photos(String tripId) async => album;

  /// Errore dei caricamenti di foto (es. senza rete); null = riescono.
  ApiException? photoUploadError;

  @override
  Future<void> uploadPhoto(String tripId, {List<int>? bytes, String? path, required String fileName, DateTime? modifiedAt}) async {
    if (photoUploadError case final e?) throw e;
    photoUploads.add((tripId, fileName, bytes?.length ?? File(path!).lengthSync()));
  }

  var photosByPerson = false;

  @override
  Future<Trip> setPhotoGrouping(String tripId, {required bool byPerson}) async {
    photosByPerson = byPerson;
    return _changed();
  }

  /// Promemoria dei conti di chi usa l'app (scelta personale: non cambia la versione).
  int? debtReminderDays = 7;

  @override
  Future<Trip> setDebtReminders(String tripId, int days) async {
    debtReminderDays = days;
    return _trip();
  }

  /// Se impostato, le tratte sono stime con questo motivo (es. 'disabled': routing spento sul server).
  String? estimateReason;
  final _days = <_Day>[];
  final _lodgings = <_Lodging>[];
  var _version = 7;
  var _name = 'Roma in primavera';
  final members = <TripMember>[
    const TripMember(userId: 'u-admin', email: 'giulia@example.com', displayName: 'Giulia Bianchi', role: TripRole.owner),
    const TripMember(userId: 'u-2', email: 'marco.rossi@example.com', displayName: 'Marco Rossi', role: TripRole.editor),
    const TripMember(userId: 'u-3', email: 'anna.verdi@example.com', displayName: 'Anna Verdi', role: TripRole.viewer),
  ];
  var _created = false;

  _Lodging? _night(DateTime date) => _lodgings.where((l) => l.toModel().coversNight(date)).firstOrNull;

  /// Come il server: alloggio della notte prima (o della sera stessa) per partire, della notte per arrivare.
  (Place, String?, bool)? _anchor(AnchorSetting setting, _Lodging? Function() suggested) {
    switch (setting.kind) {
      case AnchorKind.none:
        return null;
      case AnchorKind.custom:
        return (Place(id: 'custom', name: setting.name!, latitude: setting.latitude!, longitude: setting.longitude!, category: PlaceCategory.other), null, false);
      case AnchorKind.lodging when _lodgings.any((l) => l.id == setting.lodgingId):
        final l = _lodgings.firstWhere((l) => l.id == setting.lodgingId);
        return (Place(id: l.id, name: l.name, latitude: l.place.latitude, longitude: l.place.longitude, category: PlaceCategory.other), l.id, false);
      default:
        final l = suggested();
        return l == null ? null : (Place(id: l.id, name: l.name, latitude: l.place.latitude, longitude: l.place.longitude, category: PlaceCategory.other), l.id, true);
    }
  }

  (Place, String?, bool)? _startOf(_Day d) => _anchor(d.startSetting, () => _night(d.date.subtract(const Duration(days: 1))) ?? _night(d.date));

  (Place, String?, bool)? _endOf(_Day d) => _anchor(d.endSetting, () => _night(d.date));

  /// Spostamenti (come sul server, semplificati): orari locali, fuso dalla longitudine (Lisbona a ovest di 6° O), durate
  /// delle tratte libere scritte o 30 minuti, Casa nel fuso di Roma.
  final journeys = <FakeJourney>[];

  static int _offsetHours(String zone) => zone == 'Europe/Lisbon' ? 1 : 2;

  static String _zoneOf(JourneyPoint p) => p.isHome ? 'Europe/Rome' : _zoneAtLongitude(p.longitude!);

  static String _zoneAtLongitude(double longitude) => longitude < -6 ? 'Europe/Lisbon' : 'Europe/Rome';

  static DateTime _instant(DateTime date, String time, String zone) {
    final [h, m] = time.split(':').map(int.parse).toList();
    return DateTime.utc(date.year, date.month, date.day, h, m).subtract(Duration(hours: _offsetHours(zone)));
  }

  static JourneyTime _time(DateTime at, String zone) {
    final local = at.add(Duration(hours: _offsetHours(zone)));
    return JourneyTime(
      date: DateTime(local.year, local.month, local.day),
      time: '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}',
      timeZone: zone,
      at: at,
    );
  }

  int _advance(JourneyLegDraft l) => l.advanceMinutes ?? switch (l.kind) { JourneyLegKind.flight => 120, JourneyLegKind.ferry => 45, JourneyLegKind.train || JourneyLegKind.bus => 10, _ => 0 };

  int _exit(JourneyLegDraft l) => l.exitMinutes ?? switch (l.kind) { JourneyLegKind.flight => 30 + (l.checkedBaggage ? 15 : 0), JourneyLegKind.ferry => 20, _ => 0 };

  int _duration(JourneyLegDraft l) => l.kind.family == JourneyLegFamily.stop
      ? (l.durationMinutes ?? 15) + (l.kind.isParking && l.shuttle ? l.shuttleMinutes ?? 15 : 0)
      : l.needsTimes
          ? 90
          : l.durationMinutes ?? 30;

  /// Come JourneySchedule sul server: biglietti fissi, prima all'indietro, dopo in avanti, tratte personali fino al ritrovo.
  Journey _journey(FakeJourney j) {
    final legs = j.legs;
    bool travels(JourneyLegDraft l, String? person) => l.passengerIds.isEmpty || l.passengerIds.contains(person);
    final persons = <String?>{for (final (_, l) in legs) ...l.passengerIds, if (legs.any((x) => x.$2.passengerIds.isEmpty)) null};
    final start = List<DateTime?>.filled(legs.length, null), end = List<DateTime?>.filled(legs.length, null);
    DateTime? fixedDeparture(JourneyLegDraft l) =>
        l.departureTime == null || l.departureDate == null ? null : _instant(l.departureDate!, l.departureTime!, _zoneOf(l.from)).add(Duration(minutes: l.delayMinutes));
    for (final (i, (_, l)) in legs.indexed) {
      if (l.kind.isTicketed && !l.needsTimes) {
        start[i] = fixedDeparture(l);
        end[i] = _instant(l.arrivalDate!, l.arrivalTime!, _zoneOf(l.to)).add(Duration(minutes: l.delayMinutes));
      } else if (fixedDeparture(l) case final d?) {
        start[i] = d;
        end[i] = d.add(Duration(minutes: _duration(l)));
      }
    }
    int? nextOf(int i, String? person) {
      for (var k = i + 1; k < legs.length; k++) {
        if (travels(legs[k].$2, person)) return k;
      }
      return null;
    }

    // All'indietro dalle tratte fisse dopo.
    for (var i = legs.length - 1; i >= 0; i--) {
      if (start[i] != null) continue;
      final l = legs[i].$2;
      DateTime? latest;
      for (final person in l.passengerIds.isEmpty ? persons : <String?>{...l.passengerIds}) {
        final k = nextOf(i, person);
        if (k == null || start[k] == null) continue;
        final margin = legs[k].$2.kind.isTicketed && !legs[k].$2.needsTimes ? _advance(legs[k].$2) : 0;
        final candidate = start[k]!.subtract(Duration(minutes: margin));
        if (latest == null || candidate.isBefore(latest)) latest = candidate;
      }
      if (latest != null) {
        end[i] = latest;
        start[i] = latest.subtract(Duration(minutes: _duration(l)));
      }
    }
    // In avanti: dopo le tratte già fisse, o dalle 9 del giorno.
    for (final (i, (_, l)) in legs.indexed) {
      if (start[i] != null) continue;
      DateTime? from;
      for (var k = i - 1; k >= 0; k--) {
        final other = legs[k].$2;
        final shared = l.passengerIds.isEmpty || other.passengerIds.isEmpty || other.passengerIds.any(l.passengerIds.contains);
        if (!shared || end[k] == null) continue;
        final margin = legs[k].$2.kind.isTicketed && !legs[k].$2.needsTimes ? _exit(legs[k].$2) : 0;
        from = end[k]!.add(Duration(minutes: margin));
        break;
      }
      start[i] = from ?? _instant(j.date, '09:00', legs.isEmpty ? 'Europe/Rome' : _zoneOf(legs.first.$2.from));
      end[i] = start[i]!.add(Duration(minutes: _duration(l)));
    }
    final models = [
      for (final (i, (id, l)) in legs.indexed)
        JourneyLeg(
          id: id, position: i, kind: l.kind, from: l.from, to: l.kind.family == JourneyLegFamily.stop ? l.from : l.to,
          passengerIds: members.every((m) => l.passengerIds.contains(m.userId)) ? const [] : l.passengerIds,
          driverId: l.driverId, departureDate: l.departureDate, departureTime: l.departureTime, arrivalDate: l.arrivalDate, arrivalTime: l.arrivalTime,
          carrier: l.carrier, number: l.number, bookingCode: l.bookingCode, seats: l.seats, terminal: l.terminal, notes: l.notes,
          advanceMinutes: l.advanceMinutes, exitMinutes: l.exitMinutes, minConnectionMinutes: l.minConnectionMinutes, checkedBaggage: l.checkedBaggage,
          delayMinutes: l.delayMinutes, durationMinutes: l.durationMinutes, shuttle: l.shuttle, shuttleMinutes: l.shuttleMinutes,
          departure: _time(start[i]!, _zoneOf(l.from)), arrival: _time(end[i]!, _zoneOf(l.kind.family == JourneyLegFamily.stop ? l.from : l.to)),
          scheduledMinutes: end[i]!.difference(start[i]!).inMinutes, advance: _advance(l), exit: _exit(l),
          routeSource: l.kind.family == JourneyLegFamily.free ? 'estimate' : null, routeEstimated: l.kind.family == JourneyLegFamily.free && l.durationMinutes == null,
          rate: l.rate, openingHours: l.openingHours, parkingLevel: l.parkingLevel, parkingSpot: l.parkingSpot, parkingTicket: l.parkingTicket,
          parkingNote: l.parkingNote, pairedLegId: l.pairedLegId, needsTimes: l.needsTimes,
          checkInHours: l.checkInHours, checkInUrl: l.checkInUrl, baggageAllowance: l.baggageAllowance, doneBy: legsDone[id] ?? const {},
        ),
    ];
    if (models.isEmpty) return Journey(id: j.id, date: j.date, legs: const [], title: j.title, notes: j.notes, meetingNote: j.meetingNote, meetingTime: j.meetingTime);
    JourneyTime leaveBy(JourneyLeg l) => l.isTicketed && !l.needsTimes ? _time(l.departure!.at.subtract(Duration(minutes: l.advance)), _zoneOf(l.from)) : l.departure!;
    JourneyTime ready(JourneyLeg l) => l.isTicketed && !l.needsTimes ? _time(l.arrival!.at.add(Duration(minutes: l.exit)), _zoneOf(l.to)) : l.arrival!;
    final common = [for (final l in models) if (l.isCommon) l];
    final meeting = common.isNotEmpty && models.indexOf(common.first) > 0 ? common.first : null;
    final origin = meeting ?? models.first;
    final destination = common.isNotEmpty ? common.last : models.last;
    final people = [
      for (final person in persons)
        if (models.where((l) => l.travels(person)).toList() case final mine when mine.isNotEmpty)
          JourneyPerson(userId: person, firstLegId: mine.first.id, lastLegId: mine.last.id, leaveBy: leaveBy(mine.first), departure: mine.first.departure!,
              arrival: mine.last.arrival!, ready: ready(mine.last)),
    ];
    return Journey(
      id: j.id, date: j.date, legs: models, title: j.title, notes: j.notes, meetingNote: j.meetingNote, meetingTime: j.meetingTime,
      origin: origin.from, destination: destination.to, leaveBy: leaveBy(origin), departure: origin.departure, arrival: destination.arrival, ready: ready(destination),
      meetingLegId: meeting?.id, meetingAt: meeting == null ? null : leaveBy(meeting), people: people,
      anchored: legs.any((x) => (x.$2.kind.isTicketed && !x.$2.needsTimes) || (x.$2.kind.family == JourneyLegFamily.free && x.$2.departureTime != null)),
    );
  }

  /// Spostamenti della giornata: partiti prima (in cima) o in partenza oggi, con la posizione tra le tappe.
  List<DayJourney> _journeysOf(_Day d, List<Journey> all) {
    final list = <DayJourney>[];
    for (final j in all) {
      if (j.leaveBy == null) continue;
      int minute(JourneyTime t) => t.minuteOf(d.date);
      final departs = j.leaveBy!.date == d.date, arrives = j.arrival!.date == d.date;
      if (departs) {
        final fake = journeys.firstWhere((f) => f.id == j.id);
        final early = arrives && minute(j.departure!) < _minutes(d.startTime);
        var position = early ? 0 : d.stops.length;
        if (fake.placed && fake.placedDayId == d.id) {
          final index = fake.placedAfterStopId == null ? -1 : d.stops.indexWhere((s) => s.id == fake.placedAfterStopId);
          position = fake.placedAfterStopId == null ? 0 : index < 0 ? position : index + 1;
        }
        list.add(DayJourney(journeyId: j.id, position: position, placed: fake.placed && fake.placedDayId == d.id, continues: !arrives,
            leaveByMinute: minute(j.leaveBy!), departureMinute: minute(j.departure!), arrivalMinute: minute(j.arrival!), readyMinute: minute(j.ready!)));
      } else if (j.leaveBy!.date.isBefore(d.date) && arrives) {
        list.add(DayJourney(journeyId: j.id, position: 0, inbound: true, leaveByMinute: minute(j.leaveBy!), departureMinute: minute(j.departure!),
            arrivalMinute: minute(j.arrival!), readyMinute: minute(j.ready!)));
      }
    }
    return list;
  }

  Trip _trip() {
    final allJourneys = [for (final j in journeys) _journey(j)]..sort((a, b) => (a.leaveBy?.at ?? DateTime.utc(a.date.year, a.date.month, a.date.day)).compareTo(b.leaveBy?.at ?? DateTime.utc(b.date.year, b.date.month, b.date.day)));
    final days = [
      for (final d in _days)
        () {
          final dayJourneys = _journeysOf(d, allJourneys);
          Journey journeyOf(DayJourney b) => allJourneys.firstWhere((j) => j.id == b.journeyId);
          final inbound = d.startSetting.kind == AnchorKind.auto ? dayJourneys.where((b) => b.inbound).lastOrNull : null;
          final departing = [for (final b in dayJourneys) if (!b.inbound) b]..sort((a, b) => a.position.compareTo(b.position));
          // Come sul server: apre la giornata solo se parte prima dell'ora d'inizio o è stato messo in cima a mano.
          final openers = departing.where((b) => b.position == 0 && (b.placed || !b.continues && b.departureMinute < _minutes(d.startTime))).toList();
          final earliest = [?inbound?.readyMinute, for (final b in openers) b.readyMinute].fold<int?>(null, (m, v) => m == null || v > m ? v : m);
          final startMinute = earliest != null && earliest > _minutes(d.startTime) ? earliest : _minutes(d.startTime);
          var clock = startMinute;
          final stops = <TripStop>[];
          (Place, String?, bool)? point(JourneyPoint? p) => p == null || p.isHome
              ? null
              : (Place(id: 'journey', name: p.name, latitude: p.latitude!, longitude: p.longitude!, category: PlaceCategory.other), null, true);
          final lastContinues = departing.lastOrNull?.continues ?? false;
          final start = inbound != null ? point(journeyOf(inbound).destination) : openers.isNotEmpty ? point(journeyOf(openers.last).destination) : _startOf(d);
          final end = lastContinues ? null : _endOf(d);
          final placed = <DayJourney>[];
          for (final (i, s) in d.stops.indexed) {
            Leg? leg;
            Place? previous = i > 0 ? d.stops[i - 1].place : start?.$1;
            for (final b in departing.where((b) => b.position == i && i > 0)) {
              placed.add(DayJourney(journeyId: b.journeyId, position: b.position, placed: b.placed, continues: b.continues, leaveByMinute: b.leaveByMinute,
                  departureMinute: b.departureMinute, arrivalMinute: b.arrivalMinute, readyMinute: b.readyMinute, approachArrivalMinute: clock,
                  lateMinutes: math.max(0, clock - b.leaveByMinute)));
              clock = b.readyMinute;
              previous = point(journeyOf(b).destination)?.$1;
            }
            final from = previous;
            if (from != null) {
              final mode = s.mode ?? d.defaultMode;
              leg = _leg(from, s.place, mode, s.mode == null, s.option, i + d.stops.length, estimateReason, clock,
                  via: mode == TravelMode.transit ? const [] : s.via);
              clock += leg.durationMinutes;
            }
            if (s.id == d.delayFrom) clock += d.delayMinutes;
            var wait = 0, late = 0;
            if (s.fixedTime != null) {
              final f = _minutes(s.fixedTime!);
              if (clock <= f) {
                wait = f - clock;
              } else {
                late = clock - f;
              }
              clock += wait;
            }
            stops.add(TripStop(
              id: s.id, dayId: d.id, placeId: s.place.id, name: s.name, latitude: s.place.latitude, longitude: s.place.longitude,
              address: s.place.address, category: s.place.category, durationMinutes: s.duration, fixedTime: s.fixedTime, notes: s.notes,
              openingHours: s.openingHours, opening: _opening(s.openingHours, d.date, clock, clock + s.duration),
              arrivalMinute: clock, departureMinute: clock + s.duration, waitMinutes: wait, lateMinutes: late, leg: leg,
              visit: visits[s.id],
              outdoor: s.outdoor ?? (s.place.category == PlaceCategory.park || s.place.category == PlaceCategory.viewpoint),
            ));
            clock += s.duration;
          }
          var lastPlace = d.stops.isEmpty ? start?.$1 : d.stops.last.place;
          for (final b in departing.where((b) => b.position == d.stops.length && b.position > 0)) {
            placed.add(DayJourney(journeyId: b.journeyId, position: b.position, placed: b.placed, continues: b.continues, leaveByMinute: b.leaveByMinute,
                departureMinute: b.departureMinute, arrivalMinute: b.arrivalMinute, readyMinute: b.readyMinute, approachArrivalMinute: clock,
                lateMinutes: math.max(0, clock - b.leaveByMinute)));
            clock = b.readyMinute;
            lastPlace = point(journeyOf(b).destination)?.$1;
          }
          final endLeg = end == null || lastPlace == null || lastPlace.name == end.$1.name ? null : _leg(lastPlace, end.$1, d.defaultMode, true, 0, 1, estimateReason, clock);
          DayAnchor? anchor((Place, String?, bool)? a, int minute, Leg? leg, String? journeyId) => a == null
              ? null
              : DayAnchor(name: a.$1.name, latitude: a.$1.latitude, longitude: a.$1.longitude, lodgingId: a.$2, suggested: a.$3, minute: minute, leg: leg, journeyId: journeyId);
          return TripDay(
            id: d.id, date: d.date, title: d.title, notes: d.notes, startTime: d.startTime, defaultMode: d.defaultMode, stops: stops,
            start: anchor(start, startMinute, null, inbound?.journeyId ?? openers.lastOrNull?.journeyId), end: anchor(end, clock + (endLeg?.durationMinutes ?? 0), endLeg, null),
            journeys: [...dayJourneys.where((b) => b.inbound), ...departing.where((b) => b.position == 0), ...placed], earliestStartMinute: earliest,
            startSetting: d.startSetting, endSetting: d.endSetting,
            // Come sul server: il fuso della partenza della giornata, altrimenti della prima tappa.
            timeZone: _zoneAtLongitude(start?.$1.longitude ?? d.stops.firstOrNull?.place.longitude ?? 12.5),
            delay: d.delayFrom == null || d.delayMinutes == 0 || !d.stops.any((s) => s.id == d.delayFrom)
                ? null
                : DayDelay(fromStopId: d.delayFrom!, minutes: d.delayMinutes),
          );
        }(),
    ];
    return Trip(
      id: 't-roma', name: _name, startDate: _days.first.date, endDate: _days.last.date, timeZone: 'Europe/Rome', currency: 'EUR',
      role: role, version: _version, members: List.of(members), days: days, photosByPerson: photosByPerson,
      debtReminderDays: debtReminderDays,
      lodgings: [for (final l in _lodgings..sort((a, b) => a.checkIn.compareTo(b.checkIn))) l.toModel()],
      expenses: List.of(expenses), attachments: List.of(attachments),
      checklist: [for (final i in checklist) i.toModel(_person)],
      budget: budget,
      proposals: [for (final p in proposals) Proposal.fromJson(p)],
      journeys: allJourneys,
      journeyDefaults: journeyDefaults,
      countries: countries,
      reviews: [for (final r in reviews) StopReview(stopId: r.stopId, user: _person(r.userId), rating: r.rating, comment: r.comment, updatedAt: r.at)],
      diary: [
        for (final e in diary)
          DiaryEntry(id: e.id, dayId: e.dayId, author: _person(e.userId), text: e.text, createdAt: e.createdAt, updatedAt: e.updatedAt),
      ],
    );
  }

  _Day _dayOf(String stopId) => _days.firstWhere((d) => d.stops.any((s) => s.id == stopId));

  Trip _changed() {
    _version++;
    return _trip();
  }

  int get version => _version;

  /// Un altro partecipante cambia il titolo di una giornata (come se avesse salvato dal suo dispositivo).
  int remoteRenameDay(String dayId, String title) {
    _days.firstWhere((d) => d.id == dayId).title = title;
    return ++_version;
  }

  /// Un altro partecipante rinomina una tappa: chi salva la stessa tappa partendo da una versione precedente riceve un conflitto.
  int remoteRenameStop(String stopId, String name, {required String by}) {
    _dayOf(stopId).stops.firstWhere((s) => s.id == stopId).name = name;
    _stopEdits[stopId] = (++_version, by);
    return _version;
  }

  final _stopEdits = <String, (int, String)>{};

  @override
  Future<List<TripSummary>> list() async => [
        if (_days.isNotEmpty)
          TripSummary(id: 't-roma', name: _name, startDate: _days.first.date, endDate: _days.last.date, role: role, memberCount: members.length, stopCount: _days.fold(0, (n, d) => n + d.stops.length)),
        if (_days.isNotEmpty && !_created)
          TripSummary(id: 't-lisbona', name: 'Lisbona con gli amici', startDate: DateTime(2027, 6, 2), endDate: DateTime(2027, 6, 6), role: TripRole.editor, memberCount: 4, stopCount: 0),
      ];

  @override
  Future<Trip> get(String id) async => _trip();

  @override
  Future<Trip> create({required String name, required DateTime startDate, required DateTime endDate}) async {
    _created = true;
    _name = name;
    _days
      ..clear()
      ..addAll([for (var d = startDate, i = 1; !d.isAfter(endDate); d = d.add(const Duration(days: 1)), i++) _Day('d-$i', d)]);
    return _trip();
  }

  @override
  Future<Trip> update(Trip trip, {required String name, required DateTime startDate, required DateTime endDate, bool confirmRemovedDays = false, int? baseVersion}) async {
    _name = name;
    return _changed();
  }

  @override
  Future<void> delete(String id) async => _days.clear();

  @override
  Future<Trip> updateDay(String tripId, String dayId,
      {String? title, String? notes, required String startTime, TravelMode? defaultMode, AnchorSetting? start, AnchorSetting? end, int? baseVersion}) async {
    final day = _days.firstWhere((d) => d.id == dayId);
    day
      ..title = (title?.isEmpty ?? true) ? null : title
      ..notes = (notes?.isEmpty ?? true) ? null : notes
      ..startTime = startTime
      ..defaultMode = defaultMode ?? day.defaultMode
      ..startSetting = start ?? day.startSetting
      ..endSetting = end ?? day.endSetting;
    return _changed();
  }

  @override
  Future<Trip> setDelay(String tripId, String dayId, {required String fromStopId, required int minutes}) async {
    _days.firstWhere((d) => d.id == dayId)
      ..delayFrom = minutes == 0 ? null : fromStopId
      ..delayMinutes = minutes;
    return _changed();
  }

  @override
  Future<Trip> clearDelay(String tripId, String dayId) async {
    _days.firstWhere((d) => d.id == dayId)
      ..delayFrom = null
      ..delayMinutes = 0;
    return _changed();
  }

  Place _place(String id) => [...samplePlaces, sampleHotel].firstWhere((p) => p.id == id,
      orElse: () => Place(id: id, name: 'Nuovo alloggio', latitude: 41.9009, longitude: 12.4833, category: PlaceCategory.other, address: 'Piazza di Trevi, Roma'));

  void _checkOverlap(String? id, DateTime checkIn, int nights) {
    final out = DateTime(checkIn.year, checkIn.month, checkIn.day + nights);
    for (final l in _lodgings.where((l) => l.id != id)) {
      final m = l.toModel();
      if (m.checkIn.isBefore(out) && checkIn.isBefore(m.checkOut)) {
        throw ApiException('Le notti si sovrappongono a “${l.name}”.', statusCode: 400);
      }
    }
  }

  @override
  Future<Trip> createLodging(String tripId, {required String placeId, String? name, required DateTime checkIn, required int nights, String? notes}) async {
    _checkOverlap(null, checkIn, nights);
    _lodgings.add(_Lodging('l-${_lodgings.length + 1}', _place(placeId), checkIn, nights, name: name, notes: (notes?.isEmpty ?? true) ? null : notes));
    return _changed();
  }

  @override
  Future<Trip> updateLodging(String tripId, String lodgingId, {String? placeId, required String name, required DateTime checkIn, required int nights, String? notes, int? baseVersion}) async {
    _checkOverlap(lodgingId, checkIn, nights);
    final l = _lodgings.firstWhere((l) => l.id == lodgingId);
    l
      ..place = placeId == null ? l.place : _place(placeId)
      ..name = name
      ..checkIn = checkIn
      ..nights = nights
      ..notes = (notes?.isEmpty ?? true) ? null : notes;
    return _changed();
  }

  @override
  Future<Trip> deleteLodging(String tripId, String lodgingId) async {
    _lodgings.removeWhere((l) => l.id == lodgingId);
    for (final d in _days) {
      if (d.startSetting.lodgingId == lodgingId) d.startSetting = AnchorSetting.auto;
      if (d.endSetting.lodgingId == lodgingId) d.endSetting = AnchorSetting.auto;
    }
    return _changed();
  }

  /// Modifiche alle tratte ricevute: (id, bozza, versione di partenza).
  final legUpdates = <(String, JourneyLegDraft, int?)>[];
  var journeyDefaults = const JourneyDefaults();
  var _legIds = 100;

  FakeJourney _fakeJourney(String id) => journeys.firstWhere((j) => j.id == id);

  @override
  Future<Trip> createJourney(String tripId, {required String id, String? title, DateTime? date, List<JourneyLegDraft> legs = const []}) async {
    final first = legs.where((l) => l.departureDate != null).firstOrNull?.departureDate;
    journeys.add(FakeJourney(id, date: first ?? date ?? _days.first.date, title: title)..legs.addAll([for (final l in legs) ('jl-${_legIds++}', l)]));
    return _changed();
  }

  @override
  Future<Trip> updateJourney(String tripId, String journeyId, {String? title, String? notes, DateTime? date, String? meetingNote, String? meetingTime, int? baseVersion}) async {
    final j = _fakeJourney(journeyId)
      ..title = title
      ..notes = notes
      ..meetingNote = meetingNote
      ..meetingTime = meetingTime;
    if (date != null) j.date = date;
    return _changed();
  }

  @override
  Future<Trip> deleteJourney(String tripId, String journeyId) async {
    journeys.removeWhere((j) => j.id == journeyId);
    return _changed();
  }

  @override
  Future<Trip> addJourneyLeg(String tripId, String journeyId, JourneyLegDraft draft, {int? position}) async {
    final legs = _fakeJourney(journeyId).legs;
    legs.insert((position ?? legs.length).clamp(0, legs.length), ('jl-${_legIds++}', draft));
    return _changed();
  }

  @override
  Future<Trip> updateJourneyLeg(String tripId, String journeyId, String legId, JourneyLegDraft draft, {int? baseVersion}) async {
    legUpdates.add((legId, draft, baseVersion));
    final legs = _fakeJourney(journeyId).legs;
    legs[legs.indexWhere((l) => l.$1 == legId)] = (legId, draft);
    return _changed();
  }

  @override
  Future<Trip> moveJourneyLeg(String tripId, String journeyId, String legId, int position) async {
    final legs = _fakeJourney(journeyId).legs;
    final leg = legs.removeAt(legs.indexWhere((l) => l.$1 == legId));
    legs.insert(position.clamp(0, legs.length), leg);
    return _changed();
  }

  @override
  Future<Trip> deleteJourneyLeg(String tripId, String journeyId, String legId) async {
    _fakeJourney(journeyId).legs.removeWhere((l) => l.$1 == legId);
    return _changed();
  }

  /// Paesi del viaggio (sul server ricavati dai fusi).
  List<TripCountry> countries = const [];

  /// Passi fatti in Oggi: tratta → persona → quando.
  final legsDone = <String, Map<String, DateTime>>{};

  @override
  Future<Trip> setJourneyLegDone(String tripId, String journeyId, String legId, {required String userId, required bool done}) async {
    final map = legsDone.putIfAbsent(legId, () => {});
    if (done) {
      map[userId] = DateTime.now().toUtc();
    } else {
      map.remove(userId);
    }
    return _changed();
  }

  /// Ritardi indicati: (tratta, minuti).
  final delays = <(String, int)>[];

  @override
  Future<Trip> setJourneyLegDelay(String tripId, String journeyId, String legId, int minutes) async {
    delays.add((legId, minutes));
    final legs = _fakeJourney(journeyId).legs;
    final i = legs.indexWhere((l) => l.$1 == legId);
    final d = legs[i].$2;
    legs[i] = (legId, JourneyLegDraft(
      kind: d.kind, from: d.from, to: d.to, passengerIds: d.passengerIds, departureDate: d.departureDate, departureTime: d.departureTime,
      arrivalDate: d.arrivalDate, arrivalTime: d.arrivalTime, carrier: d.carrier, number: d.number, bookingCode: d.bookingCode, delayMinutes: minutes,
    ));
    return _changed();
  }

  /// Come il server: tratte rovesciate, biglietti senza orari né numero, ritiro dell'auto che rimanda al parcheggio.
  @override
  Future<Trip> reverseJourney(String tripId, String journeyId, {required String id, DateTime? date, TicketTimes? times, String? number}) async {
    if (journeys.any((j) => j.id == id)) return _changed();
    final source = _fakeJourney(journeyId);
    JourneyLegKind reversed(JourneyLegKind k) => switch (k) {
          JourneyLegKind.parkingDrop => JourneyLegKind.parkingPickup,
          JourneyLegKind.rentalPickup => JourneyLegKind.rentalReturn,
          JourneyLegKind.security => JourneyLegKind.baggageClaim,
          JourneyLegKind.baggageClaim => JourneyLegKind.security,
          _ => k,
        };
    journeys.add(FakeJourney(id, date: date ?? _days.last.date)
      ..legs.addAll([
        for (final (legId, l) in source.legs.reversed)
          ('jl-${_legIds++}', JourneyLegDraft(
            kind: reversed(l.kind), from: l.to, to: l.from, passengerIds: l.passengerIds, driverId: l.driverId,
            carrier: l.kind.family == JourneyLegFamily.free ? null : l.carrier, checkedBaggage: l.checkedBaggage && l.kind.isTicketed,
            durationMinutes: l.kind.isTicketed ? null : l.durationMinutes, shuttle: l.kind.isParking && l.shuttle,
            rate: l.kind.hasDesk ? l.rate : null, openingHours: l.kind.hasDesk ? l.openingHours : null,
            pairedLegId: reversed(l.kind).pairedKind == l.kind ? legId : null,
            departureDate: l.kind.isTicketed && times != null ? date : null,
            departureTime: l.kind.isTicketed ? times?.departureTime : null,
            arrivalDate: l.kind.isTicketed ? times?.arrivalDate : null,
            arrivalTime: l.kind.isTicketed ? times?.arrivalTime : null,
            number: l.kind.isTicketed ? number : null,
          )),
      ]));
    return _changed();
  }

  /// Posizioni scelte ricevute: (spostamento, giornata, dopo la tappa).
  final placements = <(String, String?, String?)>[];

  @override
  Future<Trip> placeJourney(String tripId, String journeyId, {String? dayId, String? afterStopId}) async {
    placements.add((journeyId, dayId, afterStopId));
    _fakeJourney(journeyId)
      ..placed = dayId != null
      ..placedDayId = dayId
      ..placedAfterStopId = afterStopId;
    return _changed();
  }

  @override
  Future<Trip> setJourneyDefaults(String tripId, JourneyDefaults defaults) async {
    journeyDefaults = defaults;
    return _changed();
  }

  final expenses = <Expense>[];
  final attachments = <Attachment>[];

  /// Voci delle liste, come le salva il server.
  final checklist = <FakeChecklistItem>[];

  void _sampleChecklist() {
    final hotel = FakeChecklistItem('c-1', ChecklistKind.todo, 'Prenotare il Colosseo (ingresso Arena)')
      ..assignee = 'u-2'
      ..due = DateTime(2027, 3, 20)
      ..doneBy = 'u-2';
    checklist.addAll([
      hotel,
      FakeChecklistItem('c-2', ChecklistKind.todo, 'Comprare i biglietti del treno')
        ..assignee = 'u-admin'
        ..due = DateTime(2027, 3, 31),
      FakeChecklistItem('c-3', ChecklistKind.todo, 'Assicurazione di viaggio')..notes = 'Confrontare le offerte con annullamento.',
      FakeChecklistItem('c-4', ChecklistKind.todo, 'Scaricare le mappe offline')..assignee = 'u-3',
      FakeChecklistItem('c-5', ChecklistKind.packing, 'Documento d’identità')
        ..perPerson = true
        ..checkedBy.addAll(['u-admin', 'u-3']),
      FakeChecklistItem('c-6', ChecklistKind.packing, 'Scarpe comode')
        ..perPerson = true
        ..checkedBy.add('u-2'),
      FakeChecklistItem('c-7', ChecklistKind.packing, 'Caricabatterie da auto')
        ..assignee = 'u-2'
        ..doneBy = 'u-2',
      FakeChecklistItem('c-8', ChecklistKind.packing, 'Adattatore per le prese'),
      FakeChecklistItem('c-9', ChecklistKind.packing, 'Ombrello pieghevole')..perPerson = true,
    ]);
  }

  List<FakeChecklistItem> _ofKind(ChecklistKind kind) => [for (final i in checklist) if (i.kind == kind) i]..sort((a, b) => a.position.compareTo(b.position));

  void _renumber(List<FakeChecklistItem> ordered) {
    for (final (i, item) in ordered.indexed) {
      item.position = i;
    }
  }

  void _apply(FakeChecklistItem item, ChecklistDraft d) {
    if (item.kind != d.kind) {
      final left = _ofKind(item.kind)..remove(item);
      item
        ..kind = d.kind
        ..position = _ofKind(d.kind).length;
      _renumber(left);
    }
    if (item.perPerson != (d.kind == ChecklistKind.packing && d.perPerson)) {
      item
        ..doneBy = null
        ..checkedBy.clear();
    }
    final json = d.toJson();
    item
      ..text = d.text.trim()
      ..notes = json['notes'] as String?
      ..assignee = d.assigneeUserId
      ..due = json['dueDate'] == null ? null : d.dueDate
      ..perPerson = json['perPerson'] as bool;
  }

  @override
  Future<Trip> createChecklistItem(String tripId, ChecklistDraft draft, {String? id}) async {
    final item = FakeChecklistItem(id ?? 'c-new-${_nextId++}', draft.kind, draft.text)..position = _ofKind(draft.kind).length;
    _apply(item, draft);
    checklist.add(item);
    return _changed();
  }

  @override
  Future<Trip> createChecklistItems(String tripId, List<ChecklistDraft> drafts) async {
    batches.add(drafts);
    for (final draft in drafts) {
      final item = FakeChecklistItem('c-new-${_nextId++}', draft.kind, draft.text)..position = _ofKind(draft.kind).length;
      _apply(item, draft);
      checklist.add(item);
    }
    return _changed();
  }

  /// Voci aggiunte in blocco (liste modello), una lista per richiesta.
  final batches = <List<ChecklistDraft>>[];

  @override
  Future<Trip> updateChecklistItem(String tripId, String itemId, ChecklistDraft draft, {int? baseVersion}) async {
    _apply(checklist.firstWhere((i) => i.id == itemId), draft);
    return _changed();
  }

  @override
  Future<Trip> deleteChecklistItem(String tripId, String itemId) async {
    final item = checklist.firstWhere((i) => i.id == itemId);
    checklist.remove(item);
    _renumber(_ofKind(item.kind));
    return _changed();
  }

  @override
  Future<Trip> setChecklistDone(String tripId, String itemId, String userId, bool done) async {
    final item = checklist.firstWhere((i) => i.id == itemId);
    if (item.perPerson) {
      item.checkedBy.remove(userId);
      if (done) item.checkedBy.add(userId);
    } else {
      item.doneBy = done ? item.doneBy ?? userId : null;
    }
    return _changed();
  }

  @override
  Future<Trip> reorderChecklist(String tripId, ChecklistKind kind, List<String> itemIds) async {
    _renumber([for (final id in itemIds) checklist.firstWhere((i) => i.id == id)]);
    return _changed();
  }
  var _nextId = 1;

  /// Proposte come le restituisce il server (JSON), dalla più vecchia.
  final proposals = <Map<String, dynamic>>[];

  Map<String, dynamic> _personJson(String userId) {
    final p = _person(userId);
    return {'userId': p.userId, 'displayName': p.displayName, 'isMember': p.isMember};
  }

  Map<String, dynamic> _option(String id, String text, String by, {List<String> votes = const [], (double, double, String)? place, String? note, String category = 'Restaurant'}) => {
        'id': id,
        'text': text,
        'latitude': place?.$1,
        'longitude': place?.$2,
        'address': place?.$3,
        'category': place == null ? null : category,
        'note': note,
        'createdBy': _personJson(by),
        'votes': [for (final v in votes) _personJson(v)],
      };

  Map<String, dynamic> _proposal(String id, String question, String by, List<Map<String, dynamic>> options,
          {String? dayId, String? deadline, bool multiple = false, DateTime? createdAt}) =>
      {
        'id': id,
        'question': question,
        'dayId': dayId,
        'deadline': deadline,
        'multipleChoice': multiple,
        'createdBy': _personJson(by),
        'createdAt': (createdAt ?? DateTime.utc(2027, 3, 20, 18)).toIso8601String(),
        'closedAt': null,
        'closedBy': null,
        'winner': null,
        'stopId': null,
        'options': options,
      };

  void _sampleProposals() {
    proposals.addAll([
      _proposal('pr-1', 'Dove ceniamo sabato sera?', 'u-2', dayId: 'd-1', deadline: '2027-04-08', [
        _option('o-1', 'Da Enzo al 29', 'u-2', votes: ['u-2', 'u-3'], place: (41.8888, 12.4772, 'Via dei Vascellari 29')),
        _option('o-2', 'Roscioli', 'u-admin', votes: ['u-admin'], place: (41.8941, 12.4730, 'Via dei Giubbonari 21'), note: 'Prenotare con una settimana di anticipo'),
        _option('o-3', 'Pizza al taglio in hotel', 'u-3'),
      ]),
      _proposal('pr-2', 'Cosa vediamo domenica pomeriggio?', 'u-admin', dayId: 'd-2', multiple: true, createdAt: DateTime.utc(2027, 3, 22, 9), [
        _option('o-4', 'Villa Borghese in bici', 'u-admin', votes: ['u-admin', 'u-2'], place: (41.9142, 12.4923, 'Piazzale Napoleone I'), category: 'Park'),
        _option('o-5', 'Galleria Borghese', 'u-admin', votes: ['u-3', 'u-2'], place: (41.9142, 12.4921, 'Piazzale Scipione Borghese 5'), category: 'Museum', note: 'Prenotazione obbligatoria'),
        _option('o-6', 'Trastevere a piedi', 'u-2', votes: ['u-admin']),
      ]),
      _proposal('pr-3', 'A che ora partiamo lunedì?', 'u-3', createdAt: DateTime.utc(2027, 3, 18, 21), [
        _option('o-7', 'Alle 9, per evitare il traffico', 'u-3', votes: ['u-3']),
        _option('o-8', 'Alle 10:30, colazione con calma', 'u-admin', votes: ['u-admin', 'u-2']),
      ])
        ..['closedAt'] = DateTime.utc(2027, 3, 25, 20).toIso8601String()
        ..['closedBy'] = _personJson('u-admin')
        ..['winner'] = 'o-8',
    ]);
  }

  Map<String, dynamic> _proposalById(String id) => proposals.firstWhere((p) => p['id'] == id);

  List<Map<String, dynamic>> _optionsOf(Map<String, dynamic> p) => [for (final o in p['options'] as List) o as Map<String, dynamic>];

  /// Opzione dalla bozza dell'app, come la salverebbe il server.
  Map<String, dynamic> _optionFromDraft(ProposalOptionDraft d) {
    final json = d.toJson();
    return {...json, 'createdBy': _personJson(d.author ?? 'u-admin'), 'votes': const <dynamic>[]}..remove('createdByUserId');
  }

  @override
  Future<Trip> createProposal(String tripId, ProposalDraft draft, {String? id}) async {
    final json = draft.toJson();
    proposals.add(_proposal(id ?? 'pr-new-${_nextId++}', draft.question.trim(), draft.author ?? 'u-admin', [for (final o in draft.options) _optionFromDraft(o)],
        dayId: draft.dayId, deadline: json['deadline'] as String?, multiple: draft.multipleChoice, createdAt: DateTime.now().toUtc()));
    return _changed();
  }

  @override
  Future<Trip> updateProposal(String tripId, String proposalId, ProposalDraft draft, {int? baseVersion}) async {
    final json = draft.toJson();
    _proposalById(proposalId)
      ..['question'] = json['question']
      ..['dayId'] = json['dayId']
      ..['deadline'] = json['deadline']
      ..['multipleChoice'] = json['multipleChoice'];
    return _changed();
  }

  @override
  Future<Trip> deleteProposal(String tripId, String proposalId) async {
    proposals.removeWhere((p) => p['id'] == proposalId);
    return _changed();
  }

  @override
  Future<Trip> addProposalOption(String tripId, String proposalId, ProposalOptionDraft option) async {
    final p = _proposalById(proposalId);
    p['options'] = [..._optionsOf(p), _optionFromDraft(option)];
    return _changed();
  }

  @override
  Future<Trip> deleteProposalOption(String tripId, String proposalId, String optionId) async {
    final p = _proposalById(proposalId);
    p['options'] = [for (final o in _optionsOf(p)) if (o['id'] != optionId) o];
    return _changed();
  }

  @override
  Future<Trip> voteProposal(String tripId, String proposalId, String userId, List<String> optionIds) async {
    final p = _proposalById(proposalId);
    if (p['closedAt'] != null) throw ApiException('La proposta è chiusa.', statusCode: 409);
    for (final o in _optionsOf(p)) {
      o['votes'] = [
        for (final v in o['votes'] as List) if ((v as Map)['userId'] != userId) v,
        if (optionIds.contains(o['id'])) _personJson(userId),
      ];
    }
    return _changed();
  }

  @override
  Future<Trip> closeProposal(String tripId, String proposalId, String optionId) async {
    _proposalById(proposalId)
      ..['closedAt'] = DateTime.now().toUtc().toIso8601String()
      ..['closedBy'] = _personJson('u-admin')
      ..['winner'] = optionId;
    return _changed();
  }

  @override
  Future<Trip> reopenProposal(String tripId, String proposalId) async {
    _proposalById(proposalId)
      ..['closedAt'] = null
      ..['closedBy'] = null
      ..['winner'] = null
      ..['stopId'] = null;
    return _changed();
  }

  @override
  Future<Trip> addProposalStop(String tripId, String proposalId, {String? dayId}) async {
    final p = _proposalById(proposalId);
    final o = _optionsOf(p).firstWhere((o) => o['id'] == p['winner']);
    final day = _days.firstWhere((d) => d.id == (dayId ?? p['dayId']));
    final stopId = 's-${_nextId++}';
    final place = Place(
      id: 'p-$stopId', name: o['text'] as String, latitude: o['latitude'] as double, longitude: o['longitude'] as double,
      category: PlaceCategory.fromApi(o['category'] as String?), address: o['address'] as String?,
    );
    day.stops.add(_Stop(stopId, place, 60));
    p
      ..['stopId'] = stopId
      ..['dayId'] = day.id;
    return _changed();
  }

  /// File caricati (per i test): nome → byte.
  final uploads = <String, List<int>>{};

  /// "Ci siamo stati" per tappa.
  final visits = <String, StopVisit>{};

  /// Voti alle tappe, uno per persona e tappa.
  final reviews = <({String stopId, String userId, int rating, String? comment, DateTime at})>[];

  /// Voci del diario, dalla più vecchia.
  final diary = <({String id, String dayId, String userId, String text, DateTime createdAt, DateTime updatedAt})>[];

  /// Ora delle modifiche al diario e ai voti (fissa, per i golden).
  DateTime diaryClock = DateTime(2027, 4, 10, 21, 30);

  void _sampleDiary() {
    visits['s-1'] = StopVisit(at: DateTime(2027, 4, 10, 11), userId: 'u-admin');
    visits['s-2'] = StopVisit(at: DateTime(2027, 4, 10, 12), userId: 'u-2');
    reviews.addAll([
      (stopId: 's-1', userId: 'u-admin', rating: 5, comment: 'Da brividi, soprattutto i sotterranei.', at: DateTime(2027, 4, 10, 21)),
      (stopId: 's-1', userId: 'u-2', rating: 4, comment: 'Tanta coda anche con il biglietto.', at: DateTime(2027, 4, 10, 21, 5)),
      (stopId: 's-2', userId: 'u-3', rating: 3, comment: null, at: DateTime(2027, 4, 10, 21, 10)),
    ]);
    diary.addAll([
      (id: 'e-1', dayId: 'd-1', userId: 'u-2', text: 'Gelato da Giolitti dopo il Pantheon: promosso.', createdAt: DateTime(2027, 4, 10, 18, 40), updatedAt: DateTime(2027, 4, 10, 18, 40)),
      (id: 'e-2', dayId: 'd-1', userId: 'u-admin', text: 'Giornata lunga ma bellissima, domani sveglia presto.', createdAt: DateTime(2027, 4, 10, 22, 15), updatedAt: DateTime(2027, 4, 10, 22, 15)),
    ]);
  }

  @override
  Future<Trip> setStopVisited(String tripId, String stopId, bool visited) async {
    if (visited) {
      visits[stopId] ??= StopVisit(at: diaryClock, userId: 'u-admin');
    } else {
      visits.remove(stopId);
    }
    return _changed();
  }

  @override
  Future<Trip> setStopReview(String tripId, String stopId, String userId, {required int rating, String? comment}) async {
    reviews.removeWhere((r) => r.stopId == stopId && r.userId == userId);
    reviews.add((stopId: stopId, userId: userId, rating: rating, comment: comment, at: diaryClock));
    return _changed();
  }

  @override
  Future<Trip> deleteStopReview(String tripId, String stopId, String userId) async {
    reviews.removeWhere((r) => r.stopId == stopId && r.userId == userId);
    return _changed();
  }

  @override
  Future<Trip> createDiaryEntry(String tripId, String dayId, String userId, String text, {String? id}) async {
    diary.add((id: id ?? 'e-${diary.length + 1}', dayId: dayId, userId: userId, text: text, createdAt: diaryClock, updatedAt: diaryClock));
    return _changed();
  }

  @override
  Future<Trip> updateDiaryEntry(String tripId, String entryId, String text) async {
    final index = diary.indexWhere((e) => e.id == entryId);
    final e = diary[index];
    diary[index] = (id: e.id, dayId: e.dayId, userId: e.userId, text: text, createdAt: e.createdAt, updatedAt: diaryClock);
    return _changed();
  }

  @override
  Future<Trip> deleteDiaryEntry(String tripId, String entryId) async {
    diary.removeWhere((e) => e.id == entryId);
    return _changed();
  }

  PersonRef _person(String userId) {
    final m = members.where((m) => m.userId == userId).firstOrNull;
    return PersonRef(userId: userId, displayName: m?.displayName ?? 'Ex partecipante', isMember: m != null);
  }

  Expense _expense(String id, ExpenseDraft d, DateTime createdAt) {
    final rate = d.currency == 'EUR' ? 1.0 : d.exchangeRate!;
    return Expense(
      id: id, description: d.description, category: d.category, amountCents: d.amountCents, currency: d.currency, exchangeRate: rate,
      tripAmountCents: (d.amountCents * rate).round(), paidBy: _person(d.paidByUserId),
      splitBetween: [for (final u in d.splitBetween.isEmpty ? members.map((m) => m.userId) : d.splitBetween) _person(u)],
      splitMode: d.splitMode, splitWeights: d.splitMode == SplitMode.equal ? const [] : d.splitWeights,
      dayId: d.dayId, stopId: d.stopId, notes: d.notes, createdAt: createdAt, journeyLegId: d.journeyLegId,
    );
  }

  void _sampleBudget() {
    final at = DateTime(2027, 4, 10, 9);
    ExpenseDraft draft(String description, ExpenseCategory c, int cents, String paidBy,
            {List<String> split = const [], String? dayId, String? stopId, String currency = 'EUR', double? rate}) =>
        ExpenseDraft(description: description, category: c, amountCents: cents, currency: currency, exchangeRate: rate,
            paidByUserId: paidBy, splitBetween: split, dayId: dayId, stopId: stopId);
    expenses.addAll([
      _expense('e-1', draft('Hotel Campo de’ Fiori, 3 notti', ExpenseCategory.lodging, 54000, 'u-admin'), at),
      _expense('e-2', draft('Biglietti Colosseo e Fori', ExpenseCategory.tickets, 5400, 'u-2', dayId: 'd-1', stopId: 's-1'), at),
      _expense('e-3', draft('Pranzo da Enzo al 29', ExpenseCategory.food, 8650, 'u-2', dayId: 'd-1', stopId: 's-3'), at),
      _expense('e-4', draft('Musei Vaticani', ExpenseCategory.tickets, 4000, 'u-admin', split: ['u-admin', 'u-2'], dayId: 'd-2', stopId: 's-5'), at),
      _expense('e-5', draft('Treno da Milano', ExpenseCategory.transport, 11980, 'u-3'), at),
      _expense('e-6', draft('Libro di fotografie', ExpenseCategory.shopping, 3500, 'u-3', split: ['u-3'], currency: 'CHF', rate: 1.05), at),
    ]);
    attachments.addAll([
      Attachment(id: 'a-1', fileName: 'Biglietti Colosseo.pdf', contentType: 'application/pdf', size: 248000, uploadedBy: _person('u-2'),
          createdAt: at, dayId: 'd-1', stopId: 's-1'),
      Attachment(id: 'a-2', fileName: 'Prenotazione hotel.pdf', contentType: 'application/pdf', size: 1468006, uploadedBy: _person('u-admin'),
          createdAt: at, expenseId: 'e-1'),
      Attachment(id: 'a-3', fileName: 'Mappa metro.png', contentType: 'image/png', size: 820000, uploadedBy: _person('u-3'), createdAt: at),
    ]);
  }

  TripBudget? budget;

  @override
  Future<Trip> setBudget(String tripId, TripBudget? budget, {int? baseVersion}) async {
    this.budget = budget == null || budget.isEmpty ? null : budget;
    return _changed();
  }

  @override
  Future<Trip> createExpense(String tripId, ExpenseDraft draft, {String? id, int? baseVersion}) async {
    expenses.add(_expense(id ?? 'e-new-${_nextId++}', draft, DateTime.now()));
    return _changed();
  }

  @override
  Future<Trip> updateExpense(String tripId, String expenseId, ExpenseDraft draft, {int? baseVersion}) async {
    final i = expenses.indexWhere((e) => e.id == expenseId);
    expenses[i] = _expense(expenseId, draft, expenses[i].createdAt ?? DateTime.now());
    return _changed();
  }

  @override
  Future<Trip> deleteExpense(String tripId, String expenseId, {int? baseVersion}) async {
    expenses.removeWhere((e) => e.id == expenseId);
    return _changed();
  }

  @override
  Future<Trip> uploadAttachment(String tripId, {required List<int> bytes, required String fileName, AttachmentLinks links = AttachmentLinks.none, String? id}) async {
    // Come il server: lo stesso identificativo inviato di nuovo non crea un secondo allegato.
    if (id != null && attachments.any((a) => a.id == id)) return _changed();
    uploads[fileName] = bytes;
    final lower = fileName.toLowerCase();
    attachments.add(Attachment(
      id: id ?? 'a-new-${_nextId++}', fileName: fileName, size: bytes.length, uploadedBy: _person('u-admin'), createdAt: DateTime.now(),
      contentType: lower.endsWith('.pdf') ? 'application/pdf' : lower.endsWith('.txt') ? 'text/plain' : 'image/jpeg',
      dayId: links.dayId, stopId: links.stopId, lodgingId: links.lodgingId, expenseId: links.expenseId, journeyLegId: links.journeyLegId,
    ));
    return _changed();
  }

  @override
  Future<Trip> updateAttachmentLinks(String tripId, String attachmentId, AttachmentLinks links) async {
    final i = attachments.indexWhere((a) => a.id == attachmentId);
    final a = attachments[i];
    attachments[i] = Attachment(
      id: a.id, fileName: a.fileName, contentType: a.contentType, size: a.size, uploadedBy: a.uploadedBy, createdAt: a.createdAt,
      dayId: links.dayId, stopId: links.stopId, lodgingId: links.lodgingId, expenseId: links.expenseId,
    );
    return _changed();
  }

  @override
  Future<Trip> deleteAttachment(String tripId, String attachmentId) async {
    attachments.removeWhere((a) => a.id == attachmentId);
    return _changed();
  }

  @override
  Future<Uri> attachmentUrl(String tripId, String attachmentId, {bool download = false}) async =>
      Uri.parse('https://example.com/api/attachments/$attachmentId/content?expires=1&signature=x${download ? '&download=true' : ''}');

  /// Copie richieste: (viaggio, giornata, viaggio di destinazione, giornata di destinazione).
  final dayCopies = <(String, String, String, String)>[];

  @override
  Future<Trip> copyDay(String tripId, String dayId, String targetTripId, String targetDayId) async {
    dayCopies.add((tripId, dayId, targetTripId, targetDayId));
    final source = _days.firstWhere((d) => d.id == dayId);
    final target = _days.firstWhere((d) => d.id == targetDayId);
    if (target.stops.isEmpty) target.title ??= source.title;
    target.stops.addAll([for (final s in source.stops) _Stop('${s.id}-copia-${target.stops.length}', s.place, s.duration, notes: s.notes, fixedTime: s.fixedTime, openingHours: s.openingHours)]);
    return _changed();
  }

  /// Viaggi duplicati: (viaggio, nome, data di inizio).
  final tripCopies = <(String, String, DateTime)>[];

  @override
  Future<Trip> copyTrip(String tripId, {required String name, required DateTime startDate}) async {
    tripCopies.add((tripId, name, startDate));
    // Il fake ha un solo viaggio: la "copia" è lo stesso.
    return _trip();
  }

  @override
  Future<Uri> exportUrl(String tripId, String format) async =>
      Uri.parse('https://example.com/api/trips/$tripId/export/$format?lang=it&expires=1&signature=x');

  @override
  Future<Trip> updateLeg(String tripId, String stopId, {TravelMode? mode, int? option, List<List<double>>? via, int? baseVersion}) async {
    final stop = _dayOf(stopId).stops.firstWhere((s) => s.id == stopId);
    final changed = stop.mode != mode || via != null;
    stop
      ..mode = mode
      ..via = via ?? stop.via
      ..option = option ?? (changed ? 0 : stop.option);
    return _changed();
  }

  /// Come il server, ma provando tutte le permutazioni (bastano per le giornate di prova).
  @override
  Future<OptimizationResult> optimizeDay(String tripId, String dayId, {bool? keepFirst, bool keepLast = false}) async {
    optimizeCalls++;
    final day = _days.firstWhere((d) => d.id == dayId);
    final start = _startOf(day)?.$1, end = _endOf(day)?.$1;
    final speeds = {TravelMode.walk: 4.5, TravelMode.bike: 14.0, TravelMode.car: 25.0, TravelMode.transit: 18.0};
    int minutes(Place a, Place b) => math.max(1, (_meters(a, b) * 1.3 / 1000 / speeds[day.defaultMode]! * 60).round());
    int travel(_Stop a, _Stop b) => minutes(a.place, b.place);

    TourSummary evaluate(List<_Stop> order) {
      var clock = _minutes(day.startTime);
      final stops = <OptimizedStop>[];
      var moving = 0, lateTotal = 0, issues = 0;
      for (final (i, s) in order.indexed) {
        final t = i == 0 ? (start == null ? 0 : minutes(start, s.place)) : travel(order[i - 1], s);
        clock += t;
        moving += t;
        var late = 0;
        if (s.fixedTime != null) {
          final f = _minutes(s.fixedTime!);
          if (clock < f) {
            clock = f;
          } else {
            late = clock - f;
          }
        }
        final opening = _opening(s.openingHours, day.date, clock, clock + s.duration);
        final problem = opening != null && opening.isProblem ? opening.status : null;
        if (problem != null) issues++;
        lateTotal += late;
        stops.add(OptimizedStop(id: s.id, name: s.name, arrivalMinute: clock, departureMinute: clock + s.duration, travelMinutes: t, lateMinutes: late, opening: problem));
        clock += s.duration;
      }
      final back = end == null ? 0 : minutes(order.last.place, end);
      return TourSummary(stops: stops, travelMinutes: moving + back, endMinute: clock + back, lateMinutes: lateTotal, openingIssues: issues, endTravelMinutes: back);
    }

    int score(TourSummary t) => t.lateMinutes * 100 + t.openingIssues * 300 + t.travelMinutes;

    Iterable<List<_Stop>> permutations(List<_Stop> items) sync* {
      if (items.length <= 1) {
        yield items;
        return;
      }
      for (var i = 0; i < items.length; i++) {
        for (final rest in permutations([...items.take(i), ...items.skip(i + 1)])) {
          yield [items[i], ...rest];
        }
      }
    }

    final stops = day.stops;
    final first = keepFirst ?? start == null ? [stops.first] : <_Stop>[];
    final last = keepLast ? [stops.last] : <_Stop>[];
    final middle = stops.where((s) => !first.contains(s) && !last.contains(s)).toList();
    final current = evaluate(stops);
    var best = current;
    for (final p in permutations(middle)) {
      final candidate = evaluate([...first, ...p, ...last]);
      if (score(candidate) < score(best)) best = candidate;
    }
    final improved = !identical(best, current);
    return OptimizationResult(
      mode: day.defaultMode, source: estimateReason == null ? 'valhalla' : 'estimate', improved: improved, current: current, proposed: best,
      start: start?.name, end: end?.name,
    );
  }

  var optimizeCalls = 0;

  @override
  Future<Trip> reorderDay(String tripId, String dayId, List<String> stopIds) async {
    final day = _days.firstWhere((d) => d.id == dayId);
    final byId = {for (final s in day.stops) s.id: s};
    day.stops
      ..clear()
      ..addAll([for (final id in stopIds) byId[id]!]);
    return _changed();
  }

  @override
  Future<MapConfig> mapConfig() async => MapConfig(basemap: basemapConfig);

  @override
  Future<List<CoverageRegion>> regions() async => coverage;

  @override
  Future<RoutingStatus> routingStatus() async => RoutingStatus(
        streetEnabled: estimateReason != 'disabled',
        streetAvailable: estimateReason == null,
        transitEnabled: estimateReason != 'disabled',
        transitAvailable: estimateReason == null,
        transitAttribution: 'Orari del trasporto pubblico: Roma Mobilità (dati di esempio)',
      );

  /// Tappa in fondo alla giornata [dayIndex] da un luogo qualsiasi (es. in un'altra città).
  void addStopAt(Place place, {int dayIndex = 0}) => _days[dayIndex].stops.add(_Stop('s-${place.id}', place, place.defaultVisitMinutes ?? 60));

  @override
  Future<Trip> addStopFromPlace(String tripId, String dayId, String placeId, {int? position}) async {
    final place = samplePlaces.firstWhere((p) => p.id == placeId, orElse: () => Place(id: placeId, name: 'Nuovo luogo', latitude: 41.9, longitude: 12.48, category: PlaceCategory.sight));
    final stops = _days.firstWhere((d) => d.id == dayId).stops;
    stops.insert((position ?? stops.length).clamp(0, stops.length), _Stop('s-nuova-${++_added}', place, place.defaultVisitMinutes ?? 60));
    return _changed();
  }

  @override
  Future<Trip> updateStop(String tripId, String stopId, {required String name, required int durationMinutes, String? fixedTime, String? notes, String? openingHours, bool? outdoor, int? baseVersion}) async {
    if (_stopEdits[stopId] case (final v, final by) when baseVersion != null && v > baseVersion) {
      throw ApiException('$by ha appena modificato questa tappa: controlla i dati aggiornati e salva di nuovo.', statusCode: 409);
    }
    final stop = _dayOf(stopId).stops.firstWhere((s) => s.id == stopId);
    stop
      ..name = name
      ..duration = durationMinutes
      ..fixedTime = fixedTime
      ..notes = (notes?.isEmpty ?? true) ? null : notes
      ..openingHours = (openingHours?.isEmpty ?? true) ? null : openingHours
      ..outdoor = outdoor ?? stop.outdoor;
    return _changed();
  }

  /// Scambi di giornate chiesti: (giornata, altra giornata).
  final swaps = <(String, String)>[];

  @override
  Future<Trip> swapDays(String tripId, String dayId, String otherDayId, {int? baseVersion}) async {
    swaps.add((dayId, otherDayId));
    final a = _days.firstWhere((d) => d.id == dayId);
    final b = _days.firstWhere((d) => d.id == otherDayId);
    final stops = [...a.stops];
    a.stops
      ..clear()
      ..addAll(b.stops);
    b.stops
      ..clear()
      ..addAll(stops);
    final (title, notes, startTime, mode) = (a.title, a.notes, a.startTime, a.defaultMode);
    a
      ..title = b.title
      ..notes = b.notes
      ..startTime = b.startTime
      ..defaultMode = b.defaultMode;
    b
      ..title = title
      ..notes = notes
      ..startTime = startTime
      ..defaultMode = mode;
    for (final d in [a, b]) {
      d
        ..delayFrom = null
        ..delayMinutes = 0;
    }
    return _changed();
  }

  @override
  Future<Trip> moveStop(String tripId, String stopId, {String? dayId, int? position}) async {
    final source = _dayOf(stopId);
    final stop = source.stops.firstWhere((s) => s.id == stopId);
    source.stops.remove(stop);
    final target = dayId == null ? source : _days.firstWhere((d) => d.id == dayId);
    target.stops.insert((position ?? target.stops.length).clamp(0, target.stops.length), stop);
    return _changed();
  }

  @override
  Future<Trip> deleteStop(String tripId, String stopId) async {
    final day = _dayOf(stopId);
    final index = day.stops.indexWhere((s) => s.id == stopId);
    final stop = day.stops.removeAt(index);
    _removed[stopId] = (day.id, index, stop);
    deleted.insert(
        0,
        DeletedStop(
            stopId: stopId, name: stop.name, dayId: day.id, date: day.date, deletedById: 'u-admin', deletedByName: 'Giulia Bianchi',
            deletedAt: historyClock, restorableUntil: historyClock.add(const Duration(days: 30))));
    return _changed();
  }

  /// Cronologia del server finto, e le tappe eliminate che si possono recuperare.
  static final historyClock = notificationsNow;
  final _removed = <String, (String, int, _Stop)>{};
  final deleted = <DeletedStop>[];
  List<HistoryPage> historyPages = [const HistoryPage(entries: [])];
  final historyRequests = <int?>[];
  final restored = <(String, String?)>[];
  ApiException? restoreError;

  @override
  Future<HistoryPage> history(String tripId, {int? before}) async {
    historyRequests.add(before);
    return historyPages[before == null ? 0 : 1];
  }

  @override
  Future<List<DeletedStop>> deletedStops(String tripId) async => [...deleted];

  @override
  Future<Trip> restoreStop(String tripId, String stopId, {String? dayId}) async {
    if (restoreError case final e?) throw e;
    restored.add((stopId, dayId));
    deleted.removeWhere((d) => d.stopId == stopId);
    final (oldDay, index, stop) = _removed.remove(stopId) ?? ('d-1', 0, _Stop(stopId, samplePlaces.first, 60));
    final day = _days.firstWhere((d) => d.id == (dayId ?? oldDay));
    day.stops.insert(index.clamp(0, day.stops.length), stop);
    return _changed();
  }

  /// Una settimana di modifiche di più persone.
  void sampleHistory() {
    HistoryEntry entry(int version, DateTime at, String user, HistoryKind kind, HistoryAction action, {String? subject, List<DateTime> dates = const [], int count = 1}) =>
        HistoryEntry(
            version: version, at: at, userId: user, userName: user == 'u-admin' ? 'Giulia Bianchi' : user == 'u-2' ? 'Marco Rossi' : 'Anna Verdi',
            kind: kind, action: action, subject: subject, dates: dates, count: count);
    final today = DateTime(2027, 4, 2), before = DateTime(2027, 3, 31);
    historyPages = [
      HistoryPage(before: 12, entries: [
        entry(21, today.add(const Duration(hours: 18, minutes: 12)), 'u-2', HistoryKind.stop, HistoryAction.deleted, subject: 'Galleria Borghese'),
        entry(20, today.add(const Duration(hours: 17, minutes: 55)), 'u-admin', HistoryKind.stop, HistoryAction.moved, subject: 'Terrazza del Pincio'),
        entry(19, today.add(const Duration(hours: 9, minutes: 3)), 'u-2', HistoryKind.day, HistoryAction.swapped, dates: [DateTime(2027, 4, 10), DateTime(2027, 4, 11)], count: 2),
        entry(18, before.add(const Duration(hours: 21, minutes: 30)), 'u-3', HistoryKind.proposal, HistoryAction.added, subject: 'Dove ceniamo sabato?'),
        entry(17, before.add(const Duration(hours: 21, minutes: 4)), 'u-admin', HistoryKind.checklist, HistoryAction.added, count: 12),
        entry(16, before.add(const Duration(hours: 20, minutes: 48)), 'u-2', HistoryKind.expense, HistoryAction.modified, subject: 'Biglietti dei Musei Vaticani'),
        entry(15, before.add(const Duration(hours: 20, minutes: 31)), 'u-2', HistoryKind.expense, HistoryAction.deleted),
      ]),
      HistoryPage(entries: [entry(11, DateTime(2027, 3, 2, 8, 15), 'u-admin', HistoryKind.trip, HistoryAction.modified)]),
    ];
    deleted.addAll([
      DeletedStop(
          stopId: 'x-1', name: 'Galleria Borghese', dayId: 'd-2', date: DateTime(2027, 4, 11), deletedById: 'u-2', deletedByName: 'Marco Rossi',
          deletedAt: today.add(const Duration(hours: 18, minutes: 12)), restorableUntil: today.add(const Duration(days: 30, hours: 18, minutes: 12))),
      DeletedStop(
          stopId: 'x-2', name: 'Terme di Caracalla', deletedById: 'u-admin', deletedByName: 'Giulia Bianchi',
          deletedAt: DateTime(2027, 3, 4, 10), restorableUntil: DateTime(2027, 4, 3, 10)),
    ]);
  }

  @override
  Future<Trip> addMember(String tripId, String email, TripRole role) async {
    if (!email.endsWith('@example.com')) {
      throw ApiException('Nessun account attivo con questa email: la persona deve entrare almeno una volta in Travel Planner.', statusCode: 400);
    }
    members.add(TripMember(userId: 'u-${members.length + 1}', email: email, displayName: email.split('@').first, role: role));
    return _changed();
  }

  @override
  Future<Trip> changeMemberRole(String tripId, String userId, TripRole role) async {
    final i = members.indexWhere((m) => m.userId == userId);
    final m = members[i];
    members[i] = TripMember(userId: m.userId, email: m.email, displayName: m.displayName, role: role);
    return _changed();
  }

  @override
  Future<void> removeMember(String tripId, String userId) async => members.removeWhere((m) => m.userId == userId);
}
