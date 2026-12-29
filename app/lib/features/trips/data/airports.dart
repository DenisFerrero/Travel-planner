import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'journey_models.dart';

/// Aeroporto con voli di linea (`assets/airports.json`, generato da `app/tool/airports.py`).
class Airport {
  const Airport({required this.code, required this.name, required this.city, required this.latitude, required this.longitude, required this.timeZone});

  final String code;
  final String name;
  final String city;
  final double latitude;
  final double longitude;
  final String timeZone;

  JourneyPoint toPoint() =>
      JourneyPoint(name: '$name ($code)', latitude: latitude, longitude: longitude, address: city.isEmpty ? null : city, timeZone: timeZone);
}

Map<String, Airport> parseAirports(String json) => {
      for (final MapEntry(:key, :value) in (jsonDecode(json) as Map<String, dynamic>).entries)
        if (value case [final String name, final String city, final num lat, final num lon, final String zone])
          key: Airport(code: key, name: name, city: city, latitude: lat.toDouble(), longitude: lon.toDouble(), timeZone: zone),
    };

/// Aeroporti per codice IATA; letti solo quando serve una carta d'imbarco.
final airportsProvider = FutureProvider<Map<String, Airport>>((ref) async {
  // Non loadString: per i file grandi passa da un altro isolate, inutile per così poco.
  final data = await rootBundle.load('assets/airports.json');
  return parseAirports(utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)));
});
