import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';

/// Categorie dei luoghi, allineate all'enum PlaceCategory dell'API.
enum PlaceCategory {
  sight('Sight', Icons.account_balance_outlined),
  museum('Museum', Icons.museum_outlined),
  restaurant('Restaurant', Icons.restaurant),
  cafe('Cafe', Icons.local_cafe_outlined),
  bar('Bar', Icons.local_bar_outlined),
  shop('Shop', Icons.storefront_outlined),
  park('Park', Icons.park_outlined),
  viewpoint('Viewpoint', Icons.landscape_outlined),
  accommodation('Accommodation', Icons.hotel_outlined),
  transport('Transport', Icons.train_outlined),
  other('Other', Icons.place_outlined);

  const PlaceCategory(this.apiName, this.icon);

  final String apiName;
  final IconData icon;

  String get label => switch (this) {
        sight => l10n.placeCategorySight,
        museum => l10n.placeCategoryMuseum,
        restaurant => l10n.placeCategoryRestaurant,
        cafe => l10n.placeCategoryCafe,
        bar => l10n.placeCategoryBar,
        shop => l10n.placeCategoryShop,
        park => l10n.placeCategoryPark,
        viewpoint => l10n.placeCategoryViewpoint,
        accommodation => l10n.placeCategoryAccommodation,
        transport => l10n.placeCategoryTransport,
        other => l10n.placeCategoryOther,
      };

  static PlaceCategory fromApi(String? value) =>
      PlaceCategory.values.firstWhere((c) => c.apiName == value, orElse: () => PlaceCategory.other);
}

class Place {
  const Place({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.category,
    this.address,
    this.defaultVisitMinutes,
    this.tags = const [],
    this.collectionIds = const [],
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final PlaceCategory category;
  final String? address;
  final int? defaultVisitMinutes;
  final List<String> tags;
  final List<String> collectionIds;

  factory Place.fromJson(Map<String, dynamic> json) => Place(
        id: json['id'] as String,
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        category: PlaceCategory.fromApi(json['category'] as String?),
        address: json['address'] as String?,
        defaultVisitMinutes: json['defaultVisitMinutes'] as int?,
        tags: [for (final t in json['tags'] as List? ?? const []) t as String],
        collectionIds: [for (final c in json['collectionIds'] as List? ?? const []) c as String],
      );
}

class PlaceCollection {
  const PlaceCollection({required this.id, required this.name, required this.color, required this.placeCount});

  final String id;
  final String name;
  final Color color;
  final int placeCount;

  factory PlaceCollection.fromJson(Map<String, dynamic> json) => PlaceCollection(
        id: json['id'] as String,
        name: json['name'] as String,
        color: _parseColor(json['color'] as String?),
        placeCount: json['placeCount'] as int? ?? 0,
      );

  static Color _parseColor(String? hex) {
    final value = int.tryParse((hex ?? '').replaceFirst('#', ''), radix: 16);
    return value == null ? const Color(0xFF2F7F8A) : Color(0xFF000000 | value);
  }
}

/// Risultato della ricerca su OpenStreetMap, non ancora salvato.
class GeocodingResult {
  const GeocodingResult({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.category,
    this.address,
    this.osmRef,
    this.openingHours,
    this.website,
    this.phone,
  });

  final String name;
  final double latitude;
  final double longitude;
  final PlaceCategory category;
  final String? address;
  final String? osmRef;

  /// Orari (formato OpenStreetMap), sito e telefono: ci sono se l'istanza di ricerca li ha importati.
  final String? openingHours;
  final String? website;
  final String? phone;

  factory GeocodingResult.fromJson(Map<String, dynamic> json) => GeocodingResult(
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        category: PlaceCategory.fromApi(json['category'] as String?),
        address: json['address'] as String?,
        osmRef: json['osmRef'] as String?,
        openingHours: json['openingHours'] as String?,
        website: json['website'] as String?,
        phone: json['phone'] as String?,
      );
}

/// Luogo letto da un link: con la posizione si salva così com'è, altrimenti si cerca [query] (vicino al punto che era
/// al centro della mappa, se si sa).
class SharedPlace {
  const SharedPlace({this.name, this.latitude, this.longitude, this.query, this.nearLatitude, this.nearLongitude});

  final String? name;
  final double? latitude;
  final double? longitude;
  final String? query;
  final double? nearLatitude;
  final double? nearLongitude;

  bool get hasPosition => latitude != null && longitude != null;

  factory SharedPlace.fromJson(Map<String, dynamic> json) => SharedPlace(
        name: json['name'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        query: json['query'] as String?,
        nearLatitude: (json['nearLatitude'] as num?)?.toDouble(),
        nearLongitude: (json['nearLongitude'] as num?)?.toDouble(),
      );
}

/// Stato di un luogo nell'anteprima dell'importazione (enum PlaceImportStatus dell'API).
enum PlaceImportStatus {
  newPlace('New'),
  duplicate('Duplicate'),
  toCheck('ToCheck'),
  noLocation('NoLocation');

  const PlaceImportStatus(this.apiName);

  final String apiName;

  static PlaceImportStatus fromApi(String? value) =>
      PlaceImportStatus.values.firstWhere((s) => s.apiName == value, orElse: () => PlaceImportStatus.noLocation);
}

/// Luogo letto dal file, non ancora salvato.
class PlaceImportItem {
  const PlaceImportItem({
    required this.name,
    required this.category,
    required this.status,
    this.latitude,
    this.longitude,
    this.address,
    this.notes,
    this.group,
    this.existingPlaceId,
  });

  final String name;
  final double? latitude;
  final double? longitude;
  final String? address;
  final String? notes;

  /// Cartella (KML) o tipo (GPX) del file: diventa un tag.
  final String? group;
  final PlaceCategory category;
  final PlaceImportStatus status;

  /// Luogo già salvato uguale a questo; nullo se il doppione è nel file stesso.
  final String? existingPlaceId;

  bool get hasPosition => latitude != null && longitude != null;

  factory PlaceImportItem.fromJson(Map<String, dynamic> json) => PlaceImportItem(
        name: json['name'] as String,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        address: json['address'] as String?,
        notes: json['notes'] as String?,
        group: json['group'] as String?,
        category: PlaceCategory.fromApi(json['category'] as String?),
        status: PlaceImportStatus.fromApi(json['status'] as String?),
        existingPlaceId: json['existingPlaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'address': address,
        'notes': notes,
        'group': group,
        'category': category.apiName,
      };
}

/// Anteprima dell'importazione: nulla è ancora salvato.
class PlaceImportPreview {
  const PlaceImportPreview({
    required this.suggestedCollection,
    required this.places,
    this.skipped = 0,
    this.geocodingUnavailable = false,
    this.geocodingLimitReached = false,
  });

  final String suggestedCollection;
  final List<PlaceImportItem> places;

  /// Elementi del file senza nome o che non sono punti (linee, aree).
  final int skipped;
  final bool geocodingUnavailable;
  final bool geocodingLimitReached;

  factory PlaceImportPreview.fromJson(Map<String, dynamic> json) => PlaceImportPreview(
        suggestedCollection: json['suggestedCollection'] as String,
        places: [for (final p in json['places'] as List) PlaceImportItem.fromJson(p as Map<String, dynamic>)],
        skipped: json['skipped'] as int? ?? 0,
        geocodingUnavailable: json['geocodingUnavailable'] as bool? ?? false,
        geocodingLimitReached: json['geocodingLimitReached'] as bool? ?? false,
      );
}

/// Viaggio in cui si è stati in un luogo salvato, con la giornata della tappa.
class PlaceTripVisit {
  const PlaceTripVisit({required this.tripId, required this.tripName, required this.date});

  final String tripId;
  final String tripName;
  final DateTime date;

  factory PlaceTripVisit.fromJson(Map<String, dynamic> json) =>
      PlaceTripVisit(tripId: json['tripId'] as String, tripName: json['tripName'] as String, date: DateTime.parse(json['date'] as String));
}

/// Riassunto di un luogo salvato: voti alle tappe che lo riguardano e viaggi in cui ci si è stati (solo i propri).
class PlaceVisits {
  const PlaceVisits({required this.placeId, this.rating, this.ratingCount = 0, this.trips = const []});

  final String placeId;
  final double? rating;
  final int ratingCount;

  /// Dal più recente.
  final List<PlaceTripVisit> trips;

  factory PlaceVisits.fromJson(Map<String, dynamic> json) => PlaceVisits(
        placeId: json['placeId'] as String,
        rating: (json['rating'] as num?)?.toDouble(),
        ratingCount: json['ratingCount'] as int? ?? 0,
        trips: [for (final t in json['trips'] as List? ?? const []) PlaceTripVisit.fromJson(t as Map<String, dynamic>)],
      );
}
