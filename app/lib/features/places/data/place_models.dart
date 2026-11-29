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
