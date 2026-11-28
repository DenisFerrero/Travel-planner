import 'package:dio/browser.dart';
import 'package:dio/dio.dart';

/// Sul web il refresh token vive in un cookie HttpOnly: il browser deve inviarlo anche all'API su un'altra porta.
void configureHttpAdapter(Dio dio) {
  dio.httpClientAdapter = BrowserHttpClientAdapter(withCredentials: true);
}
