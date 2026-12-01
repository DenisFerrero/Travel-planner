import 'budget_models.dart';

/// Cosa mostra la pagina ricordo oltre al programma.
class MemoryOptions {
  const MemoryOptions({
    this.includeMap = true,
    this.includePhotos = true,
    this.includeExpenses = false,
    this.includeParticipants = true,
    this.includeNotes = false,
    this.includeDiary = false,
  });

  final bool includeMap;
  final bool includePhotos;

  /// Totale speso e per categoria: mai i conti tra le persone.
  final bool includeExpenses;

  /// Solo i nomi di battesimo.
  final bool includeParticipants;

  /// Note delle tappe e descrizione del viaggio.
  final bool includeNotes;

  /// "Ci siamo stati", voti, frasi (con il nome di battesimo) e diario delle giornate.
  final bool includeDiary;

  MemoryOptions copyWith({bool? includeMap, bool? includePhotos, bool? includeExpenses, bool? includeParticipants, bool? includeNotes, bool? includeDiary}) =>
      MemoryOptions(
        includeMap: includeMap ?? this.includeMap,
        includePhotos: includePhotos ?? this.includePhotos,
        includeExpenses: includeExpenses ?? this.includeExpenses,
        includeParticipants: includeParticipants ?? this.includeParticipants,
        includeNotes: includeNotes ?? this.includeNotes,
        includeDiary: includeDiary ?? this.includeDiary,
      );

  Map<String, dynamic> toJson() => {
        'includeMap': includeMap,
        'includePhotos': includePhotos,
        'includeExpenses': includeExpenses,
        'includeParticipants': includeParticipants,
        'includeNotes': includeNotes,
        'includeDiary': includeDiary,
      };

  factory MemoryOptions.fromJson(Map<String, dynamic> json) => MemoryOptions(
        includeMap: json['includeMap'] as bool? ?? true,
        includePhotos: json['includePhotos'] as bool? ?? true,
        includeExpenses: json['includeExpenses'] as bool? ?? false,
        includeParticipants: json['includeParticipants'] as bool? ?? true,
        includeNotes: json['includeNotes'] as bool? ?? false,
        includeDiary: json['includeDiary'] as bool? ?? false,
      );
}

/// Link in sola lettura alla pagina ricordo; [url] è assoluto, da condividere così com'è.
class MemoryLink {
  const MemoryLink({required this.url, required this.language, required this.expiresAt, required this.options, this.createdBy});

  final String url;

  /// Lingua della pagina (it, en, es); chi la apre può cambiarla.
  final String language;
  final DateTime expiresAt;
  final MemoryOptions options;
  final PersonRef? createdBy;

  factory MemoryLink.fromJson(Map<String, dynamic> json, String baseUrl) => MemoryLink(
        url: '$baseUrl${json['url']}',
        language: json['language'] as String? ?? 'it',
        expiresAt: DateTime.parse(json['expiresAt'] as String).toLocal(),
        options: MemoryOptions.fromJson(json),
        createdBy: json['createdBy'] == null ? null : PersonRef.fromJson(json['createdBy'] as Map<String, dynamic>),
      );
}

/// Stato della pagina ricordo del viaggio: [link] nullo se non è mai stata creata (o è stata ritirata).
class MemorySettings {
  const MemorySettings({this.photosAvailable = false, this.lifetimeDays = const [7, 30, 365], this.link});

  /// Il server ha le foto (Immich): solo allora ha senso l'opzione.
  final bool photosAvailable;

  /// Durate possibili del link, in giorni.
  final List<int> lifetimeDays;
  final MemoryLink? link;

  factory MemorySettings.fromJson(Map<String, dynamic> json, String baseUrl) => MemorySettings(
        photosAvailable: json['photosAvailable'] as bool? ?? false,
        lifetimeDays: [for (final d in json['lifetimeDays'] as List<dynamic>? ?? const [7, 30, 365]) d as int],
        link: json['link'] == null ? null : MemoryLink.fromJson(json['link'] as Map<String, dynamic>, baseUrl),
      );
}
