import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/dates.dart';
import '../application/trip_today.dart';
import 'airports.dart';
import 'journey_models.dart';

/// Perché un file non si può leggere come carta d'imbarco.
enum BoardingPassError { unreadable, notBoardingPass }

class BoardingPassException implements Exception {
  const BoardingPassException(this.error);

  final BoardingPassError error;

  @override
  String toString() => 'BoardingPassException($error)';
}

/// Una tratta letta da una carta d'imbarco: null quello che il file non dice.
class BoardingPassLeg {
  const BoardingPassLeg({
    required this.kind,
    this.from,
    this.to,
    this.fromCode,
    this.toCode,
    this.departureDate,
    this.departureTime,
    this.departureUncertain = false,
    this.arrivalDate,
    this.arrivalTime,
    this.carrier,
    this.carrierCode,
    this.flightNumber,
    this.bookingCode,
    this.seats,
    this.terminal,
  });

  final JourneyLegKind kind;
  final JourneyPoint? from;
  final JourneyPoint? to;

  /// Codici IATA scritti sulla carta, anche se l'aeroporto non è tra quelli conosciuti.
  final String? fromCode;
  final String? toCode;
  final DateTime? departureDate;
  final String? departureTime;

  /// L'ora viene da un campo che per molte compagnie è quella d'imbarco: va controllata.
  final bool departureUncertain;
  final DateTime? arrivalDate;
  final String? arrivalTime;
  final String? carrier;
  final String? carrierCode;
  final String? flightNumber;
  final String? bookingCode;
  final String? seats;
  final String? terminal;

  /// "FR 9515".
  String? get number => flightNumber == null ? null : [?carrierCode, flightNumber!].join(' ');

  /// [text] (il numero scritto a mano in una tratta) è questo volo: "FR9515", "fr 9515", "FR 09515" e "9515" lo sono.
  bool hasNumber(String? text) {
    if (text == null || flightNumber == null) return false;
    var other = text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    final code = carrierCode ?? '';
    if (other.startsWith(code)) other = other.substring(code.length);
    return other.replaceFirst(RegExp('^0+'), '') == flightNumber!.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  }
}

const _maxPassBytes = 20 * 1024 * 1024;
const _maxJsonBytes = 1024 * 1024;

/// Legge un file `.pkpass` (Apple Wallet). Le etichette dei campi visibili cambiano da compagnia a compagnia, quindi
/// non si interpretano: valgono i dati strutturati (`semantics`), poi il codice a barre IATA, poi `relevantDate`.
/// [near]: data vicino a cui cade il viaggio, perché il codice a barre porta il giorno dell'anno senza l'anno.
List<BoardingPassLeg> readBoardingPass(List<int> bytes, Map<String, Airport> airports, {required DateTime near}) {
  final pass = _passJson(bytes);
  final boarding = pass['boardingPass'];
  if (boarding is! Map<String, dynamic>) throw const BoardingPassException(BoardingPassError.notBoardingPass);

  final kind = switch (boarding['transitType']) {
    'PKTransitTypeTrain' => JourneyLegKind.train,
    'PKTransitTypeBus' => JourneyLegKind.bus,
    'PKTransitTypeBoat' => JourneyLegKind.ferry,
    _ => JourneyLegKind.flight,
  };
  final semantics = _Semantics(_semanticsOf(pass, boarding));
  final relevant = _Moment.parse(_text(pass['relevantDate']) ?? _firstRelevant(pass['relevantDates']));
  final codes = kind == JourneyLegKind.flight ? _barcodeLegs(pass) : const <BcbpLeg>[];
  if (codes.isEmpty) return [_leg(kind, semantics, null, relevant, airports, near, pass)];

  // I dati strutturati e relevantDate descrivono una sola delle tratte: quella che parte dallo stesso aeroporto, o la prima.
  final described = codes.indexWhere((c) => c.from == semantics.text('departureAirportCode'));
  return [
    for (final (i, code) in codes.indexed)
      i == (described < 0 ? 0 : described)
          ? _leg(kind, semantics, code, relevant, airports, near, pass)
          : _leg(kind, const _Semantics({}), code, null, airports, near, pass),
  ];
}

BoardingPassLeg _leg(JourneyLegKind kind, _Semantics s, BcbpLeg? code, _Moment? relevant, Map<String, Airport> airports, DateTime near, Map<String, dynamic> pass) {
  final fromCode = s.code('departureAirportCode') ?? code?.from;
  final toCode = s.code('destinationAirportCode') ?? code?.to;
  final from = airports[fromCode]?.toPoint() ?? s.point('departure');
  final to = airports[toCode]?.toPoint() ?? s.point('destination');
  final fromZone = airports[fromCode]?.timeZone ?? s.text('departureLocationTimeZone');
  final toZone = airports[toCode]?.timeZone ?? s.text('destinationLocationTimeZone');

  final departure = s.moment('DepartureDate')?.at(fromZone);
  final guess = departure == null ? (s.moment('BoardingDate') ?? relevant)?.at(fromZone) : null;
  final arrival = s.moment('ArrivalDate')?.at(toZone);
  final printed = code == null ? null : _dayOfYear(code.day, departure?.date ?? guess?.date ?? near);
  // Un'ora di un altro giorno rispetto alla carta (imbarco prima di mezzanotte, promemoria del giorno prima) non è la partenza.
  final usable = departure ?? (guess != null && (printed == null || printed == guess.date) ? guess : null);

  return BoardingPassLeg(
    kind: kind,
    from: from,
    to: to,
    fromCode: fromCode,
    toCode: toCode,
    departureDate: usable?.date ?? printed ?? guess?.date,
    departureTime: usable?.time,
    departureUncertain: departure == null && usable != null,
    arrivalDate: arrival?.date,
    arrivalTime: arrival?.time,
    carrier: _limit(s.text('transitProvider') ?? _text(pass['organizationName']), 100),
    carrierCode: _limit(s.code('airlineCode') ?? code?.carrier, 3),
    flightNumber: _limit((s.text('flightNumber') ?? code?.flight ?? s.text('vehicleNumber'))?.replaceFirst(RegExp('^0+(?=.)'), ''), 20),
    bookingCode: _limit(s.text('confirmationNumber') ?? code?.booking, 50),
    seats: _limit(s.seats ?? code?.seat, 100),
    terminal: _limit(s.text('departureTerminal'), 50),
  );
}

Map<String, dynamic> _passJson(List<int> bytes) {
  const unreadable = BoardingPassException(BoardingPassError.unreadable);
  if (bytes.length > _maxPassBytes) throw unreadable;
  try {
    final file = ZipDecoder().decodeBytes(bytes is Uint8List ? bytes : Uint8List.fromList(bytes)).findFile('pass.json');
    // La dimensione dichiarata può mentire: conta anche quella compressa, che al più si espande mille volte.
    if (file == null || file.size > _maxJsonBytes || (file.rawContent?.length ?? 0) > _maxJsonBytes ~/ 16) throw unreadable;
    final text = utf8.decode(file.content, allowMalformed: true);
    final json = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
    return json is Map<String, dynamic> ? json : throw unreadable;
  } on BoardingPassException {
    rethrow;
  } catch (_) {
    // File rovinato: la libreria lancia tipi diversi (anche RangeError) a seconda di dove si ferma.
    throw unreadable;
  }
}

/// `semantics` del pass e di ogni suo campo, in un'unica mappa.
Map<String, dynamic> _semanticsOf(Map<String, dynamic> pass, Map<String, dynamic> boarding) {
  final all = <String, dynamic>{};
  void add(Object? semantics) {
    if (semantics is Map<String, dynamic>) semantics.forEach((key, value) => all.putIfAbsent(key, () => value));
  }

  add(pass['semantics']);
  for (final group in ['headerFields', 'primaryFields', 'secondaryFields', 'auxiliaryFields', 'backFields']) {
    if (boarding[group] case final List<dynamic> fields) {
      for (final field in fields.whereType<Map<String, dynamic>>()) {
        add(field['semantics']);
      }
    }
  }
  return all;
}

String? _firstRelevant(Object? dates) => switch (dates) {
      [final Map<String, dynamic> first, ...] => _text(first['date']) ?? _text(first['startDate']),
      _ => null,
    };

String? _text(Object? value) {
  final text = switch (value) { final String s => s.trim(), final num n => n is int ? '$n' : n.toStringAsFixed(0), _ => '' };
  return text.isEmpty ? null : text;
}

String? _limit(String? text, int length) => text == null || text.length <= length ? text : text.substring(0, length).trimRight();

class _Semantics {
  const _Semantics(this._values);

  final Map<String, dynamic> _values;

  String? text(String key) => _text(_values[key]);

  String? code(String key) => text(key)?.toUpperCase();

  /// L'orario aggiornato, se c'è, altrimenti quello previsto.
  _Moment? moment(String name) => _Moment.parse(text('current$name')) ?? _Moment.parse(text('original$name'));

  /// Stazione, porto o aeroporto fuori tabella: serve la posizione, il nome da solo non basta.
  JourneyPoint? point(String prefix) {
    final location = _values['${prefix}Location'];
    final name = text('${prefix}StationName') ?? text('${prefix}AirportName') ?? text('${prefix}LocationDescription') ?? text('${prefix}CityName');
    if (location is! Map || name == null) return null;
    final lat = location['latitude'], lon = location['longitude'];
    if (lat is! num || lon is! num || lat.abs() > 90 || lon.abs() > 180) return null;
    return JourneyPoint(name: _limit(name, 200)!, latitude: lat.toDouble(), longitude: lon.toDouble());
  }

  String? get seats {
    if (_values['seats'] case final List<dynamic> list) {
      final names = [
        for (final seat in list.whereType<Map<String, dynamic>>())
          ?switch ((_text(seat['seatRow']), _text(seat['seatNumber']))) {
            (final row?, final number?) when !number.startsWith(row) => '$row$number',
            (_, final number) => number ?? _text(seat['seatIdentifier']),
          },
      ];
      if (names.isNotEmpty) return names.join(', ');
    }
    return null;
  }
}

/// Data e ora ISO 8601: con lo scostamento è un istante, da portare nel fuso del luogo.
class _Moment {
  const _Moment(this._date, this._time, this._instant);

  final DateTime _date;
  final String _time;
  final DateTime? _instant;

  static final _iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?$');

  static _Moment? parse(String? text) {
    final m = text == null ? null : _iso.firstMatch(text);
    if (m == null) return null;
    int n(int group) => int.parse(m.group(group)!);
    if (n(2) < 1 || n(2) > 12 || n(3) < 1 || n(3) > 31 || n(4) > 23 || n(5) > 59) return null;
    return _Moment(DateTime(n(1), n(2), n(3)), '${m.group(4)}:${m.group(5)}', m.group(6) == null ? null : DateTime.tryParse(text!));
  }

  /// Ora dell'orologio nel fuso [zone]; senza un fuso conosciuto resta quella scritta, che di solito è già locale.
  ({DateTime date, String time}) at(String? zone) {
    final instant = _instant;
    if (instant == null || zone == null) return (date: _date, time: _time);
    final location = zoneLocation(zone);
    if (location == tz.UTC) return (date: _date, time: _time);
    final local = tz.TZDateTime.from(instant, location);
    String two(int n) => '$n'.padLeft(2, '0');
    return (date: DateTime(local.year, local.month, local.day), time: '${two(local.hour)}:${two(local.minute)}');
  }
}

/// Una tratta del codice a barre; [day] è il giorno dell’anno.
typedef BcbpLeg = ({String from, String to, String? carrier, String? flight, int day, String? seat, String? booking});

List<BcbpLeg> _barcodeLegs(Map<String, dynamic> pass) {
  final barcodes = [if (pass['barcodes'] case final List<dynamic> list) ...list, pass['barcode']];
  for (final barcode in barcodes.whereType<Map<String, dynamic>>()) {
    if (barcode['message'] case final String message) {
      final legs = parseBcbp(message);
      if (legs.isNotEmpty) return legs;
    }
  }
  return const [];
}

/// Codice a barre IATA delle carte d'imbarco (BCBP, formato M): campi a posizione fissa, poi per ogni tratta una parte
/// facoltativa lunga quanto dicono due cifre esadecimali. Si ferma alla prima tratta che non torna.
List<BcbpLeg> parseBcbp(String message) {
  final legs = <BcbpLeg>[];
  if (!RegExp(r'^M[1-4]').hasMatch(message)) return legs;
  final count = int.parse(message[1]);
  var start = 23;
  for (var i = 0; i < count && message.length >= start + 37; i++) {
    String field(int offset, int length) => message.substring(start + offset, start + offset + length).trim();
    final from = field(7, 3), to = field(10, 3);
    final day = int.tryParse(field(21, 3));
    final airport = RegExp(r'^[A-Z]{3}$');
    if (!airport.hasMatch(from) || !airport.hasMatch(to) || day == null || day < 1 || day > 366) break;
    String? value(int offset, int length) => _text(field(offset, length).replaceFirst(RegExp('^0+'), ''));
    legs.add((from: from, to: to, carrier: _text(field(13, 3)), flight: value(16, 5), day: day, seat: value(25, 4), booking: _text(field(0, 7))));
    final extra = int.tryParse(field(35, 2), radix: 16);
    if (extra == null) break;
    start += 37 + extra;
  }
  return legs;
}

/// Giorno dell'anno [day] nell'anno che lo mette più vicino a [near].
DateTime _dayOfYear(int day, DateTime near) {
  final candidates = [
    for (final year in [near.year - 1, near.year, near.year + 1])
      if (DateTime(year, 1, day) case final date when date.year == year) date,
  ];
  return candidates.reduce((a, b) => daysBetween(near, a).abs() <= daysBetween(near, b).abs() ? a : b);
}

/// Biglietto già nel viaggio che questa carta completa: stesso numero (e stesso giorno, se c'è già), altrimenti l'unico
/// ancora senza orari con la stessa partenza.
JourneyLeg? matchingTicket(Iterable<JourneyLeg> legs, BoardingPassLeg pass) {
  final tickets = [for (final l in legs) if (l.kind == pass.kind) l];
  final sameNumber = tickets.where((l) =>
      pass.hasNumber(l.number) && (l.departureDate == null || pass.departureDate == null || daysBetween(l.departureDate!, pass.departureDate!) == 0));
  if (sameNumber.isNotEmpty) return sameNumber.first;
  final open = [for (final l in tickets) if (l.needsTimes && l.number == null && _near(l.from, pass.from) && _near(l.to, pass.to)) l];
  return open.length == 1 ? open.single : null;
}

/// Stesso luogo a meno di circa mezzo grado: un aeroporto scritto a mano può stare in centro città.
bool _near(JourneyPoint a, JourneyPoint? b) =>
    a.latitude == null || b?.latitude == null || ((a.latitude! - b!.latitude!).abs() < 0.5 && (a.longitude! - b.longitude!).abs() < 0.7);

/// Dati della carta in un biglietto esistente: riempie i campi vuoti; quelli scritti e diversi solo con [replace]. I
/// posti si aggiungono, perché ogni persona ha la sua carta. [conflicts]: quanti campi restano diversi senza [replace].
({JourneyLegDraft draft, int conflicts}) completeTicket(JourneyLeg leg, JourneyLegDraft read, {bool replace = false}) {
  var conflicts = 0;
  String? pick(String? old, String? value, {bool Function()? same}) {
    if (value == null || old == null) return old ?? value;
    if (same?.call() ?? old.trim().toUpperCase() == value.trim().toUpperCase()) return old;
    conflicts++;
    return replace ? value : old;
  }

  final hasTimes = read.departureTime != null && read.arrivalTime != null;
  final sameTimes = leg.departureTime == null ||
      (leg.departureTime == read.departureTime && leg.arrivalTime == read.arrivalTime && leg.departureDate == read.departureDate && leg.arrivalDate == read.arrivalDate);
  if (hasTimes && !sameTimes) conflicts++;
  final times = hasTimes && (leg.departureTime == null || (replace && !sameTimes));

  String compact(String text) => text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  final seats = {for (final text in [?leg.seats, ?read.seats]) ...text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty)};
  final notes = read.notes == null || (leg.notes?.contains(read.notes!) ?? false) ? leg.notes : [?leg.notes, read.notes!].join('\n');
  final draft = leg.toDraft().withTicket(
        departureDate: times ? read.departureDate : leg.departureDate,
        departureTime: times ? read.departureTime : leg.departureTime,
        arrivalDate: times ? read.arrivalDate : leg.arrivalDate,
        arrivalTime: times ? read.arrivalTime : leg.arrivalTime,
        carrier: leg.carrier ?? read.carrier,
        number: pick(leg.number, read.number, same: () => compact(leg.number!) == compact(read.number!)),
        bookingCode: pick(leg.bookingCode, read.bookingCode),
        seats: seats.isEmpty ? null : seats.join(', '),
        terminal: pick(leg.terminal, read.terminal),
        notes: notes,
      );
  return (draft: draft, conflicts: conflicts);
}
