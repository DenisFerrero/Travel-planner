/// Zona coperta dall'installazione (GET /api/regions): lì ci sono percorsi reali e mappa dettagliata.
class CoverageRegion {
  const CoverageRegion({
    required this.id,
    required this.name,
    required this.west,
    required this.south,
    required this.east,
    required this.north,
    this.routing = false,
    this.transit = false,
    this.basemap = false,
  });

  final String id;
  final String name;
  final double west;
  final double south;
  final double east;
  final double north;

  /// Percorsi reali a piedi, in bici e in auto.
  final bool routing;

  /// Orari dei mezzi pubblici.
  final bool transit;

  /// Mappa vettoriale dettagliata, scaricabile per l'uso offline.
  final bool basemap;

  bool contains(double latitude, double longitude) =>
      latitude >= south && latitude <= north && longitude >= west && longitude <= east;

  factory CoverageRegion.fromJson(Map<String, dynamic> json) {
    final bbox = [for (final v in json['bbox'] as List) (v as num).toDouble()];
    return CoverageRegion(
      id: json['id'] as String,
      name: json['name'] as String,
      west: bbox[0],
      south: bbox[1],
      east: bbox[2],
      north: bbox[3],
      routing: json['routing'] as bool? ?? false,
      transit: json['transit'] as bool? ?? false,
      basemap: json['basemap'] as bool? ?? false,
    );
  }
}
