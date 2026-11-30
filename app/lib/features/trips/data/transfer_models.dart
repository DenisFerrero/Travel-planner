import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';

/// Mezzo di uno spostamento lungo, allineato all'enum TransferKind dell'API.
enum TransferKind {
  flight('Flight', Icons.flight),
  train('Train', Icons.train_outlined),
  ferry('Ferry', Icons.directions_boat_outlined),
  bus('Bus', Icons.directions_bus_outlined),
  other('Other', Icons.commute);

  const TransferKind(this.apiName, this.icon);

  final String apiName;
  final IconData icon;

  String get label => switch (this) {
        flight => l10n.transferFlight,
        train => l10n.transferTrain,
        ferry => l10n.transferFerry,
        bus => l10n.transferBus,
        other => l10n.transferOther,
      };

  static TransferKind fromApi(String? value) => TransferKind.values.firstWhere((k) => k.apiName == value, orElse: () => TransferKind.other);
}

/// Luogo di partenza o di arrivo (stazione, aeroporto, porto…).
class TransferPoint {
  const TransferPoint({required this.name, required this.latitude, required this.longitude, this.address});

  final String name;
  final double latitude;
  final double longitude;
  final String? address;

  factory TransferPoint.fromJson(Map<String, dynamic> json) => TransferPoint(
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        address: json['address'] as String?,
      );

  Map<String, dynamic> toJson() => {'name': name, 'latitude': latitude, 'longitude': longitude, 'address': address};
}

/// Volo, treno, traghetto o bus tra due città. Date e orari ("HH:mm") sono quelli locali di ciascun luogo, nel fuso
/// indicato; [departureAt] e [arrivalAt] sono gli stessi istanti in UTC. [passengerIds] vuoto = tutti.
class Transfer {
  const Transfer({
    required this.id,
    required this.kind,
    required this.from,
    required this.to,
    required this.departureDate,
    required this.departureTime,
    required this.departureTimeZone,
    required this.arrivalDate,
    required this.arrivalTime,
    required this.arrivalTimeZone,
    required this.departureAt,
    required this.arrivalAt,
    required this.durationMinutes,
    this.checkInMinutes = 0,
    this.exitMinutes = 0,
    this.carrier,
    this.number,
    this.bookingCode,
    this.seats,
    this.notes,
    this.passengerIds = const [],
  });

  final String id;
  final TransferKind kind;
  final TransferPoint from;
  final TransferPoint to;
  final DateTime departureDate;
  final String departureTime;
  final String departureTimeZone;
  final DateTime arrivalDate;
  final String arrivalTime;
  final String arrivalTimeZone;
  final DateTime departureAt;
  final DateTime arrivalAt;
  final int durationMinutes;

  /// Quanto prima della partenza conviene essere sul posto, e quanto dopo l'arrivo si è liberi.
  final int checkInMinutes;
  final int exitMinutes;
  final String? carrier;
  final String? number;
  final String? bookingCode;
  final String? seats;
  final String? notes;
  final List<String> passengerIds;

  /// "Volo TP 841"
  String get title => number == null ? kind.label : '${kind.label} $number';

  /// Giorni tra partenza e arrivo (date locali): "19:35 (+1)".
  int get extraDays => DateTime.utc(arrivalDate.year, arrivalDate.month, arrivalDate.day).difference(DateTime.utc(departureDate.year, departureDate.month, departureDate.day)).inDays;

  /// Differenza dall'UTC alla partenza e all'arrivo.
  Duration get departureOffset => _wall(departureDate, departureTime).difference(departureAt);
  Duration get arrivalOffset => _wall(arrivalDate, arrivalTime).difference(arrivalAt);

  /// Si cambia ora durante il viaggio: gli orari vanno letti come locali.
  bool get crossesTimeZones => departureOffset != arrivalOffset;

  bool travels(String userId) => passengerIds.isEmpty || passengerIds.contains(userId);

  factory Transfer.fromJson(Map<String, dynamic> json) => Transfer(
        id: json['id'] as String,
        kind: TransferKind.fromApi(json['kind'] as String?),
        from: TransferPoint.fromJson(json['from'] as Map<String, dynamic>),
        to: TransferPoint.fromJson(json['to'] as Map<String, dynamic>),
        departureDate: _date(json['departureDate']),
        departureTime: json['departureTime'] as String,
        departureTimeZone: json['departureTimeZone'] as String,
        arrivalDate: _date(json['arrivalDate']),
        arrivalTime: json['arrivalTime'] as String,
        arrivalTimeZone: json['arrivalTimeZone'] as String,
        departureAt: DateTime.parse(json['departureAt'] as String).toUtc(),
        arrivalAt: DateTime.parse(json['arrivalAt'] as String).toUtc(),
        durationMinutes: json['durationMinutes'] as int,
        checkInMinutes: json['checkInMinutes'] as int? ?? 0,
        exitMinutes: json['exitMinutes'] as int? ?? 0,
        carrier: json['carrier'] as String?,
        number: json['number'] as String?,
        bookingCode: json['bookingCode'] as String?,
        seats: json['seats'] as String?,
        notes: json['notes'] as String?,
        passengerIds: [for (final id in json['passengerIds'] as List? ?? const []) id as String],
      );
}

/// Spostamento visto da una giornata: minuti dalla mezzanotte nell'ora locale di ciascun luogo (negativi = giorno
/// prima). [arrival]: si arriva in questa giornata, altrimenti si parte.
class DayTransfer {
  const DayTransfer({required this.transferId, required this.arrival, required this.departureMinute, required this.arrivalMinute});

  final String transferId;
  final bool arrival;
  final int departureMinute;
  final int arrivalMinute;

  factory DayTransfer.fromJson(Map<String, dynamic> json) => DayTransfer(
        transferId: json['transferId'] as String,
        arrival: json['arrival'] as bool,
        departureMinute: json['departureMinute'] as int,
        arrivalMinute: json['arrivalMinute'] as int,
      );
}

/// Dati di uno spostamento da salvare.
class TransferDraft {
  const TransferDraft({
    required this.kind,
    required this.from,
    required this.to,
    required this.departureDate,
    required this.departureTime,
    required this.arrivalDate,
    required this.arrivalTime,
    this.carrier,
    this.number,
    this.bookingCode,
    this.seats,
    this.notes,
    this.passengerIds = const [],
  });

  final TransferKind kind;
  final TransferPoint from;
  final TransferPoint to;
  final DateTime departureDate;
  final String departureTime;
  final DateTime arrivalDate;
  final String arrivalTime;
  final String? carrier;
  final String? number;
  final String? bookingCode;
  final String? seats;
  final String? notes;
  final List<String> passengerIds;

  Map<String, dynamic> toJson() => {
        'kind': kind.apiName,
        'from': from.toJson(),
        'to': to.toJson(),
        'departureDate': _iso(departureDate),
        'departureTime': departureTime,
        'arrivalDate': _iso(arrivalDate),
        'arrivalTime': arrivalTime,
        'carrier': carrier,
        'number': number,
        'bookingCode': bookingCode,
        'seats': seats,
        'notes': notes,
        'passengerIds': passengerIds,
      };
}

DateTime _date(Object? value) {
  final parts = (value as String).split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}

DateTime _wall(DateTime date, String hhmm) {
  final parts = hhmm.split(':').map(int.parse).toList();
  return DateTime.utc(date.year, date.month, date.day, parts[0], parts[1]);
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
