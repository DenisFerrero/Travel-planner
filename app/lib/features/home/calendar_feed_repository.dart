import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';

final calendarFeedRepositoryProvider = Provider<CalendarFeedRepository>((ref) => CalendarFeedRepository(ref.watch(apiClientProvider)));

/// Calendario in abbonamento: il link personale (https) con tutti i viaggi, nullo se non c'è.
class CalendarFeedRepository {
  CalendarFeedRepository(this._dio);

  final Dio _dio;

  Future<Uri?> get() async => _url(await callApi(() => _dio.get<Map<String, dynamic>>('/api/me/calendar')));

  /// Crea il link o ne fa uno nuovo: quello di prima smette di funzionare.
  Future<Uri?> create() async => _url(await callApi(() => _dio.post<Map<String, dynamic>>('/api/me/calendar')));

  Future<void> revoke() async => callApi(() => _dio.delete<Map<String, dynamic>>('/api/me/calendar'));

  static Uri? _url(Response<dynamic> response) => switch ((response.data as Map<String, dynamic>)['url']) {
        final String url => Uri.parse('$apiBaseUrl$url'),
        _ => null,
      };
}

/// Lo stesso indirizzo con lo schema webcal://, che i calendari riconoscono come abbonamento.
Uri webcalUrl(Uri url) => url.replace(scheme: 'webcal');

/// Pagina di Google Calendar che propone di aggiungere l'abbonamento (Google scarica il file dai suoi server).
Uri googleCalendarUrl(Uri url) => Uri.https('calendar.google.com', '/calendar/r', {'cid': webcalUrl(url).toString()});
