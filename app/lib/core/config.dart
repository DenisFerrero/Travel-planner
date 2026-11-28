/// Indirizzo dell'API, impostabile con `--dart-define=API_BASE_URL=...`.
/// Sull'emulatore Android l'host della macchina è 10.0.2.2.
const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:5147');
