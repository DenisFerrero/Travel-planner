import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/formatting.dart';
import 'nearby_models.dart';
import 'place_models.dart';

final placesRepositoryProvider = Provider<PlacesRepository>((ref) => PlacesRepository(ref.watch(apiClientProvider)));

class PlacesRepository {
  PlacesRepository(this._dio);

  final Dio _dio;

  Future<List<Place>> list({String? search, String? collectionId}) async {
    final response = await callApi(() => _dio.get('/api/places', queryParameters: {
          if (search != null && search.isNotEmpty) 'q': search,
          'collectionId': ?collectionId,
        }));
    return [for (final item in response.data as List) Place.fromJson(item as Map<String, dynamic>)];
  }

  /// Salva un risultato della ricerca OSM tra i luoghi dell'utente.
  Future<Place> create(GeocodingResult result, {List<String> collectionIds = const []}) async {
    final response = await callApi(() => _dio.post('/api/places', data: {
          'name': result.name,
          'latitude': result.latitude,
          'longitude': result.longitude,
          'address': result.address,
          'category': result.category.apiName,
          'osmRef': result.osmRef,
          'openingHours': result.openingHours,
          'website': result.website,
          'phone': result.phone,
          'collectionIds': collectionIds,
        }));
    return Place.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> delete(String id) => callApi(() => _dio.delete('/api/places/$id'));

  Future<List<PlaceCollection>> collections() async {
    final response = await callApi(() => _dio.get('/api/collections'));
    return [for (final item in response.data as List) PlaceCollection.fromJson(item as Map<String, dynamic>)];
  }

  Future<PlaceCollection> createCollection(String name) async {
    final response = await callApi(() => _dio.post('/api/collections', data: {'name': name}));
    return PlaceCollection.fromJson(response.data as Map<String, dynamic>);
  }

  /// Legge il file sul server e mostra cosa si importerebbe: luoghi nuovi, già salvati, senza posizione.
  Future<PlaceImportPreview> previewImport(String fileName, Uint8List bytes) async {
    final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: fileName)});
    final response = await callApi(() => _dio.post('/api/places/import/preview', data: form));
    return PlaceImportPreview.fromJson(response.data as Map<String, dynamic>);
  }

  /// Salva i luoghi scelti; restituisce quanti e la collezione in cui sono finiti.
  Future<({int imported, String? collectionId})> importPlaces(
    List<PlaceImportItem> places, {
    String? collectionId,
    String? newCollectionName,
    List<String> tags = const [],
  }) async {
    final response = await callApi(() => _dio.post('/api/places/import', data: {
          'places': [for (final p in places) p.toJson()],
          'collectionId': ?collectionId,
          'newCollectionName': ?newCollectionName,
          'tags': tags,
        }));
    final data = response.data as Map<String, dynamic>;
    return (imported: data['imported'] as int, collectionId: data['collectionId'] as String?);
  }

  /// Voti e viaggi in cui si è stati nei luoghi salvati (solo dai viaggi a cui si partecipa), per luogo.
  Future<Map<String, PlaceVisits>> visits() async {
    final response = await callApi(() => _dio.get('/api/places/visits'));
    return {
      for (final item in response.data as List)
        if (PlaceVisits.fromJson(item as Map<String, dynamic>) case final v) v.placeId: v,
    };
  }

  /// Che luogo è un link o un testo condiviso da un'altra app; i link brevi di Google Maps li apre il server.
  Future<SharedPlace> resolveLink(String text) async {
    final response = await callApi(() => _dio.post('/api/places/resolve-link', data: {'text': text}));
    return SharedPlace.fromJson(response.data as Map<String, dynamic>);
  }

  Future<List<GeocodingResult>> searchOsm(String query, {double? lat, double? lon}) async {
    final response = await callApi(() => _dio.get('/api/geocoding/search', queryParameters: {
          'q': query,
          'lat': ?lat,
          'lon': ?lon,
        }));
    return [for (final item in response.data as List) GeocodingResult.fromJson(item as Map<String, dynamic>)];
  }

  /// Luoghi di una categoria intorno a un punto, dal più vicino; con [date] e [minute] (ora locale) dice se sono aperti.
  Future<List<NearbyPlace>> nearby(double lat, double lon, NearbyCategory category, {int? radius, DateTime? date, int? minute}) async {
    final response = await callApi(() => _dio.get('/api/geocoding/nearby', queryParameters: {
          'lat': lat,
          'lon': lon,
          'category': category.apiName,
          'radius': ?radius,
          if (date != null && minute != null) ...{'date': Fmt.isoDate(date), 'minute': minute},
        }));
    return [for (final item in response.data as List) NearbyPlace.fromJson(item as Map<String, dynamic>)];
  }
}

/// Filtri dell'elenco luoghi: testo e collezione.
typedef PlaceFilter = ({String search, String? collectionId});

final placesProvider = FutureProvider.autoDispose.family<List<Place>, PlaceFilter>(
  (ref, filter) => ref.watch(placesRepositoryProvider).list(search: filter.search, collectionId: filter.collectionId),
);

final collectionsProvider = FutureProvider.autoDispose<List<PlaceCollection>>((ref) => ref.watch(placesRepositoryProvider).collections());

/// Voti e viaggi dei luoghi salvati; vuoto se non arrivano (è un di più e non deve dare errori).
final placeVisitsProvider = FutureProvider.autoDispose<Map<String, PlaceVisits>>((ref) async {
  try {
    return await ref.watch(placesRepositoryProvider).visits();
  } catch (_) {
    return const {};
  }
});
