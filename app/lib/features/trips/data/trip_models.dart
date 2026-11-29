import '../../places/data/place_models.dart';

enum TripRole {
  viewer('Viewer', 'Può vedere'),
  editor('Editor', 'Può modificare'),
  owner('Owner', 'Proprietario');

  const TripRole(this.apiName, this.label);

  final String apiName;
  final String label;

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

  int get dayCount => endDate.difference(startDate).inDays + 1;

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
  const TripDay({required this.id, required this.date, required this.startTime, required this.stops, this.title, this.notes});

  final String id;
  final DateTime date;
  final String? title;
  final String? notes;

  /// "HH:mm"
  final String startTime;
  final List<TripStop> stops;

  /// Minuti totali dalla partenza alla fine dell'ultima tappa.
  int get plannedMinutes {
    if (stops.isEmpty) return 0;
    final parts = startTime.split(':').map(int.parse).toList();
    return stops.last.departureMinute - (parts[0] * 60 + parts[1]);
  }

  factory TripDay.fromJson(Map<String, dynamic> json) => TripDay(
        id: json['id'] as String,
        date: _date(json['date']),
        title: json['title'] as String?,
        notes: json['notes'] as String?,
        startTime: json['startTime'] as String,
        stops: [for (final s in json['stops'] as List) TripStop.fromJson(s as Map<String, dynamic>)],
      );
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
      );
}
