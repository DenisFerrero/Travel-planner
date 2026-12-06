/// Foto o video dell'album del viaggio, con la giornata e la tappa in cui è stato scattato (se si capisce).
/// Gli indirizzi sono assoluti e firmati: si aprono senza token.
class TripPhoto {
  const TripPhoto({
    required this.id,
    this.isVideo = false,
    this.takenAt,
    this.latitude,
    this.longitude,
    this.width,
    this.height,
    this.dayId,
    this.stopId,
    required this.thumbnailUrl,
    required this.previewUrl,
    required this.originalUrl,
    this.uploadedBy,
    this.locationDerived = false,
  });

  final String id;
  final bool isVideo;

  /// Ora locale dello scatto.
  final DateTime? takenAt;
  final double? latitude;
  final double? longitude;
  final int? width;
  final int? height;
  final String? dayId;
  final String? stopId;
  final String thumbnailUrl;
  final String previewUrl;
  final String originalUrl;

  /// Chi l'ha caricata (id dell'utente); null se non si sa.
  final String? uploadedBy;

  /// La foto non aveva il GPS: la posizione è quella della tappa.
  final bool locationDerived;

  factory TripPhoto.fromJson(Map<String, dynamic> json, String baseUrl) => TripPhoto(
        id: json['id'] as String,
        isVideo: json['isVideo'] as bool? ?? false,
        takenAt: json['takenAt'] == null ? null : DateTime.parse((json['takenAt'] as String).replaceFirst(RegExp(r'(Z|[+-]\d\d:\d\d)$'), '')),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        width: json['width'] as int?,
        height: json['height'] as int?,
        dayId: json['dayId'] as String?,
        stopId: json['stopId'] as String?,
        thumbnailUrl: '$baseUrl${json['thumbnailUrl']}',
        previewUrl: '$baseUrl${json['previewUrl']}',
        originalUrl: '$baseUrl${json['originalUrl']}',
        uploadedBy: json['uploadedByUserId'] as String?,
        locationDerived: json['locationDerived'] as bool? ?? false,
      );
}

/// Foto del viaggio. [available] falso = il server non ha Immich; [albumUrl] nullo finché nessuno carica una foto.
class TripPhotos {
  const TripPhotos({required this.available, this.albumUrl, this.maxBytes = 25 * 1024 * 1024, this.maxVideoBytes = 300 * 1024 * 1024, this.photos = const []});

  final bool available;
  final String? albumUrl;

  /// Peso massimo di una foto; i video hanno il loro, [maxVideoBytes] (dal server).
  final int maxBytes;
  final int maxVideoBytes;
  final List<TripPhoto> photos;

  /// Video riconosciuti dall'estensione, come sul server.
  static bool isVideoFile(String name) => RegExp(r'\.(mp4|mov|m4v|3gp|webm)$', caseSensitive: false).hasMatch(name);

  /// Nome per un file scelto con il selettore di foto di Android, che dà solo l'identificativo (`1000000021.mp4`):
  /// come quelli della fotocamera, dalla data dello scatto (`VID_20270305_111500.mp4`, `IMG_...jpg`), ora del
  /// telefono. Gli altri nomi, o senza data, restano com'erano.
  static String pickedName(String name, DateTime? takenAt) {
    final match = RegExp(r'^\d+(\.\w+)?$').firstMatch(name);
    if (match == null || takenAt == null) return name;
    final t = takenAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}';
    return '${isVideoFile(name) ? 'VID' : 'IMG'}_$stamp${match.group(1) ?? ''}';
  }

  /// Peso massimo per il file [name]: quello dei video o quello delle foto.
  int maxBytesFor(String name) => isVideoFile(name) ? maxVideoBytes : maxBytes;

  factory TripPhotos.fromJson(Map<String, dynamic> json, String baseUrl) => TripPhotos(
        available: json['available'] as bool? ?? false,
        albumUrl: json['albumUrl'] as String?,
        maxBytes: json['maxBytes'] as int? ?? 25 * 1024 * 1024,
        maxVideoBytes: json['maxVideoBytes'] as int? ?? 300 * 1024 * 1024,
        photos: [for (final p in json['photos'] as List<dynamic>? ?? const []) TripPhoto.fromJson(p as Map<String, dynamic>, baseUrl)],
      );
}
