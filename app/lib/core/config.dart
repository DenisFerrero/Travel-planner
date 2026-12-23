import 'package:flutter/foundation.dart';

/// Indirizzo dell'API fissato alla build con `--dart-define=API_BASE_URL=...`. Sul web vuoto = stesso dominio della
/// pagina (app web servita insieme all'API, come in produzione dietro Caddy). Su Android serve solo in sviluppo (dall'
/// emulatore il PC è 10.0.2.2): l'APK pubblicato non lo ha e l'indirizzo lo sceglie chi usa l'app (`core/server/`).
const _definedApiBaseUrl = String.fromEnvironment('API_BASE_URL');

/// Senza indirizzo alla build: l'API di sviluppo sul PC (non nell'app Android, che lo chiede).
const _developmentApiBaseUrl = 'http://localhost:5147';

/// Indirizzo fissato alla build, null se non c'è.
String? get definedApiBaseUrl => _definedApiBaseUrl.isEmpty ? null : _definedApiBaseUrl.replaceFirst(RegExp(r'/+$'), '');

String? _chosenApiBaseUrl;

/// App Android: da qui in poi le chiamate vanno al server scelto. Vale per l'isolate in cui si chiama: anche il
/// controllo in background deve farlo prima di chiamare il server.
void useApiBaseUrl(String? address) => _chosenApiBaseUrl = address;

/// Indirizzo assoluto dell'API, senza barra finale.
String get apiBaseUrl =>
    _chosenApiBaseUrl ??
    definedApiBaseUrl ??
    (kIsWeb && const bool.hasEnvironment('API_BASE_URL') ? Uri.base.origin : _developmentApiBaseUrl);

/// Tile raster della mappa, impostabili con `--dart-define=MAP_TILE_URL=...` (vuoto = nessuno sfondo).
/// I tile di tile.openstreetmap.org vanno bene per lo sviluppo; in produzione usare un server proprio o un fornitore.
const mapTileUrl = String.fromEnvironment('MAP_TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

const mapAttribution = String.fromEnvironment('MAP_ATTRIBUTION', defaultValue: '© OpenStreetMap');
