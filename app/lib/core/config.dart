/// Indirizzo dell'API, impostabile con `--dart-define=API_BASE_URL=...`.
/// Sull'emulatore Android l'host della macchina è 10.0.2.2. Vuoto = stesso dominio della pagina (app web servita
/// insieme all'API, come in produzione dietro Caddy).
const _apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:5147');

/// Indirizzo assoluto dell'API, senza barra finale.
final apiBaseUrl = _apiBaseUrl.isEmpty ? Uri.base.origin : _apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');

/// Tile raster della mappa, impostabili con `--dart-define=MAP_TILE_URL=...` (vuoto = nessuno sfondo).
/// I tile di tile.openstreetmap.org vanno bene per lo sviluppo; in produzione usare un server proprio o un fornitore.
const mapTileUrl = String.fromEnvironment('MAP_TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

const mapAttribution = String.fromEnvironment('MAP_ATTRIBUTION', defaultValue: '© OpenStreetMap');
