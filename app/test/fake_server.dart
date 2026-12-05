import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';

Map<String, dynamic> leg(int minutes) => {
      'mode': 'Walk', 'isDefaultMode': true, 'source': 'valhalla', 'durationMinutes': minutes, 'distanceMeters': minutes * 80,
      'optionIndex': 0, 'options': [{'durationMinutes': minutes, 'distanceMeters': minutes * 80}], 'path': [[41.9, 12.49], [41.89, 12.48]],
    };

Map<String, dynamic> stop(String id, String name, int duration, {Map<String, dynamic>? leg, String? fixedTime}) => {
      'id': id, 'dayId': 'd-1', 'name': name, 'latitude': 41.89, 'longitude': 12.49, 'category': 'Sight', 'durationMinutes': duration,
      'fixedTime': fixedTime, 'notes': null, 'arrivalMinute': 0, 'departureMinute': 0, 'waitMinutes': 0, 'lateMinutes': 0, 'leg': leg,
    };

/// Viaggio come lo restituisce il server: partenza dall'hotel alle 9, tre tappe, arrivo all'hotel.
Map<String, dynamic> tripJson({int version = 5}) {
  final day = <String, dynamic>{
    'id': 'd-1', 'date': '2027-04-10', 'title': 'Roma antica', 'notes': null, 'startTime': '09:00', 'defaultMode': 'Walk',
    'startSetting': {'kind': 'Auto'}, 'endSetting': {'kind': 'Auto'},
    'start': {'name': 'Hotel Monti', 'latitude': 41.89, 'longitude': 12.49, 'lodgingId': 'l-1', 'suggested': true, 'minute': 540, 'leg': null},
    'end': {'name': 'Hotel Monti', 'latitude': 41.89, 'longitude': 12.49, 'lodgingId': 'l-1', 'suggested': true, 'minute': 0, 'leg': leg(12)},
    'stops': [
      stop('s-1', 'Colosseo', 60, leg: leg(10)),
      stop('s-2', 'Fori Imperiali', 30, leg: leg(15), fixedTime: '11:00'),
      stop('s-3', 'Pantheon', 45, leg: leg(20)),
    ],
  };
  reschedule(day);
  return {
    'id': 't-1', 'name': 'Roma', 'description': null, 'startDate': '2027-04-10', 'endDate': '2027-04-10', 'timeZone': 'Europe/Rome',
    'currency': 'EUR', 'role': 'Owner', 'version': version, 'lodgings': [], 'days': [day],
    'members': [{'userId': 'u-admin', 'email': 'giulia@example.com', 'displayName': 'Giulia Bianchi', 'role': 'Owner'}],
  };
}

List<dynamic> stopsOf(Map<String, dynamic> trip) => (trip['days'] as List).first['stops'] as List;

/// Pagina di errore del proxy (Traefik, Caddy) con l'API ferma: testo, non JSON.
class ProxyError {
  const ProxyError(this.text);

  final String text;
}

/// Server finto: risponde con [handle] finché è [online], altrimenti la connessione fallisce.
class FakeServer implements HttpClientAdapter {
  var online = true;
  final requests = <(String, String, Object?)>[];
  (int, Object?) Function(RequestOptions options) handle = (_) => (200, tripJson());

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (!online) throw DioException.connectionError(requestOptions: options, reason: 'rete assente');
    requests.add((options.method, options.path, options.data));
    final (status, body) = handle(options);
    if (body is ProxyError) {
      return ResponseBody.fromString(body.text, status, headers: {
        Headers.contentTypeHeader: ['text/plain; charset=utf-8'],
      });
    }
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}
