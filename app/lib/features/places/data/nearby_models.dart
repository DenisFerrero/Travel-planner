import 'package:material_ui/material_ui.dart';

import '../../../core/l10n.dart';
import '../../trips/data/trip_models.dart';
import 'place_models.dart';

/// Categorie di "Cosa c'è qui vicino", allineate all'enum NearbyCategory dell'API.
enum NearbyCategory {
  restaurants('Restaurants', Icons.restaurant),
  cafes('Cafes', Icons.local_cafe_outlined),
  iceCream('IceCream', Icons.icecream_outlined),
  supermarkets('Supermarkets', Icons.local_grocery_store_outlined),
  pharmacies('Pharmacies', Icons.local_pharmacy_outlined),
  toilets('Toilets', Icons.wc),
  atms('Atms', Icons.local_atm),
  transitStops('TransitStops', Icons.directions_bus_outlined),
  parking('Parking', Icons.local_parking),
  sights('Sights', Icons.museum_outlined);

  const NearbyCategory(this.apiName, this.icon);

  final String apiName;
  final IconData icon;

  String get label => switch (this) {
        restaurants => l10n.nearbyCatRestaurants,
        cafes => l10n.nearbyCatCafes,
        iceCream => l10n.nearbyCatIceCream,
        supermarkets => l10n.nearbyCatSupermarkets,
        pharmacies => l10n.nearbyCatPharmacies,
        toilets => l10n.nearbyCatToilets,
        atms => l10n.nearbyCatAtms,
        transitStops => l10n.nearbyCatTransit,
        parking => l10n.nearbyCatParking,
        sights => l10n.nearbyCatSights,
      };

  /// Nome da mostrare per gli oggetti senza nome (un bagno, un bancomat isolato).
  String get unnamed => switch (this) {
        toilets => l10n.nearbyUnnamedToilet,
        atms => l10n.nearbyUnnamedAtm,
        parking => l10n.nearbyUnnamedParking,
        _ => l10n.nearbyUnnamed,
      };
}

/// Luogo trovato intorno a un punto, con la distanza a piedi stimata e, se si conoscono gli orari, l'apertura
/// all'ora indicata.
class NearbyPlace {
  const NearbyPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.category,
    required this.distanceMeters,
    required this.walkMinutes,
    this.address,
    this.osmRef,
    this.openingHours,
    this.website,
    this.phone,
    this.opening,
  });

  /// Nullo per gli oggetti senza nome.
  final String? name;
  final double latitude;
  final double longitude;
  final PlaceCategory category;
  final String? address;
  final String? osmRef;
  final String? openingHours;
  final String? website;
  final String? phone;
  final int distanceMeters;
  final int walkMinutes;
  final OpeningInfo? opening;

  factory NearbyPlace.fromJson(Map<String, dynamic> json) => NearbyPlace(
        name: json['name'] as String?,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        category: PlaceCategory.fromApi(json['category'] as String?),
        address: json['address'] as String?,
        osmRef: json['osmRef'] as String?,
        openingHours: json['openingHours'] as String?,
        website: json['website'] as String?,
        phone: json['phone'] as String?,
        distanceMeters: json['distanceMeters'] as int,
        walkMinutes: json['walkMinutes'] as int,
        opening: json['opening'] == null ? null : OpeningInfo.fromJson(json['opening'] as Map<String, dynamic>),
      );

  /// Come risultato di ricerca, per salvarlo tra i luoghi; senza nome prende quello della categoria.
  GeocodingResult toGeocodingResult(NearbyCategory searched) => GeocodingResult(
        name: name ?? searched.unnamed,
        latitude: latitude,
        longitude: longitude,
        category: category,
        address: address,
        osmRef: osmRef,
        openingHours: openingHours,
        website: website,
        phone: phone,
      );
}
