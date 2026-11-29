import 'package:material_ui/material_ui.dart';

/// Categorie dei luoghi, allineate all'enum PlaceCategory dell'API.
enum PlaceCategory {
  sight('Sight', 'Da vedere', Icons.account_balance_outlined),
  museum('Museum', 'Museo', Icons.museum_outlined),
  restaurant('Restaurant', 'Ristorante', Icons.restaurant),
  cafe('Cafe', 'Caffè', Icons.local_cafe_outlined),
  bar('Bar', 'Bar', Icons.local_bar_outlined),
  shop('Shop', 'Negozio', Icons.storefront_outlined),
  park('Park', 'Parco', Icons.park_outlined),
  viewpoint('Viewpoint', 'Panorama', Icons.landscape_outlined),
  accommodation('Accommodation', 'Alloggio', Icons.hotel_outlined),
  transport('Transport', 'Trasporti', Icons.train_outlined),
  other('Other', 'Altro', Icons.place_outlined);

  const PlaceCategory(this.apiName, this.label, this.icon);

  final String apiName;
  final String label;
  final IconData icon;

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
  });

  final String name;
  final double latitude;
  final double longitude;
  final PlaceCategory category;
  final String? address;
  final String? osmRef;

  factory GeocodingResult.fromJson(Map<String, dynamic> json) => GeocodingResult(
        name: json['name'] as String,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        category: PlaceCategory.fromApi(json['category'] as String?),
        address: json['address'] as String?,
        osmRef: json['osmRef'] as String?,
      );
}
